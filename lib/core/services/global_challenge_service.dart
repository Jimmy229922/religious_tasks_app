import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:religious_tasks_app/core/services/backup_service.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/features/garden/models/dhikr_garden.dart';
import 'package:religious_tasks_app/features/garden/services/dhikr_garden_service.dart';
import 'package:religious_tasks_app/shared/services/anti_spam_guard.dart';

class GlobalChallengeService {
  static final GlobalChallengeService _instance =
      GlobalChallengeService._internal();
  factory GlobalChallengeService() => _instance;
  GlobalChallengeService._internal();

  static const String _banStateKey = 'challenge_ban_state_v1';
  static const String _ownerUidKey = 'challenge_ban_owner_uid_v1';

  final AntiSpamGuard _banGuard = AntiSpamGuard(
    prefPrefix: 'challenge_ban_',
    scopeLabel: 'تحدي المليون بالسبحة',
    banReasonText: 'الضغط السريع المتكرر في تحدي المليون بالسبحة دون قراءة الذكر',
    actionVerb: 'التسبيح',
    requireGoogleMessage:
        'يرجى ربط حساب Google (Gmail) أولاً لتتمكن من التسبيح والمشاركة في تحدي المليون 🤍',
  );

  final ValueNotifier<SpamBanState> challengeBanNotifier =
      ValueNotifier<SpamBanState>(const SpamBanState());

  bool _localInitDone = false;

  SupabaseClient? get _supabase {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get hasAuthenticatedSession => _supabase?.auth.currentSession != null;
  Stream<AuthState> get authStateChanges =>
      _supabase?.auth.onAuthStateChange ?? const Stream<AuthState>.empty();
  Duration get serverClockOffset => _banGuard.serverClockOffset;
  bool get isCurrentlyBanned =>
      challengeBanNotifier.value.hasActiveBan(_banGuard.serverClockOffset);
  bool get requiresHumanVerification => _banGuard.requiresHumanVerification;

  final _countController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get challengeStream => _countController.stream;

  RealtimeChannel? _channel;
  bool _isSubscribed = false;
  static Completer<void>? _supabaseInitCompleter;

  static void beginSupabaseInit() {
    if (_supabaseInitCompleter == null ||
        _supabaseInitCompleter!.isCompleted) {
      _supabaseInitCompleter = Completer<void>();
    }
  }

  static void completeSupabaseInit() {
    final completer = _supabaseInitCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  void initLocal() {
    if (_localInitDone || !StorageService.isInitialized) return;
    _localInitDone = true;
    final prefs = StorageService.instance.prefs;
    final client = _supabase;
    final currentUid = client?.auth.currentUser?.id;
    final savedOwner = prefs.getString(_ownerUidKey);
    if (client != null &&
        ((currentUid == null && savedOwner != null) ||
            (currentUid != null &&
                savedOwner != null &&
                savedOwner != currentUid))) {
      _banGuard.resetAll();
      challengeBanNotifier.value = const SpamBanState();
      unawaited(prefs.remove(_banStateKey));
      unawaited(prefs.remove(_ownerUidKey));
      if (currentUid != null) {
        unawaited(prefs.setString(_ownerUidKey, currentUid));
      }
      return;
    }

    _banGuard.loadPrefs();
    final raw = prefs.getString(_banStateKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          var parsed = SpamBanState.fromMap(
            Map<String, dynamic>.from(decoded),
          );
          if (_banGuard.hasPendingUnsyncedBan) {
            parsed = _banGuard.reconcileServerBan(parsed);
          }
          _commitBanState(parsed);
        }
      } catch (_) {}
    } else if (_banGuard.hasPendingUnsyncedBan) {
      _commitBanState(
        _banGuard.reconcileServerBan(const SpamBanState()),
      );
    }
  }

  void _commitBanState(SpamBanState next) {
    challengeBanNotifier.value = next;
    if (StorageService.isInitialized) {
      unawaited(
        StorageService.instance.prefs.setString(
          _banStateKey,
          jsonEncode(next.toMap()),
        ),
      );
    }
  }

  Future<void> clearLocalChallengeBan() async {
    _banGuard.resetAll();
    challengeBanNotifier.value = const SpamBanState();
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    await prefs.remove(_banStateKey);
    await prefs.remove(_ownerUidKey);
  }

  Future<void> handleSessionChanged(String? uid) async {
    if (uid == null || uid.isEmpty) {
      await clearLocalChallengeBan();
      return;
    }
    initLocal();
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    final savedOwner = prefs.getString(_ownerUidKey);
    if (savedOwner != null && savedOwner != uid) {
      await clearLocalChallengeBan();
    }
    await prefs.setString(_ownerUidKey, uid);
    await refreshBanStatus();
  }

  Future<SpamBanState> refreshBanStatus() async {
    initLocal();
    final client = _supabase;
    if (client == null || !hasAuthenticatedSession) {
      return challengeBanNotifier.value;
    }
    try {
      final res = await client
          .rpc('get_my_challenge_ban_status')
          .timeout(const Duration(seconds: 12));
      if (res is Map) {
        final parsed = SpamBanState.fromMap(Map<String, dynamic>.from(res));
        final reconciled = _banGuard.reconcileServerBan(
          parsed,
          onUnsyncedLocalBan: (reason) => unawaited(_reportBanToCloud(reason)),
        );
        _commitBanState(reconciled);
        return reconciled;
      }
    } catch (e) {
      debugPrint('refreshBanStatus failed: $e');
      await BackupService.handleSessionReplacedIfError(e);
    }
    return challengeBanNotifier.value;
  }

  Future<void> _reportBanToCloud(String reason) async {
    final client = _supabase;
    if (client == null || !hasAuthenticatedSession) return;
    try {
      final res = await client
          .rpc(
            'report_my_challenge_spam_ban',
            params: {'p_reason': reason},
          )
          .timeout(const Duration(seconds: 12));
      if (res is Map) {
        _banGuard.markBanSynced();
        final parsed = SpamBanState.fromMap(Map<String, dynamic>.from(res));
        _commitBanState(_banGuard.reconcileServerBan(parsed));
      }
    } catch (e) {
      debugPrint('_reportBanToCloud failed: $e');
    }
  }

  void clearExpiredBanIfNeeded() {
    final updated = _banGuard.clearExpiredBanIfNeeded(challengeBanNotifier.value);
    if (updated != null) {
      _commitBanState(updated);
    }
  }

  void completeHumanVerification() {
    _banGuard.verifyHumanCheck();
  }

  int cooldownMsForDhikr(String dhikrText) {
    final state = challengeBanNotifier.value;
    final classified = DhikrGardenService.classifyDhikrText(dhikrText);
    if (classified != null) {
      if (classified == GardenDhikrType.salawat) {
        return (state.shortCooldownMs + state.longCooldownMs) ~/ 2;
      }
      return classified == GardenDhikrType.treasure
          ? state.longCooldownMs
          : state.shortCooldownMs;
    }
    return DhikrGardenService.cooldownForText(dhikrText).inMilliseconds;
  }

  AntiSpamTapOutcome recordChallengeTap(String dhikrText) {
    initLocal();
    final requiredMs = cooldownMsForDhikr(dhikrText);
    final res = _banGuard.evaluateTap(
      currentState: challengeBanNotifier.value,
      requiredCooldownMs: requiredMs,
      hasAuthenticatedSession: hasAuthenticatedSession,
      requireAuth: true,
    );
    if (!identical(res.updatedState, challengeBanNotifier.value)) {
      _commitBanState(res.updatedState);
    }
    if (res.outcome.triggeredNewBan) {
      unawaited(
        _reportBanToCloud(res.outcome.banReason ?? _banGuard.banReasonText),
      );
    }
    return res.outcome;
  }

  Future<void> ensureInitializedAndSubscribed() async {
    initLocal();
    if (_supabase == null && _supabaseInitCompleter != null) {
      await _supabaseInitCompleter!.future;
    }
    if (_supabase != null && !_isSubscribed) {
      subscribeToChallenge();
    }
    if (hasAuthenticatedSession) {
      unawaited(refreshBanStatus());
    }
  }

  void subscribeToChallenge() {
    final client = _supabase;
    if (client == null) return;
    _channel?.unsubscribe();
    _channel = client
        .channel('public:global_challenges')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'global_challenges',
          callback: (payload) {
            if (payload.newRecord.isNotEmpty) {
              _applyChallengeSettingsFromRow(payload.newRecord);
              if (!_countController.isClosed) {
                _countController.add(payload.newRecord);
              }
            }
          },
        )
        .subscribe();
    _isSubscribed = true;

    fetchCurrentStatus();
  }

  void _applyChallengeSettingsFromRow(Map<String, dynamic> row) {
    final maxRapid = (row['spam_max_rapid_taps'] as num?)?.toInt();
    final banMins = (row['spam_ban_minutes'] as num?)?.toInt();
    final shortMs = (row['short_cooldown_ms'] as num?)?.toInt();
    final longMs = (row['long_cooldown_ms'] as num?)?.toInt();
    if (maxRapid == null &&
        banMins == null &&
        shortMs == null &&
        longMs == null) {
      return;
    }
    final cur = challengeBanNotifier.value;
    final next = cur.copyWith(
      spamMaxRapidTaps: maxRapid?.clamp(3, 25),
      spamBanMinutes: banMins?.clamp(1, 60),
      shortCooldownMs: shortMs?.clamp(500, 5000),
      longCooldownMs: longMs?.clamp(800, 8000),
    );
    if (next.spamMaxRapidTaps != cur.spamMaxRapidTaps ||
        next.spamBanMinutes != cur.spamBanMinutes ||
        next.shortCooldownMs != cur.shortCooldownMs ||
        next.longCooldownMs != cur.longCooldownMs) {
      _commitBanState(next);
    }
  }

  Future<void> fetchCurrentStatus() async {
    final client = _supabase;
    if (client == null) return;
    try {
      final data = await client
          .from('global_challenges')
          .select()
          .eq('id', 'tasbih_challenge')
          .single()
          .timeout(const Duration(seconds: 12));
      _applyChallengeSettingsFromRow(data);
      if (!_countController.isClosed) {
        _countController.add(data);
      }
    } catch (e) {
      debugPrint('Error fetching challenge status: $e');
    }
  }

  Future<({bool ok, bool isBanned})> incrementGlobalCounter(int amount) async {
    if (amount <= 0 || amount > 100) return (ok: false, isBanned: false);
    final client = _supabase;
    if (client == null || !hasAuthenticatedSession) {
      return (ok: false, isBanned: false);
    }

    try {
      await client
          .rpc('increment_challenge', params: {'amount': amount})
          .timeout(const Duration(seconds: 12));
      await fetchCurrentStatus();
      return (ok: true, isBanned: false);
    } catch (e) {
      final raw = e.toString();
      if (BackupService.isSessionReplacedError(e)) {
        unawaited(BackupService.handleSessionReplacedOnAnotherDevice());
        return (ok: false, isBanned: false);
      }
      if (raw.contains('SPAM_BANNED')) {
        unawaited(refreshBanStatus());
        return (ok: false, isBanned: true);
      }
      debugPrint('Error incrementing global counter: $e');
      return (ok: false, isBanned: false);
    }
  }

  void dispose() {
    _channel?.unsubscribe();
    _channel = null;
    _isSubscribed = false;
  }
}
