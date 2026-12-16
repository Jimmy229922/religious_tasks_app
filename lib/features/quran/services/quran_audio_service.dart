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
import 'package:religious_tasks_app/features/quran/services/quran_surah_download_service.dart';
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

class _PlaylistVerseEntry {
  final int surah;
  final int ayah;
  final int ayahRepeat;
  final int pageRepeat;
  final int? loopPageNumber;
  final bool isLocal;
  final bool isPermanentOffline;

  const _PlaylistVerseEntry({
    required this.surah,
    required this.ayah,
    required this.ayahRepeat,
    required this.pageRepeat,
    required this.loopPageNumber,
    required this.isLocal,
    this.isPermanentOffline = false,
  });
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
  static const int _initialLocalBatchMax = 40;
  static const int _topUpTriggerThreshold = 8;
  static const int _localBatchAddMax = 20;
  static const int _preCacheOnlineBatchSize = 4;
  static const Duration _autoHighlightOnset = Duration(milliseconds: 45);
  static const Duration _midAyahSafeAddThreshold = Duration(milliseconds: 220);
  static const ProgressiveAudioSourceOptions _mp3SourceOptions =
      ProgressiveAudioSourceOptions(
    androidExtractorOptions: AndroidExtractorOptions(
      constantBitrateSeekingEnabled: true,
      constantBitrateSeekingAlwaysEnabled: true,
      mp3Flags: AndroidExtractorOptions.flagMp3EnableIndexSeeking |
          AndroidExtractorOptions.flagMp3DisableId3Metadata,
    ),
  );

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
  int _mediaItemSeq = 0;
  Directory? _cacheRootDir;
  ConcatenatingAudioSource? _activePlaylist;
  final List<_PlaylistVerseEntry> _playlistEntries = <_PlaylistVerseEntry>[];
  Future<void> _playlistMutationChain = Future<void>.value();
  final List<({int playlistIndex, String url, File cacheFile})>
      _deferredPostCacheQueue =
      <({int playlistIndex, String url, File cacheFile})>[];
  Timer? _pumpDebounceTimer;
  bool _isPumpRunning = false;
  int _appliedPlaylistIndex = -1;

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
      unawaited(_flushPlayedDeferredCache(forceAll: true));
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
      if (playerState.playing && _activePlaylist != null) {
        final player =
            SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
        final idx = player?.currentIndex;
        if (player != null &&
            idx != null &&
            idx != _appliedPlaylistIndex &&
            _hasCrossedAudibleOnset(player, idx)) {
          _commitPlaylistIndex(idx);
        }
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
    unawaited(_flushPlayedDeferredCache(forceAll: true));
    _clearPlaylistState();
    _updateState(QuranPlaybackState.idle(reciterNotifier.value));
  }

  void _clearPlaylistState() {
    _pumpDebounceTimer?.cancel();
    _pumpDebounceTimer = null;
    _isPumpRunning = false;
    _activePlaylist = null;
    _playlistEntries.clear();
    _appliedPlaylistIndex = -1;
  }

  Future<void> _enqueuePlaylistMutation(Future<void> Function() task) {
    final next = _playlistMutationChain.then((_) => task()).catchError((_) {});
    _playlistMutationChain = next;
    return next;
  }

  bool _hasCrossedAudibleOnset(AudioPlayer player, int targetIndex) {
    if (player.currentIndex != targetIndex) return false;
    final proc = player.processingState;
    if (proc == ProcessingState.loading ||
        proc == ProcessingState.buffering ||
        proc == ProcessingState.idle) {
      return false;
    }
    return player.position >= _autoHighlightOnset;
  }

  void _commitPlaylistIndex(int index) {
    if (index < 0 || index >= _playlistEntries.length) return;
    _appliedPlaylistIndex = index;
    _applyPlaylistEntryState(index);
  }

  void _applyPlaylistEntryState(int index) {
    if (index < 0 || index >= _playlistEntries.length) return;
    final entry = _playlistEntries[index];
    final state = stateNotifier.value;
    if (!state.isActive) return;

    if (state.surahNumber != entry.surah ||
        state.ayahNumber != entry.ayah ||
        state.currentAyahRepeat != entry.ayahRepeat ||
        state.currentPageRepeat != entry.pageRepeat ||
        state.loopPageNumber != entry.loopPageNumber) {
      _updateState(
        state.copyWith(
          surahNumber: entry.surah,
          ayahNumber: entry.ayah,
          currentAyahRepeat: entry.ayahRepeat,
          currentPageRepeat: entry.pageRepeat,
          loopPageNumber: entry.loopPageNumber,
          clearLoopPageNumber: entry.loopPageNumber == null,
        ),
      );
    }
  }

  void _handleCurrentIndexChanged(int? index) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
    final token = _playToken;
    if (_sourceReadyToken != token) return;
    if (_activePlaylist == null || index == null) return;
    if (index < 0 || index >= _playlistEntries.length) return;

    _scheduleBackgroundPump(delay: const Duration(milliseconds: 20));
    if (index == _appliedPlaylistIndex) return;

    final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
    if (player != null && _hasCrossedAudibleOnset(player, index)) {
      _commitPlaylistIndex(index);
    }
  }

  void _handlePositionTick(Duration position) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
    final token = _playToken;
    if (_sourceReadyToken != token) return;
    final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
    if (player == null || _activePlaylist == null) return;
    final index = player.currentIndex;
    if (index == null || index < 0 || index >= _playlistEntries.length) return;
    if (index == _appliedPlaylistIndex) return;
    if (_hasCrossedAudibleOnset(player, index)) {
      _commitPlaylistIndex(index);
    }
  }

  Future<AudioPlayer> _ensurePlayerInitialized() {
    return SharedAudioPlayerService.instance.acquirePlayer(
      ownerId: _ownerId,
      onOwnershipLost: _releaseOwnershipToIdle,
      onPlayerState: _handlePlayerState,
      onPlaybackError: _handlePlaybackError,
      onCurrentIndex: _handleCurrentIndexChanged,
      onPosition: _handlePositionTick,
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

    final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
    final playerIdx = player?.currentIndex;
    final _PlaylistVerseEntry? lastEntry;
    if (_activePlaylist != null && _playlistEntries.isNotEmpty) {
      if (playerIdx != null &&
          playerIdx >= 0 &&
          playerIdx < _playlistEntries.length) {
        lastEntry = _playlistEntries[playerIdx];
      } else {
        lastEntry = _playlistEntries.last;
      }
    } else {
      lastEntry = null;
    }
    final surah = lastEntry?.surah ?? state.surahNumber!;
    final ayah = lastEntry?.ayah ?? state.ayahNumber!;
    final effectiveAyahRepeat =
        lastEntry?.ayahRepeat ?? state.currentAyahRepeat;
    final effectivePageRepeat =
        lastEntry?.pageRepeat ?? state.currentPageRepeat;
    final effectiveLoopPage =
        lastEntry?.loopPageNumber ?? state.loopPageNumber;
    final infiniteAyah = state.ayahRepeatTarget <= 0;

    if (infiniteAyah || effectiveAyahRepeat < state.ayahRepeatTarget) {
      if (completedForToken == _playToken) {
        await playVerse(
          surahNumber: surah,
          ayahNumber: ayah,
          continuous: state.continuous,
          scope: state.scope,
          singleSurahOnly: state.singleSurahOnly,
          ayahRepeatTarget: state.ayahRepeatTarget,
          currentAyahRepeat: effectiveAyahRepeat + 1,
          pageRepeatTarget: state.pageRepeatTarget,
          currentPageRepeat: effectivePageRepeat,
          loopPageNumber: effectiveLoopPage,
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
      final page = effectiveLoopPage ?? pageForVerse(surah, ayah);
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
            currentPageRepeat: effectivePageRepeat,
            loopPageNumber: page,
          );
        }
        return;
      }

      final infinitePage = state.pageRepeatTarget <= 0;
      if (infinitePage || effectivePageRepeat < state.pageRepeatTarget) {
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
            currentPageRepeat: effectivePageRepeat + 1,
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
        currentPageRepeat: effectivePageRepeat,
        loopPageNumber: effectiveLoopPage,
        rangeStartAyah: state.rangeStartAyah,
        rangeEndAyah: state.rangeEndAyah,
      );
    }
  }

  Future<void> playSurah({
    required int surahNumber,
    QuranReciter? reciter,
    int startAyah = 1,
  }) {
    if (reciter != null && reciterNotifier.value.id != reciter.id) {
      reciterNotifier.value = reciter;
      _savePreferredReciter(reciter.id);
    }
    return playVerse(
      surahNumber: surahNumber,
      ayahNumber: startAyah,
      continuous: true,
      scope: QuranPlaybackScope.continuous,
      singleSurahOnly: true,
    );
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

  _PlaylistVerseEntry? _nextEntryAfter(
    _PlaylistVerseEntry current,
    QuranPlaybackState template,
  ) {
    if (template.ayahRepeatTarget <= 0) return null;
    if (current.ayahRepeat < template.ayahRepeatTarget) {
      return _PlaylistVerseEntry(
        surah: current.surah,
        ayah: current.ayah,
        ayahRepeat: current.ayahRepeat + 1,
        pageRepeat: current.pageRepeat,
        loopPageNumber: current.loopPageNumber,
        isLocal: current.isLocal,
      );
    }
    if (template.scope == QuranPlaybackScope.singleAyah) return null;
    if (template.rangeEndAyah != null &&
        current.ayah >= template.rangeEndAyah!) {
      return null;
    }

    if (template.scope == QuranPlaybackScope.pageLoop) {
      final page =
          current.loopPageNumber ?? pageForVerse(current.surah, current.ayah);
      final inPage = nextAyahWithinPage(
        surahNumber: current.surah,
        ayahNumber: current.ayah,
        pageNumber: page,
        singleSurahOnly: template.singleSurahOnly,
      );
      if (inPage != null) {
        return _PlaylistVerseEntry(
          surah: inPage.surah,
          ayah: inPage.ayah,
          ayahRepeat: 1,
          pageRepeat: current.pageRepeat,
          loopPageNumber: page,
          isLocal: false,
        );
      }
      final infinitePage = template.pageRepeatTarget <= 0;
      if (infinitePage || current.pageRepeat < template.pageRepeatTarget) {
        final first = firstVerseOfPage(
          page,
          onlySurah: template.singleSurahOnly ? current.surah : null,
        );
        return _PlaylistVerseEntry(
          surah: first.surah,
          ayah: first.ayah,
          ayahRepeat: 1,
          pageRepeat: current.pageRepeat + 1,
          loopPageNumber: page,
          isLocal: false,
        );
      }
      return null;
    }

    final next = nextAyahCoordinates(
      current.surah,
      current.ayah,
      singleSurahOnly: template.singleSurahOnly,
    );
    if (next == null) return null;
    return _PlaylistVerseEntry(
      surah: next.surah,
      ayah: next.ayah,
      ayahRepeat: 1,
      pageRepeat: current.pageRepeat,
      loopPageNumber: null,
      isLocal: false,
    );
  }

  Future<
      ({
        AudioSource source,
        bool isLocal,
        bool isPermanentOffline,
        File? cacheFile,
        String url,
      })> _resolveVerseAudioSource(
    QuranReciter reciter,
    int surahNumber,
    int ayahNumber, {
    int repeatSuffix = 1,
  }) async {
    final url = reciter.buildAyahUrl(surahNumber, ayahNumber);
    final offlineFile = await QuranSurahDownloadService.instance
        .offlineAyahFile(reciter.id, surahNumber, ayahNumber);
    final surahName = _surahInfoFor(surahNumber).name;
    final arabicAyah = QuranTextFormatter.toArabicDigits(ayahNumber.toString());
    final seq = ++_mediaItemSeq;
    final mediaItem = MediaItem(
      id: 'quran_${reciter.id}_${surahNumber}_${ayahNumber}_r${repeatSuffix}_$seq',
      album: reciter.name,
      title: 'سورة $surahName • آية $arabicAyah',
      artist: reciter.name,
    );

    if (offlineFile != null) {
      return (
        source: ProgressiveAudioSource(
          Uri.file(offlineFile.path),
          tag: mediaItem,
          options: _mp3SourceOptions,
        ),
        isLocal: true,
        isPermanentOffline: true,
        cacheFile: null,
        url: url,
      );
    }

    final cacheFile = await _cacheFileFor(reciter.id, surahNumber, ayahNumber);
    final hasCachedFile = cacheFile != null &&
        await cacheFile.exists() &&
        await cacheFile.length() > _minValidMp3Bytes;

    if (hasCachedFile) {
      unawaited(_touchCacheFile(cacheFile));
      return (
        source: ProgressiveAudioSource(
          Uri.file(cacheFile.path),
          tag: mediaItem,
          options: _mp3SourceOptions,
        ),
        isLocal: true,
        isPermanentOffline: false,
        cacheFile: cacheFile,
        url: url,
      );
    }

    return (
      source: ProgressiveAudioSource(
        Uri.parse(url),
        tag: mediaItem,
        options: _mp3SourceOptions,
      ),
      isLocal: false,
      isPermanentOffline: false,
      cacheFile: cacheFile,
      url: url,
    );
  }

  Future<void> _flushPlayedDeferredCache({
    int? currentIndex,
    bool forceAll = false,
  }) async {
    if (_deferredPostCacheQueue.isEmpty) return;
    final due = <({int playlistIndex, String url, File cacheFile})>[];
    _deferredPostCacheQueue.removeWhere((item) {
      final isDue = forceAll ||
          (currentIndex != null && item.playlistIndex < currentIndex);
      if (isDue) {
        due.add(item);
      }
      return isDue;
    });

    for (final item in due) {
      try {
        if (await item.cacheFile.exists() &&
            await item.cacheFile.length() > _minValidMp3Bytes) {
          continue;
        }
        await _downloadToCache(item.url, item.cacheFile);
      } catch (_) {}
    }
  }

  void _scheduleBackgroundPump({
    Duration delay = const Duration(milliseconds: 120),
  }) {
    _pumpDebounceTimer?.cancel();
    _pumpDebounceTimer = Timer(delay, () {
      unawaited(_runBackgroundPump(_playToken));
    });
  }

  Future<void> _runBackgroundPump(int token) async {
    if (_isPumpRunning || token != _playToken) return;
    final playlist = _activePlaylist;
    if (playlist == null || _playlistEntries.isEmpty) return;

    _isPumpRunning = true;
    try {
      final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
      final initialIdx = player?.currentIndex ?? 0;
      await _flushPlayedDeferredCache(currentIndex: initialIdx);
      if (token != _playToken || _activePlaylist != playlist) return;

      while (token == _playToken && _activePlaylist == playlist) {
        final activePlayer =
            SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
        final currentIdx = activePlayer?.currentIndex ?? 0;
        final ahead = _playlistEntries.length - 1 - currentIdx;
        if (ahead >= _topUpTriggerThreshold) break;

        final state = stateNotifier.value;
        final reciter = state.reciter;
        var cursor = _playlistEntries.last;
        final batchEntries = <_PlaylistVerseEntry>[];
        final batchSources = <AudioSource>[];

        for (int i = 0; i < _localBatchAddMax; i++) {
          final nextEntry = _nextEntryAfter(cursor, state);
          if (nextEntry == null) break;

          final resolved = await _resolveVerseAudioSource(
            reciter,
            nextEntry.surah,
            nextEntry.ayah,
            repeatSuffix: nextEntry.ayahRepeat,
          );
          if (token != _playToken || _activePlaylist != playlist) return;

          if (resolved.isLocal) {
            final localEntry = _PlaylistVerseEntry(
              surah: nextEntry.surah,
              ayah: nextEntry.ayah,
              ayahRepeat: nextEntry.ayahRepeat,
              pageRepeat: nextEntry.pageRepeat,
              loopPageNumber: nextEntry.loopPageNumber,
              isLocal: true,
              isPermanentOffline: resolved.isPermanentOffline,
            );
            batchEntries.add(localEntry);
            batchSources.add(resolved.source);
            cursor = localEntry;
            continue;
          }

          if (batchSources.isNotEmpty) break;

          for (int j = 0; j < _preCacheOnlineBatchSize; j++) {
            final onlineNext = j == 0 ? nextEntry : _nextEntryAfter(cursor, state);
            if (onlineNext == null) break;

            var onlineResolved = j == 0
                ? resolved
                : await _resolveVerseAudioSource(
                    reciter,
                    onlineNext.surah,
                    onlineNext.ayah,
                    repeatSuffix: onlineNext.ayahRepeat,
                  );
            if (token != _playToken || _activePlaylist != playlist) return;

            if (!onlineResolved.isLocal && onlineResolved.cacheFile != null) {
              await _downloadToCache(
                onlineResolved.url,
                onlineResolved.cacheFile!,
              );
              if (token != _playToken || _activePlaylist != playlist) return;
              onlineResolved = await _resolveVerseAudioSource(
                reciter,
                onlineNext.surah,
                onlineNext.ayah,
                repeatSuffix: onlineNext.ayahRepeat,
              );
              if (token != _playToken || _activePlaylist != playlist) return;
            }

            final addedEntry = _PlaylistVerseEntry(
              surah: onlineNext.surah,
              ayah: onlineNext.ayah,
              ayahRepeat: onlineNext.ayahRepeat,
              pageRepeat: onlineNext.pageRepeat,
              loopPageNumber: onlineNext.loopPageNumber,
              isLocal: onlineResolved.isLocal,
              isPermanentOffline: onlineResolved.isPermanentOffline,
            );
            batchEntries.add(addedEntry);
            batchSources.add(onlineResolved.source);
            cursor = addedEntry;
          }
          break;
        }

        if (batchSources.isEmpty) break;

        final p = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
        final pIdx = p?.currentIndex ?? 0;
        final pAhead = _playlistEntries.length - 1 - pIdx;
        if (p != null &&
            p.playing &&
            p.position < _midAyahSafeAddThreshold &&
            pAhead >= 1) {
          await Future<void>.delayed(const Duration(milliseconds: 180));
          if (token != _playToken || _activePlaylist != playlist) return;
        }

        await _enqueuePlaylistMutation(() async {
          if (token != _playToken || _activePlaylist != playlist) return;
          await playlist.addAll(batchSources);
          _playlistEntries.addAll(batchEntries);
        });
      }
    } catch (_) {
    } finally {
      _isPumpRunning = false;
    }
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
    _clearPlaylistState();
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

    final nextState = QuranPlaybackState(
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
    );
    _updateState(nextState);

    try {
      final player = await _ensurePlayerInitialized();
      if (token != _playToken) return;

      final firstResolved = await _resolveVerseAudioSource(
        reciter,
        clampedSurah,
        clampedAyah,
        repeatSuffix: currentAyahRepeat,
      );
      if (token != _playToken) return;

      final usePlaylist =
          resolvedScope != QuranPlaybackScope.singleAyah && ayahRepeatTarget > 0;
      final AudioSource source;
      if (usePlaylist) {
        final initialEntry = _PlaylistVerseEntry(
          surah: clampedSurah,
          ayah: clampedAyah,
          ayahRepeat: currentAyahRepeat,
          pageRepeat: currentPageRepeat,
          loopPageNumber: resolvedLoopPage,
          isLocal: firstResolved.isLocal,
          isPermanentOffline: firstResolved.isPermanentOffline,
        );
        final entries = <_PlaylistVerseEntry>[initialEntry];
        final sources = <AudioSource>[firstResolved.source];

        if (!firstResolved.isLocal && firstResolved.cacheFile != null) {
          _deferredPostCacheQueue.add((
            playlistIndex: 0,
            url: firstResolved.url,
            cacheFile: firstResolved.cacheFile!,
          ));
        }

        _PlaylistVerseEntry cursor = initialEntry;
        if (firstResolved.isLocal) {
          for (int i = 0; i < _initialLocalBatchMax - 1; i++) {
            final nextEntry = _nextEntryAfter(cursor, nextState);
            if (nextEntry == null) break;
            final resolved = await _resolveVerseAudioSource(
              reciter,
              nextEntry.surah,
              nextEntry.ayah,
              repeatSuffix: nextEntry.ayahRepeat,
            );
            if (token != _playToken) return;
            if (!resolved.isLocal) break;
            final localEntry = _PlaylistVerseEntry(
              surah: nextEntry.surah,
              ayah: nextEntry.ayah,
              ayahRepeat: nextEntry.ayahRepeat,
              pageRepeat: nextEntry.pageRepeat,
              loopPageNumber: nextEntry.loopPageNumber,
              isLocal: true,
              isPermanentOffline: resolved.isPermanentOffline,
            );
            entries.add(localEntry);
            sources.add(resolved.source);
            cursor = localEntry;
          }
        } else {
          final secondEntry = _nextEntryAfter(cursor, nextState);
          if (secondEntry != null) {
            final secondResolved = await _resolveVerseAudioSource(
              reciter,
              secondEntry.surah,
              secondEntry.ayah,
              repeatSuffix: secondEntry.ayahRepeat,
            );
            if (token != _playToken) return;
            if (!secondResolved.isLocal && secondResolved.cacheFile != null) {
              _deferredPostCacheQueue.add((
                playlistIndex: 1,
                url: secondResolved.url,
                cacheFile: secondResolved.cacheFile!,
              ));
            }
            entries.add(
              _PlaylistVerseEntry(
                surah: secondEntry.surah,
                ayah: secondEntry.ayah,
                ayahRepeat: secondEntry.ayahRepeat,
                pageRepeat: secondEntry.pageRepeat,
                loopPageNumber: secondEntry.loopPageNumber,
                isLocal: secondResolved.isLocal,
                isPermanentOffline: secondResolved.isPermanentOffline,
              ),
            );
            sources.add(secondResolved.source);
          }
        }

        final playlist = ConcatenatingAudioSource(
          useLazyPreparation: false,
          children: sources,
        );
        _activePlaylist = playlist;
        _playlistEntries
          ..clear()
          ..addAll(entries);
        source = playlist;
      } else {
        source = firstResolved.source;
        if (!firstResolved.isLocal && firstResolved.cacheFile != null) {
          _deferredPostCacheQueue.add((
            playlistIndex: 0,
            url: firstResolved.url,
            cacheFile: firstResolved.cacheFile!,
          ));
        }
      }

      final started = await SharedAudioPlayerService.instance.loadAndPlay(
        ownerId: _ownerId,
        player: player,
        source: source,
        isCancelled: () => token != _playToken,
        loadTimeout: _downloadTimeout,
        forcePreload: firstResolved.isLocal,
      );
      if (!started || token != _playToken) {
        if (token == _playToken && !started) {
          throw TimeoutException('quran audio did not start');
        }
        return;
      }

      _sourceReadyToken = token;
      _startedPlayingToken = token;

      if (token != _playToken) return;
      if (player.processingState == ProcessingState.completed) {
        _updateState(
          nextState.copyWith(
            status: QuranPlaybackStatus.playing,
            clearError: true,
          ),
        );
        unawaited(_flushPlayedDeferredCache(forceAll: true));
        if (_completedToken != token) {
          _completedToken = token;
          unawaited(_onAyahCompleted(token));
        }
      } else {
        final activeIdx = player.currentIndex ?? 0;
        if (_activePlaylist != null &&
            activeIdx >= 0 &&
            activeIdx < _playlistEntries.length) {
          _commitPlaylistIndex(activeIdx);
          _updateState(
            stateNotifier.value.copyWith(
              status: QuranPlaybackStatus.playing,
              clearError: true,
            ),
          );
          _scheduleBackgroundPump();
        } else {
          _updateState(
            nextState.copyWith(
              status: QuranPlaybackStatus.playing,
              clearError: true,
            ),
          );
        }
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

    if (state.status == QuranPlaybackStatus.error ||
        state.status == QuranPlaybackStatus.loading) {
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
      final activeIdx = player.currentIndex;
      if (_activePlaylist != null &&
          activeIdx != null &&
          activeIdx >= 0 &&
          activeIdx < _playlistEntries.length) {
        _commitPlaylistIndex(activeIdx);
        _updateState(
          stateNotifier.value.copyWith(
            status: QuranPlaybackStatus.playing,
            clearError: true,
          ),
        );
        _scheduleBackgroundPump();
      } else {
        _updateState(
          state.copyWith(status: QuranPlaybackStatus.playing, clearError: true),
        );
      }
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

    final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
    final currentIdx = player?.currentIndex;
    if (_activePlaylist != null && player != null && currentIdx != null) {
      for (int i = currentIdx + 1; i < _playlistEntries.length; i++) {
        final entry = _playlistEntries[i];
        if (entry.surah != state.surahNumber ||
            entry.ayah != state.ayahNumber) {
          await player.seek(Duration.zero, index: i);
          _commitPlaylistIndex(i);
          _scheduleBackgroundPump();
          return;
        }
      }
    }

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

    final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
    final currentIdx = player?.currentIndex;
    if (_activePlaylist != null &&
        player != null &&
        currentIdx != null &&
        currentIdx > 0) {
      for (int i = currentIdx - 1; i >= 0; i--) {
        final entry = _playlistEntries[i];
        if (entry.surah != state.surahNumber ||
            entry.ayah != state.ayahNumber) {
          int startOfAyahIdx = i;
          while (startOfAyahIdx > 0 &&
              _playlistEntries[startOfAyahIdx - 1].surah == entry.surah &&
              _playlistEntries[startOfAyahIdx - 1].ayah == entry.ayah) {
            startOfAyahIdx--;
          }
          await player.seek(Duration.zero, index: startOfAyahIdx);
          _commitPlaylistIndex(startOfAyahIdx);
          return;
        }
      }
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
      final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
      final currentIdx = player?.currentIndex;
      if (_activePlaylist != null &&
          currentIdx != null &&
          currentIdx >= 0 &&
          currentIdx < _playlistEntries.length) {
        unawaited(_rebuildFuturePlaylistTail(currentIdx));
      }
    } else if (nextScope == QuranPlaybackScope.singleAyah) {
      final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
      final currentIdx = player?.currentIndex;
      if (_activePlaylist != null &&
          currentIdx != null &&
          currentIdx >= 0 &&
          currentIdx < _playlistEntries.length) {
        unawaited(
          _enqueuePlaylistMutation(
            () => _trimPlaylistAfterIndex(currentIdx),
          ),
        );
      }
    }
  }

  Future<void> _trimPlaylistAfterIndex(int currentIndex) async {
    final playlist = _activePlaylist;
    if (playlist == null) return;
    if (_playlistEntries.length > currentIndex + 1) {
      _playlistEntries.removeRange(currentIndex + 1, _playlistEntries.length);
      if (playlist.length > currentIndex + 1) {
        await playlist.removeRange(currentIndex + 1, playlist.length);
      }
    }
  }

  Future<void> _rebuildFuturePlaylistTail(int currentIndex) async {
    final token = _playToken;
    await _enqueuePlaylistMutation(() async {
      if (token != _playToken) return;
      await _trimPlaylistAfterIndex(currentIndex);
    });
    if (token == _playToken) {
      _scheduleBackgroundPump(delay: Duration.zero);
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
    unawaited(_flushPlayedDeferredCache(forceAll: true));
    _clearPlaylistState();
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
