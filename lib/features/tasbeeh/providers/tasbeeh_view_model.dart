import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:religious_tasks_app/core/services/backup_service.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/services/global_challenge_service.dart';
import 'package:religious_tasks_app/features/garden/services/dhikr_garden_service.dart';
import 'package:religious_tasks_app/shared/services/anti_spam_guard.dart';

class TasbeehViewModel extends ChangeNotifier {
  static const String _prefsKey = 'custom_tasbeeh_athkar';
  static const String _totalCountKey = 'total_tasbeeh_count_v1';
  static const String _pendingGlobalCountKey =
      'pending_global_tasbeeh_count_v1';
  static const String _pendingRiverCountKey = 'pending_river_tasbeeh_count_v1';
  static const String customOption = '__custom__';

  final GlobalChallengeService _globalService = GlobalChallengeService();
  int _globalCount = 0;
  int _participantsCount = 0;
  final int _maxTarget = 1000000;
  int _localSessionCount = 0;
  int _pendingRiverTaps = 0;
  int _inFlightSyncedRiverTaps = 0;
  int _recentlyUnlockedRivers = 0;
  bool _globalSyncFailed = false;
  bool _isSyncing = false;
  bool _isRefreshingBan = false;
  bool _isLinkingAccount = false;
  int _lastCooldownRemainingMs = 0;
  Timer? _syncTimer;
  StreamSubscription<Map<String, dynamic>>? _challengeSubscription;
  StreamSubscription<dynamic>? _authSubscription;
  bool _isDisposed = false;

  Duration get currentCooldown => Duration(
        milliseconds: _globalService.cooldownMsForDhikr(_selectedDhikr),
      );

  final List<int> _milestones = [
    1000,
    5000,
    10000,
    50000,
    100000,
    500000,
    1000000
  ];

  int get globalCount => _globalCount;
  int get participantsCount => _participantsCount;
  int get maxTarget => _maxTarget;
  bool get globalSyncFailed => _globalSyncFailed;
  bool get hasPendingGlobalSync => _localSessionCount > 0;
  bool get globalContributionRequiresAccount =>
      !_globalService.hasAuthenticatedSession;
  bool get isLinkingAccount => _isLinkingAccount;
  bool get isRefreshingBan => _isRefreshingBan;
  int get lastCooldownRemainingMs => _lastCooldownRemainingMs;
  SpamBanState get challengeBan => _globalService.challengeBanNotifier.value;
  bool get isChallengeBanned => _globalService.isCurrentlyBanned;
  Duration get serverClockOffset => _globalService.serverClockOffset;
  bool get canEarnGardenRiver =>
      DhikrGardenService.instance.myGardenNotifier.value.hasBaseRiver;
  bool get isGardenBanned => DhikrGardenService.instance.isCurrentlyBanned;
  int get gardenRiversCount =>
      DhikrGardenService.instance.myGardenNotifier.value.morningEveningCompletions;
  int get _rawCombinedRiverProgress =>
      DhikrGardenService.instance.myGardenNotifier.value.challengeTasbeehProgress +
      _pendingRiverTaps +
      _inFlightSyncedRiverTaps;
  int get challengeRiverProgress =>
      _rawCombinedRiverProgress >= 100 && _globalService.hasAuthenticatedSession
          ? 100
          : _rawCombinedRiverProgress.clamp(0, 99);
  int get challengeRiverRemaining =>
      (100 - challengeRiverProgress).clamp(0, 100);
  int get recentlyUnlockedRivers => _recentlyUnlockedRivers;

  int consumeRecentlyUnlockedRivers() {
    final unlocked = _recentlyUnlockedRivers;
    _recentlyUnlockedRivers = 0;
    return unlocked;
  }

  int get currentMilestone {
    for (int milestone in _milestones) {
      if (_globalCount < milestone) return milestone;
    }
    return _maxTarget;
  }

  int get lastAchievedMilestone {
    int last = 0;
    for (int milestone in _milestones) {
      if (_globalCount >= milestone) {
        last = milestone;
      } else {
        break;
      }
    }
    return last;
  }

  List<int> get achievedMilestones {
    return _milestones.where((m) => _globalCount >= m).toList();
  }

  double get globalProgress {
    if (_globalCount >= _maxTarget) return 1.0;
    return (_globalCount / currentMilestone).clamp(0.0, 1.0);
  }

  bool get isChallengeCompleted => _globalCount >= _maxTarget;

  static const List<String> _defaultAthkar = [
    'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ',
  ];

  int _counter = 0;
  int _totalCounter = 0;
  String _selectedDhikr = _defaultAthkar.first;
  bool _isCustomInput = false;
  List<String> _customAthkar = [];
  final TextEditingController customController = TextEditingController();

  int get counter => _counter;
  int get totalCounter => _totalCounter;
  String get selectedDhikr => _selectedDhikr;
  bool get isCustomInput => _isCustomInput;
  List<String> get allAthkar => [..._defaultAthkar, ..._customAthkar];

  TasbeehViewModel() {
    DhikrGardenService.instance.initLocal();
    _globalService.initLocal();
    DhikrGardenService.instance.myGardenNotifier.addListener(_onGardenUpdated);
    _globalService.challengeBanNotifier.addListener(_onChallengeBanUpdated);
    BackupService.backupRestoredTickNotifier.addListener(_onBackupRestored);
    _loadCustomAthkar();
    _loadTotalCount();
    unawaited(_initGlobalSync());
  }

  void _onGardenUpdated() {
    notifyListeners();
  }

  void _onChallengeBanUpdated() {
    notifyListeners();
  }

  void _onBackupRestored() {
    unawaited(_loadCustomAthkar());
    unawaited(_loadTotalCount());
  }

  Future<void> _initGlobalSync() async {
    _challengeSubscription = _globalService.challengeStream.listen((data) {
      final rawCount = data['count'];
      final parsedCount = rawCount is num
          ? rawCount.toInt()
          : int.tryParse(rawCount?.toString() ?? '');
      final rawParticipants = data['participants_count'];
      final parsedParticipants = rawParticipants is num
          ? rawParticipants.toInt()
          : int.tryParse(rawParticipants?.toString() ?? '');

      bool changed = false;
      if (parsedCount != null && parsedCount != _globalCount) {
        _globalCount = parsedCount;
        changed = true;
      }
      if (parsedParticipants != null &&
          parsedParticipants != _participantsCount) {
        _participantsCount = parsedParticipants;
        changed = true;
      }
      if (changed) {
        notifyListeners();
      }
    });

    await _globalService.ensureInitializedAndSubscribed();
    if (_isDisposed) return;

    _authSubscription = _globalService.authStateChanges.listen((_) {
      notifyListeners();
      if (_globalService.hasAuthenticatedSession) {
        unawaited(_globalService.refreshBanStatus());
        unawaited(DhikrGardenService.instance.fetchOrSyncMyGarden());
        if (_localSessionCount > 0 && !isChallengeBanned) {
          _startSyncTimer(const Duration(seconds: 5));
        }
      }
    });

    if (_localSessionCount > 0 &&
        _globalService.hasAuthenticatedSession &&
        !isChallengeBanned) {
      _startSyncTimer(const Duration(seconds: 5));
    }
    if (_globalService.hasAuthenticatedSession) {
      unawaited(DhikrGardenService.instance.fetchOrSyncMyGarden());
      unawaited(_globalService.refreshBanStatus());
    }
  }

  Future<void> _loadTotalCount() async {
    final prefs = StorageService.instance.prefs;
    _totalCounter = prefs.getInt(_totalCountKey) ?? 0;
    _localSessionCount = prefs.getInt(_pendingGlobalCountKey) ?? 0;
    _pendingRiverTaps =
        (prefs.getInt(_pendingRiverCountKey) ?? 0).clamp(0, _localSessionCount);
    if (_localSessionCount > 0) {
      _startSyncTimer();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    DhikrGardenService.instance.myGardenNotifier
        .removeListener(_onGardenUpdated);
    _globalService.challengeBanNotifier.removeListener(_onChallengeBanUpdated);
    BackupService.backupRestoredTickNotifier.removeListener(_onBackupRestored);
    _syncTimer?.cancel();
    _challengeSubscription?.cancel();
    _authSubscription?.cancel();
    customController.dispose();
    _isDisposed = true;
    super.dispose();
  }

  Future<void> _loadCustomAthkar() async {
    final prefs = StorageService.instance.prefs;
    _customAthkar = prefs.getStringList(_prefsKey) ?? [];
    notifyListeners();
  }

  Future<void> _saveCustomAthkar() async {
    final prefs = StorageService.instance.prefs;
    await prefs.setStringList(_prefsKey, _customAthkar);
  }

  Future<String?> linkGoogleAccount() async {
    if (_isLinkingAccount) return null;
    _isLinkingAccount = true;
    notifyListeners();
    try {
      final email = await BackupService.selectGoogleAccount();
      if (email != null) {
        await refreshBanStatus();
        if (_localSessionCount > 0 && !isChallengeBanned) {
          _startSyncTimer(const Duration(milliseconds: 450));
        }
      }
      return email;
    } finally {
      _isLinkingAccount = false;
      notifyListeners();
    }
  }

  Future<void> refreshBanStatus() async {
    if (_isRefreshingBan) return;
    _isRefreshingBan = true;
    notifyListeners();
    try {
      await _globalService.refreshBanStatus();
      if (_localSessionCount > 0 &&
          _globalService.hasAuthenticatedSession &&
          !isChallengeBanned) {
        _startSyncTimer(const Duration(milliseconds: 450));
      }
    } finally {
      _isRefreshingBan = false;
      notifyListeners();
    }
  }

  void clearExpiredBan() {
    _globalService.clearExpiredBanIfNeeded();
    if (_localSessionCount > 0 &&
        _globalService.hasAuthenticatedSession &&
        !isChallengeBanned) {
      _startSyncTimer(const Duration(milliseconds: 450));
    }
    notifyListeners();
  }

  void completeHumanCheck() {
    _globalService.completeHumanVerification();
    notifyListeners();
  }

  AntiSpamTapOutcome increment() {
    _lastCooldownRemainingMs = 0;
    if (isChallengeCompleted) {
      return const AntiSpamTapOutcome(accepted: false);
    }
    final outcome = _globalService.recordChallengeTap(_selectedDhikr);
    _lastCooldownRemainingMs = outcome.cooldownRemainingMs;
    if (!outcome.accepted) {
      if (outcome.isBanned) {
        _syncTimer?.cancel();
        notifyListeners();
      }
      return outcome;
    }

    _counter++;
    _totalCounter++;
    _localSessionCount++;
    final garden = DhikrGardenService.instance.myGardenNotifier.value;
    final eligibleForRiver =
        garden.hasBaseRiver && !DhikrGardenService.instance.isCurrentlyBanned;
    if (eligibleForRiver) {
      _pendingRiverTaps++;
    }
    HapticFeedback.lightImpact();
    unawaited(
      StorageService.instance.prefs.setInt(_totalCountKey, _totalCounter),
    );
    unawaited(_persistPendingGlobalCount());

    final hitRiverMilestone = eligibleForRiver &&
        _globalService.hasAuthenticatedSession &&
        (garden.challengeTasbeehProgress + _pendingRiverTaps) >= 100;
    _startSyncTimer(
      hitRiverMilestone
          ? const Duration(milliseconds: 450)
          : const Duration(seconds: 5),
    );

    notifyListeners();
    return outcome;
  }

  void _startSyncTimer([
    Duration delay = const Duration(seconds: 5),
  ]) {
    _syncTimer?.cancel();
    _syncTimer = Timer(delay, () {
      unawaited(_syncToSupabase());
    });
  }

  Future<void> _syncToSupabase() async {
    if (_isSyncing || _localSessionCount <= 0 || isChallengeBanned) return;
    if (!_globalService.hasAuthenticatedSession) {
      _globalSyncFailed = false;
      notifyListeners();
      return;
    }

    _isSyncing = true;
    var successfulBatches = 0;
    final riversBefore = DhikrGardenService
        .instance.myGardenNotifier.value.challengeRiversCount;
    try {
      if (DhikrGardenService.instance.hasPendingMorningOrEvening) {
        await DhikrGardenService.instance.syncWithCloud();
      }
      while (_localSessionCount > 0 && successfulBatches < 3) {
        if (isChallengeBanned) {
          _globalSyncFailed = false;
          _syncTimer?.cancel();
          break;
        }
        final amountToSync = _localSessionCount.clamp(1, 100);
        final syncRes =
            await _globalService.incrementGlobalCounter(amountToSync);
        if (syncRes.isBanned) {
          _globalSyncFailed = false;
          _syncTimer?.cancel();
          break;
        }
        if (!syncRes.ok) {
          _globalSyncFailed = true;
          _startSyncTimer(const Duration(minutes: 1));
          break;
        }

        final riverConsumed =
            canEarnGardenRiver ? math.min(_pendingRiverTaps, amountToSync) : 0;
        _localSessionCount -= amountToSync;
        _pendingRiverTaps =
            (_pendingRiverTaps - amountToSync).clamp(0, _localSessionCount);
        _inFlightSyncedRiverTaps += riverConsumed;
        successfulBatches++;
        _globalSyncFailed = false;
        await _persistPendingGlobalCount();
      }

      if (successfulBatches > 0) {
        final refreshed =
            await DhikrGardenService.instance.refreshAfterChallengeSync();
        _inFlightSyncedRiverTaps = 0;
        if (!refreshed.hasBaseRiver) {
          _pendingRiverTaps = 0;
          await _persistPendingGlobalCount();
        }
        final unlockedDelta = refreshed.challengeRiversCount - riversBefore;
        if (unlockedDelta > 0) {
          _recentlyUnlockedRivers += unlockedDelta;
        }
      }

      if (_localSessionCount > 0 && !_globalSyncFailed) {
        final nextDelay = successfulBatches >= 3
            ? const Duration(seconds: 65)
            : const Duration(seconds: 5);
        _startSyncTimer(nextDelay);
      }
    } finally {
      _inFlightSyncedRiverTaps = 0;
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _persistPendingGlobalCount() async {
    final prefs = StorageService.instance.prefs;
    if (_localSessionCount <= 0) {
      _pendingRiverTaps = 0;
      await prefs.remove(_pendingGlobalCountKey);
      await prefs.remove(_pendingRiverCountKey);
    } else {
      await prefs.setInt(_pendingGlobalCountKey, _localSessionCount);
      await prefs.setInt(_pendingRiverCountKey, _pendingRiverTaps);
    }
  }

  void reset() {
    _counter = 0;
    HapticFeedback.mediumImpact();
    notifyListeners();
  }

  void selectDhikr(String? value) {
    if (value == null) return;
    if (value == customOption) {
      _isCustomInput = true;
      _selectedDhikr = customController.text.trim();
    } else {
      _isCustomInput = false;
      _selectedDhikr = value;
    }
    _counter = 0;
    notifyListeners();
  }

  void updateCustomText(String value) {
    if (_isCustomInput) {
      _selectedDhikr = value;
      notifyListeners();
    }
  }

  String? addCustomDhikr() {
    final text = customController.text.trim();
    if (text.isEmpty) {
      return 'اكتب الذكر أولاً';
    }

    final exists =
        _defaultAthkar.contains(text) || _customAthkar.contains(text);

    if (!exists) {
      _customAthkar.add(text);
      _saveCustomAthkar();
    }

    _selectedDhikr = text;
    _isCustomInput = false;
    _counter = 0;
    customController.clear();
    notifyListeners();

    return 'تمت إضافة الذكر';
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }
}
