import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:religious_tasks_app/features/names_of_allah/data/names_of_allah_data.dart';
import 'package:religious_tasks_app/shared/services/audio/shared_audio_player_service.dart';

enum NamesAudioStatus {
  idle,
  loading,
  playing,
  paused,
  error,
}

enum NamesAudioMode {
  none,
  fullRecitation,
  singleName,
}

class NamesAudioState {
  final NamesAudioStatus status;
  final NamesAudioMode mode;
  final int? activeNameId;
  final bool repeatEnabled;
  final String? errorMessage;

  const NamesAudioState({
    required this.status,
    required this.mode,
    required this.activeNameId,
    required this.repeatEnabled,
    this.errorMessage,
  });

  static const NamesAudioState idle = NamesAudioState(
    status: NamesAudioStatus.idle,
    mode: NamesAudioMode.none,
    activeNameId: null,
    repeatEnabled: false,
  );

  bool get isActive => status != NamesAudioStatus.idle;

  NamesAudioState copyWith({
    NamesAudioStatus? status,
    NamesAudioMode? mode,
    int? activeNameId,
    bool? repeatEnabled,
    String? errorMessage,
    bool clearActiveName = false,
    bool clearError = false,
  }) {
    return NamesAudioState(
      status: status ?? this.status,
      mode: mode ?? this.mode,
      activeNameId: clearActiveName ? null : (activeNameId ?? this.activeNameId),
      repeatEnabled: repeatEnabled ?? this.repeatEnabled,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class NamesOfAllahAudioService {
  NamesOfAllahAudioService._();

  static final NamesOfAllahAudioService instance = NamesOfAllahAudioService._();

  static const String _ownerId = 'names_of_allah';
  static const String _cacheFolderName = 'names_of_allah_audio_cache';
  static const int _maxCacheBytes = 25 * 1024 * 1024;
  static const int _targetCacheBytes = 20 * 1024 * 1024;
  static const int _minValidBytes = 1024;
  static const Duration _loadTimeout = Duration(seconds: 15);
  static const ProgressiveAudioSourceOptions _mp3Options =
      ProgressiveAudioSourceOptions(
    androidExtractorOptions: AndroidExtractorOptions(
      constantBitrateSeekingEnabled: true,
      constantBitrateSeekingAlwaysEnabled: true,
      mp3Flags: AndroidExtractorOptions.flagMp3EnableIndexSeeking |
          AndroidExtractorOptions.flagMp3DisableId3Metadata,
    ),
  );

  final ValueNotifier<NamesAudioState> stateNotifier =
      ValueNotifier<NamesAudioState>(NamesAudioState.idle);

  final ValueNotifier<int?> activeNameIdNotifier = ValueNotifier<int?>(null);

  final ValueNotifier<({Duration position, Duration duration})>
      progressNotifier = ValueNotifier<({Duration position, Duration duration})>(
    (position: Duration.zero, duration: Duration.zero),
  );

  int _playToken = 0;
  int _sourceReadyToken = -1;
  int _startedPlayingToken = -1;
  int _completedToken = -1;
  int _mediaSeq = 0;
  Directory? _cacheDir;
  Duration _lastEmittedPos = Duration.zero;
  Duration _lastEmittedDur = Duration.zero;

  NamesAudioState get state => stateNotifier.value;

  void _emitState(NamesAudioState next) {
    stateNotifier.value = next;
    final nextId = next.isActive ? next.activeNameId : null;
    if (activeNameIdNotifier.value != nextId) {
      activeNameIdNotifier.value = nextId;
    }
  }

  void _resetProgress() {
    _lastEmittedPos = Duration.zero;
    _lastEmittedDur = Duration.zero;
    progressNotifier.value = (position: Duration.zero, duration: Duration.zero);
  }

  Future<AudioPlayer> _acquirePlayer() {
    return SharedAudioPlayerService.instance.acquirePlayer(
      ownerId: _ownerId,
      onOwnershipLost: _releaseOwnershipToIdle,
      onPlayerState: _handlePlayerState,
      onPlaybackError: _handlePlaybackError,
      onPosition: _handlePositionTick,
    );
  }

  Future<void> _releaseOwnershipToIdle() async {
    _playToken++;
    _sourceReadyToken = -1;
    _startedPlayingToken = -1;
    _completedToken = -1;
    _resetProgress();
    _emitState(
      NamesAudioState.idle.copyWith(repeatEnabled: stateNotifier.value.repeatEnabled),
    );
  }

  void _handlePlayerState(PlayerState playerState) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
    final token = _playToken;
    final current = stateNotifier.value;
    if (!current.isActive) return;

    if (playerState.processingState == ProcessingState.ready) {
      _sourceReadyToken = token;
    }

    if (playerState.playing) {
      if (token == _sourceReadyToken) {
        _startedPlayingToken = token;
        if (current.status != NamesAudioStatus.playing) {
          _emitState(
            current.copyWith(
              status: NamesAudioStatus.playing,
              clearError: true,
            ),
          );
        }
      }
    } else if (token == _startedPlayingToken &&
        playerState.processingState != ProcessingState.completed &&
        current.status == NamesAudioStatus.playing) {
      _emitState(current.copyWith(status: NamesAudioStatus.paused));
    }

    if (playerState.processingState == ProcessingState.completed) {
      if (token != _sourceReadyToken || _completedToken == token) return;
      _completedToken = token;
      unawaited(_handleTrackCompleted(token));
    }
  }

  void _handlePlaybackError(Object error, StackTrace stackTrace) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
    final current = stateNotifier.value;
    if (!current.isActive) return;
    _emitState(
      current.copyWith(
        status: NamesAudioStatus.error,
        errorMessage: _friendlyErrorMessage(error),
      ),
    );
  }

  void _handlePositionTick(Duration position) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
    final token = _playToken;
    if (_sourceReadyToken != token) return;
    final current = stateNotifier.value;
    if (!current.isActive) return;

    final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
    final duration = player?.duration ?? _lastEmittedDur;
    if ((position - _lastEmittedPos).abs() >= const Duration(milliseconds: 80) ||
        duration != _lastEmittedDur) {
      _lastEmittedPos = position;
      _lastEmittedDur = duration;
      progressNotifier.value = (position: position, duration: duration);
    }

    if (current.mode == NamesAudioMode.fullRecitation) {
      final nextId = NamesOfAllahData.nameIdAtPositionMs(position.inMilliseconds);
      if (nextId != current.activeNameId) {
        _emitState(current.copyWith(activeNameId: nextId));
      }
    }
  }

  Future<void> _handleTrackCompleted(int token) async {
    if (token != _playToken) return;
    final current = stateNotifier.value;
    if (!current.isActive) return;

    if (current.repeatEnabled) {
      final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
      if (player != null) {
        _completedToken = -1;
        await player.seek(Duration.zero);
        if (token != _playToken) return;
        if (current.mode == NamesAudioMode.fullRecitation) {
          _emitState(current.copyWith(activeNameId: 1));
        }
        await SharedAudioPlayerService.instance.startAndVerifyPlaying(
          ownerId: _ownerId,
          player: player,
          isCancelled: () => token != _playToken,
        );
        return;
      }
    }

    await stop();
  }

  Future<void> playFullRecitation({int? startFromNameId}) async {
    final token = ++_playToken;
    _sourceReadyToken = -1;
    _startedPlayingToken = -1;
    _completedToken = -1;
    _resetProgress();

    final targetId = (startFromNameId ?? 1).clamp(1, NamesOfAllahData.names.length);
    final targetName = NamesOfAllahData.byId(targetId);

    _emitState(
      stateNotifier.value.copyWith(
        status: NamesAudioStatus.loading,
        mode: NamesAudioMode.fullRecitation,
        activeNameId: targetId,
        clearError: true,
      ),
    );

    try {
      final player = await _acquirePlayer();
      if (token != _playToken) return;

      final mediaItem = MediaItem(
        id: 'names_full_${++_mediaSeq}',
        album: 'أسماء الله الحسنى',
        title: 'أسماء الله الحسنى الـ ٩٩ (تلاوة كاملة)',
        artist: 'رفيق المسلم',
      );

      final cacheFile = await _cacheFileNamed('full_asma_ul_husna_v1.mp3');
      if (token != _playToken) return;

      final hasCached = cacheFile != null &&
          await cacheFile.exists() &&
          await cacheFile.length() > _minValidBytes;
      if (token != _playToken) return;

      bool started = false;
      if (hasCached) {
        final source = ProgressiveAudioSource(
          Uri.file(cacheFile.path),
          tag: mediaItem,
          options: _mp3Options,
        );
        started = await SharedAudioPlayerService.instance.loadAndPlay(
          ownerId: _ownerId,
          player: player,
          source: source,
          isCancelled: () => token != _playToken,
          loadTimeout: _loadTimeout,
          forcePreload: true,
        );
      } else {
        final primarySource = ProgressiveAudioSource(
          Uri.parse(NamesOfAllahData.fullRecitationUrl),
          tag: mediaItem,
          options: _mp3Options,
        );
        started = await SharedAudioPlayerService.instance.loadAndPlay(
          ownerId: _ownerId,
          player: player,
          source: primarySource,
          isCancelled: () => token != _playToken,
          loadTimeout: _loadTimeout,
        );

        if (!started && token == _playToken) {
          final fallbackSource = ProgressiveAudioSource(
            Uri.parse(NamesOfAllahData.fullRecitationFallbackUrl),
            tag: mediaItem,
            options: _mp3Options,
          );
          started = await SharedAudioPlayerService.instance.loadAndPlay(
            ownerId: _ownerId,
            player: player,
            source: fallbackSource,
            isCancelled: () => token != _playToken,
            loadTimeout: _loadTimeout,
          );
        }

        if (started && token == _playToken && cacheFile != null) {
          unawaited(
            _downloadWithFallback(
              NamesOfAllahData.fullRecitationUrl,
              NamesOfAllahData.fullRecitationFallbackUrl,
              cacheFile,
            ),
          );
        }
      }

      if (!started || token != _playToken) {
        if (token == _playToken && !started) {
          throw TimeoutException('names full audio did not start');
        }
        return;
      }

      _sourceReadyToken = token;
      _startedPlayingToken = token;

      if (targetId > 1 && targetName.fullTrackStartMs > 0) {
        final seekPos = Duration(milliseconds: targetName.fullTrackStartMs);
        await player.seek(seekPos);
        if (token != _playToken) return;
      }

      final pos = player.position;
      final dur = player.duration ?? Duration.zero;
      _lastEmittedPos = pos;
      _lastEmittedDur = dur;
      progressNotifier.value = (position: pos, duration: dur);

      _emitState(
        stateNotifier.value.copyWith(
          status: NamesAudioStatus.playing,
          mode: NamesAudioMode.fullRecitation,
          activeNameId: targetId,
          clearError: true,
        ),
      );
    } catch (error) {
      if (token != _playToken) return;
      _emitState(
        stateNotifier.value.copyWith(
          status: NamesAudioStatus.error,
          errorMessage: _friendlyErrorMessage(error),
        ),
      );
    }
  }

  Future<void> playSingleName(NameOfAllah item) async {
    final current = stateNotifier.value;
    if (current.mode == NamesAudioMode.singleName &&
        current.activeNameId == item.id &&
        (current.status == NamesAudioStatus.playing ||
            current.status == NamesAudioStatus.paused)) {
      await togglePlayPause();
      return;
    }

    final token = ++_playToken;
    _sourceReadyToken = -1;
    _startedPlayingToken = -1;
    _completedToken = -1;
    _resetProgress();

    _emitState(
      current.copyWith(
        status: NamesAudioStatus.loading,
        mode: NamesAudioMode.singleName,
        activeNameId: item.id,
        clearError: true,
      ),
    );

    try {
      final player = await _acquirePlayer();
      if (token != _playToken) return;

      final mediaItem = MediaItem(
        id: 'names_single_${item.id}_${++_mediaSeq}',
        album: 'أسماء الله الحسنى',
        title: '${item.name} — أسماء الله الحسنى',
        artist: 'رفيق المسلم',
      );

      final isMp3 = item.cacheExtension == 'mp3';
      final cacheFile =
          await _cacheFileNamed('name_${item.id}.${item.cacheExtension}');
      if (token != _playToken) return;

      File? localFile;
      if (cacheFile != null) {
        if (await cacheFile.exists() &&
            await cacheFile.length() > _minValidBytes) {
          localFile = cacheFile;
        } else {
          localFile = await _downloadWithFallback(
            item.primaryAudioUrl,
            item.fallbackAudioUrl,
            cacheFile,
          );
        }
      }
      if (token != _playToken) return;

      bool started = false;
      if (localFile != null) {
        final source = isMp3
            ? ProgressiveAudioSource(
                Uri.file(localFile.path),
                tag: mediaItem,
                options: _mp3Options,
              )
            : AudioSource.file(localFile.path, tag: mediaItem);
        started = await SharedAudioPlayerService.instance.loadAndPlay(
          ownerId: _ownerId,
          player: player,
          source: source,
          isCancelled: () => token != _playToken,
          loadTimeout: _loadTimeout,
          forcePreload: true,
        );
      } else {
        final primarySource = isMp3
            ? ProgressiveAudioSource(
                Uri.parse(item.primaryAudioUrl),
                tag: mediaItem,
                options: _mp3Options,
              )
            : AudioSource.uri(Uri.parse(item.primaryAudioUrl), tag: mediaItem);
        started = await SharedAudioPlayerService.instance.loadAndPlay(
          ownerId: _ownerId,
          player: player,
          source: primarySource,
          isCancelled: () => token != _playToken,
          loadTimeout: _loadTimeout,
        );
        if (!started && token == _playToken) {
          final fallbackSource = isMp3
              ? ProgressiveAudioSource(
                  Uri.parse(item.fallbackAudioUrl),
                  tag: mediaItem,
                  options: _mp3Options,
                )
              : AudioSource.uri(
                  Uri.parse(item.fallbackAudioUrl),
                  tag: mediaItem,
                );
          started = await SharedAudioPlayerService.instance.loadAndPlay(
            ownerId: _ownerId,
            player: player,
            source: fallbackSource,
            isCancelled: () => token != _playToken,
            loadTimeout: _loadTimeout,
          );
        }
      }

      if (!started || token != _playToken) {
        if (token == _playToken && !started) {
          throw TimeoutException('single name audio did not start');
        }
        return;
      }

      _sourceReadyToken = token;
      _startedPlayingToken = token;

      _emitState(
        stateNotifier.value.copyWith(
          status: NamesAudioStatus.playing,
          mode: NamesAudioMode.singleName,
          activeNameId: item.id,
          clearError: true,
        ),
      );
    } catch (error) {
      if (token != _playToken) return;
      _emitState(
        stateNotifier.value.copyWith(
          status: NamesAudioStatus.error,
          errorMessage: _friendlyErrorMessage(error),
        ),
      );
    }
  }

  Future<void> togglePlayPause() async {
    final current = stateNotifier.value;
    if (!current.isActive) {
      await playFullRecitation();
      return;
    }

    if (current.status == NamesAudioStatus.error ||
        current.status == NamesAudioStatus.loading) {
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
      _emitState(current.copyWith(status: NamesAudioStatus.paused));
    } else {
      final token = _playToken;
      final started =
          await SharedAudioPlayerService.instance.startAndVerifyPlaying(
        ownerId: _ownerId,
        player: player,
        isCancelled: () => token != _playToken,
      );
      if (token != _playToken || !started) return;
      _emitState(
        stateNotifier.value.copyWith(
          status: NamesAudioStatus.playing,
          clearError: true,
        ),
      );
    }
  }

  Future<void> seekTo(Duration position) async {
    final current = stateNotifier.value;
    if (current.mode != NamesAudioMode.fullRecitation) return;
    final player = SharedAudioPlayerService.instance.playerIfOwner(_ownerId);
    if (player == null) return;

    final maxDur = player.duration ?? _lastEmittedDur;
    final clamped = maxDur > Duration.zero && position > maxDur
        ? maxDur
        : (position < Duration.zero ? Duration.zero : position);

    await player.seek(clamped);
    _lastEmittedPos = clamped;
    progressNotifier.value = (position: clamped, duration: maxDur);
    final nextId = NamesOfAllahData.nameIdAtPositionMs(clamped.inMilliseconds);
    if (nextId != stateNotifier.value.activeNameId) {
      _emitState(stateNotifier.value.copyWith(activeNameId: nextId));
    }
  }

  Future<void> jumpToNextName() async {
    final current = stateNotifier.value;
    final curId = current.activeNameId ?? 1;
    final nextId = curId >= NamesOfAllahData.names.length ? 1 : curId + 1;
    if (current.mode == NamesAudioMode.fullRecitation) {
      final item = NamesOfAllahData.byId(nextId);
      await seekTo(Duration(milliseconds: item.fullTrackStartMs));
      return;
    }
    await playSingleName(NamesOfAllahData.byId(nextId));
  }

  Future<void> jumpToPreviousName() async {
    final current = stateNotifier.value;
    final curId = current.activeNameId ?? 1;
    final prevId = curId <= 1 ? NamesOfAllahData.names.length : curId - 1;
    if (current.mode == NamesAudioMode.fullRecitation) {
      final item = NamesOfAllahData.byId(prevId);
      await seekTo(Duration(milliseconds: item.fullTrackStartMs));
      return;
    }
    await playSingleName(NamesOfAllahData.byId(prevId));
  }

  void toggleRepeat() {
    final current = stateNotifier.value;
    _emitState(current.copyWith(repeatEnabled: !current.repeatEnabled));
  }

  Future<void> retry() async {
    final current = stateNotifier.value;
    if (current.mode == NamesAudioMode.singleName &&
        current.activeNameId != null) {
      await playSingleName(NamesOfAllahData.byId(current.activeNameId!));
      return;
    }
    await playFullRecitation(startFromNameId: current.activeNameId);
  }

  Future<void> stop() async {
    _playToken++;
    _sourceReadyToken = -1;
    _startedPlayingToken = -1;
    _completedToken = -1;
    _resetProgress();
    await SharedAudioPlayerService.instance.releaseOwner(_ownerId);
    _emitState(
      NamesAudioState.idle.copyWith(repeatEnabled: stateNotifier.value.repeatEnabled),
    );
  }

  Future<Directory?> _ensureCacheDir() async {
    if (_cacheDir != null) return _cacheDir;
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/$_cacheFolderName');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _cacheDir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<File?> _cacheFileNamed(String fileName) async {
    final dir = await _ensureCacheDir();
    if (dir == null) return null;
    return File('${dir.path}/$fileName');
  }

  Future<File?> _downloadWithFallback(
    String primaryUrl,
    String fallbackUrl,
    File targetFile,
  ) async {
    final primary = await SharedAudioCache.instance.downloadToFile(
      url: primaryUrl,
      targetFile: targetFile,
      minValidBytes: _minValidBytes,
      timeout: _loadTimeout,
      onStored: () => unawaited(_pruneCacheIfNeeded()),
    );
    if (primary != null) return primary;
    return SharedAudioCache.instance.downloadToFile(
      url: fallbackUrl,
      targetFile: targetFile,
      minValidBytes: _minValidBytes,
      timeout: _loadTimeout,
      onStored: () => unawaited(_pruneCacheIfNeeded()),
    );
  }

  Future<void> _pruneCacheIfNeeded() async {
    final dir = await _ensureCacheDir();
    if (dir == null) return;
    await SharedAudioCache.instance.pruneDirectory(
      rootDir: dir,
      maxBytes: _maxCacheBytes,
      targetBytes: _targetCacheBytes,
    );
  }

  String _friendlyErrorMessage(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('timeout') ||
        text.contains('network')) {
      return 'تعذّر تحميل الصوت — تأكد من اتصالك بالإنترنت وحاول مرة أخرى';
    }
    return 'حدث خطأ أثناء تشغيل الصوت — حاول مرة أخرى';
  }
}
