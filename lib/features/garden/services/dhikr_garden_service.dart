import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:religious_tasks_app/core/services/storage_service.dart';
import '../models/dhikr_garden.dart';

class GardenException implements Exception {
  final String message;

  const GardenException(this.message);

  @override
  String toString() => message;
}

class GardenTapOutcome {
  final bool accepted;
  final int cooldownRemainingMs;
  final bool requiresHumanCheck;
  final bool requiresGoogleLink;
  final bool isBanned;
  final Duration banRemaining;
  final String? feedbackMessage;
  final int newPalacesBuilt;

  const GardenTapOutcome({
    required this.accepted,
    this.cooldownRemainingMs = 0,
    this.requiresHumanCheck = false,
    this.requiresGoogleLink = false,
    this.isBanned = false,
    this.banRemaining = Duration.zero,
    this.feedbackMessage,
    this.newPalacesBuilt = 0,
  });
}

class DhikrGardenService {
  DhikrGardenService._internal();
  static final DhikrGardenService instance = DhikrGardenService._internal();

  static const String _profileKey = 'dhikr_garden_profile_v1';
  static const String _pendingKey = 'dhikr_garden_pending_v1';
  static const String _baselinesKey = 'dhikr_garden_realm_baselines_v1';
  static const String _ownerUidKey = 'dhikr_garden_owner_uid_v1';
  static const String _lastAuthUidKey = 'dhikr_garden_last_auth_uid_v1';
  static const String _localBanUntilKey = 'dhikr_garden_ban_until_v1';
  static const String _localBanStartedAtKey = 'dhikr_garden_ban_started_at_v1';
  static const String _localBanReasonKey = 'dhikr_garden_ban_reason_v1';
  static const String _localBanSyncedKey = 'dhikr_garden_ban_synced_v1';

  final ValueNotifier<DhikrGardenProfile> myGardenNotifier =
      ValueNotifier<DhikrGardenProfile>(const DhikrGardenProfile());

  final Map<int, Map<String, int>> _realmBaselines = <int, Map<String, int>>{};

  final Map<String, int> _pending = <String, int>{
    'palms': 0,
    'trees': 0,
    'salawat': 0,
    'treasures': 0,
    'ikhlas': 0,
    'rawatib': 0,
    'morning': 0,
    'evening': 0,
    'kahf': 0,
    'night': 0,
  };

  final List<int> _recentTapIntervalsMs = <int>[];
  final List<DateTime> _rapidViolationTimestamps = <DateTime>[];
  DateTime? _lastTapAt;
  DateTime? _localBanUntil;
  DateTime? _localBanStartedAt;
  String _localBanReason = '';
  bool _localBanSynced = false;
  Duration _serverClockOffset = Duration.zero;
  bool _requiresHumanVerification = false;
  bool _isSyncing = false;
  Timer? _syncDebounce;
  bool _initialized = false;
  StreamSubscription<AuthState>? _authSub;

  Duration get serverClockOffset => _serverClockOffset;
  DateTime get _effectiveNow => DateTime.now().add(_serverClockOffset);
  Duration get activeBanRemaining =>
      myGardenNotifier.value.remainingSpamBan(_serverClockOffset);
  bool get isCurrentlyBanned => activeBanRemaining > Duration.zero;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get hasAuthenticatedSession => _client?.auth.currentSession != null;

  bool get requiresHumanVerification => _requiresHumanVerification;

  void bindAuthListener() {
    final client = _client;
    if (client == null || _authSub != null) return;
    _authSub = client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedOut) {
        unawaited(clearLocalGarden());
      } else if (data.event == AuthChangeEvent.signedIn ||
          data.event == AuthChangeEvent.tokenRefreshed ||
          data.event == AuthChangeEvent.initialSession) {
        unawaited(handleSessionChanged(data.session?.user.id));
      }
    });
  }

  Future<void> clearLocalGarden({bool resetLastAuthUid = false}) async {
    _syncDebounce?.cancel();
    for (final key in _pending.keys) {
      _pending[key] = 0;
    }
    _recentTapIntervalsMs.clear();
    _rapidViolationTimestamps.clear();
    _lastTapAt = null;
    _localBanUntil = null;
    _localBanStartedAt = null;
    _localBanReason = '';
    _localBanSynced = false;
    _serverClockOffset = Duration.zero;
    _requiresHumanVerification = false;
    _realmBaselines.clear();
    myGardenNotifier.value = const DhikrGardenProfile();
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    await prefs.remove(_profileKey);
    await prefs.remove(_pendingKey);
    await prefs.remove(_baselinesKey);
    await prefs.remove(_ownerUidKey);
    await prefs.remove(_localBanUntilKey);
    await prefs.remove(_localBanStartedAtKey);
    await prefs.remove(_localBanReasonKey);
    await prefs.remove(_localBanSyncedKey);
    if (resetLastAuthUid) {
      await prefs.remove(_lastAuthUidKey);
    }
  }

  Future<void> handleSessionChanged(String? uid) async {
    if (uid == null || uid.isEmpty) {
      await clearLocalGarden();
      return;
    }
    initLocal();
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    final savedOwner = prefs.getString(_ownerUidKey);
    final lastAuth = prefs.getString(_lastAuthUidKey);
    if ((savedOwner != null && savedOwner != uid) ||
        (lastAuth != null && lastAuth != uid)) {
      await clearLocalGarden();
    }
    await prefs.setString(_ownerUidKey, uid);
    await prefs.setString(_lastAuthUidKey, uid);
    _loadBaselinesFromPrefs();
    await fetchOrSyncMyGarden();
  }

  void initLocal() {
    bindAuthListener();
    if (_initialized || !StorageService.isInitialized) return;
    _initialized = true;
    final prefs = StorageService.instance.prefs;
    final currentUid = _client?.auth.currentUser?.id;
    final savedOwner = prefs.getString(_ownerUidKey);
    final lastAuth = prefs.getString(_lastAuthUidKey);

    final ownerMismatch = currentUid == null
        ? savedOwner != null
        : ((savedOwner != null && savedOwner != currentUid) ||
            (lastAuth != null && lastAuth != currentUid));

    if (ownerMismatch) {
      for (final key in _pending.keys) {
        _pending[key] = 0;
      }
      _realmBaselines.clear();
      myGardenNotifier.value = const DhikrGardenProfile();
      unawaited(prefs.remove(_profileKey));
      unawaited(prefs.remove(_pendingKey));
      unawaited(prefs.remove(_baselinesKey));
      unawaited(prefs.remove(_ownerUidKey));
      unawaited(prefs.remove(_localBanUntilKey));
      unawaited(prefs.remove(_localBanStartedAtKey));
      unawaited(prefs.remove(_localBanReasonKey));
      unawaited(prefs.remove(_localBanSyncedKey));
      if (currentUid != null) {
        unawaited(prefs.setString(_ownerUidKey, currentUid));
        unawaited(prefs.setString(_lastAuthUidKey, currentUid));
      }
      return;
    }

    _loadBaselinesFromPrefs();
    _loadBanPrefs();

    final rawProfile = prefs.getString(_profileKey);
    if (rawProfile != null && rawProfile.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawProfile);
        if (decoded is Map) {
          var parsed = DhikrGardenProfile.fromMap(
            Map<String, dynamic>.from(decoded),
          );
          if (_localBanUntil != null && _localBanUntil!.isAfter(_effectiveNow)) {
            parsed = parsed.copyWith(
              spamBanUntil: _localBanUntil,
              lastBanReason: _localBanReason,
            );
          }
          if (_realmBaselines.isEmpty && parsed.realmBaselines.isNotEmpty) {
            _realmBaselines.addAll(_copyBaselines(parsed.realmBaselines));
          }
          _commitProfile(parsed, persist: false);
        }
      } catch (_) {}
    } else if (_localBanUntil != null && _localBanUntil!.isAfter(_effectiveNow)) {
      _commitProfile(
        myGardenNotifier.value.copyWith(
          spamBanUntil: _localBanUntil,
          lastBanReason: _localBanReason,
        ),
        persist: false,
      );
    }

    final rawPending = prefs.getString(_pendingKey);
    if (rawPending != null && rawPending.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPending);
        if (decoded is Map) {
          for (final key in _pending.keys) {
            _pending[key] = ((decoded[key] as num?)?.toInt() ?? 0).clamp(0, 10000);
          }
        }
      } catch (_) {}
    }
  }

  static String _normalizeArabic(String input) {
    return input
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll(RegExp(r'[أإآ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static GardenDhikrType? classifyDhikrText(String text) {
    final norm = _normalizeArabic(text);
    if (norm.contains('قل هو الله احد')) {
      return GardenDhikrType.ikhlas;
    }
    if (norm.contains('سبحان الله') &&
        norm.contains('الحمد لله') &&
        norm.contains('لا اله الا الله') &&
        norm.contains('الله اكبر')) {
      return GardenDhikrType.tree;
    }
    if (norm.contains('لا حول ولا قوه الا بالله')) {
      return GardenDhikrType.treasure;
    }
    if (norm.contains('صل') && norm.contains('محمد')) {
      return GardenDhikrType.salawat;
    }
    if (norm.contains('سبحان الله وبحمده') ||
        norm.contains('سبحان الله العظيم وبحمده')) {
      return GardenDhikrType.palm;
    }
    return null;
  }

  static Duration cooldownForText(String text) {
    final classified = classifyDhikrText(text);
    if (classified != null) {
      return Duration(milliseconds: classified.defaultCooldownMs);
    }
    final words = text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    if (words >= 8) return const Duration(milliseconds: 1800);
    if (words >= 4) return const Duration(milliseconds: 1300);
    return const Duration(milliseconds: 1000);
  }

  void completeHumanVerification() {
    _requiresHumanVerification = false;
    _recentTapIntervalsMs.clear();
    _lastTapAt = DateTime.now();
  }

  void _loadBanPrefs() {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    final rawUntil = prefs.getString(_localBanUntilKey);
    final parsedUntil = rawUntil != null ? DateTime.tryParse(rawUntil)?.toLocal() : null;
    if (parsedUntil != null && parsedUntil.isAfter(_effectiveNow)) {
      _localBanUntil = parsedUntil;
      final rawStarted = prefs.getString(_localBanStartedAtKey);
      _localBanStartedAt =
          rawStarted != null ? DateTime.tryParse(rawStarted)?.toLocal() : null;
      _localBanReason = prefs.getString(_localBanReasonKey) ?? '';
      _localBanSynced = prefs.getBool(_localBanSyncedKey) ?? false;
    } else {
      _clearLocalBanState(updateNotifier: false);
    }
  }

  void _persistBanPrefs() {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    if (_localBanUntil != null) {
      unawaited(
        prefs.setString(_localBanUntilKey, _localBanUntil!.toIso8601String()),
      );
    } else {
      unawaited(prefs.remove(_localBanUntilKey));
    }
    if (_localBanStartedAt != null) {
      unawaited(
        prefs.setString(
          _localBanStartedAtKey,
          _localBanStartedAt!.toIso8601String(),
        ),
      );
    } else {
      unawaited(prefs.remove(_localBanStartedAtKey));
    }
    if (_localBanReason.isNotEmpty) {
      unawaited(prefs.setString(_localBanReasonKey, _localBanReason));
    } else {
      unawaited(prefs.remove(_localBanReasonKey));
    }
    unawaited(prefs.setBool(_localBanSyncedKey, _localBanSynced));
  }

  void _clearLocalBanState({bool updateNotifier = false}) {
    _localBanUntil = null;
    _localBanStartedAt = null;
    _localBanReason = '';
    _localBanSynced = false;
    _rapidViolationTimestamps.clear();
    if (StorageService.isInitialized) {
      final prefs = StorageService.instance.prefs;
      unawaited(prefs.remove(_localBanUntilKey));
      unawaited(prefs.remove(_localBanStartedAtKey));
      unawaited(prefs.remove(_localBanReasonKey));
      unawaited(prefs.remove(_localBanSyncedKey));
    }
    if (updateNotifier && myGardenNotifier.value.spamBanUntil != null) {
      _commitProfile(
        myGardenNotifier.value.copyWith(clearSpamBanUntil: true),
      );
    }
  }

  void clearExpiredBanIfNeeded() {
    final until = myGardenNotifier.value.spamBanUntil ?? _localBanUntil;
    if (until != null && !until.isAfter(_effectiveNow)) {
      _clearLocalBanState(updateNotifier: true);
    }
  }

  String _formatBanRemainingArabic(Duration rem) {
    final totalSecs = rem.inSeconds.clamp(1, 86400);
    final mins = totalSecs ~/ 60;
    final secs = totalSecs % 60;
    if (mins > 0) {
      return '$mins:${secs.toString().padLeft(2, '0')} دقيقة';
    }
    return '$secs ثانية';
  }

  String _buildBanMessage(Duration rem) {
    final banMins = myGardenNotifier.value.spamBanMinutes;
    return 'لقد تم حظرك مؤقتاً لمدة $banMins دقائق بسبب الضغط السريع المتكرر دون قراءة الذكر، وسيُعاد تفعيل الذكر تلقائياً بعد ${_formatBanRemainingArabic(rem)}.';
  }

  DhikrGardenProfile _reconcileServerBan(DhikrGardenProfile serverProfile) {
    if (serverProfile.serverNow != null) {
      _serverClockOffset = serverProfile.serverNow!.difference(DateTime.now());
    }
    if (serverProfile.hasActiveSpamBan(_serverClockOffset)) {
      _localBanUntil = serverProfile.spamBanUntil;
      _localBanReason = serverProfile.lastBanReason;
      _localBanSynced = true;
      _persistBanPrefs();
      return serverProfile;
    }

    final adminUnbannedAfterLocal = serverProfile.unbannedAt != null &&
        (_localBanStartedAt == null ||
            !serverProfile.unbannedAt!.isBefore(
              _localBanStartedAt!.subtract(const Duration(seconds: 3)),
            ));
    if (_localBanSynced || adminUnbannedAfterLocal) {
      _clearLocalBanState(updateNotifier: false);
      return serverProfile;
    }

    if (_localBanUntil != null && _localBanUntil!.isAfter(_effectiveNow)) {
      unawaited(_reportSpamBanToCloud(_localBanReason));
      return serverProfile.copyWith(
        spamBanUntil: _localBanUntil,
        lastBanReason: _localBanReason,
      );
    }

    _clearLocalBanState(updateNotifier: false);
    return serverProfile;
  }

  Future<void> _reportSpamBanToCloud(String reason) async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) return;
    try {
      final res = await client
          .rpc(
            'report_my_garden_spam_ban',
            params: {'p_reason': reason},
          )
          .timeout(const Duration(seconds: 12));
      if (res is Map) {
        _localBanSynced = true;
        final parsed = DhikrGardenProfile.fromMap(
          Map<String, dynamic>.from(res),
        );
        _commitProfile(_reconcileServerBan(parsed));
      }
    } catch (e) {
      debugPrint('_reportSpamBanToCloud failed: $e');
    }
  }

  GardenTapOutcome _triggerRapidTapBan() {
    _rapidViolationTimestamps.clear();
    _recentTapIntervalsMs.clear();
    final banMinutes = myGardenNotifier.value.spamBanMinutes;
    final effectiveNow = _effectiveNow;
    final banDuration = Duration(minutes: banMinutes);
    const reason = 'الضغط السريع المتكرر على زر التسبيح دون قراءة الذكر';
    _localBanStartedAt = effectiveNow;
    _localBanUntil = effectiveNow.add(banDuration);
    _localBanReason = reason;
    _localBanSynced = false;
    _persistBanPrefs();

    _commitProfile(
      myGardenNotifier.value.copyWith(
        spamBanUntil: _localBanUntil,
        spamBanCount: myGardenNotifier.value.spamBanCount + 1,
        lastBanReason: reason,
      ),
    );
    unawaited(_reportSpamBanToCloud(reason));

    return GardenTapOutcome(
      accepted: false,
      isBanned: true,
      banRemaining: banDuration,
      feedbackMessage: _buildBanMessage(banDuration),
    );
  }

  GardenTapOutcome plantInteractive(GardenDhikrType type) {
    initLocal();
    if (!hasAuthenticatedSession) {
      return const GardenTapOutcome(
        accepted: false,
        requiresGoogleLink: true,
        feedbackMessage:
            'يرجى ربط حساب Google (Gmail) أولاً لتتمكن من التسبيح والغرس في بستانك 🤍',
      );
    }
    clearExpiredBanIfNeeded();
    final banRem = activeBanRemaining;
    if (banRem > Duration.zero) {
      return GardenTapOutcome(
        accepted: false,
        isBanned: true,
        banRemaining: banRem,
        feedbackMessage: _buildBanMessage(banRem),
      );
    }
    if (_requiresHumanVerification) {
      return const GardenTapOutcome(
        accepted: false,
        requiresHumanCheck: true,
        feedbackMessage: 'يرجى إتمام التحقق البسيط للاستمرار 🌴',
      );
    }

    final now = DateTime.now();
    final requiredMs = myGardenNotifier.value.cooldownMsFor(type);
    if (_lastTapAt != null) {
      final elapsedMs = now.difference(_lastTapAt!).inMilliseconds;
      if (elapsedMs < requiredMs) {
        _rapidViolationTimestamps.add(now);
        final cutoff = now.subtract(const Duration(seconds: 10));
        _rapidViolationTimestamps.removeWhere((t) => t.isBefore(cutoff));
        final maxRapid = myGardenNotifier.value.spamMaxRapidTaps;
        if (_rapidViolationTimestamps.length >= maxRapid) {
          return _triggerRapidTapBan();
        }
        final remainingToBan = maxRapid - _rapidViolationTimestamps.length;
        final banMins = myGardenNotifier.value.spamBanMinutes;
        final msg = remainingToBan <= 2
            ? 'تنبيه: الاستمرار في الضغط السريع قبل قراءة الذكر يعرضك للحظر $banMins دقائق — تمهّل وسبّح بقلبك 🤍'
            : 'تمهّل وسبّح بقلبك ولسانك لتنال الأجر كاملاً 🤍';
        return GardenTapOutcome(
          accepted: false,
          cooldownRemainingMs: requiredMs - elapsedMs,
          feedbackMessage: msg,
        );
      }

      _rapidViolationTimestamps.clear();

      if (elapsedMs < 8000) {
        _recentTapIntervalsMs.add(elapsedMs);
        if (_recentTapIntervalsMs.length > 10) {
          _recentTapIntervalsMs.removeAt(0);
        }
        if (_isRoboticCadence()) {
          _requiresHumanVerification = true;
          return const GardenTapOutcome(
            accepted: false,
            requiresHumanCheck: true,
            feedbackMessage: 'يرجى تأكيد وجودك للاستمرار في الغرس 🤍',
          );
        }
      } else {
        _recentTapIntervalsMs.clear();
      }
    }

    _lastTapAt = now;
    final built = _applyLocalPlant(type, 1);
    return GardenTapOutcome(
      accepted: true,
      newPalacesBuilt: built,
    );
  }

  bool _isRoboticCadence() {
    if (_recentTapIntervalsMs.length < 9) return false;
    final n = _recentTapIntervalsMs.length;
    final mean = _recentTapIntervalsMs.reduce((a, b) => a + b) / n;
    double variance = 0;
    for (final v in _recentTapIntervalsMs) {
      final diff = v - mean;
      variance += diff * diff;
    }
    final stdDev = math.sqrt(variance / n);
    return stdDev < 18.0 && mean < 2500.0;
  }

  void recordFromTasbeeh(String dhikrText) {
    initLocal();
    final type = classifyDhikrText(dhikrText) ?? GardenDhikrType.salawat;
    _applyLocalPlant(type, 1);
  }

  void recordFromAthkarItem(String dhikrText) {
    initLocal();
    final type = classifyDhikrText(dhikrText);
    if (type != null) {
      _applyLocalPlant(type, 1);
    }
  }

  void recordMorningEveningCompleted({required bool isMorning}) {
    initLocal();
    final key = isMorning ? 'morning' : 'evening';
    _pending[key] = (_pending[key] ?? 0) + 1;
    final cur = myGardenNotifier.value;
    _commitProfile(
      cur.copyWith(
        morningEveningCompletions: cur.morningEveningCompletions + 1,
        totalScore: cur.totalScore + 5,
        weeklyPoints: cur.weeklyPoints + 5,
        lastWateredDate: DateTime.now(),
      ),
    );
    _scheduleSync();
  }

  void recordSurahKahfCompleted() {
    initLocal();
    _pending['kahf'] = 1;
    final cur = myGardenNotifier.value;
    final base = cur.hasActiveKahfLight ? cur.kahfLightExpiresAt! : DateTime.now();
    _commitProfile(
      cur.copyWith(
        kahfLightExpiresAt: base.add(const Duration(days: 7)),
        totalScore: cur.totalScore + 10,
        weeklyPoints: cur.weeklyPoints + 10,
        lastWateredDate: DateTime.now(),
      ),
    );
    _scheduleSync();
  }

  void recordNightWorshipCompleted() {
    initLocal();
    _pending['night'] = 1;
    final cur = myGardenNotifier.value;
    _commitProfile(
      cur.copyWith(
        nightLanternsCount: cur.nightLanternsCount + 1,
        totalScore: cur.totalScore + 5,
        weeklyPoints: cur.weeklyPoints + 5,
        lastWateredDate: DateTime.now(),
      ),
    );
    _scheduleSync();
  }

  Future<bool> recordSunanRawatibCompleted() async {
    initLocal();
    _pending['rawatib'] = 1;
    final cur = myGardenNotifier.value;
    _commitProfile(
      cur.copyWith(
        rawatibPalacesCount: cur.rawatibPalacesCount + 1,
        palacesCount: cur.palacesCount + 1,
        totalScore: cur.totalScore + 15,
        weeklyPoints: cur.weeklyPoints + 15,
        lastWateredDate: DateTime.now(),
      ),
    );
    await syncWithCloud();
    return true;
  }

  int _applyLocalPlant(GardenDhikrType type, int amount) {
    final cur = myGardenNotifier.value;
    int newPalacesBuilt = 0;

    switch (type) {
      case GardenDhikrType.palm:
        _pending['palms'] = (_pending['palms'] ?? 0) + amount;
        _commitProfile(
          cur.copyWith(
            palmsCount: cur.palmsCount + amount,
            totalScore: cur.totalScore + amount,
            weeklyPoints: cur.weeklyPoints + amount,
            lastWateredDate: DateTime.now(),
          ),
        );
      case GardenDhikrType.tree:
        _pending['trees'] = (_pending['trees'] ?? 0) + amount;
        _commitProfile(
          cur.copyWith(
            treesCount: cur.treesCount + amount,
            totalScore: cur.totalScore + amount,
            weeklyPoints: cur.weeklyPoints + amount,
            lastWateredDate: DateTime.now(),
          ),
        );
      case GardenDhikrType.salawat:
        _pending['salawat'] = (_pending['salawat'] ?? 0) + amount;
        _commitProfile(
          cur.copyWith(
            salawatRosesCount: cur.salawatRosesCount + amount,
            totalScore: cur.totalScore + amount,
            weeklyPoints: cur.weeklyPoints + amount,
            lastWateredDate: DateTime.now(),
          ),
        );
      case GardenDhikrType.treasure:
        _pending['treasures'] = (_pending['treasures'] ?? 0) + amount;
        _commitProfile(
          cur.copyWith(
            treasuresCount: cur.treasuresCount + amount,
            totalScore: cur.totalScore + amount,
            weeklyPoints: cur.weeklyPoints + amount,
            lastWateredDate: DateTime.now(),
          ),
        );
      case GardenDhikrType.ikhlas:
        _pending['ikhlas'] = (_pending['ikhlas'] ?? 0) + amount;
        final totalIkhlas = cur.ikhlasRemainder + amount;
        newPalacesBuilt = totalIkhlas ~/ 10;
        _commitProfile(
          cur.copyWith(
            palacesCount: cur.palacesCount + newPalacesBuilt,
            ikhlasRemainder: totalIkhlas % 10,
            totalScore: cur.totalScore + (newPalacesBuilt * 15),
            weeklyPoints: cur.weeklyPoints + (newPalacesBuilt * 15),
            lastWateredDate: DateTime.now(),
          ),
        );
    }

    _scheduleSync();
    return newPalacesBuilt;
  }

  static Map<int, Map<String, int>> _copyBaselines(
    Map<int, Map<String, int>> source,
  ) {
    return source.map(
      (k, v) => MapEntry(k, Map<String, int>.from(v)),
    );
  }

  void _loadBaselinesFromPrefs() {
    _realmBaselines.clear();
    if (!StorageService.isInitialized) return;
    final raw = StorageService.instance.prefs.getString(_baselinesKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      _realmBaselines.addAll(DhikrGardenProfile.parseRealmBaselines(decoded));
    } catch (_) {}
  }

  void _commitProfile(DhikrGardenProfile profile, {bool persist = true}) {
    bool baselinesChanged = false;
    final sortedKeys = _realmBaselines.keys.toList()..sort();
    for (final key in sortedKeys) {
      final b = _realmBaselines[key]!;
      final droppedBelow = profile.palmsCount < (b['palms'] ?? 0) ||
          profile.treesCount < (b['trees'] ?? 0) ||
          profile.salawatRosesCount < (b['roses'] ?? 0) ||
          profile.treasuresCount < (b['treasures'] ?? 0) ||
          profile.palacesCount < (b['palaces'] ?? 0);
      if (droppedBelow) {
        _realmBaselines.removeWhere((k, _) => k >= key);
        baselinesChanged = true;
        break;
      }
    }

    var updated = profile.copyWith(
      realmBaselines: _copyBaselines(_realmBaselines),
    );
    int r = 1;
    while (r < 50 && updated.isRealmComplete(r)) {
      final nextR = r + 1;
      if (!_realmBaselines.containsKey(nextR)) {
        _realmBaselines[nextR] = updated.snapshotAsRealmBaseline();
        updated = updated.copyWith(
          realmBaselines: _copyBaselines(_realmBaselines),
        );
        baselinesChanged = true;
      }
      r = nextR;
    }

    final orphanKeys = _realmBaselines.keys.where((k) => k > r).toList();
    if (orphanKeys.isNotEmpty) {
      for (final k in orphanKeys) {
        _realmBaselines.remove(k);
      }
      updated = updated.copyWith(
        realmBaselines: _copyBaselines(_realmBaselines),
      );
      baselinesChanged = true;
    }

    myGardenNotifier.value = updated;
    if (persist || baselinesChanged) {
      _persistLocal();
    }
  }

  void _persistLocal() {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    unawaited(
      prefs.setString(_profileKey, jsonEncode(myGardenNotifier.value.toMap())),
    );
    unawaited(prefs.setString(_pendingKey, jsonEncode(_pending)));
    unawaited(
      prefs.setString(
        _baselinesKey,
        jsonEncode(
          _realmBaselines.map((k, v) => MapEntry(k.toString(), v)),
        ),
      ),
    );
    final currentUid = _client?.auth.currentUser?.id;
    if (currentUid != null && currentUid.isNotEmpty) {
      unawaited(prefs.setString(_ownerUidKey, currentUid));
      unawaited(prefs.setString(_lastAuthUidKey, currentUid));
    }
  }

  void _scheduleSync() {
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(seconds: 6), () {
      unawaited(syncWithCloud());
    });
  }

  bool get _hasPendingDeltas => _pending.values.any((v) => v > 0);

  Future<DhikrGardenProfile> fetchOrSyncMyGarden() async {
    initLocal();
    final client = _client;
    if (client == null || !hasAuthenticatedSession) {
      return myGardenNotifier.value;
    }
    final uid = client.auth.currentUser?.id;
    if (uid != null && StorageService.isInitialized) {
      final prefs = StorageService.instance.prefs;
      final savedOwner = prefs.getString(_ownerUidKey);
      final lastAuth = prefs.getString(_lastAuthUidKey);
      if ((savedOwner != null && savedOwner != uid) ||
          (lastAuth != null && lastAuth != uid)) {
        await clearLocalGarden();
        await prefs.setString(_ownerUidKey, uid);
        await prefs.setString(_lastAuthUidKey, uid);
      }
    }
    if (_hasPendingDeltas) {
      return syncWithCloud();
    }
    try {
      final res = await client
          .rpc('get_my_dhikr_garden')
          .timeout(const Duration(seconds: 12));
      if (res is Map) {
        final parsed = DhikrGardenProfile.fromMap(
          Map<String, dynamic>.from(res),
        );
        _commitProfile(_reconcileServerBan(parsed));
        return myGardenNotifier.value;
      }
    } catch (e) {
      debugPrint('fetchOrSyncMyGarden failed: $e');
    }
    return myGardenNotifier.value;
  }

  Future<DhikrGardenProfile> syncWithCloud() async {
    initLocal();
    final client = _client;
    if (client == null || !hasAuthenticatedSession || _isSyncing) {
      return myGardenNotifier.value;
    }
    final uid = client.auth.currentUser?.id;
    if (uid != null && StorageService.isInitialized) {
      final prefs = StorageService.instance.prefs;
      final savedOwner = prefs.getString(_ownerUidKey);
      final lastAuth = prefs.getString(_lastAuthUidKey);
      if ((savedOwner != null && savedOwner != uid) ||
          (lastAuth != null && lastAuth != uid)) {
        await clearLocalGarden();
        return myGardenNotifier.value;
      }
    }

    _isSyncing = true;
    final snapshot = Map<String, int>.from(_pending);
    try {
      final res = await client
          .rpc(
            'sync_my_dhikr_garden',
            params: {
              'p_palms_delta': snapshot['palms'] ?? 0,
              'p_trees_delta': snapshot['trees'] ?? 0,
              'p_salawat_delta': snapshot['salawat'] ?? 0,
              'p_treasures_delta': snapshot['treasures'] ?? 0,
              'p_ikhlas_delta': snapshot['ikhlas'] ?? 0,
              'p_rawatib_done': (snapshot['rawatib'] ?? 0) > 0,
              'p_morning_done': (snapshot['morning'] ?? 0) > 0,
              'p_evening_done': (snapshot['evening'] ?? 0) > 0,
              'p_kahf_done': (snapshot['kahf'] ?? 0) > 0,
              'p_night_done': (snapshot['night'] ?? 0) > 0,
            },
          )
          .timeout(const Duration(seconds: 12));

      if (res is Map) {
        for (final entry in snapshot.entries) {
          final current = _pending[entry.key] ?? 0;
          _pending[entry.key] = (current - entry.value).clamp(0, 100000);
        }
        final serverProfile = DhikrGardenProfile.fromMap(
          Map<String, dynamic>.from(res),
        );
        _commitProfile(_reconcileServerBan(serverProfile));
        return myGardenNotifier.value;
      }
    } catch (e) {
      debugPrint('syncWithCloud failed: $e');
    } finally {
      _isSyncing = false;
    }
    return myGardenNotifier.value;
  }

  Future<DhikrGardenProfile> updatePreferences({
    required bool isPublic,
    required String intentionBanner,
    String? displayName,
  }) async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) {
      throw const GardenException('يرجى ربط حساب Google أولاً لحفظ التفضيلات.');
    }
    try {
      final res = await client
          .rpc(
            'update_my_garden_preferences',
            params: {
              'p_is_public': isPublic,
              'p_intention_banner': intentionBanner.trim(),
              if (displayName != null && displayName.trim().isNotEmpty)
                'p_display_name': displayName.trim(),
            },
          )
          .timeout(const Duration(seconds: 12));

      if (res is Map) {
        final parsed = DhikrGardenProfile.fromMap(
          Map<String, dynamic>.from(res),
        );
        _commitProfile(_reconcileServerBan(parsed));
        return myGardenNotifier.value;
      }
      throw const GardenException('تعذر حفظ التفضيلات الآن.');
    } catch (e) {
      if (e is GardenException) rethrow;
      throw GardenException(_mapError(e));
    }
  }

  Future<List<DhikrGardenProfile>> fetchPublicGardens({
    String board = 'weekly',
    String search = '',
    int limit = 30,
  }) async {
    final client = _client;
    if (client == null) return const [];
    try {
      final res = await client
          .rpc(
            'fetch_public_dhikr_gardens',
            params: {
              'p_board': board,
              'p_search': search.trim(),
              'p_limit': limit,
              'p_offset': 0,
            },
          )
          .timeout(const Duration(seconds: 12));

      if (res is List) {
        return res
            .whereType<Map>()
            .map(
              (m) => DhikrGardenProfile.fromMap(Map<String, dynamic>.from(m)),
            )
            .toList(growable: false);
      }
      return const [];
    } catch (e) {
      debugPrint('fetchPublicGardens failed: $e');
      throw GardenException(_mapError(e));
    }
  }

  Future<DhikrGardenProfile> visitGarden(String ownerUserId) async {
    final client = _client;
    if (client == null) {
      throw const GardenException('تعذر الاتصال بالخادم حالياً.');
    }
    try {
      final res = await client
          .rpc(
            'visit_user_dhikr_garden',
            params: {'p_owner_id': ownerUserId},
          )
          .timeout(const Duration(seconds: 12));
      if (res is Map) {
        return DhikrGardenProfile.fromMap(Map<String, dynamic>.from(res));
      }
      throw const GardenException('تعذر تحميل البستان المطلوب.');
    } catch (e) {
      if (e is GardenException) rethrow;
      throw GardenException(_mapError(e));
    }
  }

  Future<DhikrGardenProfile> blessGarden({
    required String ownerUserId,
    required String duaKey,
  }) async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) {
      throw const GardenException(
        'يرجى ربط حساب Google أولاً لإرسال سُقيا الدعاء.',
      );
    }
    try {
      final res = await client
          .rpc(
            'bless_user_dhikr_garden',
            params: {'p_owner_id': ownerUserId, 'p_dua_key': duaKey},
          )
          .timeout(const Duration(seconds: 12));
      if (res is Map) {
        return DhikrGardenProfile.fromMap(Map<String, dynamic>.from(res));
      }
      throw const GardenException('تعذر إرسال الدعاء الآن.');
    } catch (e) {
      if (e is GardenException) rethrow;
      throw GardenException(_mapError(e));
    }
  }

  String _mapError(Object error) {
    final raw = error.toString();
    if (raw.contains('ALREADY_BLESSED_TODAY')) {
      return 'لقد أرسلت سُقيا دعاء لهذا البستان اليوم بالفعل 🤍';
    }
    if (raw.contains('SELF_BLESS_NOT_ALLOWED')) {
      return 'لا يمكنك إرسال سُقيا دعاء لبستانك نفسه.';
    }
    if (raw.contains('GARDEN_PRIVATE')) {
      return 'هذا البستان خاص بصاحبه ولا يظهر للعامة حالياً.';
    }
    if (raw.contains('GARDEN_NOT_FOUND')) {
      return 'لم يتم العثور على هذا البستان بعد.';
    }
    if (raw.contains('AUTH_REQUIRED') ||
        raw.contains('GOOGLE_IDENTITY_REQUIRED')) {
      return 'يرجى ربط حساب Google أولاً للمتابعة.';
    }
    return 'تعذر الاتصال بالخادم، تحقق من الإنترنت وحاول مجدداً.';
  }
}
