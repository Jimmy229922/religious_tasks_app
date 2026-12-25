import 'dart:async';

import 'package:flutter/material.dart';

import 'package:religious_tasks_app/core/services/backup_service.dart';
import '../models/dhikr_garden.dart';
import '../services/dhikr_garden_service.dart';
import '../services/garden_ambient_sound_service.dart';

class DhikrGardenViewModel extends ChangeNotifier {
  final DhikrGardenService _service = DhikrGardenService.instance;
  final GardenAmbientSoundService _ambientService =
      GardenAmbientSoundService.instance;

  static const int _pageSize = 30;

  GardenDhikrType _selectedDhikr = GardenDhikrType.palm;
  List<DhikrGardenProfile> _publicGardens = const [];
  String _activeBoard = 'all_time';
  String _searchQuery = '';
  bool _isLoadingMyGarden = false;
  bool _isLoadingPublic = false;
  bool _isLoadingMorePublic = false;
  bool _hasMorePublicGardens = false;
  bool _isLinking = false;
  String? _publicError;
  String? _tapFeedback;
  int _burstNonce = 0;
  GardenDhikrType? _lastPlantedType;
  bool _isDisposed = false;

  DhikrGardenProfile get myGarden => _service.myGardenNotifier.value;
  GardenDhikrType get selectedDhikr => _selectedDhikr;
  List<DhikrGardenProfile> get publicGardens => _publicGardens;
  String get activeBoard => _activeBoard;
  String get searchQuery => _searchQuery;
  bool get isLoadingMyGarden => _isLoadingMyGarden;
  bool get isLoadingPublic => _isLoadingPublic;
  bool get isLoadingMorePublic => _isLoadingMorePublic;
  bool get hasMorePublicGardens => _hasMorePublicGardens;
  bool get isLinking => _isLinking;
  bool get isAuthenticated => _service.hasAuthenticatedSession;
  bool get requiresHumanVerification => _service.requiresHumanVerification;
  bool get isCurrentlyBanned => _service.isCurrentlyBanned;
  Duration get activeBanRemaining => _service.activeBanRemaining;
  Duration get serverClockOffset => _service.serverClockOffset;
  bool get isAmbientPlaying => _ambientService.isPlayingNotifier.value;
  String? get publicError => _publicError;
  String? get tapFeedback => _tapFeedback;
  int get burstNonce => _burstNonce;
  GardenDhikrType? get lastPlantedType => _lastPlantedType;

  DhikrGardenViewModel() {
    _service.initLocal();
    _service.myGardenNotifier.addListener(_onServiceUpdated);
    _service.overlaySelectedTypeNotifier.addListener(_onOverlayTypeSelected);
    _service.leaderboardTickNotifier.addListener(_onLiveLeaderboardTick);
    _ambientService.isPlayingNotifier.addListener(_onServiceUpdated);
    unawaited(refreshMyGarden());
  }

  void _onLiveLeaderboardTick() {
    if (_isDisposed ||
        _publicGardens.isEmpty ||
        _isLoadingPublic ||
        _isLoadingMorePublic) {
      return;
    }
    unawaited(loadPublicGardens(silent: true));
  }

  void _onOverlayTypeSelected() {
    final type = _service.overlaySelectedTypeNotifier.value;
    if (type == null) return;
    _service.overlaySelectedTypeNotifier.value = null;
    if (!_isDisposed && _selectedDhikr != type) {
      _selectedDhikr = type;
      _tapFeedback = null;
      notifyListeners();
    }
  }

  void _onServiceUpdated() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  void selectDhikr(GardenDhikrType type) {
    if (_selectedDhikr == type) return;
    _selectedDhikr = type;
    _tapFeedback = null;
    notifyListeners();
  }

  void clearTapFeedback() {
    if (_tapFeedback != null) {
      _tapFeedback = null;
      notifyListeners();
    }
  }

  Future<void> refreshMyGarden() async {
    if (_isLoadingMyGarden) return;
    _isLoadingMyGarden = true;
    notifyListeners();
    try {
      await _service.fetchOrSyncMyGarden();
      if (!_service.isCurrentlyBanned &&
          _tapFeedback != null &&
          _tapFeedback!.contains('حظر')) {
        _tapFeedback = null;
      }
    } finally {
      _isLoadingMyGarden = false;
      notifyListeners();
    }
  }

  void clearExpiredBan() {
    final before = _service.myGardenNotifier.value;
    _service.clearExpiredBanIfNeeded();
    var changed = !identical(before, _service.myGardenNotifier.value);
    if (!_service.isCurrentlyBanned &&
        _tapFeedback != null &&
        _tapFeedback!.contains('حظر')) {
      _tapFeedback = 'تم إعادة تفعيل الذكر، سبّح بخشوع وتدبّر 🤍';
      changed = true;
    }
    if (changed) {
      notifyListeners();
    }
  }

  GardenTapOutcome plantSelected() {
    final before = _service.myGardenNotifier.value;
    final outcome = _service.plantInteractive(_selectedDhikr);
    if (outcome.accepted) {
      _tapFeedback = outcome.newPalacesBuilt > 0
          ? 'ما شاء الله! بُني لك قصر جديد في البستان 🏰✨'
          : null;
      _burstNonce++;
      _lastPlantedType = _selectedDhikr;
    } else {
      _tapFeedback = outcome.feedbackMessage;
    }
    if (identical(before, _service.myGardenNotifier.value)) {
      notifyListeners();
    }
    return outcome;
  }

  void completeHumanCheck() {
    _service.completeHumanVerification();
    _tapFeedback = 'تقبّل الله ذكرك! يمكنك المتابعة الآن 🤍';
    notifyListeners();
  }

  Future<void> setBoard(String board) async {
    if (_activeBoard == board) return;
    _activeBoard = board;
    notifyListeners();
    await loadPublicGardens();
  }

  Future<void> setSearchQuery(String query) async {
    _searchQuery = query;
    await loadPublicGardens();
  }

  Future<void> loadPublicGardens({bool silent = false}) async {
    if (!silent) {
      _isLoadingPublic = true;
      _isLoadingMorePublic = false;
      _publicError = null;
      notifyListeners();
    }
    try {
      final fetchLimit = silent && _publicGardens.length > _pageSize
          ? _publicGardens.length.clamp(_pageSize, 120)
          : _pageSize;
      final fetched = await _service.fetchPublicGardens(
        board: _activeBoard,
        search: _searchQuery,
        limit: fetchLimit,
        offset: 0,
      );
      _publicGardens = fetched;
      _hasMorePublicGardens = fetched.length >= fetchLimit;
    } on GardenException catch (e) {
      if (!silent) _publicError = e.message;
    } catch (_) {
      if (!silent) _publicError = 'تعذر تحميل بساتين الذاكرين الآن.';
    } finally {
      if (!silent) _isLoadingPublic = false;
      notifyListeners();
    }
  }

  Future<void> loadMorePublicGardens() async {
    if (_isLoadingPublic || _isLoadingMorePublic || !_hasMorePublicGardens) {
      return;
    }
    _isLoadingMorePublic = true;
    notifyListeners();
    try {
      final nextBatch = await _service.fetchPublicGardens(
        board: _activeBoard,
        search: _searchQuery,
        limit: _pageSize,
        offset: _publicGardens.length,
      );
      final existingIds = _publicGardens.map((g) => g.userId).toSet();
      final additions = nextBatch
          .where((g) => !existingIds.contains(g.userId))
          .toList(growable: false);
      _publicGardens = [..._publicGardens, ...additions];
      _hasMorePublicGardens = nextBatch.length >= _pageSize;
    } catch (_) {
      _hasMorePublicGardens = false;
    } finally {
      _isLoadingMorePublic = false;
      notifyListeners();
    }
  }

  Future<void> updatePreferences({
    required bool isPublic,
    required String intentionBanner,
    String? displayName,
  }) async {
    await _service.updatePreferences(
      isPublic: isPublic,
      intentionBanner: intentionBanner,
      displayName: displayName,
    );
    notifyListeners();
  }

  Future<void> toggleAmbientSound() async {
    await _ambientService.setEnabled(!_ambientService.isPlayingNotifier.value);
  }

  Future<String?> linkGoogleAccount() async {
    if (_isLinking) return null;
    _isLinking = true;
    notifyListeners();
    try {
      final email = await BackupService.selectGoogleAccount();
      if (email != null) {
        await refreshMyGarden();
      }
      return email;
    } finally {
      _isLinking = false;
      notifyListeners();
    }
  }

  Future<void> flushSync() => _service.syncWithCloud();

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _service.myGardenNotifier.removeListener(_onServiceUpdated);
    _service.overlaySelectedTypeNotifier.removeListener(_onOverlayTypeSelected);
    _service.leaderboardTickNotifier.removeListener(_onLiveLeaderboardTick);
    _ambientService.isPlayingNotifier.removeListener(_onServiceUpdated);
    super.dispose();
  }
}
