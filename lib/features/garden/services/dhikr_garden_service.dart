import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:adhan/adhan.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:religious_tasks_app/core/services/backup_service.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/shared/services/telemetry/app_error_reporter.dart';
import '../models/dhikr_garden.dart';
import 'garden_contest_service.dart';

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
  static const String _localBanPermKey = 'dhikr_garden_ban_perm_v1';
  static const String _localBanStageKey = 'dhikr_garden_ban_stage_v1';
  static const String _localBanDurationMinsKey = 'dhikr_garden_ban_dur_mins_v1';
  static const MethodChannel _overlayChannel = MethodChannel(
    'religious_tasks_app/native_adhan',
  );
  static const String _overlayModeGarden = 'GARDEN_MODE';

  final ValueNotifier<DhikrGardenProfile> myGardenNotifier =
      ValueNotifier<DhikrGardenProfile>(const DhikrGardenProfile());
  final ValueNotifier<bool> overlayActiveNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<GardenDhikrType?> overlaySelectedTypeNotifier =
      ValueNotifier<GardenDhikrType?>(null);
  final ValueNotifier<bool> liveConnectedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> leaderboardTickNotifier = ValueNotifier<int>(0);

  RealtimeChannel? _liveChannel;
  Timer? _ownRefreshDebounce;
  Timer? _boardRefreshDebounce;
  int _liveSubscribers = 0;
  int _lastLeaderboardRev = -1;
  int _lastBlessingRev = -1;
  int _lastAwardRev = -1;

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
  bool _localBanPermanent = false;
  int _localBanStage = 0;
  int _localBanDurationMins = 0;
  Duration _serverClockOffset = Duration.zero;
  bool _requiresHumanVerification = false;
  bool _isSyncing = false;
  Future<DhikrGardenProfile>? _inFlightSyncFuture;
  Future<DhikrGardenProfile>? _inFlightFetchFuture;
  Timer? _syncDebounce;
  Timer? _persistDebounce;
  bool _hasDeferredPersist = false;
  bool _initialized = false;
  StreamSubscription<AuthState>? _authSub;

  Duration get serverClockOffset => _serverClockOffset;
  DateTime get _effectiveNow => DateTime.now().add(_serverClockOffset);
  Duration get activeBanRemaining =>
      myGardenNotifier.value.remainingSpamBan(_serverClockOffset);
  bool get isCurrentlyBanned =>
      myGardenNotifier.value.hasActiveSpamBan(_serverClockOffset);

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  void attachLiveListener() {
    _liveSubscribers++;
    if (_liveChannel != null) return;
    final client = _client;
    if (client == null) return;
    _liveChannel = client
        .channel('public:garden_live_signals')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'garden_live_signals',
          callback: _handleLiveSignalPayload,
        )
        .subscribe((status, _) {
      liveConnectedNotifier.value =
          status == RealtimeSubscribeStatus.subscribed;
    });
  }

  void detachLiveListener() {
    if (_liveSubscribers > 0) _liveSubscribers--;
    if (_liveSubscribers > 0) return;
    _ownRefreshDebounce?.cancel();
    _ownRefreshDebounce = null;
    _boardRefreshDebounce?.cancel();
    _boardRefreshDebounce = null;
    _liveChannel?.unsubscribe();
    _liveChannel = null;
    liveConnectedNotifier.value = false;
  }

  void _handleLiveSignalPayload(PostgresChangePayload payload) {
    if (_liveSubscribers <= 0) return;
    final row = payload.newRecord;
    if (row.isEmpty) return;

    final myUid = _client?.auth.currentUser?.id;
    final ownerId = row['last_garden_owner_id']?.toString() ?? '';
    final boardRev = (row['leaderboard_revision'] as num?)?.toInt() ?? 0;
    final blessingRev = (row['blessing_revision'] as num?)?.toInt() ?? 0;
    final awardRev = (row['award_revision'] as num?)?.toInt() ?? 0;

    final isMine = myUid != null && myUid.isNotEmpty && ownerId == myUid;
    final isInitial = _lastLeaderboardRev == -1 &&
        _lastBlessingRev == -1 &&
        _lastAwardRev == -1;
    final blessingChanged = blessingRev != _lastBlessingRev;
    final awardChanged = awardRev != _lastAwardRev;
    final boardChanged = boardRev != _lastLeaderboardRev;

    _lastLeaderboardRev = boardRev;
    _lastBlessingRev = blessingRev;
    _lastAwardRev = awardRev;

    if (isMine && (isInitial || blessingChanged || awardChanged || boardChanged)) {
      _scheduleOwnLiveRefresh();
    }
    if (isInitial || boardChanged) {
      _scheduleBoardLiveRefresh();
    }
  }

  void _scheduleOwnLiveRefresh() {
    if (_ownRefreshDebounce?.isActive ?? false) return;
    _ownRefreshDebounce = Timer(const Duration(milliseconds: 550), () {
      _ownRefreshDebounce = null;
      if (_liveSubscribers > 0 && hasAuthenticatedSession) {
        unawaited(fetchOrSyncMyGarden());
      }
    });
  }

  void _scheduleBoardLiveRefresh() {
    if (_boardRefreshDebounce?.isActive ?? false) return;
    _boardRefreshDebounce = Timer(const Duration(milliseconds: 2800), () {
      _boardRefreshDebounce = null;
      if (_liveSubscribers > 0) {
        leaderboardTickNotifier.value++;
      }
    });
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
    _persistDebounce?.cancel();
    _hasDeferredPersist = false;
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
    _localBanPermanent = false;
    _localBanStage = 0;
    _localBanDurationMins = 0;
    _serverClockOffset = Duration.zero;
    _requiresHumanVerification = false;
    _realmBaselines.clear();
    myGardenNotifier.value = const DhikrGardenProfile();
    overlaySelectedTypeNotifier.value = null;
    unawaited(closeGardenOverlay());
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
    await prefs.remove(_localBanPermKey);
    await prefs.remove(_localBanStageKey);
    await prefs.remove(_localBanDurationMinsKey);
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
    await consumeOverlayDeltas();
    await fetchOrSyncMyGarden();
  }

  Future<bool> hasOverlayPermission() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _overlayChannel.invokeMethod<bool>('hasOverlayPermission') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestOverlayPermission() async {
    if (!Platform.isAndroid) return;
    try {
      await _overlayChannel.invokeMethod<void>('requestOverlayPermission');
    } catch (_) {}
  }

  Future<bool> isGardenOverlayActive() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _overlayChannel.invokeMethod<bool>(
            'isNativeOverlayActive',
            <String, dynamic>{'mode': _overlayModeGarden},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> _buildOverlaySnapshot({
    GardenDhikrType? selectedType,
    int? realmNumber,
  }) {
    final cur = myGardenNotifier.value;
    final effectiveRealm = (realmNumber ?? cur.unlockedRealmsCount)
        .clamp(1, cur.unlockedRealmsCount);
    final banRem = activeBanRemaining;
    final banUntilMs = (!cur.isPermanentlyBanned && banRem > Duration.zero)
        ? DateTime.now().millisecondsSinceEpoch + banRem.inMilliseconds
        : 0;
    final currentCounts = <String, int>{};
    final targetCounts = <String, int>{};
    final cooldownsMs = <String, int>{};
    for (final t in GardenDhikrType.values) {
      final p = cur.realmDhikrProgress(effectiveRealm, t);
      currentCounts[t.name] = p.current;
      targetCounts[t.name] = p.target;
      cooldownsMs[t.name] = cur.cooldownMsFor(t);
    }
    return <String, dynamic>{
      'ownerUid': _client?.auth.currentUser?.id ?? '',
      if (selectedType != null) 'selectedType': selectedType.name,
      'realmNumber': effectiveRealm,
      'ikhlasRemainder': cur.ikhlasRemainder,
      'palacesCount': cur.palacesCount,
      'spamMaxRapidTaps': cur.spamMaxRapidTaps,
      'spamBanMinutes': cur.spamBanMinutes,
      'banUntilMs': banUntilMs,
      'banIsPerm': cur.isPermanentlyBanned,
      'banStage': cur.spamBanStage,
      'banDurationMins': cur.effectiveBanDurationMinutes,
      'currentCounts': currentCounts,
      'targetCounts': targetCounts,
      'cooldownsMs': cooldownsMs,
    };
  }

  void setOverlayActiveFromNative(bool active) {
    if (overlayActiveNotifier.value != active) {
      overlayActiveNotifier.value = active;
    }
    if (!active) {
      unawaited(consumeOverlayDeltas());
    }
  }

  Future<void> refreshOverlayActiveState() async {
    final active = await isGardenOverlayActive();
    if (overlayActiveNotifier.value != active) {
      overlayActiveNotifier.value = active;
    }
  }

  Future<bool> launchGardenOverlay({
    required GardenDhikrType selectedType,
    int? realmNumber,
  }) async {
    if (!Platform.isAndroid) return false;
    await consumeOverlayDeltas();
    try {
      final shown = await _overlayChannel.invokeMethod<bool>(
            'showGardenOverlay',
            _buildOverlaySnapshot(
              selectedType: selectedType,
              realmNumber: realmNumber,
            ),
          ) ??
          false;
      if (shown) {
        overlayActiveNotifier.value = true;
      }
      return shown;
    } catch (_) {
      return false;
    }
  }

  Future<void> syncGardenOverlaySnapshot({
    GardenDhikrType? selectedType,
    int? realmNumber,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      final active = await isGardenOverlayActive();
      if (!active) return;
      await _overlayChannel.invokeMethod<void>(
        'syncGardenOverlaySnapshot',
        _buildOverlaySnapshot(
          selectedType: selectedType,
          realmNumber: realmNumber,
        ),
      );
    } catch (_) {}
  }

  Future<void> closeGardenOverlay() async {
    overlayActiveNotifier.value = false;
    if (!Platform.isAndroid) return;
    try {
      await _overlayChannel.invokeMethod<void>(
        'closeNativeOverlay',
        <String, dynamic>{'mode': _overlayModeGarden},
      );
    } catch (_) {}
  }

  Future<int> consumeOverlayDeltas({
    bool immediateSync = true,
    bool syncBackToOverlay = true,
  }) async {
    if (!Platform.isAndroid) return 0;
    initLocal();
    final currentUid = _client?.auth.currentUser?.id;
    if (currentUid == null || currentUid.isEmpty) return 0;
    try {
      final res = await _overlayChannel.invokeMapMethod<String, dynamic>(
        'consumeGardenOverlayDelta',
      );
      if (res == null) return 0;
      final ownerUid = res['ownerUid']?.toString() ?? '';
      if (ownerUid.isNotEmpty && ownerUid != currentUid) {
        return 0;
      }

      final rawSelectedType = res['selectedType']?.toString() ?? '';
      GardenDhikrType? syncedType;
      for (final t in GardenDhikrType.values) {
        if (t.name == rawSelectedType) {
          syncedType = t;
          break;
        }
      }

      var totalAdded = 0;
      for (final type in GardenDhikrType.values) {
        final count = ((res[type.name] as num?)?.toInt() ?? 0).clamp(0, 5000);
        if (count > 0) {
          _applyLocalPlant(type, count);
          totalAdded += count;
        }
      }

      if (syncedType != null && (overlayActiveNotifier.value || totalAdded > 0)) {
        overlaySelectedTypeNotifier.value = syncedType;
      }

      final banTriggered = res['banTriggered'] == true;
      if (banTriggered && !isCurrentlyBanned) {
        _triggerRapidTapBan();
      }

      if (totalAdded > 0) {
        if (immediateSync) {
          flushLocalPersist();
          unawaited(syncWithCloud());
        }
        if (syncBackToOverlay) {
          unawaited(syncGardenOverlaySnapshot());
        }
      } else if (banTriggered && syncBackToOverlay) {
        unawaited(syncGardenOverlaySnapshot());
      }
      return totalAdded;
    } catch (_) {
      return 0;
    }
  }

  void initLocal() {
    DhikrGardenProfile.fridayWindowResolver = _computeFridayMaghribPair;
    bindAuthListener();
    if (_initialized || !StorageService.isInitialized) return;
    _initialized = true;
    final prefs = StorageService.instance.prefs;
    final client = _client;
    final currentUid = client?.auth.currentUser?.id;
    final savedOwner = prefs.getString(_ownerUidKey);
    final lastAuth = prefs.getString(_lastAuthUidKey);

    final ownerMismatch = client != null &&
        (currentUid == null
            ? savedOwner != null
            : ((savedOwner != null && savedOwner != currentUid) ||
                (lastAuth != null && lastAuth != currentUid)));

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
      unawaited(prefs.remove(_localBanPermKey));
      unawaited(prefs.remove(_localBanStageKey));
      unawaited(prefs.remove(_localBanDurationMinsKey));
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
          if (_localBanPermanent ||
              (_localBanUntil != null && _localBanUntil!.isAfter(_effectiveNow))) {
            parsed = parsed.copyWith(
              spamBanUntil: _localBanUntil,
              clearSpamBanUntil: _localBanPermanent,
              spamBanStage:
                  _localBanStage > 0 ? _localBanStage : parsed.spamBanStage,
              isPermanentlyBanned:
                  _localBanPermanent || parsed.isPermanentlyBanned,
              lastBanDurationMinutes: _localBanDurationMins > 0
                  ? _localBanDurationMins
                  : parsed.lastBanDurationMinutes,
              lastBanReason:
                  _localBanReason.isNotEmpty ? _localBanReason : parsed.lastBanReason,
            );
          }
          if (_realmBaselines.isEmpty && parsed.realmBaselines.isNotEmpty) {
            _realmBaselines.addAll(_copyBaselines(parsed.realmBaselines));
          }
          _commitProfile(parsed, persist: false);
        }
      } catch (_) {}
    } else if (_localBanPermanent ||
        (_localBanUntil != null && _localBanUntil!.isAfter(_effectiveNow))) {
      _commitProfile(
        myGardenNotifier.value.copyWith(
          spamBanUntil: _localBanUntil,
          clearSpamBanUntil: _localBanPermanent,
          spamBanStage: _localBanStage,
          isPermanentlyBanned: _localBanPermanent,
          lastBanDurationMinutes: _localBanDurationMins,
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
    final isPerm = prefs.getBool(_localBanPermKey) ?? false;
    final rawUntil = prefs.getString(_localBanUntilKey);
    final parsedUntil = rawUntil != null ? DateTime.tryParse(rawUntil)?.toLocal() : null;
    if (isPerm || (parsedUntil != null && parsedUntil.isAfter(_effectiveNow))) {
      _localBanPermanent = isPerm;
      _localBanUntil = isPerm ? null : parsedUntil;
      final rawStarted = prefs.getString(_localBanStartedAtKey);
      _localBanStartedAt =
          rawStarted != null ? DateTime.tryParse(rawStarted)?.toLocal() : null;
      _localBanReason = prefs.getString(_localBanReasonKey) ?? '';
      _localBanSynced = prefs.getBool(_localBanSyncedKey) ?? false;
      _localBanStage = prefs.getInt(_localBanStageKey) ?? (isPerm ? 4 : 1);
      _localBanDurationMins = prefs.getInt(_localBanDurationMinsKey) ?? 0;
    } else {
      _clearLocalBanState(updateNotifier: false);
    }
  }

  void _persistBanPrefs() {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    if (_localBanUntil != null && !_localBanPermanent) {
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
    unawaited(prefs.setBool(_localBanPermKey, _localBanPermanent));
    unawaited(prefs.setInt(_localBanStageKey, _localBanStage));
    unawaited(prefs.setInt(_localBanDurationMinsKey, _localBanDurationMins));
  }

  void _clearLocalBanState({bool updateNotifier = false}) {
    _localBanUntil = null;
    _localBanStartedAt = null;
    _localBanReason = '';
    _localBanSynced = false;
    _localBanPermanent = false;
    _localBanStage = 0;
    _localBanDurationMins = 0;
    _rapidViolationTimestamps.clear();
    if (StorageService.isInitialized) {
      final prefs = StorageService.instance.prefs;
      unawaited(prefs.remove(_localBanUntilKey));
      unawaited(prefs.remove(_localBanStartedAtKey));
      unawaited(prefs.remove(_localBanReasonKey));
      unawaited(prefs.remove(_localBanSyncedKey));
      unawaited(prefs.remove(_localBanPermKey));
      unawaited(prefs.remove(_localBanStageKey));
      unawaited(prefs.remove(_localBanDurationMinsKey));
    }
    if (updateNotifier &&
        (myGardenNotifier.value.spamBanUntil != null ||
            myGardenNotifier.value.isPermanentlyBanned)) {
      _commitProfile(
        myGardenNotifier.value.copyWith(
          clearSpamBanUntil: true,
          isPermanentlyBanned: false,
          lastBanDurationMinutes: 0,
        ),
      );
    }
  }

  void clearExpiredBanIfNeeded() {
    if (myGardenNotifier.value.isPermanentlyBanned || _localBanPermanent) {
      return;
    }
    final until = myGardenNotifier.value.spamBanUntil ?? _localBanUntil;
    if (until != null && !until.isAfter(_effectiveNow)) {
      final keepStage = myGardenNotifier.value.spamBanStage;
      _clearLocalBanState(updateNotifier: true);
      if (keepStage > 0) {
        _commitProfile(
          myGardenNotifier.value.copyWith(spamBanStage: keepStage),
        );
      }
    }
  }

  String _formatBanRemainingArabic(Duration rem) {
    final totalSecs = rem.inSeconds.clamp(1, 864000);
    final hrs = totalSecs ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    final secs = totalSecs % 60;
    if (hrs > 0) {
      if (mins > 0) {
        return '$hrs ساعة و$mins دقيقة';
      }
      return '$hrs ساعة';
    }
    if (mins > 0) {
      return '$mins:${secs.toString().padLeft(2, '0')} دقيقة';
    }
    return '$secs ثانية';
  }

  String _buildBanMessage(Duration rem) {
    final p = myGardenNotifier.value;
    if (p.isPermanentlyBanned || p.spamBanStage >= 4) {
      return 'تم حظرك بشكل دائم من البستان بسبب تكرار النقر السريع المخالف بعد حظر اليوم الكامل، ولا يُفك الحظر الدائم إلا بمراجعة الإدارة يدوياً.';
    }
    if (p.spamBanStage == 3) {
      return 'تم حظرك لمدة يوم كامل (٢٤ ساعة) — متبقي ${_formatBanRemainingArabic(rem)}. تنبيه: تكرار نفس المخالفة بعد انتهاء اليوم سيعرّضك لحظر دائم.';
    }
    if (p.spamBanStage == 2) {
      return 'تم حظرك لمدة ساعة كاملة — متبقي ${_formatBanRemainingArabic(rem)}. تنبيه: تكرار نفس المخالفة في نفس اليوم سيكون حظره يوماً كاملاً.';
    }
    final banMins = p.effectiveBanDurationMinutes;
    return 'لقد تم حظرك مؤقتاً لمدة $banMins دقائق بسبب الضغط السريع المتكرر دون قراءة الذكر، وسيُعاد تفعيل الذكر تلقائياً بعد ${_formatBanRemainingArabic(rem)}.';
  }

  DhikrGardenProfile _reconcileServerBan(DhikrGardenProfile serverProfile) {
    if (serverProfile.serverNow != null) {
      _serverClockOffset = serverProfile.serverNow!.difference(DateTime.now());
    }
    if (serverProfile.hasActiveSpamBan(_serverClockOffset)) {
      _localBanPermanent = serverProfile.isPermanentlyBanned;
      _localBanUntil = serverProfile.isPermanentlyBanned
          ? null
          : serverProfile.spamBanUntil;
      _localBanStage = serverProfile.spamBanStage;
      _localBanDurationMins = serverProfile.effectiveBanDurationMinutes;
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

    if (_localBanPermanent ||
        (_localBanUntil != null && _localBanUntil!.isAfter(_effectiveNow))) {
      unawaited(_reportSpamBanToCloud(_localBanReason));
      return serverProfile.copyWith(
        spamBanUntil: _localBanUntil,
        clearSpamBanUntil: _localBanPermanent,
        spamBanStage: _localBanStage,
        isPermanentlyBanned: _localBanPermanent,
        lastBanDurationMinutes: _localBanDurationMins,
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
        _commitProfile(_applyPendingOverlay(_reconcileServerBan(parsed)));
      }
    } catch (e) {
      debugPrint('_reportSpamBanToCloud failed: $e');
    }
  }

  GardenTapOutcome _triggerRapidTapBan() {
    _rapidViolationTimestamps.clear();
    _recentTapIntervalsMs.clear();
    final current = myGardenNotifier.value;
    final nextStage = (current.spamBanStage + 1).clamp(1, 4);
    final isPerm = nextStage >= 4;
    final banMinutes = isPerm
        ? 0
        : (nextStage == 3
            ? 1440
            : (nextStage == 2 ? 60 : current.spamBanMinutes));
    final effectiveNow = _effectiveNow;
    final banDuration = Duration(minutes: banMinutes);
    const reason = 'الضغط السريع المتكرر على زر التسبيح دون قراءة الذكر';
    _localBanStartedAt = effectiveNow;
    _localBanPermanent = isPerm;
    _localBanStage = nextStage;
    _localBanDurationMins = banMinutes;
    _localBanUntil = isPerm ? null : effectiveNow.add(banDuration);
    _localBanReason = reason;
    _localBanSynced = false;
    _persistBanPrefs();

    _commitProfile(
      current.copyWith(
        spamBanUntil: _localBanUntil,
        clearSpamBanUntil: isPerm,
        spamBanCount: current.spamBanCount + 1,
        spamBanStage: nextStage,
        isPermanentlyBanned: isPerm,
        lastBanDurationMinutes: banMinutes,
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
    if (overlayActiveNotifier.value) {
      return const GardenTapOutcome(
        accepted: false,
        feedbackMessage:
            'الفقاعة العائمة شغّالة الآن — سبّح منها أو اقفلها (✕) عشان ترجع تغرس من هنا 🤍',
      );
    }
    if (!hasAuthenticatedSession) {
      return const GardenTapOutcome(
        accepted: false,
        requiresGoogleLink: true,
        feedbackMessage:
            'يرجى ربط حساب Google (Gmail) أولاً لتتمكن من التسبيح والغرس في بستانك 🤍',
      );
    }
    clearExpiredBanIfNeeded();
    if (myGardenNotifier.value.isPermanentlyBanned) {
      return GardenTapOutcome(
        accepted: false,
        isBanned: true,
        banRemaining: Duration.zero,
        feedbackMessage: _buildBanMessage(Duration.zero),
      );
    }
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
        final curProfile = myGardenNotifier.value;
        final nextStage = (curProfile.spamBanStage + 1).clamp(1, 4);
        final nextDurationLabel = switch (nextStage) {
          4 => 'حظر دائم لا يُفك إلا من الإدارة',
          3 => 'لمدة يوم كامل (٢٤ ساعة)',
          2 => 'لمدة ساعة كاملة',
          _ => '${curProfile.spamBanMinutes} دقائق',
        };
        final msg = remainingToBan <= 2
            ? 'تنبيه: الاستمرار في الضغط السريع قبل قراءة الذكر يعرضك للحظر ($nextDurationLabel) — تمهّل وسبّح بقلبك 🤍'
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

  void recordMorningEveningCompleted({required bool isMorning}) {
    initLocal();
    clearExpiredBanIfNeeded();
    if (isCurrentlyBanned) return;
    final cur = myGardenNotifier.value;
    final key = isMorning ? 'morning' : 'evening';
    final alreadyDoneToday = isMorning
        ? (cur.isMorningDoneToday(_serverClockOffset) ||
            (_pending['morning'] ?? 0) > 0)
        : (cur.isEveningDoneToday(_serverClockOffset) ||
            (_pending['evening'] ?? 0) > 0);
    if (alreadyDoneToday) return;

    final todayKey = cur.effectiveTodayKey(_serverClockOffset);
    _pending[key] = 1;
    _commitProfile(
      cur.copyWith(
        morningEveningCompletions: cur.morningEveningCompletions + 1,
        totalScore: cur.totalScore + 5,
        weeklyPoints: cur.weeklyPoints + 5,
        lastWateredDate: DateTime.now(),
        lastMorningDate: isMorning ? todayKey : cur.lastMorningDate,
        lastEveningDate: isMorning ? cur.lastEveningDate : todayKey,
      ),
    );
    _scheduleSync();
  }

  static (DateTime, DateTime) _computeFridayMaghribPair(DateTime now) {
    final thursday = now.weekday == DateTime.thursday
        ? DateTime(now.year, now.month, now.day)
        : DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 1));
    final friday = thursday.add(const Duration(days: 1));
    final fallback = (
      DateTime(thursday.year, thursday.month, thursday.day, 18),
      DateTime(friday.year, friday.month, friday.day, 18),
    );
    if (!StorageService.isInitialized) return fallback;
    try {
      final prefs = StorageService.instance.prefs;
      final lat = double.tryParse(prefs.getString('last_latitude') ?? '');
      final lng = double.tryParse(prefs.getString('last_longitude') ?? '');
      if (lat == null || lng == null) return fallback;
      final savedMethod = prefs.getString('calculation_method');
      final method = CalculationMethod.values.firstWhere(
        (e) => e.name == savedMethod,
        orElse: () => CalculationMethod.egyptian,
      );
      final params = method.getParameters();
      final coords = Coordinates(lat, lng);
      final thuTimes = PrayerTimes(
        coords,
        DateComponents.from(thursday),
        params,
      );
      final friTimes = PrayerTimes(
        coords,
        DateComponents.from(friday),
        params,
      );
      return (thuTimes.maghrib, friTimes.maghrib);
    } catch (_) {
      return fallback;
    }
  }

  void recordSurahKahfCompleted() {
    initLocal();
    clearExpiredBanIfNeeded();
    if (isCurrentlyBanned) return;
    final cur = myGardenNotifier.value;
    if (cur.isKahfDoneToday(_serverClockOffset) ||
        (_pending['kahf'] ?? 0) > 0) {
      return;
    }

    final todayKey = cur.effectiveTodayKey(_serverClockOffset);
    _pending['kahf'] = 1;
    final fridayWindow =
        DhikrGardenProfile.currentFridayKahfWindow(_effectiveNow);
    _commitProfile(
      cur.copyWith(
        kahfLightExpiresAt: fridayWindow?.$2,
        kahfCompletionsCount: cur.kahfCompletionsCount + 1,
        lastKahfDate: todayKey,
        totalScore: cur.totalScore + 10,
        weeklyPoints: cur.weeklyPoints + 10,
        lastWateredDate: DateTime.now(),
      ),
    );
    _scheduleSync();
  }

  void recordNightWorshipCompleted() {
    initLocal();
    clearExpiredBanIfNeeded();
    if (isCurrentlyBanned) return;
    final cur = myGardenNotifier.value;
    if (cur.isNightDoneToday(_serverClockOffset) ||
        (_pending['night'] ?? 0) > 0) {
      return;
    }

    final todayKey = cur.effectiveTodayKey(_serverClockOffset);
    _pending['night'] = 1;
    _commitProfile(
      cur.copyWith(
        nightLanternsCount: cur.nightLanternsCount + 1,
        lastNightDate: todayKey,
        totalScore: cur.totalScore + 5,
        weeklyPoints: cur.weeklyPoints + 5,
        lastWateredDate: DateTime.now(),
      ),
    );
    _scheduleSync();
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
          deferPersist: true,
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
          deferPersist: true,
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
          deferPersist: true,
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
          deferPersist: true,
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
          deferPersist: true,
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

  void _commitProfile(
    DhikrGardenProfile profile, {
    bool persist = true,
    bool deferPersist = false,
  }) {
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
    var orphanRemoved = false;
    int r = 1;
    while (r < DhikrGardenProfile.maxRealms && updated.isRealmComplete(r)) {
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
      orphanRemoved = true;
      baselinesChanged = true;
    }

    if (orphanRemoved) {
      updated = updated.copyWith(
        realmBaselines: _copyBaselines(_realmBaselines),
      );
    }

    myGardenNotifier.value = updated;
    if (persist || baselinesChanged) {
      if (deferPersist && !baselinesChanged) {
        _schedulePersistLocal();
      } else {
        _persistDebounce?.cancel();
        _hasDeferredPersist = false;
        _persistLocal();
      }
    }
  }

  void _schedulePersistLocal() {
    _hasDeferredPersist = true;
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 1200), () {
      flushLocalPersist();
    });
  }

  void flushLocalPersist() {
    _persistDebounce?.cancel();
    if (!_hasDeferredPersist) return;
    _hasDeferredPersist = false;
    _persistLocal();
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
    if (GardenContestService.instance.hasActiveContest) {
      if (_syncDebounce?.isActive ?? false) return;
      _syncDebounce = Timer(const Duration(milliseconds: 2500), () {
        _syncDebounce = null;
        unawaited(syncWithCloud());
      });
      return;
    }
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(seconds: 6), () {
      unawaited(syncWithCloud());
    });
  }

  bool get _hasPendingDeltas => _pending.values.any((v) => v > 0);

  bool get hasPendingMorningOrEvening =>
      (_pending['morning'] ?? 0) > 0 || (_pending['evening'] ?? 0) > 0;

  bool _realmBaselinesDiffer(
    Map<int, Map<String, int>> a,
    Map<int, Map<String, int>> b,
  ) {
    if (a.length != b.length) return true;
    for (final entry in a.entries) {
      final other = b[entry.key];
      if (other == null) return true;
      for (final sub in entry.value.entries) {
        if ((other[sub.key] ?? -1) != sub.value) return true;
      }
    }
    return false;
  }

  DhikrGardenProfile _reconcileBaselinesWithServer(
    DhikrGardenProfile serverProfile,
  ) {
    final serverBaselines = serverProfile.realmBaselines;
    if (_realmBaselines.isEmpty && serverBaselines.isNotEmpty) {
      _realmBaselines.addAll(_copyBaselines(serverBaselines));
      return serverProfile;
    }
    if (serverBaselines.isEmpty && _realmBaselines.isEmpty) {
      return serverProfile;
    }

    final merged = _copyBaselines(serverBaselines);
    var shouldPushToServer = false;

    for (final entry in _realmBaselines.entries) {
      final realm = entry.key;
      final localB = entry.value;
      final validWithinServer = (localB['palms'] ?? 0) <= serverProfile.palmsCount &&
          (localB['trees'] ?? 0) <= serverProfile.treesCount &&
          (localB['roses'] ?? 0) <= serverProfile.salawatRosesCount &&
          (localB['treasures'] ?? 0) <= serverProfile.treasuresCount &&
          (localB['palaces'] ?? 0) <= serverProfile.palacesCount;
      if (!validWithinServer) continue;

      final srvB = merged[realm];
      if (srvB == null) {
        merged[realm] = Map<String, int>.from(localB);
        shouldPushToServer = true;
      } else {
        final localMoreSpecific =
            (localB['palms'] ?? 0) < (srvB['palms'] ?? 0) ||
            (localB['trees'] ?? 0) < (srvB['trees'] ?? 0) ||
            (localB['roses'] ?? 0) < (srvB['roses'] ?? 0) ||
            (localB['treasures'] ?? 0) < (srvB['treasures'] ?? 0) ||
            (localB['palaces'] ?? 0) < (srvB['palaces'] ?? 0);
        if (localMoreSpecific) {
          merged[realm] = Map<String, int>.from(localB);
          shouldPushToServer = true;
        }
      }
    }

    _realmBaselines
      ..clear()
      ..addAll(_copyBaselines(merged));

    if (shouldPushToServer ||
        (_realmBaselines.isNotEmpty &&
            _realmBaselinesDiffer(_realmBaselines, serverBaselines))) {
      unawaited(_pushRealmBaselinesToCloud(_copyBaselines(_realmBaselines)));
    }

    return serverProfile.copyWith(
      realmBaselines: _copyBaselines(_realmBaselines),
    );
  }

  Future<void> _pushRealmBaselinesToCloud(
    Map<int, Map<String, int>> baselines,
  ) async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession || baselines.isEmpty) return;
    try {
      await client
          .rpc(
            'sync_my_realm_baselines',
            params: {
              'p_realm_baselines': baselines.map(
                (k, v) => MapEntry(k.toString(), v),
              ),
            },
          )
          .timeout(const Duration(seconds: 10));
    } catch (e, stack) {
      debugPrint('sync_my_realm_baselines failed: $e');
      AppErrorReporter.instance.reportSilent(
        e,
        stack,
        source: 'DhikrGardenService.syncRealmBaselines',
      );
    }
  }

  Future<DhikrGardenProfile> refreshAfterChallengeSync() async {
    initLocal();
    final inFlight = _inFlightSyncFuture;
    if (inFlight != null) {
      await inFlight;
    }
    return fetchOrSyncMyGarden();
  }

  DhikrGardenProfile _applyPendingOverlay(DhikrGardenProfile serverProfile) {
    if (serverProfile.hasActiveSpamBan(_serverClockOffset)) {
      for (final key in _pending.keys) {
        _pending[key] = 0;
      }
      return serverProfile;
    }

    final pPalms = _pending['palms'] ?? 0;
    final pTrees = _pending['trees'] ?? 0;
    final pSalawat = _pending['salawat'] ?? 0;
    final pTreasures = _pending['treasures'] ?? 0;
    final pIkhlas = _pending['ikhlas'] ?? 0;

    final todayKey = serverProfile.effectiveTodayKey(_serverClockOffset);
    final addRawatib = ((_pending['rawatib'] ?? 0) > 0 &&
            !serverProfile.isRawatibDoneToday(_serverClockOffset))
        ? 1
        : 0;
    final addMorning = ((_pending['morning'] ?? 0) > 0 &&
            !serverProfile.isMorningDoneToday(_serverClockOffset))
        ? 1
        : 0;
    final addEvening = ((_pending['evening'] ?? 0) > 0 &&
            !serverProfile.isEveningDoneToday(_serverClockOffset))
        ? 1
        : 0;
    final addNight = ((_pending['night'] ?? 0) > 0 &&
            !serverProfile.isNightDoneToday(_serverClockOffset))
        ? 1
        : 0;
    final addKahf = ((_pending['kahf'] ?? 0) > 0 &&
            !serverProfile.isKahfDoneToday(_serverClockOffset))
        ? 1
        : 0;

    if (addRawatib == 0) _pending['rawatib'] = 0;
    if (addMorning == 0) _pending['morning'] = 0;
    if (addEvening == 0) _pending['evening'] = 0;
    if (addNight == 0) _pending['night'] = 0;
    if (addKahf == 0) _pending['kahf'] = 0;

    final totalIkhlas = serverProfile.ikhlasRemainder + pIkhlas;
    final newPalacesFromIkhlas = totalIkhlas ~/ 10;
    final addedPoints = pPalms +
        pTrees +
        pSalawat +
        pTreasures +
        ((newPalacesFromIkhlas + addRawatib) * 15) +
        ((addMorning + addEvening + addNight) * 5) +
        (addKahf * 10);

    if (addedPoints == 0 && pIkhlas == 0) {
      return serverProfile;
    }

    final fridayWindow =
        DhikrGardenProfile.currentFridayKahfWindow(_effectiveNow);

    return serverProfile.copyWith(
      palmsCount: serverProfile.palmsCount + pPalms,
      treesCount: serverProfile.treesCount + pTrees,
      salawatRosesCount: serverProfile.salawatRosesCount + pSalawat,
      treasuresCount: serverProfile.treasuresCount + pTreasures,
      palacesCount:
          serverProfile.palacesCount + newPalacesFromIkhlas + addRawatib,
      ikhlasRemainder: totalIkhlas % 10,
      rawatibPalacesCount: serverProfile.rawatibPalacesCount + addRawatib,
      morningEveningCompletions:
          serverProfile.morningEveningCompletions + addMorning + addEvening,
      nightLanternsCount: serverProfile.nightLanternsCount + addNight,
      kahfCompletionsCount: serverProfile.kahfCompletionsCount + addKahf,
      kahfLightExpiresAt: (addKahf > 0 && fridayWindow != null)
          ? fridayWindow.$2
          : serverProfile.kahfLightExpiresAt,
      lastRawatibDate: addRawatib > 0 ? todayKey : serverProfile.lastRawatibDate,
      lastMorningDate: addMorning > 0 ? todayKey : serverProfile.lastMorningDate,
      lastEveningDate: addEvening > 0 ? todayKey : serverProfile.lastEveningDate,
      lastNightDate: addNight > 0 ? todayKey : serverProfile.lastNightDate,
      lastKahfDate: addKahf > 0 ? todayKey : serverProfile.lastKahfDate,
      totalScore: serverProfile.totalScore + addedPoints,
      weeklyPoints: serverProfile.weeklyPoints + addedPoints,
      lastWateredDate: DateTime.now(),
    );
  }

  Future<DhikrGardenProfile> fetchOrSyncMyGarden() async {
    initLocal();
    final inFlightSync = _inFlightSyncFuture;
    if (inFlightSync != null) {
      await inFlightSync;
    }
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
    final inFlightFetch = _inFlightFetchFuture;
    if (inFlightFetch != null) {
      return inFlightFetch;
    }
    final completer = Completer<DhikrGardenProfile>();
    _inFlightFetchFuture = completer.future;
    try {
      final res = await _rpcWithTransientRetry(
        () => client
            .rpc('get_my_dhikr_garden')
            .timeout(const Duration(seconds: 12)),
      );
      if (client.auth.currentUser?.id != uid) {
        completer.complete(myGardenNotifier.value);
        return myGardenNotifier.value;
      }
      if (res is Map) {
        final parsed = DhikrGardenProfile.fromMap(
          Map<String, dynamic>.from(res),
        );
        _commitProfile(
          _applyPendingOverlay(
            _reconcileBaselinesWithServer(_reconcileServerBan(parsed)),
          ),
        );
        if (_hasPendingDeltas) {
          _scheduleSync();
        }
        completer.complete(myGardenNotifier.value);
        return myGardenNotifier.value;
      }
    } catch (e, stack) {
      debugPrint('fetchOrSyncMyGarden failed: $e');
      if (BackupService.isSessionReplacedError(e)) {
        unawaited(BackupService.handleSessionReplacedOnAnotherDevice());
      } else {
        AppErrorReporter.instance.reportSilent(
          e,
          stack,
          source: 'DhikrGardenService.fetchOrSync',
        );
      }
    } finally {
      _inFlightFetchFuture = null;
      if (!completer.isCompleted) {
        completer.complete(myGardenNotifier.value);
      }
    }
    return myGardenNotifier.value;
  }

  Future<DhikrGardenProfile> syncWithCloud() async {
    initLocal();
    flushLocalPersist();
    final inFlight = _inFlightSyncFuture;
    if (inFlight != null) {
      return inFlight;
    }
    final client = _client;
    if (client == null || !hasAuthenticatedSession || _isSyncing) {
      return myGardenNotifier.value;
    }
    if (!_hasPendingDeltas) {
      return fetchOrSyncMyGarden();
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
    final completer = Completer<DhikrGardenProfile>();
    _inFlightSyncFuture = completer.future;
    final snapshot = Map<String, int>.from(_pending);
    var syncSucceeded = false;
    try {
      final res = await _rpcWithTransientRetry(
        () => client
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
            .timeout(const Duration(seconds: 12)),
      );

      if (client.auth.currentUser?.id != uid) {
        completer.complete(myGardenNotifier.value);
        return myGardenNotifier.value;
      }
      if (res is Map) {
        syncSucceeded = true;
        for (final entry in snapshot.entries) {
          final current = _pending[entry.key] ?? 0;
          _pending[entry.key] = (current - entry.value).clamp(0, 100000);
        }
        final serverProfile = DhikrGardenProfile.fromMap(
          Map<String, dynamic>.from(res),
        );
        _commitProfile(
          _applyPendingOverlay(
            _reconcileBaselinesWithServer(_reconcileServerBan(serverProfile)),
          ),
        );
        completer.complete(myGardenNotifier.value);
        return myGardenNotifier.value;
      }
    } catch (e, stack) {
      debugPrint('syncWithCloud failed: $e');
      if (BackupService.isSessionReplacedError(e)) {
        unawaited(BackupService.handleSessionReplacedOnAnotherDevice());
      } else {
        AppErrorReporter.instance.reportSilent(
          e,
          stack,
          source: 'DhikrGardenService.syncWithCloud',
        );
      }
    } finally {
      _isSyncing = false;
      _inFlightSyncFuture = null;
      if (_hasPendingDeltas && (syncSucceeded || hasAuthenticatedSession)) {
        _scheduleSync();
      }
      if (!completer.isCompleted) {
        completer.complete(myGardenNotifier.value);
      }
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
        _commitProfile(_applyPendingOverlay(_reconcileServerBan(parsed)));
        return myGardenNotifier.value;
      }
      throw const GardenException('تعذر حفظ التفضيلات الآن.');
    } catch (e) {
      if (BackupService.isSessionReplacedError(e)) {
        unawaited(BackupService.handleSessionReplacedOnAnotherDevice());
      }
      if (e is GardenException) rethrow;
      throw GardenException(_mapError(e));
    }
  }

  void applyUnifiedDisplayName(String displayName) {
    final clean = displayName.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.length < 2 || clean.length > 35) return;
    final current = myGardenNotifier.value;
    if (current.displayName == clean) return;
    myGardenNotifier.value = current.copyWith(displayName: clean);
    _persistLocal();
  }

  bool _isTransientGatewayError(Object error) {
    if (BackupService.isSessionReplacedError(error)) return false;
    if (error is TimeoutException) return true;
    final raw = error.toString().toLowerCase();
    if (raw.contains('auth_required') ||
        raw.contains('google_identity_required') ||
        raw.contains('spam_banned')) {
      return false;
    }
    return raw.contains('504') ||
        raw.contains('503') ||
        raw.contains('502') ||
        raw.contains('gateway timeout') ||
        raw.contains('timed out');
  }

  Future<dynamic> _rpcWithTransientRetry(
    Future<dynamic> Function() rpcCall,
  ) async {
    try {
      return await rpcCall();
    } catch (e) {
      if (!_isTransientGatewayError(e)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      return await rpcCall();
    }
  }

  Future<List<DhikrGardenProfile>> fetchPublicGardens({
    String board = 'all_time',
    String search = '',
    int limit = 30,
    int offset = 0,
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
              'p_offset': offset,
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
      if (BackupService.isSessionReplacedError(e)) {
        unawaited(BackupService.handleSessionReplacedOnAnotherDevice());
      }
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
    if (raw.contains('SESSION_REPLACED')) {
      return 'تم فتح حسابك على جهاز آخر، وتم تسجيل الخروج من هذا الجهاز.';
    }
    if (raw.contains('AUTH_REQUIRED') ||
        raw.contains('GOOGLE_IDENTITY_REQUIRED')) {
      return 'يرجى ربط حساب Google أولاً للمتابعة.';
    }
    return 'تعذر الاتصال بالخادم، تحقق من الإنترنت وحاول مجدداً.';
  }
}
