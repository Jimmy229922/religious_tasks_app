import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SalawatVoice {
  final String id;
  final String title;
  final String description;
  final String? audioUrl;
  final String fileExt;
  final int sizeBytes;
  final bool isBuiltIn;
  final bool isSystem;
  final int sortOrder;

  const SalawatVoice({
    required this.id,
    required this.title,
    required this.description,
    this.audioUrl,
    this.fileExt = 'mp3',
    this.sizeBytes = 0,
    this.isBuiltIn = false,
    this.isSystem = false,
    this.sortOrder = 100,
  });

  bool get isDownloadable =>
      !isBuiltIn && !isSystem && audioUrl != null && audioUrl!.isNotEmpty;

  String get sizeLabel {
    if (isBuiltIn) return 'مدمج';
    if (isSystem) return 'النظام';
    if (sizeBytes <= 0) return 'سحابي';
    if (sizeBytes < 1024 * 1024) {
      final kb = (sizeBytes / 1024).round().clamp(1, 9999);
      return '~$kb ك.ب';
    }
    return '~${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} ميجا';
  }

  factory SalawatVoice.fromMap(Map<String, dynamic> map) {
    return SalawatVoice(
      id: (map['slug'] ?? map['id'] ?? '').toString().trim(),
      title: (map['title']?.toString() ?? '').trim(),
      description: (map['description']?.toString() ?? '').trim(),
      audioUrl: (map['audio_url']?.toString() ?? '').trim(),
      fileExt: (map['file_ext']?.toString() ?? 'mp3').trim().toLowerCase(),
      sizeBytes: (map['size_bytes'] as num?)?.toInt() ?? 0,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 100,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'slug': id,
        'title': title,
        'description': description,
        'audio_url': audioUrl ?? '',
        'file_ext': fileExt,
        'size_bytes': sizeBytes,
        'sort_order': sortOrder,
      };
}

class SalawatAudioService {
  SalawatAudioService._();
  static final SalawatAudioService instance = SalawatAudioService._();

  static const MethodChannel _nativeChannel =
      MethodChannel('religious_tasks_app/native_adhan');
  static const String _catalogCacheKey = 'salawat_voices_catalog_cache_v1';
  static const int _minValidAudioBytes = 4 * 1024;
  static const Duration _refreshCooldown = Duration(minutes: 5);

  static const SalawatVoice defaultVoice = SalawatVoice(
    id: 'default',
    title: 'الصوت الافتراضي',
    description: 'صوت الصلاة على النبي ﷺ المدمج في التطبيق (يعمل دائماً بدون إنترنت)',
    isBuiltIn: true,
    sortOrder: 0,
  );

  static const SalawatVoice systemVoice = SalawatVoice(
    id: 'system',
    title: 'صوت النظام (إشعار عادي)',
    description: 'نغمة التنبيه الافتراضية لجهازك بدون تحميل',
    isSystem: true,
    sortOrder: 99999,
  );

  final ValueNotifier<List<SalawatVoice>> voicesNotifier =
      ValueNotifier<List<SalawatVoice>>(const [defaultVoice, systemVoice]);
  final ValueNotifier<Set<String>> downloadedIdsNotifier =
      ValueNotifier<Set<String>>(<String>{});
  final ValueNotifier<Map<String, double>> progressNotifier =
      ValueNotifier<Map<String, double>>(<String, double>{});
  final ValueNotifier<bool> isLoadingCatalogNotifier =
      ValueNotifier<bool>(false);

  final Map<String, Future<String?>> _inFlightDownloads =
      <String, Future<String?>>{};
  Directory? _cachedDir;
  bool _localLoaded = false;
  DateTime? _lastFetchedAt;
  RealtimeChannel? _channel;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  SalawatVoice findByIdOrDefault(String id) {
    for (final v in voicesNotifier.value) {
      if (v.id == id) return v;
    }
    return defaultVoice;
  }

  void initLocal() {
    if (_localLoaded || !StorageService.isInitialized) return;
    _localLoaded = true;
    final raw = StorageService.instance.prefs.getString(_catalogCacheKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final cloud = decoded
            .whereType<Map>()
            .map((m) => SalawatVoice.fromMap(Map<String, dynamic>.from(m)))
            .where((v) => v.id.isNotEmpty && v.title.isNotEmpty && v.isDownloadable)
            .toList(growable: false);
        voicesNotifier.value = <SalawatVoice>[defaultVoice, ...cloud, systemVoice];
      }
    } catch (_) {}
  }

  Future<void> refreshCatalog({bool force = false}) async {
    initLocal();
    final client = _client;
    if (client == null || isLoadingCatalogNotifier.value) return;
    final now = DateTime.now();
    if (!force &&
        _lastFetchedAt != null &&
        now.difference(_lastFetchedAt!) < _refreshCooldown) {
      return;
    }
    isLoadingCatalogNotifier.value = true;
    try {
      final rows = (await client
          .from('salawat_voices')
          .select('slug,title,description,audio_url,file_ext,size_bytes,sort_order')
          .eq('is_active', true)
          .order('sort_order', ascending: true)
          .order('created_at', ascending: true)
          .timeout(const Duration(seconds: 10))) as List<dynamic>;
      _lastFetchedAt = DateTime.now();
      final cloud = rows
          .whereType<Map>()
          .map((m) => SalawatVoice.fromMap(Map<String, dynamic>.from(m)))
          .where((v) => v.id.isNotEmpty && v.title.isNotEmpty && v.isDownloadable)
          .toList(growable: false);
      voicesNotifier.value = <SalawatVoice>[defaultVoice, ...cloud, systemVoice];
      if (StorageService.isInitialized) {
        unawaited(
          StorageService.instance.prefs.setString(
            _catalogCacheKey,
            jsonEncode(cloud.map((e) => e.toMap()).toList(growable: false)),
          ),
        );
      }
      await refreshDownloadedIds();
    } catch (e) {
      debugPrint('SalawatAudioService refreshCatalog failed: $e');
    } finally {
      isLoadingCatalogNotifier.value = false;
    }
  }

  void subscribeRealtime() {
    final client = _client;
    if (client == null || _channel != null) return;
    try {
      _channel = client
          .channel('public:salawat_voices')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'salawat_voices',
            callback: (_) => unawaited(refreshCatalog(force: true)),
          )
          .subscribe();
    } catch (e) {
      debugPrint('SalawatAudioService realtime failed: $e');
    }
  }

  Future<Directory> _resolveAudioDirectory() async {
    if (_cachedDir != null && await _cachedDir!.exists()) {
      return _cachedDir!;
    }
    String? nativePath;
    try {
      nativePath =
          await _nativeChannel.invokeMethod<String>('getSalawatAudioDir');
    } catch (_) {}

    final Directory dir;
    if (nativePath != null && nativePath.isNotEmpty) {
      dir = Directory(nativePath);
    } else {
      final supportDir = await getApplicationSupportDirectory();
      dir =
          Directory('${supportDir.path}${Platform.pathSeparator}salawat_audio');
    }

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _cachedDir = dir;
    return dir;
  }

  String _fileNameFor(SalawatVoice voice) {
    final safeExt = voice.fileExt.isNotEmpty ? voice.fileExt : 'mp3';
    return '${voice.id}.$safeExt';
  }

  Future<String?> resolveLocalFilePath(String voiceId) async {
    final voice = findByIdOrDefault(voiceId);
    if (!voice.isDownloadable) return null;
    final dir = await _resolveAudioDirectory();
    final target = File('${dir.path}${Platform.pathSeparator}${_fileNameFor(voice)}');
    if (await target.exists() && await target.length() >= _minValidAudioBytes) {
      return target.path;
    }
    return null;
  }

  Future<Set<String>> refreshDownloadedIds() async {
    final ready = <String>{};
    for (final voice in voicesNotifier.value) {
      if (voice.isDownloadable && await resolveLocalFilePath(voice.id) != null) {
        ready.add(voice.id);
      }
    }
    downloadedIdsNotifier.value = ready;
    return ready;
  }

  Future<String?> ensureVoiceDownloaded(SalawatVoice voice) {
    if (!voice.isDownloadable) return Future<String?>.value(null);
    final existing = _inFlightDownloads[voice.id];
    if (existing != null) return existing;

    final future = _downloadVoiceInternal(voice).whenComplete(() {
      _inFlightDownloads.remove(voice.id);
      final next = Map<String, double>.from(progressNotifier.value)
        ..remove(voice.id);
      progressNotifier.value = next;
    });
    _inFlightDownloads[voice.id] = future;
    return future;
  }

  void _updateProgress(String id, double fraction) {
    final next = Map<String, double>.from(progressNotifier.value);
    next[id] = fraction.clamp(0.0, 1.0);
    progressNotifier.value = next;
  }

  Future<String?> _downloadVoiceInternal(SalawatVoice voice) async {
    final existingPath = await resolveLocalFilePath(voice.id);
    if (existingPath != null) {
      downloadedIdsNotifier.value = <String>{
        ...downloadedIdsNotifier.value,
        voice.id,
      };
      return existingPath;
    }
    final url = voice.audioUrl;
    if (url == null || url.isEmpty) return null;

    final dir = await _resolveAudioDirectory();
    final targetFile =
        File('${dir.path}${Platform.pathSeparator}${_fileNameFor(voice)}');
    final partFile = File('${targetFile.path}.part');
    IOSink? sink;
    final client = http.Client();
    try {
      _updateProgress(voice.id, 0.04);
      final response = await client
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(const Duration(seconds: 25));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final contentType =
          (response.headers['content-type'] ?? '').toLowerCase();
      if (contentType.contains('text/html')) {
        return null;
      }
      if (await partFile.exists()) {
        await partFile.delete();
      }
      sink = partFile.openWrite();
      final totalBytes = response.contentLength ?? voice.sizeBytes;
      var received = 0;
      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 25))) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          _updateProgress(voice.id, (received / totalBytes).clamp(0.04, 0.99));
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (!await partFile.exists() ||
          await partFile.length() < _minValidAudioBytes) {
        if (await partFile.exists()) await partFile.delete();
        return null;
      }
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);
      _updateProgress(voice.id, 1.0);
      downloadedIdsNotifier.value = <String>{
        ...downloadedIdsNotifier.value,
        voice.id,
      };
      return targetFile.path;
    } catch (e) {
      debugPrint('SalawatAudioService download failed: $e');
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (await partFile.exists()) await partFile.delete();
      } catch (_) {}
      return null;
    } finally {
      client.close();
    }
  }

  Future<void> deleteLocalVoice(String voiceId) async {
    final voice = findByIdOrDefault(voiceId);
    if (!voice.isDownloadable) return;
    final dir = await _resolveAudioDirectory();
    final target = File('${dir.path}${Platform.pathSeparator}${_fileNameFor(voice)}');
    if (await target.exists()) {
      try {
        await target.delete();
      } catch (_) {}
    }
    downloadedIdsNotifier.value = Set<String>.from(downloadedIdsNotifier.value)
      ..remove(voiceId);
  }

  Future<void> syncSelectedToNative(String voiceId, {String? filePath}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _nativeChannel.invokeMethod<void>(
        'setSelectedSalawatVoice',
        <String, dynamic>{
          'voiceId': voiceId,
          'filePath': filePath,
        },
      );
    } catch (_) {}
  }

  Future<void> previewVoice(String voiceId, {String? filePath}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _nativeChannel.invokeMethod<void>(
        'previewSalawatVoice',
        <String, dynamic>{
          'voiceId': voiceId,
          'filePath': filePath,
        },
      );
    } catch (_) {}
  }

  Future<void> stopPreview() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _nativeChannel.invokeMethod<void>('stopSalawatPreview');
    } catch (_) {}
  }
}
