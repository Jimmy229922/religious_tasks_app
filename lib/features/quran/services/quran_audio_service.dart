import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/models/quran_reciter.dart';
import 'package:religious_tasks_app/features/athkar/services/athkar_audio_service.dart';
import 'package:religious_tasks_app/shared/services/audio/radio_service.dart';

enum QuranPlaybackStatus {
  idle,
  loading,
  playing,
  paused,
  error,
}

class QuranPlaybackState {
  final QuranPlaybackStatus status;
  final int? surahNumber;
  final int? ayahNumber;
  final bool continuous;
  final bool singleSurahOnly;
  final QuranReciter reciter;
  final String? errorMessage;

  const QuranPlaybackState({
    required this.status,
    required this.surahNumber,
    required this.ayahNumber,
    required this.continuous,
    required this.singleSurahOnly,
    required this.reciter,
    this.errorMessage,
  });

  factory QuranPlaybackState.idle(QuranReciter reciter) => QuranPlaybackState(
        status: QuranPlaybackStatus.idle,
        surahNumber: null,
        ayahNumber: null,
        continuous: false,
        singleSurahOnly: false,
        reciter: reciter,
      );

  bool get isActive => status != QuranPlaybackStatus.idle;

  String? get verseKey {
    if (surahNumber == null || ayahNumber == null) return null;
    return '$surahNumber:$ayahNumber';
  }

  QuranPlaybackState copyWith({
    QuranPlaybackStatus? status,
    int? surahNumber,
    int? ayahNumber,
    bool clearCoordinates = false,
    bool? continuous,
    bool? singleSurahOnly,
    QuranReciter? reciter,
    String? errorMessage,
    bool clearError = false,
  }) {
    return QuranPlaybackState(
      status: status ?? this.status,
      surahNumber: clearCoordinates ? null : (surahNumber ?? this.surahNumber),
      ayahNumber: clearCoordinates ? null : (ayahNumber ?? this.ayahNumber),
      continuous: continuous ?? this.continuous,
      singleSurahOnly: singleSurahOnly ?? this.singleSurahOnly,
      reciter: reciter ?? this.reciter,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class QuranAudioService {
  static final QuranAudioService instance = QuranAudioService._internal();
  factory QuranAudioService() => instance;

  static const String _reciterPrefKey = 'quran_preferred_reciter_id';
  static const int _maxCacheBytes = 50 * 1024 * 1024;
  static const int _targetCacheBytes = 40 * 1024 * 1024;
  static const Duration _downloadTimeout = Duration(seconds: 15);
  static const int _minValidMp3Bytes = 1024;

  QuranAudioService._internal() {
    final initialReciter = _loadSavedReciter();
    reciterNotifier = ValueNotifier<QuranReciter>(initialReciter);
    stateNotifier = ValueNotifier<QuranPlaybackState>(
      QuranPlaybackState.idle(initialReciter),
    );
  }

  late final ValueNotifier<QuranReciter> reciterNotifier;
  late final ValueNotifier<QuranPlaybackState> stateNotifier;
  final ValueNotifier<String?> activeVerseKeyNotifier =
      ValueNotifier<String?>(null);

  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<PlaybackEvent>? _playbackEventSub;
  final Set<String> _activeDownloads = <String>{};
  int _playToken = 0;
  int _sourceReadyToken = 0;
  int _startedPlayingToken = 0;
  int _completedToken = 0;
  bool _pruningCache = false;
  Directory? _cacheRootDir;

  QuranPlaybackState get currentState => stateNotifier.value;
  QuranReciter get currentReciter => reciterNotifier.value;

  static QuranReciter _loadSavedReciter() {
    try {
      final savedId = StorageService.instance.prefs.getString(_reciterPrefKey);
      return QuranReciters.byId(savedId);
    } catch (_) {
      return QuranReciters.all.first;
    }
  }

  void _savePreferredReciter(String reciterId) {
    try {
      StorageService.instance.prefs.setString(_reciterPrefKey, reciterId);
    } catch (_) {}
  }

  Future<AudioPlayer> _ensurePlayerInitialized() async {
    await RadioService.ensureBackgroundConfigured();
    final existing = _player;
    if (existing != null) return existing;

    final created = AudioPlayer();
    _player = created;

    _playerStateSub = created.playerStateStream.listen((playerState) {
      final token = _playToken;
      if (_sourceReadyToken != token) return;

      final state = stateNotifier.value;
      if (!state.isActive) return;

      if (playerState.playing && _startedPlayingToken != token) {
        _startedPlayingToken = token;
      }

      if (playerState.processingState == ProcessingState.completed) {
        if (_completedToken != token) {
          _completedToken = token;
          unawaited(_onAyahCompleted(token));
        }
        return;
      }

      if (state.status == QuranPlaybackStatus.error) return;

      if (playerState.processingState == ProcessingState.loading ||
          playerState.processingState == ProcessingState.buffering) {
        if (state.status != QuranPlaybackStatus.loading) {
          _updateState(state.copyWith(status: QuranPlaybackStatus.loading));
        }
        return;
      }

      if (playerState.processingState == ProcessingState.ready) {
        if (!playerState.playing && _startedPlayingToken != token) {
          return;
        }
        final nextStatus = playerState.playing
            ? QuranPlaybackStatus.playing
            : QuranPlaybackStatus.paused;
        if (state.status != nextStatus) {
          _updateState(state.copyWith(status: nextStatus, clearError: true));
        }
      }
    });

    _playbackEventSub = created.playbackEventStream.listen(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        final state = stateNotifier.value;
        if (!state.isActive) return;
        _updateState(
          state.copyWith(
            status: QuranPlaybackStatus.error,
            errorMessage: _friendlyErrorMessage(error),
          ),
        );
      },
    );

    return created;
  }

  void _updateState(QuranPlaybackState next) {
    stateNotifier.value = next;
    final nextKey = next.isActive ? next.verseKey : null;
    if (activeVerseKeyNotifier.value != nextKey) {
      activeVerseKeyNotifier.value = nextKey;
    }
  }

  static SurahInfo _surahInfoFor(int surahNumber) {
    for (final s in QuranData.surahs) {
      if (s.number == surahNumber) return s;
    }
    return QuranData.surahs.first;
  }

  static ({int surah, int ayah})? nextAyahCoordinates(
    int surahNumber,
    int ayahNumber, {
    bool singleSurahOnly = false,
  }) {
    final surahInfo = _surahInfoFor(surahNumber);
    if (ayahNumber < surahInfo.ayahCount) {
      return (surah: surahNumber, ayah: ayahNumber + 1);
    }
    if (singleSurahOnly || surahNumber >= 114) {
      return null;
    }
    return (surah: surahNumber + 1, ayah: 1);
  }

  static ({int surah, int ayah})? previousAyahCoordinates(
    int surahNumber,
    int ayahNumber, {
    bool singleSurahOnly = false,
  }) {
    if (ayahNumber > 1) {
      return (surah: surahNumber, ayah: ayahNumber - 1);
    }
    if (singleSurahOnly || surahNumber <= 1) {
      return null;
    }
    final prevSurah = _surahInfoFor(surahNumber - 1);
    return (surah: prevSurah.number, ayah: prevSurah.ayahCount);
  }

  Future<void> _onAyahCompleted(int completedForToken) async {
    if (completedForToken != _playToken) return;
    final state = stateNotifier.value;
    if (!state.isActive ||
        state.surahNumber == null ||
        state.ayahNumber == null) {
      return;
    }
    if (!state.continuous) {
      await stop();
      return;
    }

    final next = nextAyahCoordinates(
      state.surahNumber!,
      state.ayahNumber!,
      singleSurahOnly: state.singleSurahOnly,
    );
    if (next == null) {
      await stop();
      return;
    }

    if (completedForToken == _playToken) {
      await playVerse(
        surahNumber: next.surah,
        ayahNumber: next.ayah,
        continuous: true,
        singleSurahOnly: state.singleSurahOnly,
      );
    }
  }

  Future<void> playVerse({
    required int surahNumber,
    required int ayahNumber,
    required bool continuous,
    bool singleSurahOnly = false,
  }) async {
    final token = ++_playToken;
    final reciter = reciterNotifier.value;
    final clampedSurah = surahNumber.clamp(1, 114);
    final maxAyah = _surahInfoFor(clampedSurah).ayahCount;
    final clampedAyah = ayahNumber.clamp(1, maxAyah);

    _updateState(
      QuranPlaybackState(
        status: QuranPlaybackStatus.loading,
        surahNumber: clampedSurah,
        ayahNumber: clampedAyah,
        continuous: continuous,
        singleSurahOnly: singleSurahOnly,
        reciter: reciter,
      ),
    );

    try {
      await RadioService().stop();
      if (token != _playToken) return;
      await AthkarAudioService.instance.stop();
      if (token != _playToken) return;

      final player = await _ensurePlayerInitialized();
      if (token != _playToken) return;

      final url = reciter.buildAyahUrl(clampedSurah, clampedAyah);
      final cacheFile = await _cacheFileFor(reciter.id, clampedSurah, clampedAyah);
      if (token != _playToken) return;

      final surahName = _surahInfoFor(clampedSurah).name;
      final arabicAyah = QuranTextFormatter.toArabicDigits(
        clampedAyah.toString(),
      );
      final mediaItem = MediaItem(
        id: 'quran_${reciter.id}_${clampedSurah}_$clampedAyah',
        album: reciter.name,
        title: 'سورة $surahName • آية $arabicAyah',
        artist: reciter.name,
      );

      final hasCachedFile = cacheFile != null &&
          await cacheFile.exists() &&
          await cacheFile.length() > _minValidMp3Bytes;
      if (token != _playToken) return;

      final AudioSource source;
      if (hasCachedFile) {
        unawaited(_touchCacheFile(cacheFile));
        source = AudioSource.file(cacheFile.path, tag: mediaItem);
      } else {
        source = AudioSource.uri(Uri.parse(url), tag: mediaItem);
        if (cacheFile != null) {
          unawaited(_downloadToCache(url, cacheFile));
        }
      }

      if (continuous) {
        _prefetchNextAyah(
          reciter: reciter,
          surahNumber: clampedSurah,
          ayahNumber: clampedAyah,
          singleSurahOnly: singleSurahOnly,
        );
      }

      if (player.playing) {
        await player.pause();
        if (token != _playToken) return;
      }

      await player
          .setAudioSource(source, initialPosition: Duration.zero)
          .timeout(_downloadTimeout);
      if (token != _playToken) return;

      _sourceReadyToken = token;
      unawaited(player.play());
      _updateState(
        QuranPlaybackState(
          status: QuranPlaybackStatus.playing,
          surahNumber: clampedSurah,
          ayahNumber: clampedAyah,
          continuous: continuous,
          singleSurahOnly: singleSurahOnly,
          reciter: reciter,
        ),
      );
    } catch (error) {
      if (token != _playToken) return;
      _updateState(
        QuranPlaybackState(
          status: QuranPlaybackStatus.error,
          surahNumber: clampedSurah,
          ayahNumber: clampedAyah,
          continuous: continuous,
          singleSurahOnly: singleSurahOnly,
          reciter: reciter,
          errorMessage: _friendlyErrorMessage(error),
        ),
      );
    }
  }

  Future<void> togglePlayPause() async {
    final state = stateNotifier.value;
    if (!state.isActive) return;

    if (state.status == QuranPlaybackStatus.error) {
      await retry();
      return;
    }

    final player = _player;
    if (player == null) return;

    if (player.playing) {
      await player.pause();
      _updateState(state.copyWith(status: QuranPlaybackStatus.paused));
    } else {
      await RadioService().stop();
      unawaited(player.play());
      _updateState(state.copyWith(status: QuranPlaybackStatus.playing));
    }
  }

  Future<void> pause() async {
    final state = stateNotifier.value;
    final player = _player;
    if (player == null || !state.isActive) return;
    await player.pause();
    _updateState(state.copyWith(status: QuranPlaybackStatus.paused));
  }

  Future<void> nextAyah() async {
    final state = stateNotifier.value;
    if (state.surahNumber == null || state.ayahNumber == null) return;
    final next = nextAyahCoordinates(
      state.surahNumber!,
      state.ayahNumber!,
      singleSurahOnly: state.singleSurahOnly,
    );
    if (next == null) {
      await stop();
      return;
    }
    await playVerse(
      surahNumber: next.surah,
      ayahNumber: next.ayah,
      continuous: state.continuous,
      singleSurahOnly: state.singleSurahOnly,
    );
  }

  Future<void> previousAyah() async {
    final state = stateNotifier.value;
    if (state.surahNumber == null || state.ayahNumber == null) return;
    final prev = previousAyahCoordinates(
      state.surahNumber!,
      state.ayahNumber!,
      singleSurahOnly: state.singleSurahOnly,
    );
    if (prev == null) return;
    await playVerse(
      surahNumber: prev.surah,
      ayahNumber: prev.ayah,
      continuous: state.continuous,
      singleSurahOnly: state.singleSurahOnly,
    );
  }

  void setContinuous(bool value) {
    final state = stateNotifier.value;
    if (!state.isActive || state.continuous == value) return;
    _updateState(state.copyWith(continuous: value));
    if (value && state.surahNumber != null && state.ayahNumber != null) {
      _prefetchNextAyah(
        reciter: state.reciter,
        surahNumber: state.surahNumber!,
        ayahNumber: state.ayahNumber!,
        singleSurahOnly: state.singleSurahOnly,
      );
    }
  }

  Future<void> setReciter(QuranReciter reciter) async {
    if (reciterNotifier.value.id == reciter.id) return;
    reciterNotifier.value = reciter;
    _savePreferredReciter(reciter.id);

    final state = stateNotifier.value;
    if (!state.isActive ||
        state.surahNumber == null ||
        state.ayahNumber == null) {
      _updateState(state.copyWith(reciter: reciter));
      return;
    }

    await playVerse(
      surahNumber: state.surahNumber!,
      ayahNumber: state.ayahNumber!,
      continuous: state.continuous,
      singleSurahOnly: state.singleSurahOnly,
    );
  }

  Future<void> retry() async {
    final state = stateNotifier.value;
    if (state.surahNumber == null || state.ayahNumber == null) return;
    await playVerse(
      surahNumber: state.surahNumber!,
      ayahNumber: state.ayahNumber!,
      continuous: state.continuous,
      singleSurahOnly: state.singleSurahOnly,
    );
  }

  Future<void> stop() async {
    _playToken++;
    _sourceReadyToken = 0;
    _startedPlayingToken = 0;
    _completedToken = 0;
    final player = _player;
    if (player != null) {
      try {
        await player.stop();
      } catch (_) {}
    }
    _updateState(QuranPlaybackState.idle(reciterNotifier.value));
  }

  Future<void> dispose() async {
    await stop();
    await _playerStateSub?.cancel();
    _playerStateSub = null;
    await _playbackEventSub?.cancel();
    _playbackEventSub = null;
    await _player?.dispose();
    _player = null;
  }

  Future<Directory?> _ensureCacheRootDir() async {
    final cached = _cacheRootDir;
    if (cached != null) return cached;
    try {
      final tempDir = await getTemporaryDirectory();
      final root = Directory('${tempDir.path}${Platform.pathSeparator}quran_audio_cache');
      if (!await root.exists()) {
        await root.create(recursive: true);
      }
      _cacheRootDir = root;
      return root;
    } catch (_) {
      return null;
    }
  }

  Future<File?> _cacheFileFor(
    String reciterId,
    int surahNumber,
    int ayahNumber,
  ) async {
    final root = await _ensureCacheRootDir();
    if (root == null) return null;
    final reciterDir = Directory('${root.path}${Platform.pathSeparator}$reciterId');
    if (!await reciterDir.exists()) {
      await reciterDir.create(recursive: true);
    }
    final s = surahNumber.toString().padLeft(3, '0');
    final a = ayahNumber.toString().padLeft(3, '0');
    return File('${reciterDir.path}${Platform.pathSeparator}$s$a.mp3');
  }

  Future<void> _touchCacheFile(File file) async {
    try {
      await file.setLastModified(DateTime.now());
    } catch (_) {}
  }

  void _prefetchNextAyah({
    required QuranReciter reciter,
    required int surahNumber,
    required int ayahNumber,
    required bool singleSurahOnly,
  }) {
    final next = nextAyahCoordinates(
      surahNumber,
      ayahNumber,
      singleSurahOnly: singleSurahOnly,
    );
    if (next == null) return;
    unawaited(_prefetchCoordinates(reciter, next.surah, next.ayah));
  }

  Future<void> _prefetchCoordinates(
    QuranReciter reciter,
    int surahNumber,
    int ayahNumber,
  ) async {
    final file = await _cacheFileFor(reciter.id, surahNumber, ayahNumber);
    if (file == null) return;
    if (await file.exists() && await file.length() > _minValidMp3Bytes) {
      return;
    }
    final url = reciter.buildAyahUrl(surahNumber, ayahNumber);
    await _downloadToCache(url, file);
  }

  Future<void> _downloadToCache(String url, File targetFile) async {
    final key = targetFile.path;
    if (_activeDownloads.contains(key)) return;
    _activeDownloads.add(key);

    final client = http.Client();
    final partFile = File('${targetFile.path}.part');
    try {
      final request = http.Request('GET', Uri.parse(url));
      final streamed = await client.send(request).timeout(_downloadTimeout);
      if (streamed.statusCode != 200) return;

      final sink = partFile.openWrite();
      try {
        await for (final chunk in streamed.stream.timeout(_downloadTimeout)) {
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (await partFile.exists() && await partFile.length() > _minValidMp3Bytes) {
        if (await targetFile.exists()) {
          await targetFile.delete();
        }
        await partFile.rename(targetFile.path);
        unawaited(_pruneCacheIfNeeded());
      }
    } catch (_) {
      try {
        if (await partFile.exists()) {
          await partFile.delete();
        }
      } catch (_) {}
    } finally {
      _activeDownloads.remove(key);
      client.close();
    }
  }

  Future<void> _pruneCacheIfNeeded() async {
    if (_pruningCache) return;
    _pruningCache = true;
    try {
      final root = await _ensureCacheRootDir();
      if (root == null || !await root.exists()) return;

      final entries = <({File file, int size, DateTime modified})>[];
      int totalBytes = 0;

      await for (final entity in root.list(recursive: true, followLinks: false)) {
        if (entity is File && entity.path.endsWith('.mp3')) {
          try {
            final stat = await entity.stat();
            totalBytes += stat.size;
            entries.add((
              file: entity,
              size: stat.size,
              modified: stat.modified,
            ));
          } catch (_) {}
        }
      }

      if (totalBytes <= _maxCacheBytes) return;

      entries.sort((a, b) => a.modified.compareTo(b.modified));
      for (final item in entries) {
        if (totalBytes <= _targetCacheBytes) break;
        try {
          await item.file.delete();
          totalBytes -= item.size;
        } catch (_) {}
      }
    } finally {
      _pruningCache = false;
    }
  }

  String _friendlyErrorMessage(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('timeout') ||
        text.contains('network')) {
      return 'تعذّر تحميل التلاوة — تأكد من اتصالك بالإنترنت وحاول مرة أخرى';
    }
    return 'حدث خطأ أثناء تشغيل التلاوة — حاول مرة أخرى';
  }
}
