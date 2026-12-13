import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';
import 'package:religious_tasks_app/features/quran/models/quran_reciter.dart';
import 'package:religious_tasks_app/shared/services/audio/shared_audio_player_service.dart';

enum QuranPlaybackStatus {
  idle,
  loading,
  playing,
  paused,
  error,
}

enum QuranPlaybackScope {
  singleAyah,
  pageLoop,
  continuous,
}

class QuranPlaybackState {
  final QuranPlaybackStatus status;
  final int? surahNumber;
  final int? ayahNumber;
  final QuranPlaybackScope scope;
  final bool singleSurahOnly;
  final int ayahRepeatTarget;
  final int currentAyahRepeat;
  final int pageRepeatTarget;
  final int currentPageRepeat;
  final int? loopPageNumber;
  final int? rangeStartAyah;
  final int? rangeEndAyah;
  final QuranReciter reciter;
  final String? errorMessage;

  const QuranPlaybackState({
    required this.status,
    required this.surahNumber,
    required this.ayahNumber,
    required this.scope,
    required this.singleSurahOnly,
    this.ayahRepeatTarget = 1,
    this.currentAyahRepeat = 1,
    this.pageRepeatTarget = 1,
    this.currentPageRepeat = 1,
    this.loopPageNumber,
    this.rangeStartAyah,
    this.rangeEndAyah,
    required this.reciter,
    this.errorMessage,
  });

  factory QuranPlaybackState.idle(QuranReciter reciter) => QuranPlaybackState(
        status: QuranPlaybackStatus.idle,
        surahNumber: null,
        ayahNumber: null,
        scope: QuranPlaybackScope.singleAyah,
        singleSurahOnly: false,
        ayahRepeatTarget: 1,
        currentAyahRepeat: 1,
        pageRepeatTarget: 1,
        currentPageRepeat: 1,
        loopPageNumber: null,
        rangeStartAyah: null,
        rangeEndAyah: null,
        reciter: reciter,
      );

  bool get continuous => scope != QuranPlaybackScope.singleAyah;

  bool get isActive => status != QuranPlaybackStatus.idle;

  bool isPlayingRange(int surah, int startAyah, int endAyah) {
    return isActive &&
        surahNumber == surah &&
        rangeStartAyah == startAyah &&
        rangeEndAyah == endAyah;
  }

  String? get verseKey {
    if (surahNumber == null || ayahNumber == null) return null;
    return '$surahNumber:$ayahNumber';
  }

  QuranPlaybackState copyWith({
    QuranPlaybackStatus? status,
    int? surahNumber,
    int? ayahNumber,
    bool clearCoordinates = false,
    QuranPlaybackScope? scope,
    bool? singleSurahOnly,
    int? ayahRepeatTarget,
    int? currentAyahRepeat,
    int? pageRepeatTarget,
    int? currentPageRepeat,
    int? loopPageNumber,
    bool clearLoopPageNumber = false,
    int? rangeStartAyah,
    int? rangeEndAyah,
    bool clearRange = false,
    QuranReciter? reciter,
    String? errorMessage,
    bool clearError = false,
  }) {
    return QuranPlaybackState(
      status: status ?? this.status,
      surahNumber: clearCoordinates ? null : (surahNumber ?? this.surahNumber),
      ayahNumber: clearCoordinates ? null : (ayahNumber ?? this.ayahNumber),
      scope: scope ?? this.scope,
      singleSurahOnly: singleSurahOnly ?? this.singleSurahOnly,
      ayahRepeatTarget: ayahRepeatTarget ?? this.ayahRepeatTarget,
      currentAyahRepeat: currentAyahRepeat ?? this.currentAyahRepeat,
      pageRepeatTarget: pageRepeatTarget ?? this.pageRepeatTarget,
      currentPageRepeat: currentPageRepeat ?? this.currentPageRepeat,
      loopPageNumber: clearLoopPageNumber
          ? null
          : (loopPageNumber ?? this.loopPageNumber),
      rangeStartAyah:
          clearRange ? null : (rangeStartAyah ?? this.rangeStartAyah),
      rangeEndAyah: clearRange ? null : (rangeEndAyah ?? this.rangeEndAyah),
      reciter: reciter ?? this.reciter,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class QuranAudioService {
  static final QuranAudioService instance = QuranAudioService._internal();
  factory QuranAudioService() => instance;

  static const String _ownerId = 'quran';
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

  int _playToken = 0;
  int _sourceReadyToken = 0;
  int _startedPlayingToken = 0;
  int _completedToken = 0;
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

  void _handlePlayerState(PlayerState playerState) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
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
  }

  void _handlePlaybackError(Object error, StackTrace stackTrace) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
    final state = stateNotifier.value;
    if (!state.isActive) return;
    _updateState(
      state.copyWith(
        status: QuranPlaybackStatus.error,
        errorMessage: _friendlyErrorMessage(error),
      ),
    );
  }

  Future<void> _releaseOwnershipToIdle() async {
    _playToken++;
    _sourceReadyToken = 0;
    _startedPlayingToken = 0;
    _completedToken = 0;
    _updateState(QuranPlaybackState.idle(reciterNotifier.value));
  }

  Future<AudioPlayer> _ensurePlayerInitialized() {
    return SharedAudioPlayerService.instance.acquirePlayer(
      ownerId: _ownerId,
      onOwnershipLost: _releaseOwnershipToIdle,
      onPlayerState: _handlePlayerState,
      onPlaybackError: _handlePlaybackError,
    );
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

  static int _compareCoords(int s1, int a1, int s2, int a2) {
    if (s1 != s2) return s1.compareTo(s2);
    return a1.compareTo(a2);
  }

  static int pageForVerse(int surahNumber, int ayahNumber) {
    int low = 1;
    int high = 604;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final range = QuranPageMapping.getPageRange(mid);
      if (_compareCoords(surahNumber, ayahNumber, range.startSurah, range.startAyah) < 0) {
        high = mid - 1;
      } else if (_compareCoords(surahNumber, ayahNumber, range.endSurah, range.endAyah) > 0) {
        low = mid + 1;
      } else {
        return mid;
      }
    }
    return 1;
  }

  static ({int surah, int ayah}) firstVerseOfPage(
    int pageNumber, {
    int? onlySurah,
  }) {
    final range = QuranPageMapping.getPageRange(pageNumber);
    if (onlySurah == null || range.startSurah == onlySurah) {
      return (surah: range.startSurah, ayah: range.startAyah);
    }
    return (surah: onlySurah, ayah: 1);
  }

  static ({int surah, int ayah}) lastVerseOfPage(
    int pageNumber, {
    int? onlySurah,
  }) {
    final range = QuranPageMapping.getPageRange(pageNumber);
    if (onlySurah == null || range.endSurah == onlySurah) {
      return (surah: range.endSurah, ayah: range.endAyah);
    }
    return (surah: onlySurah, ayah: _surahInfoFor(onlySurah).ayahCount);
  }

  static ({int surah, int ayah})? nextAyahWithinPage({
    required int surahNumber,
    required int ayahNumber,
    required int pageNumber,
    required bool singleSurahOnly,
  }) {
    final end = lastVerseOfPage(
      pageNumber,
      onlySurah: singleSurahOnly ? surahNumber : null,
    );
    if (_compareCoords(surahNumber, ayahNumber, end.surah, end.ayah) >= 0) {
      return null;
    }
    final next = nextAyahCoordinates(
      surahNumber,
      ayahNumber,
      singleSurahOnly: singleSurahOnly,
    );
    if (next == null) return null;
    if (_compareCoords(next.surah, next.ayah, end.surah, end.ayah) > 0) {
      return null;
    }
    return next;
  }

  Future<void> _onAyahCompleted(int completedForToken) async {
    if (completedForToken != _playToken) return;
    final state = stateNotifier.value;
    if (!state.isActive ||
        state.surahNumber == null ||
        state.ayahNumber == null) {
      return;
    }

    final surah = state.surahNumber!;
    final ayah = state.ayahNumber!;
    final infiniteAyah = state.ayahRepeatTarget <= 0;

    if (infiniteAyah || state.currentAyahRepeat < state.ayahRepeatTarget) {
      if (completedForToken == _playToken) {
        await playVerse(
          surahNumber: surah,
          ayahNumber: ayah,
          continuous: state.continuous,
          scope: state.scope,
          singleSurahOnly: state.singleSurahOnly,
          ayahRepeatTarget: state.ayahRepeatTarget,
          currentAyahRepeat: state.currentAyahRepeat + 1,
          pageRepeatTarget: state.pageRepeatTarget,
          currentPageRepeat: state.currentPageRepeat,
          loopPageNumber: state.loopPageNumber,
          rangeStartAyah: state.rangeStartAyah,
          rangeEndAyah: state.rangeEndAyah,
        );
      }
      return;
    }

    if (state.scope == QuranPlaybackScope.singleAyah) {
      await stop();
      return;
    }

    if (state.rangeEndAyah != null && ayah >= state.rangeEndAyah!) {
      await stop();
      return;
    }

    if (state.scope == QuranPlaybackScope.pageLoop) {
      final page = state.loopPageNumber ?? pageForVerse(surah, ayah);
      final nextInPage = nextAyahWithinPage(
        surahNumber: surah,
        ayahNumber: ayah,
        pageNumber: page,
        singleSurahOnly: state.singleSurahOnly,
      );

      if (nextInPage != null) {
        if (completedForToken == _playToken) {
          await playVerse(
            surahNumber: nextInPage.surah,
            ayahNumber: nextInPage.ayah,
            continuous: true,
            scope: QuranPlaybackScope.pageLoop,
            singleSurahOnly: state.singleSurahOnly,
            ayahRepeatTarget: state.ayahRepeatTarget,
            currentAyahRepeat: 1,
            pageRepeatTarget: state.pageRepeatTarget,
            currentPageRepeat: state.currentPageRepeat,
            loopPageNumber: page,
          );
        }
        return;
      }

      final infinitePage = state.pageRepeatTarget <= 0;
      if (infinitePage || state.currentPageRepeat < state.pageRepeatTarget) {
        final first = firstVerseOfPage(
          page,
          onlySurah: state.singleSurahOnly ? surah : null,
        );
        if (completedForToken == _playToken) {
          await playVerse(
            surahNumber: first.surah,
            ayahNumber: first.ayah,
            continuous: true,
            scope: QuranPlaybackScope.pageLoop,
            singleSurahOnly: state.singleSurahOnly,
            ayahRepeatTarget: state.ayahRepeatTarget,
            currentAyahRepeat: 1,
            pageRepeatTarget: state.pageRepeatTarget,
            currentPageRepeat: state.currentPageRepeat + 1,
            loopPageNumber: page,
          );
        }
        return;
      }

      await stop();
      return;
    }

    final next = nextAyahCoordinates(
      surah,
      ayah,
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
        scope: QuranPlaybackScope.continuous,
        singleSurahOnly: state.singleSurahOnly,
        ayahRepeatTarget: state.ayahRepeatTarget,
        currentAyahRepeat: 1,
        pageRepeatTarget: state.pageRepeatTarget,
        currentPageRepeat: state.currentPageRepeat,
        loopPageNumber: state.loopPageNumber,
        rangeStartAyah: state.rangeStartAyah,
        rangeEndAyah: state.rangeEndAyah,
      );
    }
  }

  Future<void> playRange({
    required int surahNumber,
    required int startAyah,
    required int endAyah,
    int? initialAyah,
  }) {
    final start = initialAyah ?? startAyah;
    return playVerse(
      surahNumber: surahNumber,
      ayahNumber: start.clamp(startAyah, endAyah),
      continuous: true,
      scope: QuranPlaybackScope.continuous,
      singleSurahOnly: true,
      rangeStartAyah: startAyah,
      rangeEndAyah: endAyah,
    );
  }

  Future<void> playVerse({
    required int surahNumber,
    required int ayahNumber,
    required bool continuous,
    QuranPlaybackScope? scope,
    bool singleSurahOnly = false,
    int ayahRepeatTarget = 1,
    int currentAyahRepeat = 1,
    int pageRepeatTarget = 1,
    int currentPageRepeat = 1,
    int? loopPageNumber,
    int? rangeStartAyah,
    int? rangeEndAyah,
  }) async {
    final token = ++_playToken;
    final reciter = reciterNotifier.value;
    final clampedSurah = surahNumber.clamp(1, 114);
    final maxAyah = _surahInfoFor(clampedSurah).ayahCount;
    final clampedAyah = ayahNumber.clamp(1, maxAyah);
    final resolvedRangeStart = rangeStartAyah?.clamp(1, maxAyah);
    final resolvedRangeEnd = rangeEndAyah?.clamp(1, maxAyah);
    final resolvedScope = scope ??
        (continuous
            ? QuranPlaybackScope.continuous
            : QuranPlaybackScope.singleAyah);
    final resolvedLoopPage = resolvedScope == QuranPlaybackScope.pageLoop
        ? (loopPageNumber ?? pageForVerse(clampedSurah, clampedAyah)).clamp(1, 604)
        : null;

    _updateState(
      QuranPlaybackState(
        status: QuranPlaybackStatus.loading,
        surahNumber: clampedSurah,
        ayahNumber: clampedAyah,
        scope: resolvedScope,
        singleSurahOnly: singleSurahOnly,
        ayahRepeatTarget: ayahRepeatTarget,
        currentAyahRepeat: currentAyahRepeat,
        pageRepeatTarget: pageRepeatTarget,
        currentPageRepeat: currentPageRepeat,
        loopPageNumber: resolvedLoopPage,
        rangeStartAyah: resolvedRangeStart,
        rangeEndAyah: resolvedRangeEnd,
        reciter: reciter,
      ),
    );

    try {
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
      }

      final started = await SharedAudioPlayerService.instance.loadAndPlay(
        ownerId: _ownerId,
        player: player,
        source: source,
        isCancelled: () => token != _playToken,
        loadTimeout: _downloadTimeout,
      );
      if (!started || token != _playToken) {
        if (token == _playToken && !started) {
          throw TimeoutException('quran audio did not start');
        }
        return;
      }

      _sourceReadyToken = token;
      _startedPlayingToken = token;

      if (!hasCachedFile && cacheFile != null) {
        unawaited(_downloadToCache(url, cacheFile));
      }

      if (resolvedScope != QuranPlaybackScope.singleAyah) {
        _prefetchNextAyah(
          reciter: reciter,
          surahNumber: clampedSurah,
          ayahNumber: clampedAyah,
          singleSurahOnly: singleSurahOnly,
          scope: resolvedScope,
          loopPageNumber: resolvedLoopPage,
          rangeEndAyah: resolvedRangeEnd,
        );
      }

      if (player.processingState != ProcessingState.completed &&
          stateNotifier.value.status != QuranPlaybackStatus.playing &&
          token == _playToken) {
        _updateState(
          stateNotifier.value.copyWith(
            status: QuranPlaybackStatus.playing,
            clearError: true,
          ),
        );
      }
    } catch (error) {
      if (token != _playToken) return;
      _updateState(
        stateNotifier.value.copyWith(
          status: QuranPlaybackStatus.error,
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

    final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
    if (player == null) {
      await retry();
      return;
    }

    if (player.playing) {
      await player.pause();
      _updateState(state.copyWith(status: QuranPlaybackStatus.paused));
    } else {
      final resumedToken = _playToken;
      final started =
          await SharedAudioPlayerService.instance.startAndVerifyPlaying(
        ownerId: _ownerId,
        player: player,
        isCancelled: () => resumedToken != _playToken,
      );
      if (resumedToken != _playToken || !started) return;
      _updateState(
        state.copyWith(status: QuranPlaybackStatus.playing, clearError: true),
      );
    }
  }

  Future<void> pause() async {
    final state = stateNotifier.value;
    final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
    if (player == null || !state.isActive) return;
    await player.pause();
    _updateState(state.copyWith(status: QuranPlaybackStatus.paused));
  }

  Future<void> nextAyah() async {
    final state = stateNotifier.value;
    if (state.surahNumber == null || state.ayahNumber == null) return;
    final ({int surah, int ayah})? next;
    if (state.scope == QuranPlaybackScope.pageLoop) {
      final page =
          state.loopPageNumber ?? pageForVerse(state.surahNumber!, state.ayahNumber!);
      final inPage = nextAyahWithinPage(
        surahNumber: state.surahNumber!,
        ayahNumber: state.ayahNumber!,
        pageNumber: page,
        singleSurahOnly: state.singleSurahOnly,
      );
      if (inPage != null) {
        next = inPage;
      } else {
        next = firstVerseOfPage(
          page,
          onlySurah: state.singleSurahOnly ? state.surahNumber : null,
        );
      }
    } else {
      next = nextAyahCoordinates(
        state.surahNumber!,
        state.ayahNumber!,
        singleSurahOnly: state.singleSurahOnly,
      );
    }
    if (state.rangeEndAyah != null &&
        state.ayahNumber! >= state.rangeEndAyah!) {
      await stop();
      return;
    }
    if (next == null) {
      await stop();
      return;
    }
    await playVerse(
      surahNumber: next.surah,
      ayahNumber: next.ayah,
      continuous: state.continuous,
      scope: state.scope,
      singleSurahOnly: state.singleSurahOnly,
      ayahRepeatTarget: state.ayahRepeatTarget,
      currentAyahRepeat: 1,
      pageRepeatTarget: state.pageRepeatTarget,
      currentPageRepeat: state.currentPageRepeat,
      loopPageNumber: state.loopPageNumber,
      rangeStartAyah: state.rangeStartAyah,
      rangeEndAyah: state.rangeEndAyah,
    );
  }

  Future<void> previousAyah() async {
    final state = stateNotifier.value;
    if (state.surahNumber == null || state.ayahNumber == null) return;
    if (state.rangeStartAyah != null &&
        state.ayahNumber! <= state.rangeStartAyah!) {
      return;
    }
    final prev = previousAyahCoordinates(
      state.surahNumber!,
      state.ayahNumber!,
      singleSurahOnly: state.singleSurahOnly,
    );
    if (prev == null) return;
    final int? updatedLoopPage = state.scope == QuranPlaybackScope.pageLoop
        ? pageForVerse(prev.surah, prev.ayah)
        : null;
    await playVerse(
      surahNumber: prev.surah,
      ayahNumber: prev.ayah,
      continuous: state.continuous,
      scope: state.scope,
      singleSurahOnly: state.singleSurahOnly,
      ayahRepeatTarget: state.ayahRepeatTarget,
      currentAyahRepeat: 1,
      pageRepeatTarget: state.pageRepeatTarget,
      currentPageRepeat: state.currentPageRepeat,
      loopPageNumber: updatedLoopPage,
      rangeStartAyah: state.rangeStartAyah,
      rangeEndAyah: state.rangeEndAyah,
    );
  }

  void setContinuous(bool value) {
    final nextScope =
        value ? QuranPlaybackScope.continuous : QuranPlaybackScope.singleAyah;
    updatePlaybackOptions(scope: nextScope);
  }

  void updatePlaybackOptions({
    QuranPlaybackScope? scope,
    int? ayahRepeatTarget,
    int? pageRepeatTarget,
    int? currentPage,
  }) {
    final state = stateNotifier.value;
    if (!state.isActive) return;

    final nextScope = scope ?? state.scope;
    final nextAyahTarget = ayahRepeatTarget ?? state.ayahRepeatTarget;
    final nextPageTarget = pageRepeatTarget ?? state.pageRepeatTarget;

    int? nextLoopPage = state.loopPageNumber;
    int nextPageRepeat = state.currentPageRepeat;
    if (nextScope == QuranPlaybackScope.pageLoop) {
      final versePage = (state.surahNumber != null && state.ayahNumber != null)
          ? pageForVerse(state.surahNumber!, state.ayahNumber!)
          : currentPage;
      nextLoopPage = (versePage ?? nextLoopPage ?? 1).clamp(1, 604);
      if (state.scope != QuranPlaybackScope.pageLoop) {
        nextPageRepeat = 1;
      }
    } else {
      nextLoopPage = null;
    }

    int nextAyahRepeat = state.currentAyahRepeat;
    if (nextAyahTarget > 0 && nextAyahRepeat > nextAyahTarget) {
      nextAyahRepeat = nextAyahTarget;
    }

    _updateState(
      state.copyWith(
        scope: nextScope,
        ayahRepeatTarget: nextAyahTarget,
        currentAyahRepeat: nextAyahRepeat,
        pageRepeatTarget: nextPageTarget,
        currentPageRepeat: nextPageRepeat,
        loopPageNumber: nextLoopPage,
        clearLoopPageNumber: nextLoopPage == null,
      ),
    );

    if (nextScope != QuranPlaybackScope.singleAyah &&
        state.surahNumber != null &&
        state.ayahNumber != null) {
      _prefetchNextAyah(
        reciter: state.reciter,
        surahNumber: state.surahNumber!,
        ayahNumber: state.ayahNumber!,
        singleSurahOnly: state.singleSurahOnly,
        scope: nextScope,
        loopPageNumber: nextLoopPage,
        rangeEndAyah: state.rangeEndAyah,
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
      scope: state.scope,
      singleSurahOnly: state.singleSurahOnly,
      ayahRepeatTarget: state.ayahRepeatTarget,
      currentAyahRepeat: state.currentAyahRepeat,
      pageRepeatTarget: state.pageRepeatTarget,
      currentPageRepeat: state.currentPageRepeat,
      loopPageNumber: state.loopPageNumber,
      rangeStartAyah: state.rangeStartAyah,
      rangeEndAyah: state.rangeEndAyah,
    );
  }

  Future<void> retry() async {
    final state = stateNotifier.value;
    if (state.surahNumber == null || state.ayahNumber == null) return;
    await playVerse(
      surahNumber: state.surahNumber!,
      ayahNumber: state.ayahNumber!,
      continuous: state.continuous,
      scope: state.scope,
      singleSurahOnly: state.singleSurahOnly,
      ayahRepeatTarget: state.ayahRepeatTarget,
      currentAyahRepeat: state.currentAyahRepeat,
      pageRepeatTarget: state.pageRepeatTarget,
      currentPageRepeat: state.currentPageRepeat,
      loopPageNumber: state.loopPageNumber,
      rangeStartAyah: state.rangeStartAyah,
      rangeEndAyah: state.rangeEndAyah,
    );
  }

  Future<void> stop() async {
    _playToken++;
    _sourceReadyToken = 0;
    _startedPlayingToken = 0;
    _completedToken = 0;
    await SharedAudioPlayerService.instance.releaseOwner(_ownerId);
    _updateState(QuranPlaybackState.idle(reciterNotifier.value));
  }

  Future<void> dispose() async {
    await stop();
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
    QuranPlaybackScope scope = QuranPlaybackScope.continuous,
    int? loopPageNumber,
    int? rangeEndAyah,
  }) {
    if (rangeEndAyah != null && ayahNumber >= rangeEndAyah) return;
    final ({int surah, int ayah})? next;
    if (scope == QuranPlaybackScope.pageLoop) {
      final page = loopPageNumber ?? pageForVerse(surahNumber, ayahNumber);
      next = nextAyahWithinPage(
            surahNumber: surahNumber,
            ayahNumber: ayahNumber,
            pageNumber: page,
            singleSurahOnly: singleSurahOnly,
          ) ??
          firstVerseOfPage(
            page,
            onlySurah: singleSurahOnly ? surahNumber : null,
          );
    } else {
      next = nextAyahCoordinates(
        surahNumber,
        ayahNumber,
        singleSurahOnly: singleSurahOnly,
      );
    }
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
    await SharedAudioCache.instance.downloadToFile(
      url: url,
      targetFile: targetFile,
      minValidBytes: _minValidMp3Bytes,
      timeout: _downloadTimeout,
      onStored: () {
        unawaited(_pruneCacheIfNeeded());
      },
    );
  }

  Future<void> _pruneCacheIfNeeded() async {
    final root = await _ensureCacheRootDir();
    if (root == null) return;
    await SharedAudioCache.instance.pruneDirectory(
      rootDir: root,
      maxBytes: _maxCacheBytes,
      targetBytes: _targetCacheBytes,
      recursive: true,
    );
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
