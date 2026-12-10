import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class MoazzenVoice {
  final String id;
  final String name;
  final String description;
  final String? fajrUrl;
  final String? othersUrl;
  final String? sizeLabel;
  final bool isBuiltIn;
  final bool isSystem;

  const MoazzenVoice({
    required this.id,
    required this.name,
    required this.description,
    this.fajrUrl,
    this.othersUrl,
    this.sizeLabel,
    this.isBuiltIn = false,
    this.isSystem = false,
  });

  bool get isDownloadable =>
      !isBuiltIn &&
      !isSystem &&
      ((fajrUrl != null && fajrUrl!.isNotEmpty) ||
          (othersUrl != null && othersUrl!.isNotEmpty));

  bool get hasDistinctFajr =>
      fajrUrl != null &&
      fajrUrl!.isNotEmpty &&
      othersUrl != null &&
      othersUrl!.isNotEmpty &&
      fajrUrl != othersUrl;
}

class MoazzenAudioService {
  MoazzenAudioService._();

  static final MoazzenAudioService instance = MoazzenAudioService._();

  static const MethodChannel _nativeChannel =
      MethodChannel('religious_tasks_app/native_adhan');
  static const int _minValidAudioBytes = 20 * 1024;

  static const List<MoazzenVoice> voices = [
    MoazzenVoice(
      id: 'default',
      name: 'الأذان الافتراضي',
      description: 'صوت الأذان الافتراضي المدمج في التطبيق (يعمل دائماً بدون إنترنت)',
      sizeLabel: 'مدمج',
      isBuiltIn: true,
    ),
    MoazzenVoice(
      id: 'makkah',
      name: 'علي بن أحمد ملا — الحرم المكي',
      description: 'أذان المسجد الحرام بمكة المكرمة (صوت مستقل للفجر وباقي الصلوات)',
      fajrUrl:
          'https://archive.org/download/90---azan---90---azan--many----sound----mp3---alazan/033--.mp3',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/54944191e2e2.mp3',
      sizeLabel: '~٩٨٠ ك.ب',
    ),
    MoazzenVoice(
      id: 'madinah',
      name: 'عصام بخاري — المسجد النبوي',
      description: 'أذان الحرم النبوي الشريف (صوت مستقل للفجر وباقي الصلوات)',
      fajrUrl:
          'https://archive.org/download/90---azan---90---azan--many----sound----mp3---alazan/034--.mp3',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/7487fa449eeb.mp3',
      sizeLabel: '~١.١ ميجا',
    ),
    MoazzenVoice(
      id: 'aqsa',
      name: 'ناجي قزاز — المسجد الأقصى',
      description: 'أذان المسجد الأقصى المبارك (صوت مستقل للفجر وباقي الصلوات)',
      fajrUrl:
          'https://archive.org/download/90---azan---90---azan--many----sound----mp3---alazan/069--.mp3',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/c888cbd50d15.mp3',
      sizeLabel: '~٨٠٠ ك.ب',
    ),
    MoazzenVoice(
      id: 'afasy',
      name: 'الشيخ مشاري راشد العفاسي',
      description: 'أذان عذب بصوت الشيخ مشاري العفاسي (فجر + باقي الصلوات)',
      fajrUrl:
          'https://archive.org/download/90---azan---90---azan--many----sound----mp3---alazan/038-1.mp3',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/b45e93f1efb3.mp3',
      sizeLabel: '~٣.٣ ميجا',
    ),
    MoazzenVoice(
      id: 'basit',
      name: 'الشيخ عبد الباسط عبد الصمد',
      description: 'أذان خاشع بصوت الشيخ عبد الباسط عبد الصمد',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/1a014366658c.mp3',
      sizeLabel: '~٤٨٠ ك.ب',
    ),
    MoazzenVoice(
      id: 'minshawi',
      name: 'الشيخ محمد صديق المنشاوي',
      description: 'أذان رصين بصوت الشيخ محمد صديق المنشاوي',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/5771e6a59f2b.mp3',
      sizeLabel: '~٤٩٠ ك.ب',
    ),
    MoazzenVoice(
      id: 'dosari',
      name: 'الشيخ ياسر الدوسري',
      description: 'أذان مميز بصوت الشيخ ياسر الدوسري',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/f5370aa1a7e2.mp3',
      sizeLabel: '~١.٤ ميجا',
    ),
    MoazzenVoice(
      id: 'qatami',
      name: 'الشيخ ناصر القطامي',
      description: 'أذان شجي بصوت الشيخ ناصر القطامي',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/6f509ec934a4.mp3',
      sizeLabel: '~٢.٠ ميجا',
    ),
    MoazzenVoice(
      id: 'hadrawe',
      name: 'فاروق حضراوي — الحرم المكي',
      description: 'أذان المسجد الحرام بصوت الشيخ فاروق حضراوي',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/1aadb2df7d5c.mp3',
      sizeLabel: '~٥٥٠ ك.ب',
    ),
    MoazzenVoice(
      id: 'surayhi',
      name: 'عبد المجيد السريحي — المسجد النبوي',
      description: 'أذان المسجد النبوي بمقام الحجاز والبيات (فجر + باقي الصلوات)',
      fajrUrl:
          'https://archive.org/download/20240306_20240306_1317/117%20%202%20%D8%A3%D8%B0%D8%A7%D9%86%20%D8%AC%D9%85%D9%8A%D9%84%20%D9%84%D8%B5%D9%84%D8%A7%D8%A9%20%D8%A7%D9%84%D9%81%D8%AC%D8%B1%20%D9%85%D9%86%20%D9%82%D9%86%D8%A7%D8%A9%20%D8%A7%D9%84%D8%B4%D8%A7%D8%B1%D9%82%D8%A9%20%D9%84%D9%84%D8%B4%D9%8A%D8%AE%20%D8%B9%D8%A8%D8%AF%D8%A7%D9%84%D9%85%D8%AC%D9%8A%D8%AF%20%D8%A7%D9%84%D8%B3%D8%B1%D9%8A%D8%AD%D9%8A%20%D9%85%D8%A4%D8%B0%D9%86%20%D8%A7%D9%84%D8%AD%D8%B1%D9%85%20%D8%A7%D9%84%D9%86%D8%A8%D9%88%D9%8A.mp3',
      othersUrl:
          'https://archive.org/download/20240306_20240306_1317/118%20%203%20%D8%A3%D8%B0%D8%A7%D9%86%20%D8%A8%D9%85%D9%82%D8%A7%D9%85%20%D8%A7%D9%84%D8%AD%D8%AC%D8%A7%D8%B2%20%D9%88%D8%A7%D9%84%D8%A8%D9%8A%D8%A7%D8%AA%20%D9%84%D9%85%D8%A4%D8%B0%D9%86%20%D8%A7%D9%84%D9%85%D8%B3%D8%AC%D8%AF%20%D8%A7%D9%84%D9%86%D8%A8%D9%88%D9%8A%20%D8%B9%D8%A8%D8%AF%20%D8%A7%D9%84%D9%85%D8%AC%D9%8A%D8%AF%20%D8%A7%D9%84%D8%B3%D8%B1%D9%8A%D8%AD%D9%8A.mp3',
      sizeLabel: '~٥.٧ ميجا',
    ),
    MoazzenVoice(
      id: 'nuinaa',
      name: 'الشيخ أحمد نعينع',
      description: 'أذان عذب بصوت الدكتور أحمد نعينع (فجر + باقي الصلوات)',
      fajrUrl:
          'https://archive.org/download/90---azan---90---azan--many----sound----mp3---alazan/035-.mp3',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/97ff79250506.mp3',
      sizeLabel: '~٨٦٠ ك.ب',
    ),
    MoazzenVoice(
      id: 'husary',
      name: 'الشيخ محمود خليل الحصري',
      description: 'أذان وقور بصوت الشيخ محمود خليل الحصري',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/cdb24a4bd658.mp3',
      sizeLabel: '~٢٥٣ ك.ب',
    ),
    MoazzenVoice(
      id: 'refaat',
      name: 'الشيخ محمد رفعت',
      description: 'أذان تراثي خاشع بصوت الشيخ محمد رفعت',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/d8a3a72860e8.mp3',
      sizeLabel: '~٤٠٢ ك.ب',
    ),
    MoazzenVoice(
      id: 'mustafa_ismail',
      name: 'الشيخ مصطفى إسماعيل',
      description: 'أذان بصوت القارئ الكبير الشيخ مصطفى إسماعيل',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/dd5f42239b71.mp3',
      sizeLabel: '~٧٢٣ ك.ب',
    ),
    MoazzenVoice(
      id: 'banna',
      name: 'الشيخ محمود علي البنا',
      description: 'أذان هادئ بصوت الشيخ محمود علي البنا',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/48f9d6984758.mp3',
      sizeLabel: '~٣٢٨ ك.ب',
    ),
    MoazzenVoice(
      id: 'zahrani',
      name: 'الشيخ منصور الزهراني',
      description: 'أذان جميل بصوت الشيخ منصور الزهراني',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/cb51ad2c0c7e.mp3',
      sizeLabel: '~٢.٨ ميجا',
    ),
    MoazzenVoice(
      id: 'daghriri',
      name: 'الشيخ حمد الدغريري',
      description: 'أذان بصوت الشيخ حمد الدغريري',
      othersUrl:
          'https://media.assabile.com/assabile/adhan_3435370/08008b8fec6c.mp3',
      sizeLabel: '~٢.٩ ميجا',
    ),
    MoazzenVoice(
      id: 'system',
      name: 'صوت النظام (المنبه)',
      description: 'نغمة التنبيه الافتراضية لجهازك بدون تحميل',
      sizeLabel: 'النظام',
      isSystem: true,
    ),
  ];

  final ValueNotifier<Set<String>> downloadedIdsNotifier =
      ValueNotifier<Set<String>>(<String>{});
  final ValueNotifier<Map<String, double>> progressNotifier =
      ValueNotifier<Map<String, double>>(<String, double>{});

  final Map<String, Future<bool>> _inFlightDownloads = <String, Future<bool>>{};
  Directory? _cachedDir;

  static MoazzenVoice findByIdOrDefault(String id) {
    for (final voice in voices) {
      if (voice.id == id) return voice;
    }
    return voices.first;
  }

  Future<Directory> _resolveAudioDirectory() async {
    if (_cachedDir != null && await _cachedDir!.exists()) {
      return _cachedDir!;
    }
    String? nativePath;
    try {
      nativePath = await _nativeChannel.invokeMethod<String>('getAdhanAudioDir');
    } catch (_) {}

    final Directory dir;
    if (nativePath != null && nativePath.isNotEmpty) {
      dir = Directory(nativePath);
    } else {
      final supportDir = await getApplicationSupportDirectory();
      dir = Directory('${supportDir.path}${Platform.pathSeparator}adhan_audio');
    }

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _cachedDir = dir;
    return dir;
  }

  List<String> _requiredFileNames(MoazzenVoice voice) {
    if (!voice.isDownloadable) return const <String>[];
    if (voice.hasDistinctFajr) {
      return <String>['${voice.id}_fajr.mp3', '${voice.id}_others.mp3'];
    }
    return <String>['${voice.id}_unified.mp3'];
  }

  Future<bool> isVoiceReady(String id) async {
    final voice = findByIdOrDefault(id);
    if (!voice.isDownloadable) return true;
    final dir = await _resolveAudioDirectory();
    for (final fileName in _requiredFileNames(voice)) {
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      if (!await file.exists()) return false;
      if (await file.length() <= _minValidAudioBytes) return false;
    }
    return true;
  }

  Future<Set<String>> refreshDownloadedIds() async {
    final readyIds = <String>{};
    for (final voice in voices) {
      if (voice.isDownloadable && await isVoiceReady(voice.id)) {
        readyIds.add(voice.id);
      }
    }
    downloadedIdsNotifier.value = readyIds;
    return readyIds;
  }

  Future<bool> ensureVoiceDownloaded(String id) {
    final voice = findByIdOrDefault(id);
    if (!voice.isDownloadable) return Future<bool>.value(true);
    final existing = _inFlightDownloads[voice.id];
    if (existing != null) return existing;

    final future = _downloadVoiceInternal(voice).whenComplete(() {
      _inFlightDownloads.remove(voice.id);
      final nextProgress = Map<String, double>.from(progressNotifier.value);
      nextProgress.remove(voice.id);
      progressNotifier.value = nextProgress;
    });
    _inFlightDownloads[voice.id] = future;
    return future;
  }

  void _updateProgress(String id, double value) {
    final next = Map<String, double>.from(progressNotifier.value);
    next[id] = value.clamp(0.0, 1.0);
    progressNotifier.value = next;
  }

  Future<bool> _downloadVoiceInternal(MoazzenVoice voice) async {
    try {
      if (await isVoiceReady(voice.id)) {
        downloadedIdsNotifier.value = <String>{
          ...downloadedIdsNotifier.value,
          voice.id,
        };
        return true;
      }

      final dir = await _resolveAudioDirectory();
      final tasks = <(String url, String fileName)>[];
      if (voice.hasDistinctFajr) {
        tasks.add((voice.fajrUrl!, '${voice.id}_fajr.mp3'));
        tasks.add((voice.othersUrl!, '${voice.id}_others.mp3'));
      } else {
        final singleUrl = voice.othersUrl ?? voice.fajrUrl;
        if (singleUrl == null || singleUrl.isEmpty) return false;
        tasks.add((singleUrl, '${voice.id}_unified.mp3'));
      }

      _updateProgress(voice.id, 0.02);
      final client = http.Client();
      try {
        for (int i = 0; i < tasks.length; i++) {
          final task = tasks[i];
          final targetFile =
              File('${dir.path}${Platform.pathSeparator}${task.$2}');
          if (await targetFile.exists() &&
              await targetFile.length() > _minValidAudioBytes) {
            _updateProgress(voice.id, (i + 1) / tasks.length);
            continue;
          }

          final ok = await _downloadSingleFile(
            client: client,
            url: task.$1,
            targetFile: targetFile,
            onFraction: (fraction) {
              final overall = (i + fraction) / tasks.length;
              _updateProgress(voice.id, overall);
            },
          );
          if (!ok) {
            return false;
          }
        }
      } finally {
        client.close();
      }

      downloadedIdsNotifier.value = <String>{
        ...downloadedIdsNotifier.value,
        voice.id,
      };
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _downloadSingleFile({
    required http.Client client,
    required String url,
    required File targetFile,
    required void Function(double fraction) onFraction,
  }) async {
    final partFile = File('${targetFile.path}.part');
    IOSink? sink;
    try {
      final request = http.Request('GET', Uri.parse(url));
      final response =
          await client.send(request).timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return false;
      }

      final contentType =
          (response.headers['content-type'] ?? '').toLowerCase();
      if (contentType.contains('text/html')) {
        return false;
      }

      if (await partFile.exists()) {
        await partFile.delete();
      }
      sink = partFile.openWrite();

      final totalBytes = response.contentLength ?? 0;
      int received = 0;
      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 30))) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          onFraction((received / totalBytes).clamp(0.0, 0.99));
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (!await partFile.exists() ||
          await partFile.length() <= _minValidAudioBytes) {
        if (await partFile.exists()) {
          await partFile.delete();
        }
        return false;
      }

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);
      onFraction(1.0);
      return true;
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (await partFile.exists()) {
          await partFile.delete();
        }
      } catch (_) {}
      return false;
    }
  }

  Future<void> deleteVoice(String id) async {
    final voice = findByIdOrDefault(id);
    if (!voice.isDownloadable) return;
    final dir = await _resolveAudioDirectory();
    for (final name in [
      '${voice.id}_fajr.mp3',
      '${voice.id}_others.mp3',
      '${voice.id}_unified.mp3',
    ]) {
      final f = File('${dir.path}${Platform.pathSeparator}$name');
      if (await f.exists()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    final next = Set<String>.from(downloadedIdsNotifier.value)..remove(voice.id);
    downloadedIdsNotifier.value = next;
  }
}
