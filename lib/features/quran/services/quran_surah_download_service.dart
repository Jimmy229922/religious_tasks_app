import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';
import 'package:religious_tasks_app/features/quran/models/quran_reciter.dart';
import 'package:religious_tasks_app/features/quran/services/quran_audio_service.dart';

enum QuranSurahDownloadStatus {
  notDownloaded,
  queued,
  downloading,
  paused,
  completed,
  error,
}

class QuranSurahDownloadRecord {
  final String reciterId;
  final int surahNumber;
  final QuranSurahDownloadStatus status;
  final int completedAyahs;
  final int totalAyahs;
  final int downloadedBytes;
  final double currentAyahProgress;
  final String? errorMessage;
  final DateTime updatedAt;

  const QuranSurahDownloadRecord({
    required this.reciterId,
    required this.surahNumber,
    required this.status,
    required this.completedAyahs,
    required this.totalAyahs,
    required this.downloadedBytes,
    this.currentAyahProgress = 0.0,
    this.errorMessage,
    required this.updatedAt,
  });

  factory QuranSurahDownloadRecord.empty({
    required String reciterId,
    required int surahNumber,
    required int totalAyahs,
  }) {
    return QuranSurahDownloadRecord(
      reciterId: reciterId,
      surahNumber: surahNumber,
      status: QuranSurahDownloadStatus.notDownloaded,
      completedAyahs: 0,
      totalAyahs: totalAyahs,
      downloadedBytes: 0,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  double get progress {
    if (totalAyahs <= 0) return 0.0;
    if (status == QuranSurahDownloadStatus.completed) return 1.0;
    final partial = status == QuranSurahDownloadStatus.downloading
        ? currentAyahProgress.clamp(0.0, 0.99)
        : 0.0;
    return ((completedAyahs + partial) / totalAyahs).clamp(0.0, 1.0);
  }

  int get percent {
    if (status == QuranSurahDownloadStatus.completed) return 100;
    return (progress * 100).floor().clamp(0, 99);
  }

  bool get isCompleted => status == QuranSurahDownloadStatus.completed;

  bool get isActive =>
      status == QuranSurahDownloadStatus.downloading ||
      status == QuranSurahDownloadStatus.queued;

  bool get canResume =>
      (status == QuranSurahDownloadStatus.paused ||
          status == QuranSurahDownloadStatus.error) &&
      completedAyahs < totalAyahs;

  QuranSurahDownloadRecord copyWith({
    QuranSurahDownloadStatus? status,
    int? completedAyahs,
    int? totalAyahs,
    int? downloadedBytes,
    double? currentAyahProgress,
    String? errorMessage,
    bool clearError = false,
    DateTime? updatedAt,
  }) {
    return QuranSurahDownloadRecord(
      reciterId: reciterId,
      surahNumber: surahNumber,
      status: status ?? this.status,
      completedAyahs: completedAyahs ?? this.completedAyahs,
      totalAyahs: totalAyahs ?? this.totalAyahs,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      currentAyahProgress: currentAyahProgress ?? this.currentAyahProgress,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'reciterId': reciterId,
        'surahNumber': surahNumber,
        'status': status.name,
        'completedAyahs': completedAyahs,
        'totalAyahs': totalAyahs,
        'downloadedBytes': downloadedBytes,
        'errorMessage': errorMessage,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory QuranSurahDownloadRecord.fromJson(Map<String, dynamic> json) {
    final rawStatus = json['status']?.toString();
    var parsedStatus = QuranSurahDownloadStatus.values.firstWhere(
      (s) => s.name == rawStatus,
      orElse: () => QuranSurahDownloadStatus.notDownloaded,
    );
    if (parsedStatus == QuranSurahDownloadStatus.downloading ||
        parsedStatus == QuranSurahDownloadStatus.queued) {
      parsedStatus = QuranSurahDownloadStatus.paused;
    }
    return QuranSurahDownloadRecord(
      reciterId: json['reciterId']?.toString() ?? QuranReciters.all.first.id,
      surahNumber: (json['surahNumber'] as num?)?.toInt() ?? 1,
      status: parsedStatus,
      completedAyahs: (json['completedAyahs'] as num?)?.toInt() ?? 0,
      totalAyahs: (json['totalAyahs'] as num?)?.toInt() ?? 1,
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
      errorMessage: json['errorMessage']?.toString(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}

class _DownloadRequest {
  final QuranReciter reciter;
  final int surahNumber;

  const _DownloadRequest({
    required this.reciter,
    required this.surahNumber,
  });

  String get key => '${reciter.id}_$surahNumber';
}

enum _ControlStopReason {
  none,
  paused,
  cancelled,
}

class QuranSurahDownloadService {
  QuranSurahDownloadService._() {
    selectedReciterIdNotifier = ValueNotifier<String>(
      QuranAudioService.instance.currentReciter.id,
    );
  }

  static final QuranSurahDownloadService instance =
      QuranSurahDownloadService._();
  factory QuranSurahDownloadService() => instance;

  static const String _rootFolderName = 'quran_offline_audio';
  static const String _indexFileName = 'index.json';
  static const int _minValidMp3Bytes = 1024;
  static const Duration _requestTimeout = Duration(seconds: 25);

  final ValueNotifier<Map<String, QuranSurahDownloadRecord>> recordsNotifier =
      ValueNotifier<Map<String, QuranSurahDownloadRecord>>(
    const <String, QuranSurahDownloadRecord>{},
  );
  final ValueNotifier<String?> activeKeyNotifier = ValueNotifier<String?>(null);
  late final ValueNotifier<String> selectedReciterIdNotifier;

  Directory? _rootDir;
  Future<void>? _initFuture;
  bool _initialized = false;
  bool _isRunning = false;

  final List<_DownloadRequest> _queue = <_DownloadRequest>[];
  String? _activeKey;
  _ControlStopReason _stopReason = _ControlStopReason.none;
  http.Client? _activeClient;
  DateTime _lastUiEmitAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _persistDebounceTimer;
  bool _persistInFlight = false;
  bool _persistAgain = false;

  static String keyFor(String reciterId, int surahNumber) =>
      '${reciterId}_$surahNumber';

  QuranReciter get selectedReciter =>
      QuranReciters.byId(selectedReciterIdNotifier.value);

  QuranSurahDownloadRecord? get activeOrPausedRecord {
    final activeKey = activeKeyNotifier.value;
    if (activeKey != null) {
      return recordsNotifier.value[activeKey];
    }
    QuranSurahDownloadRecord? candidate;
    for (final rec in recordsNotifier.value.values) {
      if (rec.isActive || rec.canResume) {
        if (candidate == null || rec.updatedAt.isAfter(candidate.updatedAt)) {
          candidate = rec;
        }
      }
    }
    return candidate;
  }

  QuranSurahDownloadRecord? get activeRunningRecord {
    final activeKey = activeKeyNotifier.value;
    if (activeKey == null) return null;
    return recordsNotifier.value[activeKey];
  }

  Future<void> ensureInitialized() {
    if (_initialized) return Future<void>.value();
    return _initFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
    try {
      final root = await _ensureRootDir();
      if (root == null) return;

      final loaded = <String, QuranSurahDownloadRecord>{};
      final indexFile = File('${root.path}${Platform.pathSeparator}$_indexFileName');
      if (await indexFile.exists()) {
        try {
          final raw = await indexFile.readAsString();
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            for (final entry in decoded.entries) {
              if (entry.value is Map<String, dynamic>) {
                final rec = QuranSurahDownloadRecord.fromJson(
                  entry.value as Map<String, dynamic>,
                );
                loaded[keyFor(rec.reciterId, rec.surahNumber)] = rec;
              }
            }
          }
        } catch (_) {}
      }

      await _reconcileDiskRecords(root, loaded);
      recordsNotifier.value = Map<String, QuranSurahDownloadRecord>.unmodifiable(
        loaded,
      );
      _initialized = true;
      await _persistIndexNow();
    } catch (_) {
      _initialized = true;
    }
  }

  Future<void> _reconcileDiskRecords(
    Directory root,
    Map<String, QuranSurahDownloadRecord> map,
  ) async {
    for (final key in map.keys.toList()) {
      final rec = map[key]!;
      final dir = await _surahDir(rec.reciterId, rec.surahNumber, create: false);
      if (dir == null || !await dir.exists()) {
        map.remove(key);
        continue;
      }
      final scanned = await _scanSurahDirectory(
        dir,
        rec.reciterId,
        rec.surahNumber,
      );
      if (scanned.completedAyahs == 0 && scanned.totalBytes == 0) {
        map.remove(key);
        continue;
      }
      final status = scanned.completedAyahs >= scanned.totalAyahs
          ? QuranSurahDownloadStatus.completed
          : (rec.status == QuranSurahDownloadStatus.error
              ? QuranSurahDownloadStatus.error
              : QuranSurahDownloadStatus.paused);
      map[key] = rec.copyWith(
        status: status,
        completedAyahs: scanned.completedAyahs,
        totalAyahs: scanned.totalAyahs,
        downloadedBytes: scanned.totalBytes,
        currentAyahProgress: 0.0,
      );
    }

    try {
      await for (final reciterEntity in root.list(followLinks: false)) {
        if (reciterEntity is! Directory) continue;
        final reciterId = reciterEntity.path.split(Platform.pathSeparator).last;
        final isKnownReciter = QuranReciters.all.any((r) => r.id == reciterId);
        if (!isKnownReciter) continue;

        await for (final surahEntity
            in reciterEntity.list(followLinks: false)) {
          if (surahEntity is! Directory) continue;
          final surahFolder =
              surahEntity.path.split(Platform.pathSeparator).last;
          final surahNumber = int.tryParse(surahFolder);
          if (surahNumber == null || surahNumber < 1 || surahNumber > 114) {
            continue;
          }
          final key = keyFor(reciterId, surahNumber);
          if (map.containsKey(key)) continue;

          final scanned = await _scanSurahDirectory(
            surahEntity,
            reciterId,
            surahNumber,
          );
          if (scanned.completedAyahs == 0 && scanned.totalBytes == 0) {
            continue;
          }
          DateTime updatedAt = DateTime.now();
          try {
            updatedAt = (await surahEntity.stat()).modified;
          } catch (_) {}

          map[key] = QuranSurahDownloadRecord(
            reciterId: reciterId,
            surahNumber: surahNumber,
            status: scanned.completedAyahs >= scanned.totalAyahs
                ? QuranSurahDownloadStatus.completed
                : QuranSurahDownloadStatus.paused,
            completedAyahs: scanned.completedAyahs,
            totalAyahs: scanned.totalAyahs,
            downloadedBytes: scanned.totalBytes,
            currentAyahProgress: 0.0,
            updatedAt: updatedAt,
          );
        }
      }
    } catch (_) {}
  }

  Future<Directory?> _ensureRootDir() async {
    if (_rootDir != null) return _rootDir;
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final root = Directory('${docsDir.path}${Platform.pathSeparator}$_rootFolderName');
      if (!await root.exists()) {
        await root.create(recursive: true);
      }
      _rootDir = root;
      return root;
    } catch (_) {
      return null;
    }
  }

  Future<Directory?> _surahDir(
    String reciterId,
    int surahNumber, {
    bool create = true,
  }) async {
    final root = await _ensureRootDir();
    if (root == null) return null;
    final s = surahNumber.toString().padLeft(3, '0');
    final dir = Directory(
      '${root.path}${Platform.pathSeparator}$reciterId${Platform.pathSeparator}$s',
    );
    if (create && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  File _ayahFileInDir(Directory surahDir, int surahNumber, int ayahNumber) {
    final s = surahNumber.toString().padLeft(3, '0');
    final a = ayahNumber.toString().padLeft(3, '0');
    return File('${surahDir.path}${Platform.pathSeparator}$s$a.mp3');
  }

  Future<File?> offlineAyahFile(
    String reciterId,
    int surahNumber,
    int ayahNumber,
  ) async {
    try {
      final dir = await _surahDir(reciterId, surahNumber, create: false);
      if (dir == null) return null;
      final file = _ayahFileInDir(dir, surahNumber, ayahNumber);
      if (await file.exists() && await file.length() > _minValidMp3Bytes) {
        return file;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  QuranSurahDownloadRecord recordFor(String reciterId, int surahNumber) {
    final key = keyFor(reciterId, surahNumber);
    final existing = recordsNotifier.value[key];
    if (existing != null) return existing;
    return QuranSurahDownloadRecord.empty(
      reciterId: reciterId,
      surahNumber: surahNumber,
      totalAyahs: _surahInfo(surahNumber).ayahCount,
    );
  }

  int completedSurahsCountForReciter(String reciterId) {
    int count = 0;
    for (final rec in recordsNotifier.value.values) {
      if (rec.reciterId == reciterId && rec.isCompleted) {
        count++;
      }
    }
    return count;
  }

  int totalBytesForReciter(String reciterId) {
    int bytes = 0;
    for (final rec in recordsNotifier.value.values) {
      if (rec.reciterId == reciterId) {
        bytes += rec.downloadedBytes;
      }
    }
    return bytes;
  }

  int totalBytesAllReciters() {
    int bytes = 0;
    for (final rec in recordsNotifier.value.values) {
      bytes += rec.downloadedBytes;
    }
    return bytes;
  }

  void selectReciter(QuranReciter reciter) {
    if (selectedReciterIdNotifier.value == reciter.id) return;
    selectedReciterIdNotifier.value = reciter.id;
  }

  Future<void> startOrResumeDownload({
    required QuranReciter reciter,
    required int surahNumber,
  }) async {
    await ensureInitialized();
    final key = keyFor(reciter.id, surahNumber);
    final current = recordFor(reciter.id, surahNumber);
    if (current.isCompleted) return;
    if (_activeKey == key) return;
    if (_queue.any((q) => q.key == key)) return;

    final dir = await _surahDir(reciter.id, surahNumber, create: true);
    if (dir == null) return;
    final scanned = await _scanSurahDirectory(dir, reciter.id, surahNumber);
    if (scanned.completedAyahs >= scanned.totalAyahs) {
      _putRecord(
        QuranSurahDownloadRecord(
          reciterId: reciter.id,
          surahNumber: surahNumber,
          status: QuranSurahDownloadStatus.completed,
          completedAyahs: scanned.totalAyahs,
          totalAyahs: scanned.totalAyahs,
          downloadedBytes: scanned.totalBytes,
          updatedAt: DateTime.now(),
        ),
        persistNow: true,
      );
      return;
    }

    _queue.add(_DownloadRequest(reciter: reciter, surahNumber: surahNumber));
    _putRecord(
      QuranSurahDownloadRecord(
        reciterId: reciter.id,
        surahNumber: surahNumber,
        status: _isRunning
            ? QuranSurahDownloadStatus.queued
            : QuranSurahDownloadStatus.downloading,
        completedAyahs: scanned.completedAyahs,
        totalAyahs: scanned.totalAyahs,
        downloadedBytes: scanned.totalBytes,
        updatedAt: DateTime.now(),
      ),
      persistNow: true,
    );

    if (!_isRunning) {
      unawaited(_processQueue());
    }
  }

  Future<void> pauseDownload(String reciterId, int surahNumber) async {
    final key = keyFor(reciterId, surahNumber);
    if (_activeKey == key) {
      _stopReason = _ControlStopReason.paused;
      final rec = recordsNotifier.value[key];
      if (rec != null) {
        _putRecord(
          rec.copyWith(
            status: QuranSurahDownloadStatus.paused,
            currentAyahProgress: 0.0,
            clearError: true,
            updatedAt: DateTime.now(),
          ),
          persistNow: true,
        );
      }
      _abortActiveHttpClient();
      return;
    }
    final removedIdx = _queue.indexWhere((q) => q.key == key);
    if (removedIdx != -1) {
      _queue.removeAt(removedIdx);
      final rec = recordsNotifier.value[key];
      if (rec != null) {
        _putRecord(
          rec.copyWith(
            status: QuranSurahDownloadStatus.paused,
            currentAyahProgress: 0.0,
            clearError: true,
            updatedAt: DateTime.now(),
          ),
          persistNow: true,
        );
      }
    }
  }

  Future<void> cancelAndDeleteDownload(String reciterId, int surahNumber) async {
    final key = keyFor(reciterId, surahNumber);
    _queue.removeWhere((q) => q.key == key);
    if (_activeKey == key) {
      _stopReason = _ControlStopReason.cancelled;
      _abortActiveHttpClient();
      while (_activeKey == key) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    }
    await _deleteSurahDirectory(reciterId, surahNumber);
    _removeRecord(key, persistNow: true);
  }

  Future<void> deleteSurah(String reciterId, int surahNumber) =>
      cancelAndDeleteDownload(reciterId, surahNumber);

  Future<void> deleteAllForReciter(String reciterId) async {
    await ensureInitialized();
    final matching = recordsNotifier.value.values
        .where((r) => r.reciterId == reciterId)
        .map((r) => r.surahNumber)
        .toList(growable: false);
    for (final surahNumber in matching) {
      await cancelAndDeleteDownload(reciterId, surahNumber);
    }
  }

  Future<void> switchReciterAndRestart({
    required String oldReciterId,
    required int surahNumber,
    required QuranReciter newReciter,
  }) async {
    await cancelAndDeleteDownload(oldReciterId, surahNumber);
    selectedReciterIdNotifier.value = newReciter.id;
    await QuranAudioService.instance.setReciter(newReciter);
    await startOrResumeDownload(
      reciter: newReciter,
      surahNumber: surahNumber,
    );
  }

  void _abortActiveHttpClient() {
    try {
      _activeClient?.close();
    } catch (_) {}
    _activeClient = null;
  }

  Future<void> _processQueue() async {
    if (_isRunning) return;
    _isRunning = true;
    try {
      while (_queue.isNotEmpty) {
        final request = _queue.removeAt(0);
        _activeKey = request.key;
        activeKeyNotifier.value = request.key;
        _stopReason = _ControlStopReason.none;

        await _runSingleSurahDownload(request);

        _activeClient = null;
        _activeKey = null;
        activeKeyNotifier.value = null;
      }
    } finally {
      _isRunning = false;
      _activeKey = null;
      activeKeyNotifier.value = null;
      _stopReason = _ControlStopReason.none;
    }
  }

  Future<void> _runSingleSurahDownload(_DownloadRequest request) async {
    final surahInfo = _surahInfo(request.surahNumber);
    final totalAyahs = surahInfo.ayahCount;
    final dir = await _surahDir(
      request.reciter.id,
      request.surahNumber,
      create: true,
    );
    if (dir == null) {
      _putRecord(
        QuranSurahDownloadRecord(
          reciterId: request.reciter.id,
          surahNumber: request.surahNumber,
          status: QuranSurahDownloadStatus.error,
          completedAyahs: 0,
          totalAyahs: totalAyahs,
          downloadedBytes: 0,
          errorMessage: 'تعذر الوصول إلى مساحة التخزين',
          updatedAt: DateTime.now(),
        ),
        persistNow: true,
      );
      return;
    }

    var scan = await _scanSurahDirectory(
      dir,
      request.reciter.id,
      request.surahNumber,
    );
    int completedCount = scan.completedAyahs;
    int completedMp3Bytes = scan.completedBytes;
    int totalBytes = scan.totalBytes;

    _putRecord(
      QuranSurahDownloadRecord(
        reciterId: request.reciter.id,
        surahNumber: request.surahNumber,
        status: QuranSurahDownloadStatus.downloading,
        completedAyahs: completedCount,
        totalAyahs: totalAyahs,
        downloadedBytes: totalBytes,
        currentAyahProgress: 0.0,
        updatedAt: DateTime.now(),
      ),
    );

    for (int ayah = 1; ayah <= totalAyahs; ayah++) {
      if (_stopReason != _ControlStopReason.none) break;

      final targetFile = _ayahFileInDir(dir, request.surahNumber, ayah);
      if (await targetFile.exists() &&
          await targetFile.length() > _minValidMp3Bytes) {
        continue;
      }

      final url = request.reciter.buildAyahUrl(request.surahNumber, ayah);
      final downloaded = await _downloadAyahWithRetries(
        url: url,
        targetFile: targetFile,
        onBytesProgress: (ayahProgress, currentAyahBytes) {
          totalBytes = completedMp3Bytes + currentAyahBytes;
          _emitDownloadingThrottled(
            reciterId: request.reciter.id,
            surahNumber: request.surahNumber,
            completedAyahs: completedCount,
            totalAyahs: totalAyahs,
            downloadedBytes: totalBytes,
            currentAyahProgress: ayahProgress,
          );
        },
      );

      if (_stopReason == _ControlStopReason.cancelled) {
        return;
      }

      if (_stopReason == _ControlStopReason.paused) {
        final latestScan = await _scanSurahDirectory(
          dir,
          request.reciter.id,
          request.surahNumber,
        );
        _putRecord(
          QuranSurahDownloadRecord(
            reciterId: request.reciter.id,
            surahNumber: request.surahNumber,
            status: QuranSurahDownloadStatus.paused,
            completedAyahs: latestScan.completedAyahs,
            totalAyahs: totalAyahs,
            downloadedBytes: latestScan.totalBytes,
            currentAyahProgress: 0.0,
            updatedAt: DateTime.now(),
          ),
          persistNow: true,
        );
        return;
      }

      if (!downloaded) {
        final latestScan = await _scanSurahDirectory(
          dir,
          request.reciter.id,
          request.surahNumber,
        );
        _putRecord(
          QuranSurahDownloadRecord(
            reciterId: request.reciter.id,
            surahNumber: request.surahNumber,
            status: QuranSurahDownloadStatus.error,
            completedAyahs: latestScan.completedAyahs,
            totalAyahs: totalAyahs,
            downloadedBytes: latestScan.totalBytes,
            currentAyahProgress: 0.0,
            errorMessage:
                'انقطع الاتصال بالإنترنت — اضغط استكمال للمتابعة من الآية ${latestScan.completedAyahs + 1}',
            updatedAt: DateTime.now(),
          ),
          persistNow: true,
        );
        return;
      }

      completedCount++;
      completedMp3Bytes += await targetFile.length();
      totalBytes = completedMp3Bytes;
      _putRecord(
        QuranSurahDownloadRecord(
          reciterId: request.reciter.id,
          surahNumber: request.surahNumber,
          status: QuranSurahDownloadStatus.downloading,
          completedAyahs: completedCount,
          totalAyahs: totalAyahs,
          downloadedBytes: totalBytes,
          currentAyahProgress: 0.0,
          updatedAt: DateTime.now(),
        ),
      );
    }

    final finalScan = await _scanSurahDirectory(
      dir,
      request.reciter.id,
      request.surahNumber,
    );
    if (finalScan.completedAyahs >= totalAyahs) {
      _putRecord(
        QuranSurahDownloadRecord(
          reciterId: request.reciter.id,
          surahNumber: request.surahNumber,
          status: QuranSurahDownloadStatus.completed,
          completedAyahs: totalAyahs,
          totalAyahs: totalAyahs,
          downloadedBytes: finalScan.totalBytes,
          currentAyahProgress: 1.0,
          updatedAt: DateTime.now(),
        ),
        persistNow: true,
      );
    }
  }

  Future<bool> _downloadAyahWithRetries({
    required String url,
    required File targetFile,
    required void Function(double ayahProgress, int currentAyahBytes)
        onBytesProgress,
  }) async {
    const maxAttempts = 3;
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      if (_stopReason != _ControlStopReason.none) return false;
      final ok = await _downloadSingleAyahResumable(
        url: url,
        targetFile: targetFile,
        onBytesProgress: onBytesProgress,
      );
      if (ok) return true;
      if (_stopReason != _ControlStopReason.none) return false;
      if (attempt < maxAttempts) {
        await Future<void>.delayed(Duration(seconds: attempt));
      }
    }
    return false;
  }

  Future<bool> _downloadSingleAyahResumable({
    required String url,
    required File targetFile,
    required void Function(double ayahProgress, int currentAyahBytes)
        onBytesProgress,
  }) async {
    final partFile = File('${targetFile.path}.part');
    final client = http.Client();
    _activeClient = client;

    try {
      int existingBytes = 0;
      if (await partFile.exists()) {
        existingBytes = await partFile.length();
      }

      final request = http.Request('GET', Uri.parse(url));
      if (existingBytes > 0) {
        request.headers['Range'] = 'bytes=$existingBytes-';
      }

      final streamed = await client.send(request).timeout(_requestTimeout);
      if (_stopReason != _ControlStopReason.none) return false;

      if (streamed.statusCode == 416) {
        if (await partFile.exists()) {
          await partFile.delete();
        }
        onBytesProgress(0.0, 0);
        return false;
      }

      final bool isPartialResume =
          existingBytes > 0 && streamed.statusCode == 206;
      if (!isPartialResume && streamed.statusCode != 200) {
        return false;
      }

      final int baselineBytes = isPartialResume ? existingBytes : 0;
      final contentLength = streamed.contentLength ?? 0;
      final totalExpected =
          contentLength > 0 ? baselineBytes + contentLength : 0;
      int receivedForAyah = baselineBytes;

      final sink = partFile.openWrite(
        mode: isPartialResume ? FileMode.append : FileMode.write,
      );
      try {
        await for (final chunk in streamed.stream.timeout(_requestTimeout)) {
          if (_stopReason != _ControlStopReason.none) {
            await sink.flush();
            return false;
          }
          sink.add(chunk);
          receivedForAyah += chunk.length;
          final progress = totalExpected > 0
              ? (receivedForAyah / totalExpected).clamp(0.0, 0.99)
              : 0.5;
          onBytesProgress(progress, receivedForAyah);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (!await partFile.exists() ||
          await partFile.length() <= _minValidMp3Bytes) {
        return false;
      }

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);
      return true;
    } catch (_) {
      return false;
    } finally {
      if (identical(_activeClient, client)) {
        _activeClient = null;
      }
      client.close();
    }
  }

  void _emitDownloadingThrottled({
    required String reciterId,
    required int surahNumber,
    required int completedAyahs,
    required int totalAyahs,
    required int downloadedBytes,
    required double currentAyahProgress,
  }) {
    final now = DateTime.now();
    if (now.difference(_lastUiEmitAt).inMilliseconds < 90) return;
    _lastUiEmitAt = now;

    _putRecord(
      QuranSurahDownloadRecord(
        reciterId: reciterId,
        surahNumber: surahNumber,
        status: QuranSurahDownloadStatus.downloading,
        completedAyahs: completedAyahs,
        totalAyahs: totalAyahs,
        downloadedBytes: downloadedBytes,
        currentAyahProgress: currentAyahProgress,
        updatedAt: now,
      ),
    );
  }

  Future<({
    int completedAyahs,
    int totalAyahs,
    int completedBytes,
    int totalBytes,
  })> _scanSurahDirectory(
    Directory dir,
    String reciterId,
    int surahNumber,
  ) async {
    final totalAyahs = _surahInfo(surahNumber).ayahCount;
    int completedAyahs = 0;
    int completedBytes = 0;
    int totalBytes = 0;

    try {
      if (!await dir.exists()) {
        return (
          completedAyahs: 0,
          totalAyahs: totalAyahs,
          completedBytes: 0,
          totalBytes: 0,
        );
      }

      final completedSet = <String>{};
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.path.split(Platform.pathSeparator).last;
        final size = await entity.length();
        if (name.endsWith('.mp3')) {
          if (size > _minValidMp3Bytes) {
            completedSet.add(name);
            completedBytes += size;
            totalBytes += size;
          }
        } else if (name.endsWith('.mp3.part')) {
          totalBytes += size;
        }
      }
      completedAyahs = completedSet.length.clamp(0, totalAyahs);
    } catch (_) {}

    return (
      completedAyahs: completedAyahs,
      totalAyahs: totalAyahs,
      completedBytes: completedBytes,
      totalBytes: totalBytes,
    );
  }

  Future<void> _deleteSurahDirectory(String reciterId, int surahNumber) async {
    try {
      final dir = await _surahDir(reciterId, surahNumber, create: false);
      if (dir != null && await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }

  void _putRecord(
    QuranSurahDownloadRecord record, {
    bool persistNow = false,
  }) {
    final next = Map<String, QuranSurahDownloadRecord>.from(
      recordsNotifier.value,
    );
    next[keyFor(record.reciterId, record.surahNumber)] = record;
    recordsNotifier.value = Map<String, QuranSurahDownloadRecord>.unmodifiable(
      next,
    );
    if (persistNow) {
      unawaited(_persistIndexNow());
    } else {
      _schedulePersist();
    }
  }

  void _removeRecord(String key, {bool persistNow = false}) {
    final next = Map<String, QuranSurahDownloadRecord>.from(
      recordsNotifier.value,
    );
    next.remove(key);
    recordsNotifier.value = Map<String, QuranSurahDownloadRecord>.unmodifiable(
      next,
    );
    if (persistNow) {
      unawaited(_persistIndexNow());
    } else {
      _schedulePersist();
    }
  }

  void _schedulePersist() {
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = Timer(
      const Duration(seconds: 1),
      () => unawaited(_persistIndexNow()),
    );
  }

  Future<void> _persistIndexNow() async {
    _persistDebounceTimer?.cancel();
    if (_persistInFlight) {
      _persistAgain = true;
      return;
    }
    _persistInFlight = true;
    try {
      do {
        _persistAgain = false;
        final root = await _ensureRootDir();
        if (root == null) return;
        final indexFile =
            File('${root.path}${Platform.pathSeparator}$_indexFileName');
        final tmpFile =
            File('${root.path}${Platform.pathSeparator}$_indexFileName.tmp');
        final payload = <String, dynamic>{};
        for (final entry in recordsNotifier.value.entries) {
          payload[entry.key] = entry.value.toJson();
        }
        await tmpFile.writeAsString(jsonEncode(payload), flush: true);
        await tmpFile.rename(indexFile.path);
      } while (_persistAgain);
    } catch (_) {
    } finally {
      _persistInFlight = false;
    }
  }

  static SurahInfo _surahInfo(int surahNumber) {
    for (final s in QuranData.surahs) {
      if (s.number == surahNumber) return s;
    }
    return QuranData.surahs.first;
  }

  static int estimateSurahBytes({
    required QuranReciter reciter,
    required int surahNumber,
  }) {
    final surah = _surahInfo(surahNumber);
    final startPage = QuranPageMapping.surahStartPage[surahNumber] ?? 1;
    final nextStartPage = surahNumber < 114
        ? (QuranPageMapping.surahStartPage[surahNumber + 1] ?? 605)
        : 605;

    final double effectivePages;
    if (surahNumber == 1) {
      effectivePages = 0.45;
    } else if (nextStartPage > startPage) {
      effectivePages = (nextStartPage - startPage).toDouble();
    } else {
      effectivePages = (surah.ayahCount / 16.0).clamp(0.15, 0.75);
    }

    final bytesPerSecond = (reciter.bitrateKbps * 1000) / 8.0;
    final estimated =
        (effectivePages * reciter.approxSecondsPerPage * bytesPerSecond).round();
    return estimated.clamp(30 * 1024, 500 * 1024 * 1024);
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '٠ ك.ب';
    if (bytes < 1024 * 1024) {
      final kb = (bytes / 1024).round().clamp(1, 1023);
      return '${QuranTextFormatter.toArabicDigits(kb.toString())} ك.ب';
    }
    final mb = bytes / (1024 * 1024);
    return '${QuranTextFormatter.toArabicDigits(mb.toStringAsFixed(1))} م.ب';
  }
}
