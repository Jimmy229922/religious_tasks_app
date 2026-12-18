import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:religious_tasks_app/shared/services/audio/radio_service.dart';
import 'package:religious_tasks_app/shared/services/telemetry/app_error_reporter.dart';

class RadioViewModel extends ChangeNotifier {
  static const String _favoritesKey = 'favorite_radio_stations';
  static const String _recentKey = 'recent_radio_stations_v1';
  static const String _volumeKey = 'radio_volume_v1';

  final RadioService _radioService = RadioService();
  RadioStation? _currentStation;
  bool _isLoading = false;

  // Search, Categories, Favorites, Recents & Volume State
  String _searchQuery = '';
  String _selectedCategory =
      'all'; // 'all', 'favorites', 'radios', 'reciters', 'tafseer'
  List<String> _favoriteStationIds = [];
  List<String> _recentStationIds = [];
  double _volume = 1.0;
  String? _currentIcyTitle;
  String? _errorMessage;

  // Sleep Timer State
  Timer? _sleepTimer;
  Timer? _countdownTicker;
  Duration? _remainingSleepTime;
  StreamSubscription<PlayerState>? _playerStateSubscription;
  StreamSubscription<IcyMetadata?>? _icySubscription;
  Future<void> _overlayOperation = Future<void>.value();
  int _overlayGeneration = 0;
  int _stationRequestToken = 0;
  bool _isDisposed = false;

  RadioViewModel() {
    _loadPrefs();
    _initPlayerListeners();
  }

  void _initPlayerListeners() {
    if (_isDisposed) return;
    _playerStateSubscription = _radioService.playerStateStream.listen((state) {
      final generation = ++_overlayGeneration;
      _overlayOperation = _overlayOperation
          .then((_) => _handleOverlay(generation))
          .catchError((Object error) {
        debugPrint('Error updating radio overlay: $error');
      });
      notifyListeners();
    });

    _icySubscription = _radioService.icyMetadataStream.listen((metadata) {
      final title = metadata?.info?.title?.trim();
      final normalized = (title != null && title.isNotEmpty) ? title : null;
      if (normalized != _currentIcyTitle) {
        _currentIcyTitle = normalized;
        notifyListeners();
      }
    });
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _favoriteStationIds = prefs.getStringList(_favoritesKey) ?? [];
      _recentStationIds = prefs.getStringList(_recentKey) ?? [];
      _volume = (prefs.getDouble(_volumeKey) ?? 1.0).clamp(0.0, 1.0);
      await _radioService.setVolume(_volume);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> toggleFavorite(String stationId) async {
    if (_favoriteStationIds.contains(stationId)) {
      _favoriteStationIds.remove(stationId);
    } else {
      _favoriteStationIds.add(stationId);
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_favoritesKey, _favoriteStationIds);
    } catch (_) {}
  }

  Future<void> _recordRecent(String stationId) async {
    _recentStationIds.remove(stationId);
    _recentStationIds.insert(0, stationId);
    if (_recentStationIds.length > 6) {
      _recentStationIds = _recentStationIds.take(6).toList();
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, _recentStationIds);
    } catch (_) {}
  }

  Future<void> setVolume(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    _volume = clamped;
    notifyListeners();
    try {
      await _radioService.setVolume(clamped);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_volumeKey, clamped);
    } catch (_) {}
  }

  bool isFavorite(String stationId) => _favoriteStationIds.contains(stationId);

  List<RadioStation> get recentStations {
    final stationsById = {
      for (final s in RadioService.stations) s.id: s,
    };
    return _recentStationIds
        .map((id) => stationsById[id])
        .whereType<RadioStation>()
        .toList();
  }

  double get volume => _volume;
  String? get currentIcyTitle => _currentIcyTitle;
  String? get errorMessage => _errorMessage;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  // Search and Category Filter
  String get searchQuery => _searchQuery;
  String get selectedCategory => _selectedCategory;

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setSelectedCategory(String category) {
    _selectedCategory = category;
    notifyListeners();
  }

  int countForCategory(String category) {
    if (category == 'all') return RadioService.stations.length;
    if (category == 'favorites') return _favoriteStationIds.length;
    if (category == 'mojawwad') {
      return RadioService.stations
          .where((s) => s.category == 'reciters' && s.badge == 'مجود')
          .length;
    }
    if (category == 'murattal') {
      return RadioService.stations
          .where((s) => s.category == 'reciters' && s.badge != 'مجود')
          .length;
    }
    return RadioService.stations
        .where((s) => s.category == category)
        .length;
  }

  List<RadioStation> get filteredStations {
    final query = _searchQuery.trim().toLowerCase();
    return RadioService.stations.where((station) {
      final matchesSearch = query.isEmpty ||
          station.title.toLowerCase().contains(query) ||
          station.subtitle.toLowerCase().contains(query) ||
          station.badge.toLowerCase().contains(query) ||
          station.category.toLowerCase().contains(query);

      if (!matchesSearch) return false;

      if (_selectedCategory == 'favorites') {
        return isFavorite(station.id);
      }
      if (_selectedCategory == 'mojawwad') {
        return station.category == 'reciters' && station.badge == 'مجود';
      }
      if (_selectedCategory == 'murattal') {
        return station.category == 'reciters' && station.badge != 'مجود';
      }
      if (_selectedCategory != 'all') {
        return station.category == _selectedCategory;
      }

      return true;
    }).toList();
  }

  // Sleep Timer Methods
  Duration? get remainingSleepTime => _remainingSleepTime;

  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _countdownTicker?.cancel();

    if (duration == null || duration <= Duration.zero) {
      _remainingSleepTime = null;
      notifyListeners();
      return;
    }

    _remainingSleepTime = duration;
    notifyListeners();

    _sleepTimer = Timer(duration, () async {
      await stop();
      _remainingSleepTime = null;
      _countdownTicker?.cancel();
      notifyListeners();
    });

    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSleepTime == null ||
          _remainingSleepTime! <= Duration.zero) {
        timer.cancel();
      } else {
        _remainingSleepTime =
            _remainingSleepTime! - const Duration(seconds: 1);
        notifyListeners();
      }
    });
  }

  String get formattedRemainingSleepTime {
    if (_remainingSleepTime == null) return '';
    final minutes = _remainingSleepTime!.inMinutes.toString().padLeft(2, '0');
    final seconds =
        (_remainingSleepTime!.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  static const MethodChannel _nativeOverlayChannel =
      MethodChannel('religious_tasks_app/native_adhan');

  Future<void> _handleOverlay(int generation) async {
    bool isStale() => _isDisposed || generation != _overlayGeneration;

    if (isStale()) return;
    if (isPlaying) {
      final hasPermission = await _nativeOverlayChannel
              .invokeMethod<bool>('hasOverlayPermission') ??
          false;
      if (!hasPermission || isStale() || !isPlaying) return;

      final isRunning = await _nativeOverlayChannel
              .invokeMethod<bool>('isNativeOverlayActive', {
            'mode': 'RADIO_MODE',
          }) ??
          false;
      if (isStale() || !isPlaying) return;
      if (!isRunning) {
        await _nativeOverlayChannel.invokeMethod<bool>('showNativeOverlay', {
          'mode': 'RADIO_MODE',
        });
      }
    } else {
      await _nativeOverlayChannel.invokeMethod<void>('closeNativeOverlay', {
        'mode': 'RADIO_MODE',
      });
    }
  }

  RadioStation? get currentStation => _currentStation;
  bool get isLoading =>
      _isLoading ||
      (!isPlaying &&
          (playerState.processingState == ProcessingState.loading ||
              playerState.processingState == ProcessingState.buffering));
  bool get isPlaying => _radioService.isPlaying;
  PlayerState get playerState => _radioService.currentPlayerState;

  Future<void> toggleStation(RadioStation station) async {
    _errorMessage = null;
    if (_currentStation?.id == station.id && isPlaying) {
      _stationRequestToken++;
      await _radioService.pause();
      notifyListeners();
    } else {
      final requestToken = ++_stationRequestToken;
      try {
        _isLoading = true;
        _currentStation = station;
        _currentIcyTitle = null;
        notifyListeners();
        await _radioService.playStation(station);
        if (requestToken != _stationRequestToken) return;
        await _recordRecent(station.id);
      } catch (e, stack) {
        if (requestToken != _stationRequestToken) return;
        debugPrint("Error in toggleStation: $e");
        AppErrorReporter.instance.reportSilent(
          e,
          stack,
          source: 'RadioViewModel.toggleStation',
          context: <String, Object?>{'station_id': station.id},
        );
        _isLoading = false;
        _currentStation = null;
        _errorMessage = 'تعذر الاتصال بالبث المباشر للمحطة، حاول مرة أخرى';
        notifyListeners();
        rethrow;
      } finally {
        if (requestToken == _stationRequestToken) {
          _isLoading = false;
          notifyListeners();
        }
      }
    }
  }

  Future<void> resumeLastOrDefaultStation() async {
    final target = _currentStation ??
        (recentStations.isNotEmpty
            ? recentStations.first
            : RadioService.stations.first);
    await toggleStation(target);
  }

  Future<void> nextStation() async {
    final pool = filteredStations.isNotEmpty
        ? filteredStations
        : RadioService.stations;
    if (pool.isEmpty) return;
    final idx = _currentStation == null
        ? -1
        : pool.indexWhere((s) => s.id == _currentStation!.id);
    final next = pool[(idx + 1) % pool.length];
    await toggleStation(next);
  }

  Future<void> previousStation() async {
    final pool = filteredStations.isNotEmpty
        ? filteredStations
        : RadioService.stations;
    if (pool.isEmpty) return;
    final idx = _currentStation == null
        ? 0
        : pool.indexWhere((s) => s.id == _currentStation!.id);
    final prevIdx = idx <= 0 ? pool.length - 1 : idx - 1;
    await toggleStation(pool[prevIdx]);
  }

  Future<void> stop() async {
    _stationRequestToken++;
    await _radioService.stop();
    _currentStation = null;
    _currentIcyTitle = null;
    setSleepTimer(null);
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _sleepTimer?.cancel();
    _countdownTicker?.cancel();
    _playerStateSubscription?.cancel();
    _icySubscription?.cancel();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }
}
