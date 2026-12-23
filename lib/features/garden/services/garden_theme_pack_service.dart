import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class GardenSpritePack {
  final String id;
  final int version;
  final Map<String, String> files;

  const GardenSpritePack({
    required this.id,
    required this.version,
    required this.files,
  });
}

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
  final String spritePack;
  final String riverSprite;
  final double riverTopY;
  final double riverWidthFactor;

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
    this.spritePack = '',
    this.riverSprite = '',
    this.riverTopY = 0.0,
    this.riverWidthFactor = 0.0,
  });

  bool get isRoyalSprites => spriteStyle == 'royal';
  bool get isBlendSprites => spriteStyle == 'blend';
  bool get isV3Sprites => spriteStyle == 'v3';
  bool get usesRoyalStructures => isRoyalSprites || isBlendSprites || isV3Sprites;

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

  static String _sanitizeId(dynamic raw) {
    final value = raw?.toString().trim().toLowerCase() ?? '';
    if (value.isEmpty) return '';
    final ok = RegExp(r'^[a-z0-9_-]+$').hasMatch(value);
    return ok ? value : '';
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
      'v3' => 'v3',
      _ => 'classic',
    };
    final riverTopRaw = map['riverTopY'];
    final riverWidthRaw = map['riverWidthFactor'];
    return GardenRealmPackEntry(
      realm: realm,
      file: _isSafeRelativePath(rawFile) ? rawFile : '',
      titleAr: map['titleAr']?.toString().trim() ?? '',
      isNight: map['isNight'] == true,
      isSunset: map['isSunset'] == true,
      palaceX: _parseClamped(map['palaceX'], 0.50, 0.22, 0.78),
      palaceY: _parseClamped(map['palaceY'], 0.49, 0.42, 0.60),
      riverX: _parseClamped(map['riverX'], 0.50, 0.22, 0.78),
      spriteStyle: spriteStyle,
      spritePack: _sanitizeId(map['spritePack']),
      riverSprite: _sanitizeId(map['riverSprite']),
      riverTopY:
          riverTopRaw == null ? 0.0 : _parseClamped(riverTopRaw, 0.0, 0.35, 0.85),
      riverWidthFactor: riverWidthRaw == null
          ? 0.0
          : _parseClamped(riverWidthRaw, 0.0, 0.15, 0.65),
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
  Map<String, GardenSpritePack> _spritePacks = <String, GardenSpritePack>{};
  final Set<int> _cachedRealms = <int>{};
  final Map<String, Set<String>> _cachedSprites = <String, Set<String>>{};
  final Set<int> _inFlightRealms = <int>{};
  final Set<String> _inFlightSpritePacks = <String>{};
  final Map<int, DateTime> _failedRealmAt = <int, DateTime>{};
  final Map<String, DateTime> _failedSpritePackAt = <String, DateTime>{};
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

  bool isSpritePackReady(String packId) {
    if (packId.isEmpty) return false;
    final pack = _spritePacks[packId];
    if (pack == null || pack.files.isEmpty) return false;
    final cached = _cachedSprites[packId];
    return cached != null && cached.length >= pack.files.length;
  }

  File? cachedSpriteFileFor(String packId, String spriteKey) {
    final packDir = _packDir;
    if (packDir == null || packId.isEmpty || spriteKey.isEmpty) return null;
    final cached = _cachedSprites[packId];
    if (cached == null || !cached.contains(spriteKey)) return null;
    final relPath = _spritePacks[packId]?.files[spriteKey];
    if (relPath == null || relPath.isEmpty) return null;
    return File('${packDir.path}/$relPath');
  }

  void markSpriteCacheInvalid(String packId, String spriteKey) {
    final cached = _cachedSprites[packId];
    if (cached == null || !cached.remove(spriteKey)) return;
    _failedSpritePackAt.remove(packId);
    final packDir = _packDir;
    final relPath = _spritePacks[packId]?.files[spriteKey];
    if (packDir != null && relPath != null && relPath.isNotEmpty) {
      final file = File('${packDir.path}/$relPath');
      unawaited(
        file.exists().then((exists) async {
          if (exists) await file.delete();
        }).catchError((_) {}),
      );
    }
    _scheduleBumpVersion();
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
    ];
    final now = DateTime.now();
    final queue = <GardenRealmPackEntry>[];
    final neededSpritePacks = <String>{};
    for (final r in orderedRealms) {
      final entry = _entries[r];
      if (entry == null || entry.file.isEmpty) continue;
      if (entry.spritePack.isNotEmpty) {
        neededSpritePacks.add(entry.spritePack);
      }
      if (_cachedRealms.contains(r) || _inFlightRealms.contains(r)) continue;
      final failedAt = _failedRealmAt[r];
      if (failedAt != null && now.difference(failedAt) < _realmFailureCooldown) {
        continue;
      }
      queue.add(entry);
    }

    final futures = <Future<void>>[];
    if (queue.isNotEmpty) {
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
      futures.addAll(List.generate(workerCount, (_) => worker()));
    }
    for (final packId in neededSpritePacks) {
      futures.add(_ensureSpritePackDownloaded(packId));
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
  }

  Future<void> ensureRealmDownloaded(int realmNumber) async {
    if (realmNumber <= 0) return;
    await initLocal();
    if (!_entries.containsKey(realmNumber)) {
      await refreshManifestIfNeeded();
    }
    final entry = _entries[realmNumber];
    if (entry == null || entry.file.isEmpty) return;

    final futures = <Future<void>>[];
    if (!_cachedRealms.contains(realmNumber) &&
        !_inFlightRealms.contains(realmNumber)) {
      final failedAt = _failedRealmAt[realmNumber];
      if (failedAt == null ||
          DateTime.now().difference(failedAt) >= _realmFailureCooldown) {
        futures.add(_downloadRealm(entry));
      }
    }
    if (entry.spritePack.isNotEmpty) {
      futures.add(_ensureSpritePackDownloaded(entry.spritePack));
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
  }

  Future<void> _ensureSpritePackDownloaded(String packId) async {
    final packDir = _packDir;
    final pack = _spritePacks[packId];
    if (packDir == null || pack == null || pack.files.isEmpty) return;
    if (isSpritePackReady(packId) || _inFlightSpritePacks.contains(packId)) {
      return;
    }
    final failedAt = _failedSpritePackAt[packId];
    if (failedAt != null &&
        DateTime.now().difference(failedAt) < _realmFailureCooldown) {
      return;
    }

    _inFlightSpritePacks.add(packId);
    try {
      final cachedSet = _cachedSprites.putIfAbsent(packId, () => <String>{});
      final missing = pack.files.entries
          .where((e) => !cachedSet.contains(e.key))
          .toList();
      if (missing.isEmpty) return;

      final base = _baseUrl.endsWith('/') ? _baseUrl : '$_baseUrl/';
      var cursor = 0;
      var anyFailure = false;
      var downloadedAny = false;

      Future<void> worker() async {
        while (cursor < missing.length) {
          final item = missing[cursor++];
          try {
            final uri = Uri.parse('$base${item.value}');
            if (uri.scheme != 'https') {
              anyFailure = true;
              continue;
            }
            final response = await http.get(uri).timeout(_requestTimeout);
            if (response.statusCode != 200) {
              anyFailure = true;
              continue;
            }
            final bytes = response.bodyBytes;
            if (!_isValidWebp(bytes)) {
              anyFailure = true;
              continue;
            }
            final target = File('${packDir.path}/${item.value}');
            await _writeFileAtomically(target, bytes);
            cachedSet.add(item.key);
            downloadedAny = true;
          } catch (_) {
            anyFailure = true;
          }
        }
      }

      final workerCount = missing.length < _maxConcurrentDownloads
          ? missing.length
          : _maxConcurrentDownloads;
      await Future.wait(List.generate(workerCount, (_) => worker()));

      if (isSpritePackReady(packId)) {
        _failedSpritePackAt.remove(packId);
        if (downloadedAny) _bumpVersion();
      } else if (anyFailure) {
        _failedSpritePackAt[packId] = DateTime.now();
      }
    } finally {
      _inFlightSpritePacks.remove(packId);
    }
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

      final parsedPacks = <String, GardenSpritePack>{};
      final rawSpritePacks = map['spritePacks'];
      if (rawSpritePacks is Map) {
        for (final entry in rawSpritePacks.entries) {
          final packId = GardenRealmPackEntry._sanitizeId(entry.key);
          if (packId.isEmpty || entry.value is! Map) continue;
          final packMap = Map<String, dynamic>.from(entry.value as Map);
          final versionRaw = packMap['version'];
          final version = versionRaw is num
              ? versionRaw.toInt()
              : (int.tryParse(versionRaw?.toString() ?? '') ?? 1);
          final rawFiles = packMap['files'];
          if (rawFiles is! Map) continue;
          final files = <String, String>{};
          for (final fileEntry in rawFiles.entries) {
            final key = GardenRealmPackEntry._sanitizeId(fileEntry.key);
            final relPath = fileEntry.value?.toString().trim() ?? '';
            if (key.isEmpty ||
                !GardenRealmPackEntry._isSafeRelativePath(relPath)) {
              continue;
            }
            files[key] = relPath;
          }
          if (files.isNotEmpty) {
            parsedPacks[packId] = GardenSpritePack(
              id: packId,
              version: version,
              files: files,
            );
          }
        }
      }
      _spritePacks = parsedPacks;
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

    final nextSprites = <String, Set<String>>{};
    for (final pack in _spritePacks.values) {
      final cachedKeys = <String>{};
      for (final fileEntry in pack.files.entries) {
        final file = File('${packDir.path}/${fileEntry.value}');
        if (await file.exists()) {
          final len = await file.length();
          if (len > _minValidImageBytes) {
            cachedKeys.add(fileEntry.key);
          }
        }
      }
      nextSprites[pack.id] = cachedKeys;
    }
    _cachedSprites
      ..clear()
      ..addAll(nextSprites);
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
