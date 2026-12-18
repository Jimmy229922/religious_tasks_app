import 'dart:async';
import 'dart:math' as math;

import 'package:religious_tasks_app/core/services/storage_service.dart';

class SpamBanState {
  final DateTime? spamBanUntil;
  final int spamBanCount;
  final int spamBanStage;
  final bool isPermanentlyBanned;
  final int lastBanDurationMinutes;
  final String lastBanReason;
  final DateTime? unbannedAt;
  final DateTime? serverNow;
  final int spamMaxRapidTaps;
  final int spamBanMinutes;
  final int shortCooldownMs;
  final int longCooldownMs;

  const SpamBanState({
    this.spamBanUntil,
    this.spamBanCount = 0,
    this.spamBanStage = 0,
    this.isPermanentlyBanned = false,
    this.lastBanDurationMinutes = 0,
    this.lastBanReason = '',
    this.unbannedAt,
    this.serverNow,
    this.spamMaxRapidTaps = 6,
    this.spamBanMinutes = 5,
    this.shortCooldownMs = 1200,
    this.longCooldownMs = 2000,
  });

  int get effectiveBanDurationMinutes {
    if (isPermanentlyBanned || spamBanStage >= 4) return 0;
    if (lastBanDurationMinutes > 0) return lastBanDurationMinutes;
    if (spamBanStage == 3) return 1440;
    if (spamBanStage == 2) return 60;
    return spamBanMinutes;
  }

  bool hasActiveBan(Duration clockOffset) {
    if (isPermanentlyBanned) return true;
    final until = spamBanUntil;
    if (until == null) return false;
    return until.isAfter(DateTime.now().add(clockOffset));
  }

  Duration remainingBan(Duration clockOffset) {
    if (isPermanentlyBanned) return Duration.zero;
    final until = spamBanUntil;
    if (until == null) return Duration.zero;
    final diff = until.difference(DateTime.now().add(clockOffset));
    return diff.isNegative ? Duration.zero : diff;
  }

  SpamBanState copyWith({
    DateTime? spamBanUntil,
    bool clearSpamBanUntil = false,
    int? spamBanCount,
    int? spamBanStage,
    bool? isPermanentlyBanned,
    int? lastBanDurationMinutes,
    String? lastBanReason,
    DateTime? unbannedAt,
    DateTime? serverNow,
    int? spamMaxRapidTaps,
    int? spamBanMinutes,
    int? shortCooldownMs,
    int? longCooldownMs,
  }) {
    return SpamBanState(
      spamBanUntil:
          clearSpamBanUntil ? null : (spamBanUntil ?? this.spamBanUntil),
      spamBanCount: spamBanCount ?? this.spamBanCount,
      spamBanStage: spamBanStage ?? this.spamBanStage,
      isPermanentlyBanned: isPermanentlyBanned ?? this.isPermanentlyBanned,
      lastBanDurationMinutes:
          lastBanDurationMinutes ?? this.lastBanDurationMinutes,
      lastBanReason: lastBanReason ?? this.lastBanReason,
      unbannedAt: unbannedAt ?? this.unbannedAt,
      serverNow: serverNow ?? this.serverNow,
      spamMaxRapidTaps: spamMaxRapidTaps ?? this.spamMaxRapidTaps,
      spamBanMinutes: spamBanMinutes ?? this.spamBanMinutes,
      shortCooldownMs: shortCooldownMs ?? this.shortCooldownMs,
      longCooldownMs: longCooldownMs ?? this.longCooldownMs,
    );
  }

  factory SpamBanState.fromMap(Map<String, dynamic> map) {
    return SpamBanState(
      spamBanUntil: map['spam_ban_until'] != null
          ? DateTime.tryParse(map['spam_ban_until'].toString())?.toLocal()
          : null,
      spamBanCount: ((map['spam_ban_count'] as num?)?.toInt() ?? 0)
          .clamp(0, 1 << 30),
      spamBanStage:
          ((map['spam_ban_stage'] as num?)?.toInt() ?? 0).clamp(0, 4),
      isPermanentlyBanned: map['is_permanently_banned'] == true,
      lastBanDurationMinutes:
          ((map['last_ban_duration_minutes'] as num?)?.toInt() ?? 0)
              .clamp(0, 10000),
      lastBanReason: map['last_ban_reason']?.toString() ?? '',
      unbannedAt: map['unbanned_at'] != null
          ? DateTime.tryParse(map['unbanned_at'].toString())?.toLocal()
          : null,
      serverNow: map['server_now'] != null
          ? DateTime.tryParse(map['server_now'].toString())?.toLocal()
          : null,
      spamMaxRapidTaps:
          ((map['spam_max_rapid_taps'] as num?)?.toInt() ?? 6).clamp(3, 25),
      spamBanMinutes:
          ((map['spam_ban_minutes'] as num?)?.toInt() ?? 5).clamp(1, 60),
      shortCooldownMs:
          ((map['short_cooldown_ms'] as num?)?.toInt() ?? 1200).clamp(500, 5000),
      longCooldownMs:
          ((map['long_cooldown_ms'] as num?)?.toInt() ?? 2000).clamp(800, 8000),
    );
  }

  Map<String, dynamic> toMap() => {
        if (spamBanUntil != null)
          'spam_ban_until': spamBanUntil!.toIso8601String(),
        'spam_ban_count': spamBanCount,
        'spam_ban_stage': spamBanStage,
        'is_permanently_banned': isPermanentlyBanned,
        'last_ban_duration_minutes': lastBanDurationMinutes,
        'last_ban_reason': lastBanReason,
        if (unbannedAt != null) 'unbanned_at': unbannedAt!.toIso8601String(),
        if (serverNow != null) 'server_now': serverNow!.toIso8601String(),
        'spam_max_rapid_taps': spamMaxRapidTaps,
        'spam_ban_minutes': spamBanMinutes,
        'short_cooldown_ms': shortCooldownMs,
        'long_cooldown_ms': longCooldownMs,
      };
}

class AntiSpamTapOutcome {
  final bool accepted;
  final int cooldownRemainingMs;
  final bool requiresHumanCheck;
  final bool requiresGoogleLink;
  final bool isBanned;
  final Duration banRemaining;
  final String? feedbackMessage;
  final bool triggeredNewBan;
  final String? banReason;

  const AntiSpamTapOutcome({
    required this.accepted,
    this.cooldownRemainingMs = 0,
    this.requiresHumanCheck = false,
    this.requiresGoogleLink = false,
    this.isBanned = false,
    this.banRemaining = Duration.zero,
    this.feedbackMessage,
    this.triggeredNewBan = false,
    this.banReason,
  });
}

class AntiSpamGuard {
  final String prefPrefix;
  final String scopeLabel;
  final String banReasonText;
  final String actionVerb;
  final String requireGoogleMessage;
  final String humanCheckEmoji;

  AntiSpamGuard({
    required this.prefPrefix,
    required this.scopeLabel,
    required this.banReasonText,
    required this.actionVerb,
    required this.requireGoogleMessage,
    this.humanCheckEmoji = '🤍',
  });

  String get _untilKey => '${prefPrefix}until_v1';
  String get _startedAtKey => '${prefPrefix}started_at_v1';
  String get _reasonKey => '${prefPrefix}reason_v1';
  String get _syncedKey => '${prefPrefix}synced_v1';
  String get _permKey => '${prefPrefix}perm_v1';
  String get _stageKey => '${prefPrefix}stage_v1';
  String get _durMinsKey => '${prefPrefix}dur_mins_v1';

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

  Duration get serverClockOffset => _serverClockOffset;
  DateTime get effectiveNow => DateTime.now().add(_serverClockOffset);
  bool get requiresHumanVerification => _requiresHumanVerification;
  bool get hasPendingUnsyncedBan =>
      !_localBanSynced &&
      (_localBanPermanent ||
          (_localBanUntil != null && _localBanUntil!.isAfter(effectiveNow)));
  String get localBanReason => _localBanReason;

  void loadPrefs() {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    final isPerm = prefs.getBool(_permKey) ?? false;
    final rawUntil = prefs.getString(_untilKey);
    final parsedUntil = rawUntil != null ? DateTime.tryParse(rawUntil) : null;
    if (isPerm || (parsedUntil != null && parsedUntil.isAfter(effectiveNow))) {
      _localBanPermanent = isPerm;
      _localBanUntil = isPerm ? null : parsedUntil;
      final rawStarted = prefs.getString(_startedAtKey);
      _localBanStartedAt =
          rawStarted != null ? DateTime.tryParse(rawStarted) : null;
      _localBanReason = prefs.getString(_reasonKey) ?? '';
      _localBanSynced = prefs.getBool(_syncedKey) ?? false;
      _localBanStage = prefs.getInt(_stageKey) ?? (isPerm ? 4 : 1);
      _localBanDurationMins = prefs.getInt(_durMinsKey) ?? 0;
    } else {
      clearLocalBanState();
    }
  }

  void persistPrefs() {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    if (_localBanUntil != null && !_localBanPermanent) {
      unawaited(prefs.setString(_untilKey, _localBanUntil!.toIso8601String()));
    } else {
      unawaited(prefs.remove(_untilKey));
    }
    if (_localBanStartedAt != null) {
      unawaited(
        prefs.setString(_startedAtKey, _localBanStartedAt!.toIso8601String()),
      );
    } else {
      unawaited(prefs.remove(_startedAtKey));
    }
    if (_localBanReason.isNotEmpty) {
      unawaited(prefs.setString(_reasonKey, _localBanReason));
    } else {
      unawaited(prefs.remove(_reasonKey));
    }
    unawaited(prefs.setBool(_syncedKey, _localBanSynced));
    unawaited(prefs.setBool(_permKey, _localBanPermanent));
    unawaited(prefs.setInt(_stageKey, _localBanStage));
    unawaited(prefs.setInt(_durMinsKey, _localBanDurationMins));
  }

  void clearLocalBanState() {
    _localBanUntil = null;
    _localBanStartedAt = null;
    _localBanReason = '';
    _localBanSynced = false;
    _localBanPermanent = false;
    _localBanStage = 0;
    _localBanDurationMins = 0;
    _rapidViolationTimestamps.clear();
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    unawaited(prefs.remove(_untilKey));
    unawaited(prefs.remove(_startedAtKey));
    unawaited(prefs.remove(_reasonKey));
    unawaited(prefs.remove(_syncedKey));
    unawaited(prefs.remove(_permKey));
    unawaited(prefs.remove(_stageKey));
    unawaited(prefs.remove(_durMinsKey));
  }

  void resetAll() {
    _recentTapIntervalsMs.clear();
    _rapidViolationTimestamps.clear();
    _lastTapAt = null;
    _serverClockOffset = Duration.zero;
    _requiresHumanVerification = false;
    clearLocalBanState();
  }

  void markBanSynced() {
    _localBanSynced = true;
    persistPrefs();
  }

  SpamBanState? clearExpiredBanIfNeeded(SpamBanState current) {
    if (current.isPermanentlyBanned || _localBanPermanent) return null;
    final until = current.spamBanUntil ?? _localBanUntil;
    if (until != null && !until.isAfter(effectiveNow)) {
      final keepStage = current.spamBanStage;
      clearLocalBanState();
      if (current.spamBanUntil != null || current.isPermanentlyBanned) {
        return current.copyWith(
          clearSpamBanUntil: true,
          isPermanentlyBanned: false,
          lastBanDurationMinutes: 0,
          spamBanStage: keepStage,
        );
      }
    }
    return null;
  }

  SpamBanState reconcileServerBan(
    SpamBanState serverState, {
    void Function(String reason)? onUnsyncedLocalBan,
  }) {
    if (serverState.serverNow != null) {
      _serverClockOffset = serverState.serverNow!.difference(DateTime.now());
    }
    if (serverState.hasActiveBan(_serverClockOffset)) {
      _localBanPermanent = serverState.isPermanentlyBanned;
      _localBanUntil = serverState.isPermanentlyBanned
          ? null
          : serverState.spamBanUntil;
      _localBanStage = serverState.spamBanStage;
      _localBanDurationMins = serverState.effectiveBanDurationMinutes;
      _localBanReason = serverState.lastBanReason;
      _localBanSynced = true;
      persistPrefs();
      return serverState;
    }

    final adminUnbannedAfterLocal = serverState.unbannedAt != null &&
        (_localBanStartedAt == null ||
            !serverState.unbannedAt!.isBefore(
              _localBanStartedAt!.subtract(const Duration(seconds: 3)),
            ));
    if (_localBanSynced || adminUnbannedAfterLocal) {
      clearLocalBanState();
      return serverState;
    }

    if (_localBanPermanent ||
        (_localBanUntil != null && _localBanUntil!.isAfter(effectiveNow))) {
      onUnsyncedLocalBan?.call(_localBanReason);
      return serverState.copyWith(
        spamBanUntil: _localBanUntil,
        clearSpamBanUntil: _localBanPermanent,
        spamBanStage: _localBanStage,
        isPermanentlyBanned: _localBanPermanent,
        lastBanDurationMinutes: _localBanDurationMins,
        lastBanReason: _localBanReason,
      );
    }

    clearLocalBanState();
    return serverState;
  }

  String formatBanRemainingArabic(Duration rem) {
    final totalSecs = rem.inSeconds.clamp(1, 864000);
    final hrs = totalSecs ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    final secs = totalSecs % 60;
    if (hrs > 0) {
      return mins > 0 ? '$hrs ساعة و$mins دقيقة' : '$hrs ساعة';
    }
    if (mins > 0) {
      return '$mins دقيقة و$secs ثانية';
    }
    return '$secs ثانية';
  }

  String buildBanMessage(SpamBanState state, Duration rem) {
    if (state.isPermanentlyBanned || state.spamBanStage >= 4) {
      return 'تم حظرك بشكل دائم من $scopeLabel بسبب تكرار النقر السريع المخالف بعد حظر اليوم الكامل، ولا يُفك الحظر الدائم إلا بمراجعة الإدارة يدوياً.';
    }
    final timeStr = formatBanRemainingArabic(rem);
    if (state.spamBanStage == 3 || state.effectiveBanDurationMinutes >= 1440) {
      return 'لقد تم حظرك لمدة يوم كامل بسبب تكرار الضغط السريع بدون قراءة الذكر.\n'
          '⚠️ تنبيه هام: إذا تكررت المخالفة خلال ٤٨ ساعة بعد انتهاء هذا الحظر، سيصبح الحظر دائماً لا يُفك إلا من الإدارة.\n'
          'المتبقي: $timeStr.';
    }
    if (state.spamBanStage == 2 || state.effectiveBanDurationMinutes >= 60) {
      return 'لقد تم حظرك لمدة ساعة كاملة بسبب تكرار الضغط السريع في نفس اليوم.\n'
          '⚠️ تنبيه: تكرار نفس المخالفة اليوم سيرفع الحظر القادم إلى يوم كامل (٢٤ ساعة).\n'
          'المتبقي: $timeStr.';
    }
    return 'لقد تم حظرك لمدة ${state.spamBanMinutes} دقائق بسبب الضغط السريع المتكرر دون قراءة الذكر.\n'
        'سيُعاد تفعيل $actionVerb تلقائياً بعد: $timeStr.\n'
        '(تنبيه: تكرار المخالفة في نفس اليوم يرفع الحظر إلى ساعة ثم يوم ثم حظر دائم).';
  }

  ({SpamBanState updatedState, AntiSpamTapOutcome outcome}) evaluateTap({
    required SpamBanState currentState,
    required int requiredCooldownMs,
    required bool hasAuthenticatedSession,
    bool requireAuth = true,
  }) {
    if (requireAuth && !hasAuthenticatedSession) {
      return (
        updatedState: currentState,
        outcome: AntiSpamTapOutcome(
          accepted: false,
          requiresGoogleLink: true,
          feedbackMessage: requireGoogleMessage,
        ),
      );
    }

    final expiredReset = clearExpiredBanIfNeeded(currentState);
    final state = expiredReset ?? currentState;

    if (state.isPermanentlyBanned) {
      return (
        updatedState: state,
        outcome: AntiSpamTapOutcome(
          accepted: false,
          isBanned: true,
          banRemaining: Duration.zero,
          feedbackMessage: buildBanMessage(state, Duration.zero),
        ),
      );
    }

    final banRem = state.remainingBan(_serverClockOffset);
    if (banRem > Duration.zero) {
      return (
        updatedState: state,
        outcome: AntiSpamTapOutcome(
          accepted: false,
          isBanned: true,
          banRemaining: banRem,
          feedbackMessage: buildBanMessage(state, banRem),
        ),
      );
    }

    if (_requiresHumanVerification) {
      return (
        updatedState: state,
        outcome: AntiSpamTapOutcome(
          accepted: false,
          requiresHumanCheck: true,
          feedbackMessage: 'يرجى إتمام التحقق البسيط للاستمرار $humanCheckEmoji',
        ),
      );
    }

    final now = DateTime.now();
    if (_lastTapAt != null) {
      final elapsedMs = now.difference(_lastTapAt!).inMilliseconds;
      if (elapsedMs < requiredCooldownMs) {
        _rapidViolationTimestamps.add(now);
        final cutoff = now.subtract(const Duration(seconds: 10));
        _rapidViolationTimestamps.removeWhere((t) => t.isBefore(cutoff));
        final maxRapid = state.spamMaxRapidTaps;
        if (_rapidViolationTimestamps.length >= maxRapid) {
          return _triggerRapidTapBan(state);
        }
        final remainingToBan = maxRapid - _rapidViolationTimestamps.length;
        final nextStage = (state.spamBanStage + 1).clamp(1, 4);
        final nextDurationLabel = switch (nextStage) {
          4 => 'حظر دائم لا يُفك إلا من الإدارة',
          3 => 'لمدة يوم كامل (٢٤ ساعة)',
          2 => 'لمدة ساعة كاملة',
          _ => '${state.spamBanMinutes} دقائق',
        };
        final msg = remainingToBan <= 2
            ? 'تنبيه: الاستمرار في الضغط السريع قبل قراءة الذكر يعرضك للحظر ($nextDurationLabel) — تمهّل وسبّح بقلبك 🤍'
            : 'تمهّل وسبّح بقلبك ولسانك لتنال الأجر كاملاً 🤍';
        return (
          updatedState: state,
          outcome: AntiSpamTapOutcome(
            accepted: false,
            cooldownRemainingMs: requiredCooldownMs - elapsedMs,
            feedbackMessage: msg,
          ),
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
          return (
            updatedState: state,
            outcome: const AntiSpamTapOutcome(
              accepted: false,
              requiresHumanCheck: true,
              feedbackMessage: 'يرجى تأكيد وجودك للاستمرار في الذكر 🤍',
            ),
          );
        }
      } else {
        _recentTapIntervalsMs.clear();
      }
    }

    _lastTapAt = now;
    return (
      updatedState: state,
      outcome: const AntiSpamTapOutcome(accepted: true),
    );
  }

  ({SpamBanState updatedState, AntiSpamTapOutcome outcome}) _triggerRapidTapBan(
    SpamBanState current,
  ) {
    _rapidViolationTimestamps.clear();
    _recentTapIntervalsMs.clear();
    final nextStage = (current.spamBanStage + 1).clamp(1, 4);
    final isPerm = nextStage >= 4;
    final banMinutes = isPerm
        ? 0
        : (nextStage == 3
            ? 1440
            : (nextStage == 2 ? 60 : current.spamBanMinutes));
    final now = effectiveNow;
    final banDuration = Duration(minutes: banMinutes);
    _localBanStartedAt = now;
    _localBanPermanent = isPerm;
    _localBanStage = nextStage;
    _localBanDurationMins = banMinutes;
    _localBanUntil = isPerm ? null : now.add(banDuration);
    _localBanReason = banReasonText;
    _localBanSynced = false;
    persistPrefs();

    final nextState = current.copyWith(
      spamBanUntil: _localBanUntil,
      clearSpamBanUntil: isPerm,
      spamBanCount: current.spamBanCount + 1,
      spamBanStage: nextStage,
      isPermanentlyBanned: isPerm,
      lastBanDurationMinutes: banMinutes,
      lastBanReason: banReasonText,
    );

    return (
      updatedState: nextState,
      outcome: AntiSpamTapOutcome(
        accepted: false,
        isBanned: true,
        banRemaining: banDuration,
        feedbackMessage: buildBanMessage(nextState, banDuration),
        triggeredNewBan: true,
        banReason: banReasonText,
      ),
    );
  }

  void verifyHumanCheck() {
    _requiresHumanVerification = false;
    _recentTapIntervalsMs.clear();
    _rapidViolationTimestamps.clear();
    _lastTapAt = DateTime.now();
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
}
