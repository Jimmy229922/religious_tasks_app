import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:religious_tasks_app/core/services/athkar_tracking_service.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/features/athkar/models/dhikr_item.dart';
import 'package:religious_tasks_app/features/quran/services/quran_audio_service.dart';
import 'package:religious_tasks_app/shared/services/audio/radio_service.dart';

enum AthkarPlaybackStatus {
  idle,
  loading,
  playing,
  paused,
  error,
}

class AthkarPlaybackState {
  final AthkarPlaybackStatus status;
  final String? categoryKey;
  final String? categoryTitle;
  final int? allIndex;
  final String? audioTitle;
  final int currentRepeat;
  final int totalRepeats;
  final bool continuous;
  final String? errorMessage;

  const AthkarPlaybackState({
    required this.status,
    required this.categoryKey,
    required this.categoryTitle,
    required this.allIndex,
    required this.audioTitle,
    required this.currentRepeat,
    required this.totalRepeats,
    required this.continuous,
    this.errorMessage,
  });

  static const AthkarPlaybackState idle = AthkarPlaybackState(
    status: AthkarPlaybackStatus.idle,
    categoryKey: null,
    categoryTitle: null,
    allIndex: null,
    audioTitle: null,
    currentRepeat: 1,
    totalRepeats: 1,
    continuous: false,
  );

  bool get isActive => status != AthkarPlaybackStatus.idle;

  AthkarPlaybackState copyWith({
    AthkarPlaybackStatus? status,
    String? categoryKey,
    String? categoryTitle,
    int? allIndex,
    String? audioTitle,
    int? currentRepeat,
    int? totalRepeats,
    bool? continuous,
    String? errorMessage,
    bool clearTrack = false,
    bool clearError = false,
  }) {
    return AthkarPlaybackState(
      status: status ?? this.status,
      categoryKey: clearTrack ? null : (categoryKey ?? this.categoryKey),
      categoryTitle: clearTrack ? null : (categoryTitle ?? this.categoryTitle),
      allIndex: clearTrack ? null : (allIndex ?? this.allIndex),
      audioTitle: clearTrack ? null : (audioTitle ?? this.audioTitle),
      currentRepeat: clearTrack ? 1 : (currentRepeat ?? this.currentRepeat),
      totalRepeats: clearTrack ? 1 : (totalRepeats ?? this.totalRepeats),
      continuous: continuous ?? this.continuous,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AthkarAudioService {
  AthkarAudioService._();

  static final AthkarAudioService instance = AthkarAudioService._();

  static const String _cacheFolderName = 'athkar_audio_cache';
  static const int _maxCacheBytes = 30 * 1024 * 1024;
  static const Duration _downloadTimeout = Duration(seconds: 15);

  final ValueNotifier<AthkarPlaybackState> stateNotifier =
      ValueNotifier<AthkarPlaybackState>(AthkarPlaybackState.idle);

  final ValueNotifier<({String categoryKey, int allIndex})?> activeItemNotifier =
      ValueNotifier<({String categoryKey, int allIndex})?>(null);

  final ValueNotifier<({String categoryKey, int allIndex, int current})?>
      counterIncrementNotifier =
      ValueNotifier<({String categoryKey, int allIndex, int current})?>(null);

  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _playerStateSub;
  bool _disposed = false;
  int _playToken = 0;
  int _sourceReadyToken = -1;
  int _startedPlayingToken = -1;
  int _completedToken = -1;
  final http.Client _httpClient = http.Client();
  final Map<String, Future<File?>> _inflightDownloads =
      <String, Future<File?>>{};

  List<DhikrItem> _playlist = const <DhikrItem>[];
  String? _activeCategoryKey;
  String? _activeCategoryTitle;
  int _activeAllIndex = 0;
  int _currentRepeat = 1;
  int _totalRepeats = 1;
  bool _skipCompletedOnAutoAdvance = false;

  AthkarPlaybackState get state => stateNotifier.value;

  static String categoryKeyFrom({
    required bool isMorning,
    required String title,
  }) {
    if (title.contains('النوم')) return 'sleep';
    return isMorning ? 'morning' : 'evening';
  }

  static String _progressKeyFor(String categoryKey) {
    switch (categoryKey) {
      case 'sleep':
        return 'athkar_sleep_progress';
      case 'morning':
        return 'athkar_morning_progress';
      default:
        return 'athkar_evening_progress';
    }
  }

  static String _dateKeyFor(String categoryKey) {
    switch (categoryKey) {
      case 'sleep':
        return 'athkar_sleep_date';
      case 'morning':
        return 'athkar_morning_date';
      default:
        return 'athkar_evening_date';
    }
  }

  static String _todayKey() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

  void _emitState(AthkarPlaybackState next) {
    if (_disposed) return;
    stateNotifier.value = next;
    final cat = next.categoryKey;
    final idx = next.allIndex;
    final target = (next.isActive && cat != null && idx != null)
        ? (categoryKey: cat, allIndex: idx)
        : null;
    if (activeItemNotifier.value != target) {
      activeItemNotifier.value = target;
    }
  }

  Future<AudioPlayer> _ensurePlayerInitialized() async {
    await RadioService.ensureBackgroundConfigured();
    if (_player != null) return _player!;

    final player = AudioPlayer();
    _playerStateSub = player.playerStateStream.listen((playerState) {
      if (_disposed) return;
      final token = _playToken;
      final current = stateNotifier.value;
      if (!current.isActive) return;

      if (playerState.processingState == ProcessingState.ready) {
        _sourceReadyToken = token;
      }

      if (playerState.playing) {
        if (token == _sourceReadyToken) {
          _startedPlayingToken = token;
          if (current.status != AthkarPlaybackStatus.playing) {
            _emitState(current.copyWith(
              status: AthkarPlaybackStatus.playing,
              clearError: true,
            ));
          }
        }
      } else {
        if (token == _startedPlayingToken &&
            playerState.processingState != ProcessingState.completed &&
            current.status == AthkarPlaybackStatus.playing) {
          _emitState(current.copyWith(status: AthkarPlaybackStatus.paused));
        }
      }

      if (playerState.processingState == ProcessingState.completed) {
        if (token != _sourceReadyToken || _completedToken == token) return;
        _completedToken = token;
        unawaited(_handleTrackCompleted(token));
      }
    });

    _player = player;
    return player;
  }

  void syncItemProgress(String categoryKey, int allIndex, int current) {
    if (_activeCategoryKey != categoryKey) return;
    if (allIndex < 0 || allIndex >= _playlist.length) return;
    final item = _playlist[allIndex];
    item.current = current.clamp(0, item.count);
  }

  void syncAllProgress(String categoryKey, List<DhikrItem> updatedItems) {
    if (_activeCategoryKey != categoryKey) return;
    for (int i = 0; i < _playlist.length && i < updatedItems.length; i++) {
      _playlist[i].current = updatedItems[i].current.clamp(0, _playlist[i].count);
    }
  }

  Future<void> playSingle({
    required String categoryKey,
    required String categoryTitle,
    required List<DhikrItem> items,
    required int allIndex,
  }) async {
    if (allIndex < 0 || allIndex >= items.length) return;
    final item = items[allIndex];
    if (!item.hasAudio) return;

    final current = stateNotifier.value;
    if (current.categoryKey == categoryKey &&
        current.allIndex == allIndex &&
        current.status == AthkarPlaybackStatus.playing) {
      await pause();
      return;
    }
    if (current.categoryKey == categoryKey &&
        current.allIndex == allIndex &&
        current.status == AthkarPlaybackStatus.paused) {
      await resume();
      return;
    }

    _clonePlaylist(categoryKey, categoryTitle, items);
    _skipCompletedOnAutoAdvance = false;
    await _startItemAtIndex(allIndex, continuous: false);
  }

  Future<void> playContinuous({
    required String categoryKey,
    required String categoryTitle,
    required List<DhikrItem> items,
    int? startIndex,
  }) async {
    _clonePlaylist(categoryKey, categoryTitle, items);
    int? chosen = startIndex;
    if (chosen == null ||
        chosen < 0 ||
        chosen >= _playlist.length ||
        !_playlist[chosen].hasAudio) {
      chosen = _findNextAudioIndex(-1, skipCompleted: true);
      _skipCompletedOnAutoAdvance = chosen != null;
      chosen ??= _findNextAudioIndex(-1, skipCompleted: false);
    } else {
      _skipCompletedOnAutoAdvance =
          _findNextAudioIndex(chosen - 1, skipCompleted: true) != null;
    }

    if (chosen == null) return;
    await _startItemAtIndex(chosen, continuous: true);
  }

  void _clonePlaylist(
    String categoryKey,
    String categoryTitle,
    List<DhikrItem> items,
  ) {
    _activeCategoryKey = categoryKey;
    _activeCategoryTitle = categoryTitle;
    _playlist = items
        .map(
          (item) => DhikrItem(
            text: item.text,
            count: item.count,
            current: item.current,
            reward: item.reward,
            virtueDetails: item.virtueDetails,
            source: item.source,
            isOptional: item.isOptional,
            audioUrl: item.audioUrl,
            fallbackAudioUrl: item.fallbackAudioUrl,
            audioRepeatOverride: item.audioRepeatOverride,
            audioTitle: item.audioTitle,
          ),
        )
        .toList(growable: false);
  }

  int? _findNextAudioIndex(int afterIndex, {required bool skipCompleted}) {
    for (int i = afterIndex + 1; i < _playlist.length; i++) {
      final item = _playlist[i];
      if (!item.hasAudio) continue;
      if (skipCompleted && item.current >= item.count) continue;
      return i;
    }
    return null;
  }

  int? _findPreviousAudioIndex(int beforeIndex) {
    for (int i = beforeIndex - 1; i >= 0; i--) {
      if (_playlist[i].hasAudio) return i;
    }
    return null;
  }

  int _computeTotalRepeats(DhikrItem item) {
    if (item.audioRepeatOverride != null) {
      return item.audioRepeatOverride!.clamp(1, item.count);
    }
    final remaining = item.count - item.current;
    if (remaining > 0) return remaining;
    return item.count.clamp(1, 100);
  }

  Future<void> _startItemAtIndex(
    int allIndex, {
    required bool continuous,
  }) async {
    if (allIndex < 0 || allIndex >= _playlist.length) return;
    final item = _playlist[allIndex];
    if (!item.hasAudio) return;

    _activeAllIndex = allIndex;
    _currentRepeat = 1;
    _totalRepeats = _computeTotalRepeats(item);

    await _startCurrentRepeat(continuous: continuous);
  }

  Future<void> _startCurrentRepeat({required bool continuous}) async {
    final categoryKey = _activeCategoryKey;
    final categoryTitle = _activeCategoryTitle;
    if (categoryKey == null ||
        categoryTitle == null ||
        _activeAllIndex < 0 ||
        _activeAllIndex >= _playlist.length) {
      return;
    }

    final item = _playlist[_activeAllIndex];
    final primaryUrl = item.audioUrl;
    if (primaryUrl == null || primaryUrl.isEmpty) return;

    final int token = ++_playToken;
    _sourceReadyToken = -1;
    _startedPlayingToken = -1;
    _completedToken = -1;

    _emitState(
      AthkarPlaybackState(
        status: AthkarPlaybackStatus.loading,
        categoryKey: categoryKey,
        categoryTitle: categoryTitle,
        allIndex: _activeAllIndex,
        audioTitle: item.audioTitle ?? _deriveShortTitle(item.text),
        currentRepeat: _currentRepeat,
        totalRepeats: _totalRepeats,
        continuous: continuous,
      ),
    );

    try {
      await RadioService().stop();
      if (_disposed || token != _playToken) return;
      await QuranAudioService.instance.stop();
      if (_disposed || token != _playToken) return;

      final player = await _ensurePlayerInitialized();
      if (_disposed || token != _playToken) return;

      final mediaItem = MediaItem(
        id: 'athkar_${categoryKey}_$_activeAllIndex',
        album: categoryTitle,
        title: item.audioTitle ?? _deriveShortTitle(item.text),
        artist: 'رفيق المسلم',
      );

      final loaded = await _loadWithFallback(
        player: player,
        token: token,
        primaryUrl: primaryUrl,
        fallbackUrl: item.fallbackAudioUrl,
        mediaItem: mediaItem,
      );
      if (!loaded || _disposed || token != _playToken) return;

      unawaited(player.play());
      _prefetchNextInPlaylist(_activeAllIndex);
    } catch (_) {
      if (_disposed || token != _playToken) return;
      _emitState(
        stateNotifier.value.copyWith(
          status: AthkarPlaybackStatus.error,
          errorMessage: 'تعذر تشغيل الصوت، تأكد من الاتصال بالإنترنت',
        ),
      );
    }
  }

  Future<bool> _loadWithFallback({
    required AudioPlayer player,
    required int token,
    required String primaryUrl,
    required String? fallbackUrl,
    required MediaItem mediaItem,
  }) async {
    final primaryCached = await _getCachedFile(primaryUrl);
    if (_disposed || token != _playToken) return false;

    if (primaryCached != null) {
      try {
        await player.setAudioSource(
          AudioSource.file(primaryCached.path, tag: mediaItem),
          initialPosition: Duration.zero,
        );
        return true;
      } catch (_) {}
    }

    if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
      final fallbackCached = await _getCachedFile(fallbackUrl);
      if (_disposed || token != _playToken) return false;
      if (fallbackCached != null) {
        try {
          await player.setAudioSource(
            AudioSource.file(fallbackCached.path, tag: mediaItem),
            initialPosition: Duration.zero,
          );
          return true;
        } catch (_) {}
      }
    }

    try {
      await player.setAudioSource(
        AudioSource.uri(Uri.parse(primaryUrl), tag: mediaItem),
        initialPosition: Duration.zero,
      );
      unawaited(_downloadToCache(primaryUrl));
      return true;
    } catch (_) {
      if (_disposed || token != _playToken) return false;
      if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
        await player.setAudioSource(
          AudioSource.uri(Uri.parse(fallbackUrl), tag: mediaItem),
          initialPosition: Duration.zero,
        );
        unawaited(_downloadToCache(fallbackUrl));
        return true;
      }
      rethrow;
    }
  }

  Future<void> _handleTrackCompleted(int token) async {
    if (_disposed || token != _playToken) return;
    final categoryKey = _activeCategoryKey;
    if (categoryKey == null ||
        _activeAllIndex < 0 ||
        _activeAllIndex >= _playlist.length) {
      return;
    }

    final item = _playlist[_activeAllIndex];
    if (item.current < item.count) {
      final updatedCount = (item.current + 1).clamp(0, item.count);
      item.current = updatedCount;
      await _persistIncrement(categoryKey, _activeAllIndex, updatedCount);
      if (!_disposed && token == _playToken) {
        counterIncrementNotifier.value = (
          categoryKey: categoryKey,
          allIndex: _activeAllIndex,
          current: updatedCount,
        );
      }
    }

    if (_disposed || token != _playToken) return;

    if (_currentRepeat < _totalRepeats) {
      _currentRepeat++;
      await _startCurrentRepeat(continuous: stateNotifier.value.continuous);
      return;
    }

    final isContinuous = stateNotifier.value.continuous;
    if (!isContinuous) {
      await _finishToIdle();
      return;
    }

    final nextIdx = _findNextAudioIndex(
      _activeAllIndex,
      skipCompleted: _skipCompletedOnAutoAdvance,
    );
    if (nextIdx == null) {
      await _finishToIdle();
      return;
    }

    await _startItemAtIndex(nextIdx, continuous: true);
  }

  Future<void> _persistIncrement(
    String categoryKey,
    int allIndex,
    int updatedCount,
  ) async {
    try {
      final prefs = StorageService.instance.prefs;
      final progressKey = _progressKeyFor(categoryKey);
      final dateKey = _dateKeyFor(categoryKey);
      final today = _todayKey();

      await prefs.setString(dateKey, today);

      final List<int> counts = List<int>.filled(_playlist.length, 0);
      final raw = prefs.getString(progressKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (int i = 0; i < counts.length && i < decoded.length; i++) {
            final value = decoded[i];
            if (value is int && value > 0) {
              counts[i] = value;
            }
          }
        }
      }

      if (allIndex >= 0 && allIndex < counts.length) {
        counts[allIndex] = updatedCount;
        await prefs.setString(progressKey, jsonEncode(counts));
      }

      final mandatory = _playlist.where((e) => !e.isOptional).toList();
      final target = mandatory.isNotEmpty ? mandatory : _playlist;
      final allDone = target.isNotEmpty &&
          target.every((e) {
            final idx = _playlist.indexOf(e);
            final saved = (idx >= 0 && idx < counts.length) ? counts[idx] : e.current;
            return saved >= e.count;
          });

      if (allDone) {
        await AthkarTrackingService.syncStreakWithStorage(categoryKey);
        if (categoryKey != 'sleep') {
          await AthkarTrackingService.markCompleted(
            isMorning: categoryKey == 'morning',
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _finishToIdle() async {
    _playToken++;
    _sourceReadyToken = -1;
    _startedPlayingToken = -1;
    _completedToken = -1;
    try {
      await _player?.stop();
    } catch (_) {}
    _emitState(AthkarPlaybackState.idle);
  }

  Future<void> pause() async {
    try {
      await _player?.pause();
    } catch (_) {}
    final current = stateNotifier.value;
    if (current.isActive && current.status != AthkarPlaybackStatus.paused) {
      _emitState(current.copyWith(status: AthkarPlaybackStatus.paused));
    }
  }

  Future<void> resume() async {
    final current = stateNotifier.value;
    if (!current.isActive) return;
    if (current.status == AthkarPlaybackStatus.error) {
      await retry();
      return;
    }
    try {
      final player = await _ensurePlayerInitialized();
      if (_disposed) return;
      _emitState(
        current.copyWith(
          status: AthkarPlaybackStatus.playing,
          clearError: true,
        ),
      );
      unawaited(player.play());
    } catch (_) {
      _emitState(
        current.copyWith(
          status: AthkarPlaybackStatus.error,
          errorMessage: 'تعذر استئناف الصوت',
        ),
      );
    }
  }

  Future<void> togglePlayPause() async {
    final current = stateNotifier.value;
    if (!current.isActive) return;
    if (current.status == AthkarPlaybackStatus.playing) {
      await pause();
    } else if (current.status == AthkarPlaybackStatus.paused) {
      await resume();
    } else if (current.status == AthkarPlaybackStatus.error) {
      await retry();
    }
  }

  Future<void> nextDhikr() async {
    if (!stateNotifier.value.isActive) return;
    final nextIdx = _findNextAudioIndex(_activeAllIndex, skipCompleted: false);
    if (nextIdx == null) return;
    await _startItemAtIndex(
      nextIdx,
      continuous: stateNotifier.value.continuous,
    );
  }

  Future<void> previousDhikr() async {
    if (!stateNotifier.value.isActive) return;
    final prevIdx = _findPreviousAudioIndex(_activeAllIndex);
    if (prevIdx == null) return;
    await _startItemAtIndex(
      prevIdx,
      continuous: stateNotifier.value.continuous,
    );
  }

  void setContinuous(bool value) {
    final current = stateNotifier.value;
    if (current.continuous == value) return;
    _emitState(current.copyWith(continuous: value));
  }

  Future<void> retry() async {
    final current = stateNotifier.value;
    if (!current.isActive) return;
    await _startCurrentRepeat(continuous: current.continuous);
  }

  Future<void> stop() async {
    if (!stateNotifier.value.isActive && _player == null) return;
    await _finishToIdle();
  }

  bool get hasNextDhikr =>
      stateNotifier.value.isActive &&
      _findNextAudioIndex(_activeAllIndex, skipCompleted: false) != null;

  bool get hasPreviousDhikr =>
      stateNotifier.value.isActive &&
      _findPreviousAudioIndex(_activeAllIndex) != null;

  String _deriveShortTitle(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= 42) return clean;
    return '${clean.substring(0, 42)}...';
  }

  void _prefetchNextInPlaylist(int currentIndex) {
    final nextIdx = _findNextAudioIndex(
      currentIndex,
      skipCompleted: _skipCompletedOnAutoAdvance,
    );
    if (nextIdx == null) return;
    final nextUrl = _playlist[nextIdx].audioUrl;
    if (nextUrl != null && nextUrl.isNotEmpty) {
      unawaited(_downloadToCache(nextUrl));
    }
  }

  Future<Directory> _cacheDirectory() async {
    final tempDir = await getTemporaryDirectory();
    final dir = Directory('${tempDir.path}/$_cacheFolderName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _cacheFileNameForUrl(String url) {
    final uri = Uri.parse(url);
    final raw = '${uri.host}_${uri.pathSegments.join('_')}';
    final sanitized = raw.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return sanitized.endsWith('.mp3') ? sanitized : '$sanitized.mp3';
  }

  Future<File?> _getCachedFile(String url) async {
    try {
      final dir = await _cacheDirectory();
      final file = File('${dir.path}/${_cacheFileNameForUrl(url)}');
      if (await file.exists()) {
        final len = await file.length();
        if (len > 0) return file;
      }
    } catch (_) {}
    return null;
  }

  Future<File?> _downloadToCache(String url) {
    final existing = _inflightDownloads[url];
    if (existing != null) return existing;

    final future = _performDownloadToCache(url).whenComplete(() {
      _inflightDownloads.remove(url);
    });
    _inflightDownloads[url] = future;
    return future;
  }

  Future<File?> _performDownloadToCache(String url) async {
    try {
      final cached = await _getCachedFile(url);
      if (cached != null) return cached;

      final response = await _httpClient
          .get(Uri.parse(url))
          .timeout(_downloadTimeout);
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return null;
      }

      final dir = await _cacheDirectory();
      final fileName = _cacheFileNameForUrl(url);
      final targetFile = File('${dir.path}/$fileName');
      final tmpFile = File('${dir.path}/$fileName.tmp');
      await tmpFile.writeAsBytes(response.bodyBytes, flush: true);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await tmpFile.rename(targetFile.path);
      unawaited(_pruneCacheIfNeeded(dir));
      return targetFile;
    } catch (_) {
      return null;
    }
  }

  Future<void> _pruneCacheIfNeeded(Directory dir) async {
    try {
      final entities = await dir.list().toList();
      final files = <({File file, int size, DateTime modified})>[];
      int totalBytes = 0;

      for (final entity in entities) {
        if (entity is! File || entity.path.endsWith('.tmp')) continue;
        final stat = await entity.stat();
        totalBytes += stat.size;
        files.add((file: entity, size: stat.size, modified: stat.modified));
      }

      if (totalBytes <= _maxCacheBytes) return;

      files.sort((a, b) => a.modified.compareTo(b.modified));
      for (final entry in files) {
        if (totalBytes <= _maxCacheBytes) break;
        await entry.file.delete();
        totalBytes -= entry.size;
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    _disposed = true;
    await _playerStateSub?.cancel();
    _playerStateSub = null;
    await _player?.dispose();
    _player = null;
    _httpClient.close();
  }
}
