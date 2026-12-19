import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class GardenRealmPackEntry {
  final int realm;
  final String file;
  final String titleAr;
  final bool isNight;
  final bool isSunset;
  final double palaceX;
  final double palaceY;
  final double riverX;
  final String spriteStyle;

  const GardenRealmPackEntry({
    required this.realm,
    required this.file,
    required this.titleAr,
    required this.isNight,
    required this.isSunset,
    required this.palaceX,
    required this.palaceY,
    required this.riverX,
    required this.spriteStyle,
  });

  bool get isRoyalSprites => spriteStyle == 'royal';
  bool get isBlendSprites => spriteStyle == 'blend';
  bool get usesRoyalStructures => isRoyalSprites || isBlendSprites;

  static double _parseClamped(
    dynamic raw,
    double fallback,
    double min,
    double max,
  ) {
    if (raw is num) {
      return raw.toDouble().clamp(min, max).toDouble();
    }
    if (raw is String) {
      final parsed = double.tryParse(raw.trim());
      if (parsed != null) {
        return parsed.clamp(min, max).toDouble();
      }
    }
    return fallback;
  }

  static bool _isSafeRelativePath(String path) {
    if (path.isEmpty || path.startsWith('/') || path.startsWith('\\')) {
      return false;
    }
    if (path.contains('..') || path.contains(':')) {
      return false;
    }
    return true;
  }

  factory GardenRealmPackEntry.fromMap(Map<String, dynamic> map) {
    final realmRaw = map['realm'];
    final realm = realmRaw is num
        ? realmRaw.toInt()
        : (int.tryParse(realmRaw?.toString() ?? '') ?? 0);
    final rawFile = map['file']?.toString().trim() ?? '';
    final rawStyle = map['spriteStyle']?.toString().trim().toLowerCase() ?? '';
    final spriteStyle = switch (rawStyle) {
      'royal' => 'royal',
      'blend' => 'blend',
      _ => 'classic',
    };
    return GardenRealmPackEntry(
      realm: realm,
      file: _isSafeRelativePath(rawFile) ? rawFile : '',
      titleAr: map['titleAr']?.toString().trim() ?? '',
      isNight: map['isNight'] == true,
      isSunset: map['isSunset'] == true,
      palaceX: _parseClamped(map['palaceX'], 0.50, 0.22, 0.78),
      palaceY: _parseClamped(map['palaceY'], 0.49, 0.42, 0.56),
      riverX: _parseClamped(map['riverX'], 0.50, 0.22, 0.78),
      spriteStyle: spriteStyle,
    );
  }
}

class GardenThemePackService {
  GardenThemePackService._();
  static final GardenThemePackService instance = GardenThemePackService._();

  static const String fallbackAsset =
      'assets/images/garden/r20/bg_r20_sapphire.webp';
  static const String _defaultBaseUrl =
      'https://kqjqqaqucsbwvlaourqy.supabase.co/storage/v1/object/public/garden-packs/';
  static const String _manifestFileName = 'manifest.json';
  static const String _manifestUrl = '$_defaultBaseUrl$_manifestFileName';
  static const Duration _manifestCooldown = Duration(minutes: 30);
  static const Duration _realmFailureCooldown = Duration(minutes: 5);
  static const Duration _requestTimeout = Duration(seconds: 12);
  static const int _minValidImageBytes = 1024;
  static const int _maxConcurrentDownloads = 2;

  final ValueNotifier<int> packVersionNotifier = ValueNotifier<int>(0);

  Directory? _packDir;
  String _baseUrl = _defaultBaseUrl;
  Map<int, GardenRealmPackEntry> _entries = <int, GardenRealmPackEntry>{};
  final Set<int> _cachedRealms = <int>{};
  final Set<int> _inFlightRealms = <int>{};
  final Map<int, DateTime> _failedRealmAt = <int, DateTime>{};
  bool _initialized = false;
  Future<void>? _initFuture;
  bool _isFetchingManifest = false;
  DateTime? _lastManifestFetchAt;
  bool _pendingNotify = false;

  Future<void> initLocal() {
    if (_initialized) return Future<void>.value();
    final ongoing = _initFuture;
    if (ongoing != null) return ongoing;
    final future = _doInitLocal();
    _initFuture = future;
    return future;
  }

  Future<void> _doInitLocal() async {
    try {
      final supportDir = await getApplicationSupportDirectory();
      final packDir = Directory('${supportDir.path}/garden_packs');
      if (!await packDir.exists()) {
        await packDir.create(recursive: true);
      }
      _packDir = packDir;

      final manifestFile = File('${packDir.path}/$_manifestFileName');
      if (await manifestFile.exists()) {
        final raw = await manifestFile.readAsString();
        if (_applyManifestJson(raw)) {
          await _scanDiskCache();
          _bumpVersion();
        }
      }
    } catch (e) {
      debugPrint('GardenThemePackService initLocal failed: $e');
    } finally {
      _initialized = true;
      _initFuture = null;
    }
  }

  GardenRealmPackEntry? entryFor(int realmNumber) => _entries[realmNumber];

  String? titleForRealm(int realmNumber) {
    final title = _entries[realmNumber]?.titleAr.trim();
    if (title == null || title.isEmpty) return null;
    return title;
  }

  File? cachedBackgroundFileFor(int realmNumber) {
    final packDir = _packDir;
    if (packDir == null || !_cachedRealms.contains(realmNumber)) return null;
    final entry = _entries[realmNumber];
    if (entry == null || entry.file.isEmpty) return null;
    return File('${packDir.path}/${entry.file}');
  }

  void markRealmCacheInvalid(int realmNumber) {
    if (!_cachedRealms.remove(realmNumber)) return;
    _failedRealmAt.remove(realmNumber);
    final packDir = _packDir;
    final entry = _entries[realmNumber];
    if (packDir != null && entry != null && entry.file.isNotEmpty) {
      final file = File('${packDir.path}/${entry.file}');
      unawaited(
        file.exists().then((exists) async {
          if (exists) await file.delete();
        }).catchError((_) {}),
      );
    }
    _scheduleBumpVersion();
  }

  Future<void> refreshManifestIfNeeded({bool force = false}) async {
    await initLocal();
    final packDir = _packDir;
    if (packDir == null || _isFetchingManifest) return;
    final now = DateTime.now();
    if (!force &&
        _lastManifestFetchAt != null &&
        now.difference(_lastManifestFetchAt!) < _manifestCooldown) {
      return;
    }

    _isFetchingManifest = true;
    try {
      final response = await http
          .get(Uri.parse(_manifestUrl))
          .timeout(_requestTimeout);
      if (response.statusCode != 200) return;
      final body = utf8.decode(response.bodyBytes);
      if (!_applyManifestJson(body)) return;
      _lastManifestFetchAt = DateTime.now();
      await _writeFileAtomically(
        File('${packDir.path}/$_manifestFileName'),
        response.bodyBytes,
      );
      await _scanDiskCache();
      _bumpVersion();
    } catch (_) {
    } finally {
      _isFetchingManifest = false;
    }
  }

  Future<void> syncForUnlockedRealms(
    int unlockedCount, {
    bool forceManifest = false,
  }) async {
    await initLocal();
    await refreshManifestIfNeeded(force: forceManifest);
    if (_entries.isEmpty) return;

    final currentRealm = unlockedCount.clamp(1, 1000);
    final prefetchRealm = (currentRealm + 1).clamp(1, 1000);
    final orderedRealms = <int>[
      currentRealm,
      if (prefetchRealm != currentRealm) prefetchRealm,
      for (int r = currentRealm - 1; r >= 1; r--) r,
    ];
    final now = DateTime.now();
    final queue = <GardenRealmPackEntry>[];
    for (final r in orderedRealms) {
      final entry = _entries[r];
      if (entry == null || entry.file.isEmpty) continue;
      if (_cachedRealms.contains(r) || _inFlightRealms.contains(r)) continue;
      final failedAt = _failedRealmAt[r];
      if (failedAt != null && now.difference(failedAt) < _realmFailureCooldown) {
        continue;
      }
      queue.add(entry);
    }
    if (queue.isEmpty) return;

    var cursor = 0;
    Future<void> worker() async {
      while (cursor < queue.length) {
        final entry = queue[cursor++];
        await _downloadRealm(entry);
      }
    }

    final workerCount = queue.length < _maxConcurrentDownloads
        ? queue.length
        : _maxConcurrentDownloads;
    await Future.wait(List.generate(workerCount, (_) => worker()));
  }

  Future<void> ensureRealmDownloaded(int realmNumber) async {
    if (realmNumber <= 0) return;
    await initLocal();
    if (_cachedRealms.contains(realmNumber) ||
        _inFlightRealms.contains(realmNumber)) {
      return;
    }
    if (!_entries.containsKey(realmNumber)) {
      await refreshManifestIfNeeded();
    }
    final entry = _entries[realmNumber];
    if (entry == null || entry.file.isEmpty) return;
    final failedAt = _failedRealmAt[realmNumber];
    if (failedAt != null &&
        DateTime.now().difference(failedAt) < _realmFailureCooldown) {
      return;
    }
    await _downloadRealm(entry);
  }

  Future<void> _downloadRealm(GardenRealmPackEntry entry) async {
    final packDir = _packDir;
    if (packDir == null ||
        entry.file.isEmpty ||
        _cachedRealms.contains(entry.realm) ||
        _inFlightRealms.contains(entry.realm)) {
      return;
    }

    _inFlightRealms.add(entry.realm);
    try {
      final base = _baseUrl.endsWith('/') ? _baseUrl : '$_baseUrl/';
      final uri = Uri.parse('$base${entry.file}');
      if (uri.scheme != 'https') return;
      final response = await http.get(uri).timeout(_requestTimeout);
      if (response.statusCode != 200) {
        _failedRealmAt[entry.realm] = DateTime.now();
        return;
      }
      final bytes = response.bodyBytes;
      if (!_isValidWebp(bytes)) {
        _failedRealmAt[entry.realm] = DateTime.now();
        return;
      }
      final target = File('${packDir.path}/${entry.file}');
      await _writeFileAtomically(target, bytes);
      _cachedRealms.add(entry.realm);
      _failedRealmAt.remove(entry.realm);
      _bumpVersion();
    } catch (_) {
      _failedRealmAt[entry.realm] = DateTime.now();
    } finally {
      _inFlightRealms.remove(entry.realm);
    }
  }

  bool _applyManifestJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      final map = Map<String, dynamic>.from(decoded);
      final rawBase = map['baseUrl']?.toString().trim() ?? '';
      if (rawBase.startsWith('https://')) {
        _baseUrl = rawBase.endsWith('/') ? rawBase : '$rawBase/';
      }
      final rawRealms = map['realms'];
      if (rawRealms is! Map) return false;
      final parsed = <int, GardenRealmPackEntry>{};
      for (final rawVal in rawRealms.values) {
        if (rawVal is! Map) continue;
        final entry = GardenRealmPackEntry.fromMap(
          Map<String, dynamic>.from(rawVal),
        );
        if (entry.realm > 0 && entry.file.isNotEmpty) {
          parsed[entry.realm] = entry;
        }
      }
      if (parsed.isEmpty) return false;
      _entries = parsed;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _scanDiskCache() async {
    final packDir = _packDir;
    if (packDir == null) return;
    final nextCached = <int>{};
    for (final entry in _entries.values) {
      if (entry.file.isEmpty) continue;
      final file = File('${packDir.path}/${entry.file}');
      if (await file.exists()) {
        final len = await file.length();
        if (len > _minValidImageBytes) {
          nextCached.add(entry.realm);
        }
      }
    }
    _cachedRealms
      ..clear()
      ..addAll(nextCached);
  }

  bool _isValidWebp(List<int> bytes) {
    if (bytes.length <= _minValidImageBytes) return false;
    return bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50;
  }

  Future<void> _writeFileAtomically(File target, List<int> bytes) async {
    final parent = target.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    await tmp.rename(target.path);
  }

  void _bumpVersion() {
    packVersionNotifier.value = packVersionNotifier.value + 1;
  }

  void _scheduleBumpVersion() {
    if (_pendingNotify) return;
    _pendingNotify = true;
    scheduleMicrotask(() {
      _pendingNotify = false;
      _bumpVersion();
    });
  }
}
