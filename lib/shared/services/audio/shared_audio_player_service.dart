import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

class SharedAudioCache {
  SharedAudioCache._();

  static final SharedAudioCache instance = SharedAudioCache._();

  final Map<String, Future<File?>> _inflightDownloads =
      <String, Future<File?>>{};
  final Set<String> _pruningDirs = <String>{};

  Future<File?> downloadToFile({
    required String url,
    required File targetFile,
    int minValidBytes = 1,
    Duration timeout = const Duration(seconds: 15),
    VoidCallback? onStored,
  }) {
    final key = targetFile.path;
    final existing = _inflightDownloads[key];
    if (existing != null) return existing;

    final future = _performDownload(
      url: url,
      targetFile: targetFile,
      minValidBytes: minValidBytes,
      timeout: timeout,
      onStored: onStored,
    ).whenComplete(() {
      _inflightDownloads.remove(key);
    });
    _inflightDownloads[key] = future;
    return future;
  }

  Future<File?> _performDownload({
    required String url,
    required File targetFile,
    required int minValidBytes,
    required Duration timeout,
    VoidCallback? onStored,
  }) async {
    final client = http.Client();
    final partFile = File('${targetFile.path}.part');
    try {
      if (await targetFile.exists() &&
          await targetFile.length() > minValidBytes) {
        return targetFile;
      }
      if (!await targetFile.parent.exists()) {
        await targetFile.parent.create(recursive: true);
      }

      final request = http.Request('GET', Uri.parse(url));
      final streamed = await client.send(request).timeout(timeout);
      if (streamed.statusCode != 200) return null;

      final sink = partFile.openWrite();
      try {
        await for (final chunk in streamed.stream.timeout(timeout)) {
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (!await partFile.exists() ||
          await partFile.length() <= minValidBytes) {
        return null;
      }

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);
      onStored?.call();
      return targetFile;
    } catch (_) {
      try {
        if (await partFile.exists()) {
          await partFile.delete();
        }
      } catch (_) {}
      return null;
    } finally {
      client.close();
    }
  }

  Future<void> pruneDirectory({
    required Directory rootDir,
    required int maxBytes,
    int? targetBytes,
    bool recursive = false,
  }) async {
    final dirKey = rootDir.path;
    if (_pruningDirs.contains(dirKey)) return;
    _pruningDirs.add(dirKey);
    try {
      if (!await rootDir.exists()) return;
      final entries = <({File file, int size, DateTime modified})>[];
      int totalBytes = 0;

      await for (final entity
          in rootDir.list(recursive: recursive, followLinks: false)) {
        if (entity is! File) continue;
        if (entity.path.endsWith('.part') || entity.path.endsWith('.tmp')) {
          continue;
        }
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

      if (totalBytes <= maxBytes) return;
      final limitBytes = targetBytes ?? maxBytes;
      entries.sort((a, b) => a.modified.compareTo(b.modified));
      for (final item in entries) {
        if (totalBytes <= limitBytes) break;
        try {
          await item.file.delete();
          totalBytes -= item.size;
        } catch (_) {}
      }
    } catch (_) {
    } finally {
      _pruningDirs.remove(dirKey);
    }
  }
}

class SharedAudioPlayerService {
  SharedAudioPlayerService._();

  static final SharedAudioPlayerService instance =
      SharedAudioPlayerService._();

  static bool _backgroundConfigured = false;
  static Future<void>? _backgroundConfigFuture;

  AudioPlayer? _player;
  bool _coldAudioReady = false;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<PlaybackEvent>? _eventSub;
  StreamSubscription<IcyMetadata?>? _icySub;
  StreamSubscription<int?>? _indexSub;
  StreamSubscription<Duration>? _positionSub;

  String? _activeOwnerId;
  Future<void> Function()? _onOwnershipLost;
  void Function(PlayerState state)? _onPlayerState;
  void Function(Object error, StackTrace stackTrace)? _onPlaybackError;
  void Function(IcyMetadata? metadata)? _onIcyMetadata;
  void Function(int? index)? _onCurrentIndex;
  void Function(Duration position)? _onPosition;

  String? get activeOwnerId => _activeOwnerId;

  bool isOwner(String ownerId) => _activeOwnerId == ownerId;

  AudioPlayer? playerIfOwner(String ownerId) =>
      _activeOwnerId == ownerId ? _player : null;

  static Future<void> ensureBackgroundConfigured() {
    if (_backgroundConfigured) return Future<void>.value();
    if (_backgroundConfigFuture != null) return _backgroundConfigFuture!;
    _backgroundConfigFuture = JustAudioBackground.init(
      androidNotificationChannelId: 'com.jimmy.religiousapp.channel.audio',
      androidNotificationChannelName: 'راديو القرآن الكريم',
      androidNotificationOngoing: true,
    ).then((_) {
      _backgroundConfigured = true;
    }).whenComplete(() {
      _backgroundConfigFuture = null;
    });
    return _backgroundConfigFuture!;
  }

  Future<AudioPlayer> acquirePlayer({
    required String ownerId,
    required Future<void> Function() onOwnershipLost,
    void Function(PlayerState state)? onPlayerState,
    void Function(Object error, StackTrace stackTrace)? onPlaybackError,
    void Function(IcyMetadata? metadata)? onIcyMetadata,
    void Function(int? index)? onCurrentIndex,
    void Function(Duration position)? onPosition,
  }) async {
    await ensureBackgroundConfigured();

    if (_activeOwnerId != null && _activeOwnerId != ownerId) {
      final previousRelease = _onOwnershipLost;
      _clearOwnerCallbacks();
      if (previousRelease != null) {
        try {
          await previousRelease();
        } catch (_) {}
      }
      try {
        await _player?.stop().timeout(const Duration(seconds: 6));
      } catch (_) {}
    }

    final player = _ensureSinglePlayer();
    await _positionSub?.cancel();
    _positionSub = null;
    _activeOwnerId = ownerId;
    _onOwnershipLost = onOwnershipLost;
    _onPlayerState = onPlayerState;
    _onPlaybackError = onPlaybackError;
    _onIcyMetadata = onIcyMetadata;
    _onCurrentIndex = onCurrentIndex;
    _onPosition = onPosition;
    if (onPosition != null) {
      _positionSub = player
          .createPositionStream(
            steps: 800,
            minPeriod: const Duration(milliseconds: 24),
            maxPeriod: const Duration(milliseconds: 40),
          )
          .listen((position) {
        _onPosition?.call(position);
      });
    }
    return player;
  }

  AudioPlayer _ensureSinglePlayer() {
    final existing = _player;
    if (existing != null) return existing;

    final created = AudioPlayer(
      audioLoadConfiguration: const AudioLoadConfiguration(
        androidLoadControl: AndroidLoadControl(
          minBufferDuration: Duration(seconds: 15),
          maxBufferDuration: Duration(seconds: 50),
          bufferForPlaybackDuration: Duration(milliseconds: 500),
          bufferForPlaybackAfterRebufferDuration: Duration(milliseconds: 1000),
          backBufferDuration: Duration(seconds: 5),
          prioritizeTimeOverSizeThresholds: true,
        ),
      ),
    );
    _player = created;
    _stateSub = created.playerStateStream.listen((state) {
      _onPlayerState?.call(state);
    });
    _eventSub = created.playbackEventStream.listen(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        _onPlaybackError?.call(error, stackTrace);
      },
    );
    _icySub = created.icyMetadataStream.listen((metadata) {
      _onIcyMetadata?.call(metadata);
    });
    _indexSub = created.currentIndexStream.listen((index) {
      _onCurrentIndex?.call(index);
    });
    return created;
  }

  void _clearOwnerCallbacks() {
    _activeOwnerId = null;
    _onOwnershipLost = null;
    _onPlayerState = null;
    _onPlaybackError = null;
    _onIcyMetadata = null;
    _onCurrentIndex = null;
    _onPosition = null;
    unawaited(_positionSub?.cancel());
    _positionSub = null;
  }

  Future<void> releaseOwner(String ownerId, {bool stopPlayer = true}) async {
    if (_activeOwnerId != ownerId) return;
    _clearOwnerCallbacks();
    if (stopPlayer) {
      try {
        await _player?.stop().timeout(const Duration(seconds: 6));
      } catch (_) {}
      try {
        await _player?.setVolume(1.0);
      } catch (_) {}
    }
  }

  Future<bool> loadAndPlay({
    required String ownerId,
    required AudioPlayer player,
    required AudioSource source,
    required bool Function() isCancelled,
    Duration loadTimeout = const Duration(seconds: 12),
    Duration verifyTimeout = const Duration(seconds: 7),
    bool preload = true,
    bool forcePreload = false,
    double volume = 1.0,
    bool retryOnceOnStall = true,
  }) async {
    final maxAttempts = retryOnceOnStall ? 2 : 1;
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      if (isCancelled() || !isOwner(ownerId)) return false;
      try {
        if (attempt > 0) {
          await player.stop();
        } else if (player.playing) {
          await player.pause();
        }
        if (isCancelled() || !isOwner(ownerId)) return false;
        try {
          await player.setVolume(volume);
        } catch (_) {}
        if (isCancelled() || !isOwner(ownerId)) return false;

        final effectivePreload =
            forcePreload || (preload && _coldAudioReady && attempt == 0);
        await player
            .setAudioSource(
              source,
              initialPosition: Duration.zero,
              preload: effectivePreload,
            )
            .timeout(loadTimeout);
        if (isCancelled() || !isOwner(ownerId)) return false;

        final playVerifyTimeout = effectivePreload
            ? (attempt == 0 && retryOnceOnStall
                ? const Duration(milliseconds: 4500)
                : verifyTimeout)
            : (loadTimeout > verifyTimeout ? loadTimeout : verifyTimeout);

        final started = await startAndVerifyPlaying(
          ownerId: ownerId,
          player: player,
          isCancelled: isCancelled,
          timeout: playVerifyTimeout,
        );
        if (started) return true;
        if (isCancelled() || !isOwner(ownerId)) return false;
        if (attempt + 1 < maxAttempts) {
          try {
            await player.stop();
          } catch (_) {}
        }
      } on TimeoutException {
        if (isCancelled() || !isOwner(ownerId)) return false;
        if (attempt + 1 >= maxAttempts) rethrow;
        try {
          await player.stop();
        } catch (_) {}
      }
    }
    return false;
  }

  Future<bool> startAndVerifyPlaying({
    required String ownerId,
    required AudioPlayer player,
    required bool Function() isCancelled,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (isCancelled() || !isOwner(ownerId)) return false;

    final startPosition = player.position;
    if (player.processingState == ProcessingState.completed) {
      _coldAudioReady = true;
      return true;
    }

    if (!(player.playing && player.processingState == ProcessingState.ready)) {
      final completer = Completer<void>();
      late final StreamSubscription<PlayerState> sub;
      late final StreamSubscription<PlaybackEvent> errSub;

      sub = player.playerStateStream.listen((state) {
        if (completer.isCompleted) return;
        if (isCancelled() || !isOwner(ownerId)) {
          completer.complete();
          return;
        }
        if ((state.playing &&
                state.processingState == ProcessingState.ready) ||
            state.processingState == ProcessingState.completed) {
          completer.complete();
        }
      });

      errSub = player.playbackEventStream.listen(
        (_) {},
        onError: (Object err, StackTrace st) {
          if (!completer.isCompleted) {
            completer.completeError(err, st);
          }
        },
      );

      try {
        unawaited(
          player.play().catchError((Object err, StackTrace st) {
            if (!completer.isCompleted) {
              completer.completeError(err, st);
            }
          }),
        );
        await completer.future.timeout(timeout);
      } finally {
        await sub.cancel();
        await errSub.cancel();
      }
    } else {
      unawaited(player.play().catchError((_) {}));
    }

    if (isCancelled() || !isOwner(ownerId)) return false;
    if (player.processingState == ProcessingState.completed) {
      _coldAudioReady = true;
      return true;
    }

    final advanced = await _waitForAudioProgression(
      ownerId: ownerId,
      player: player,
      startPosition: startPosition,
      isCancelled: isCancelled,
    );
    if (advanced) {
      _coldAudioReady = true;
    }
    return advanced;
  }

  Future<bool> _waitForAudioProgression({
    required String ownerId,
    required AudioPlayer player,
    required Duration startPosition,
    required bool Function() isCancelled,
  }) async {
    final target = startPosition + const Duration(milliseconds: 20);
    if (player.position >= target ||
        player.processingState == ProcessingState.completed) {
      return !isCancelled() && isOwner(ownerId);
    }

    final completer = Completer<bool>();
    late final StreamSubscription<Duration> posSub;
    late final StreamSubscription<PlayerState> stateSub;

    void finish(bool value) {
      if (!completer.isCompleted) {
        completer.complete(value);
      }
    }

    posSub = player.positionStream.listen((pos) {
      if (isCancelled() || !isOwner(ownerId)) {
        finish(false);
        return;
      }
      if (pos >= target) {
        finish(true);
      }
    });

    stateSub = player.playerStateStream.listen((state) {
      if (isCancelled() || !isOwner(ownerId)) {
        finish(false);
        return;
      }
      if (state.processingState == ProcessingState.completed) {
        finish(true);
      } else if (!state.playing &&
          state.processingState == ProcessingState.ready) {
        finish(false);
      }
    });

    try {
      return await completer.future.timeout(
        const Duration(milliseconds: 2200),
        onTimeout: () =>
            !isCancelled() &&
            isOwner(ownerId) &&
            player.playing &&
            (player.processingState == ProcessingState.ready ||
                player.processingState == ProcessingState.completed),
      );
    } finally {
      await posSub.cancel();
      await stateSub.cancel();
    }
  }

  Future<void> dispose() async {
    _clearOwnerCallbacks();
    _coldAudioReady = false;
    await _stateSub?.cancel();
    _stateSub = null;
    await _eventSub?.cancel();
    _eventSub = null;
    await _icySub?.cancel();
    _icySub = null;
    await _indexSub?.cancel();
    _indexSub = null;
    await _positionSub?.cancel();
    _positionSub = null;
    await _player?.dispose();
    _player = null;
  }
}
