import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';

void _qcfPerfLog(String message) {
  if (!kReleaseMode) {
    debugPrint('[QCF_PERF] $message');
  }
}

class QcfMushafWord {
  static final RegExp _pureDigitsRegex = RegExp(r'^[\u0660-\u06690-9]+$');
  static final RegExp _trailingDigitsRegex = RegExp(r'\s+[\u0660-\u06690-9]+$');
  static final RegExp _diacriticsRegex = RegExp(
    r'[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]',
  );
  static final RegExp _divineNameRegex = RegExp(
    r'^(?:[وبفتكل]|ا|اب|ول|فل|بل|تل)?(?:الله|لله|اللهم)$',
  );
  static final RegExp _rabbRegex = RegExp(
    r'^(?:[وبفل]|ول|فل|بل)?(?:ال)?رب(?:[يى]|ك|كم|كما|نا|هم|هما|هن|ها|ه)?$',
  );
  static final RegExp _ilahRegex = RegExp(
    r'^(?:[وبفول]|ا|ول|فل)?اله(?:[يى]|ك|كم|نا|هم|ه)?$',
  );
  static final RegExp _huwaRegex = RegExp(r'^(?:[وف])?هو$');
  static const Set<String> _explicitDivineHuwaLocations = <String>{
    '85:13:2',
    '85:14:1',
    '112:1:2',
    '2:255:4',
    '59:22:3',
    '59:23:3',
    '59:24:1',
  };
  static const Set<String> _verifiedDivineNames = <String>{
    'الرحمن',
    'الرحيم',
    'الغفور',
    'العزيز',
    'الحكيم',
    'العليم',
    'السميع',
    'البصير',
    'القدير',
    'اللطيف',
    'الخبير',
    'التواب',
    'الغني',
    'الحميد',
    'المجيد',
    'الودود',
    'القيوم',
    'الصمد',
    'الغفار',
    'القهار',
    'الوهاب',
    'الرزاق',
    'الفتاح',
    'الحليم',
    'العظيم',
    'الرقيب',
    'المجيب',
    'القدوس',
    'المهيمن',
    'الجبار',
    'المتكبر',
    'البارئ',
    'المصور',
    'الشكور',
    'الرؤوف',
    'الواسع',
    'الحفيظ',
    'الحسيب',
    'المقيت',
  };
  static const Set<String> _nonDivineNameContexts = <String>{
    '12:30:6',
    '12:51:19',
    '12:78:3',
    '12:88:6',
  };

  final int surahNumber;
  final int ayahNumber;
  final int wordIndex;
  final String arabicWord;
  final String glyph;
  final bool? _precomputedDivine;
  final bool? _precomputedPureOrnament;
  final bool? _precomputedSajdah;
  final bool? _precomputedTrailingOrnament;

  const QcfMushafWord({
    required this.surahNumber,
    required this.ayahNumber,
    required this.wordIndex,
    required this.arabicWord,
    required this.glyph,
    bool? precomputedDivine,
    bool? precomputedPureOrnament,
    bool? precomputedSajdah,
    bool? precomputedTrailingOrnament,
  })  : _precomputedDivine = precomputedDivine,
        _precomputedPureOrnament = precomputedPureOrnament,
        _precomputedSajdah = precomputedSajdah,
        _precomputedTrailingOrnament = precomputedTrailingOrnament;

  String get verseKey => '$surahNumber:$ayahNumber';
  String get locationKey => '$surahNumber:$ayahNumber:$wordIndex';

  bool get isPureAyahOrnament =>
      _precomputedPureOrnament ?? _pureDigitsRegex.hasMatch(arabicWord.trim());

  bool get isSajdahWord => _precomputedSajdah ?? arabicWord.contains('\u06E9');

  bool get hasTrailingAyahOrnament =>
      _precomputedTrailingOrnament ??
      (!isPureAyahOrnament &&
          _trailingDigitsRegex.hasMatch(arabicWord.trim()) &&
          glyph.contains(' '));

  String get _normalizedWord {
    final withoutDigits =
        arabicWord.trim().replaceFirst(_trailingDigitsRegex, '');
    return withoutDigits
        .replaceAll(_diacriticsRegex, '')
        .replaceAll('ٱ', 'ا')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .trim();
  }

  bool get isDivineName => _divineNameRegex.hasMatch(_normalizedWord);

  bool get isDivineReference =>
      _precomputedDivine ?? isWordDivineReference(this);

  static bool isWordDivineReference(
    QcfMushafWord word, {
    QcfMushafWord? prevWord,
    QcfMushafWord? nextWord,
  }) {
    final normalized = word._normalizedWord;
    if (normalized.isEmpty) return false;
    if (_divineNameRegex.hasMatch(normalized)) return true;
    if (_rabbRegex.hasMatch(normalized)) return true;
    if (_ilahRegex.hasMatch(normalized)) return true;

    if (_huwaRegex.hasMatch(normalized)) {
      if (_explicitDivineHuwaLocations.contains(word.locationKey)) return true;
      if (prevWord != null &&
          prevWord.verseKey == word.verseKey &&
          prevWord._normalizedWord == 'الا') {
        return true;
      }
      if (nextWord != null &&
          nextWord.verseKey == word.verseKey &&
          (_divineNameRegex.hasMatch(nextWord._normalizedWord) ||
              _verifiedDivineNames.contains(nextWord._normalizedWord))) {
        return true;
      }
      return false;
    }

    if (_nonDivineNameContexts.contains(word.locationKey)) return false;

    var baseName = normalized;
    if ((baseName.startsWith('و') ||
            baseName.startsWith('ف') ||
            baseName.startsWith('ب')) &&
        baseName.length > 3 &&
        baseName.substring(1).startsWith('ال')) {
      baseName = baseName.substring(1);
    }
    return _verifiedDivineNames.contains(baseName);
  }

  factory QcfMushafWord.fromJson(Map<String, dynamic> json) {
    final loc = (json['location'] as String? ?? '1:1:1').split(':');
    final surah = int.tryParse(loc.isNotEmpty ? loc[0] : '1') ?? 1;
    final ayah = int.tryParse(loc.length > 1 ? loc[1] : '1') ?? 1;
    final wordIdx = int.tryParse(loc.length > 2 ? loc[2] : '1') ?? 1;

    return QcfMushafWord(
      surahNumber: surah,
      ayahNumber: ayah,
      wordIndex: wordIdx,
      arabicWord: json['word'] as String? ?? '',
      glyph: json['qpcV1'] as String? ?? '',
    );
  }
}

class QcfMushafLine {
  final int lineNumber;
  final String type;
  final String text;
  final String? surahCode;
  final String? qpcV1;
  final List<QcfMushafWord> words;

  const QcfMushafLine({
    required this.lineNumber,
    required this.type,
    required this.text,
    this.surahCode,
    this.qpcV1,
    required this.words,
  });

  int? get headerSurahNumber =>
      surahCode == null ? null : int.tryParse(surahCode!);

  factory QcfMushafLine.fromJson(Map<String, dynamic> json) {
    final rawWords = json['words'] as List<dynamic>? ?? const [];
    final baseWords = rawWords
        .whereType<Map<String, dynamic>>()
        .map(QcfMushafWord.fromJson)
        .toList(growable: false);
    final words = List<QcfMushafWord>.generate(
      baseWords.length,
      (i) {
        final w = baseWords[i];
        final isDiv = QcfMushafWord.isWordDivineReference(
          w,
          prevWord: i > 0 ? baseWords[i - 1] : null,
          nextWord: i + 1 < baseWords.length ? baseWords[i + 1] : null,
        );
        final trimmedWord = w.arabicWord.trim();
        final isPureOrnament = QcfMushafWord._pureDigitsRegex.hasMatch(trimmedWord);
        final isSajdah = w.arabicWord.contains('\u06E9');
        final hasTrailingOrnament = !isPureOrnament &&
            QcfMushafWord._trailingDigitsRegex.hasMatch(trimmedWord) &&
            w.glyph.contains(' ');
        return QcfMushafWord(
          surahNumber: w.surahNumber,
          ayahNumber: w.ayahNumber,
          wordIndex: w.wordIndex,
          arabicWord: w.arabicWord,
          glyph: w.glyph,
          precomputedDivine: isDiv,
          precomputedPureOrnament: isPureOrnament,
          precomputedSajdah: isSajdah,
          precomputedTrailingOrnament: hasTrailingOrnament,
        );
      },
      growable: false,
    );
    return QcfMushafLine(
      lineNumber: json['line'] as int? ?? 1,
      type: json['type'] as String? ?? 'text',
      text: json['text'] as String? ?? '',
      surahCode: json['surah'] as String?,
      qpcV1: json['qpcV1'] as String?,
      words: words,
    );
  }
}

class QcfMushafPageData {
  final int pageNumber;
  final String fontFamily;
  final int surahNumber;
  final String surahName;
  final int juz;
  final List<QcfMushafLine> lines;

  const QcfMushafPageData({
    required this.pageNumber,
    required this.fontFamily,
    required this.surahNumber,
    required this.surahName,
    required this.juz,
    required this.lines,
  });

  factory QcfMushafPageData.fromJson(
    Map<String, dynamic> json, {
    required String fontFamily,
    int? onlySurahNumber,
  }) {
    final pageNum = (json['page'] as int? ?? 1).clamp(1, 604);
    final rawLines = json['lines'] as List<dynamic>? ?? const [];
    final allLines = rawLines
        .whereType<Map<String, dynamic>>()
        .map(QcfMushafLine.fromJson)
        .toList(growable: false);

    final filteredLines = onlySurahNumber == null
        ? allLines
        : _filterLinesForSurah(allLines, onlySurahNumber);

    int primarySurah =
        onlySurahNumber ?? QuranPageMapping.getPageRange(pageNum).startSurah;
    if (onlySurahNumber == null) {
      for (final line in filteredLines) {
        if (line.type == 'text' && line.words.isNotEmpty) {
          primarySurah = line.words.first.surahNumber;
          break;
        }
        if (line.type == 'surah-header' && line.headerSurahNumber != null) {
          primarySurah = line.headerSurahNumber!;
          break;
        }
      }
    }

    final surahMeta = QuranData.surahs.firstWhere(
      (s) => s.number == primarySurah,
      orElse: () => QuranData.surahs.first,
    );

    return QcfMushafPageData(
      pageNumber: pageNum,
      fontFamily: fontFamily,
      surahNumber: primarySurah,
      surahName: surahMeta.name,
      juz: QuranPageMapping.getJuzForPage(pageNum),
      lines: filteredLines,
    );
  }

  static List<QcfMushafLine> _filterLinesForSurah(
    List<QcfMushafLine> lines,
    int surahNumber,
  ) {
    final result = <QcfMushafLine>[];
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.type == 'surah-header') {
        if (line.headerSurahNumber == surahNumber) {
          result.add(line);
        }
      } else if (line.type == 'basmala') {
        bool belongsToSurah = false;
        for (int j = i + 1; j < lines.length; j++) {
          if (lines[j].type == 'text' && lines[j].words.isNotEmpty) {
            belongsToSurah =
                lines[j].words.any((w) => w.surahNumber == surahNumber);
            break;
          }
        }
        if (belongsToSurah) {
          result.add(line);
        }
      } else {
        final filteredWords = line.words
            .where((w) => w.surahNumber == surahNumber)
            .toList(growable: false);
        if (filteredWords.isNotEmpty) {
          result.add(
            QcfMushafLine(
              lineNumber: line.lineNumber,
              type: line.type,
              text: line.text,
              surahCode: line.surahCode,
              qpcV1: line.qpcV1,
              words: filteredWords,
            ),
          );
        }
      }
    }
    return result;
  }
}

class QcfMushafRepository {
  static const String basmalaFontFamily = 'QCF_BSML';
  static const MethodChannel _assetPackChannel =
      MethodChannel('religious_tasks_app/asset_packs');
  static const int _maxCacheSize = 30;
  static const Duration _prefetchSettleDelay = Duration(milliseconds: 350);
  static const Duration _prefetchQuietCheckDelay = Duration(milliseconds: 60);
  static const int _maxSettleAttempts = 4;
  static const int _prefetchAheadPages = 5;
  static const int _prefetchBehindPages = 3;

  static final Map<String, Future<QcfMushafPageData>> _inFlightPages =
      <String, Future<QcfMushafPageData>>{};
  static final LinkedHashMap<String, QcfMushafPageData> _pageCache =
      LinkedHashMap<String, QcfMushafPageData>();
  static final Set<String> _loadedFonts = <String>{};
  static final Map<String, Future<void>> _inFlightFonts =
      <String, Future<void>>{};
  static int _pagePrefetchGeneration = 0;
  static bool _scrollActive = false;

  static bool get isScrollActive => _scrollActive;

  static void setScrollActive(bool active) {
    _scrollActive = active;
  }

  static Future<void> _waitForScrollIdle() async {
    while (_scrollActive) {
      await Future<void>.delayed(const Duration(milliseconds: 32));
    }
  }

  static String fontFamilyFor(int pageNumber) {
    final padded = pageNumber.clamp(1, 604).toString().padLeft(3, '0');
    return 'QCF_P$padded';
  }

  static String layoutAssetPathFor(int pageNumber) {
    final padded = pageNumber.clamp(1, 604).toString().padLeft(3, '0');
    return 'assets/mushaf_qcf/layout/page_$padded.json';
  }

  static String fontAssetPathFor(int pageNumber) {
    final family = fontFamilyFor(pageNumber);
    return 'assets/mushaf_qcf/fonts/$family.ttf';
  }

  static Future<Uint8List> _readAssetBytes(String assetPath) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final bytes = await _assetPackChannel.invokeMethod<Uint8List>(
          'readAssetBytes',
          <String, dynamic>{'path': assetPath},
        );
        if (bytes != null) {
          return bytes;
        }
      } catch (_) {}
    }
    final data = await rootBundle.load(assetPath);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static Future<Uint8List> _loadLayoutJsonBytes(int page) {
    return _readAssetBytes(layoutAssetPathFor(page));
  }

  static Future<void> _dedupedFontLoad(
    String family,
    Future<Uint8List> Function() loadBytes,
  ) {
    if (_loadedFonts.contains(family)) {
      return Future<void>.value();
    }
    final existing = _inFlightFonts[family];
    if (existing != null) {
      return existing;
    }
    final future = () async {
      final bytes = await loadBytes();
      final loader = FontLoader(family);
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
      _loadedFonts.add(family);
    }().whenComplete(() {
      _inFlightFonts.remove(family);
    });
    _inFlightFonts[family] = future;
    return future;
  }

  static Future<void> _registerFontBytes(String family, Uint8List bytes) =>
      _dedupedFontLoad(family, () async => bytes);

  static Future<void> _ensureFontLoaded(String family, String assetPath) =>
      _dedupedFontLoad(family, () => _readAssetBytes(assetPath));

  static Future<Uint8List> _loadPageBundleAndFonts(int page) async {
    final pageFamily = fontFamilyFor(page);
    final basmalaFuture = _ensureFontLoaded(
      basmalaFontFamily,
      'assets/mushaf_qcf/fonts/$basmalaFontFamily.ttf',
    );

    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !_loadedFonts.contains(pageFamily)) {
      try {
        final bundle = await _assetPackChannel.invokeMapMethod<String, dynamic>(
          'readMushafPageBundle',
          <String, dynamic>{
            'layoutPath': layoutAssetPathFor(page),
            'fontPath': fontAssetPathFor(page),
          },
        );
        final layoutBytes = bundle?['layout'];
        final fontBytes = bundle?['font'];
        if (layoutBytes is Uint8List && fontBytes is Uint8List) {
          await Future.wait<void>(<Future<void>>[
            basmalaFuture,
            _registerFontBytes(pageFamily, fontBytes),
          ]);
          return layoutBytes;
        }
      } catch (_) {}
    }

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      _loadLayoutJsonBytes(page),
      basmalaFuture,
      _ensureFontLoaded(pageFamily, fontAssetPathFor(page)),
    ]);
    return results[0] as Uint8List;
  }

  static String _cacheKey(int pageNumber, int? onlySurahNumber) =>
      onlySurahNumber != null
          ? '${onlySurahNumber}_$pageNumber'
          : 'mushaf_$pageNumber';

  static QcfMushafPageData? getCachedPage(
    int pageNumber, {
    int? onlySurahNumber,
  }) {
    final page = pageNumber.clamp(1, 604);
    final key = _cacheKey(page, onlySurahNumber);
    final hit = _pageCache.remove(key);
    if (hit != null) {
      _pageCache[key] = hit;
    }
    return hit;
  }

  static Future<QcfMushafPageData> loadPage(
    int pageNumber, {
    int? onlySurahNumber,
    String origin = 'ON_DEMAND',
  }) async {
    final page = pageNumber.clamp(1, 604);
    final key = _cacheKey(page, onlySurahNumber);
    final cached = _pageCache.remove(key);
    if (cached != null) {
      _pageCache[key] = cached;
      return cached;
    }

    final existing = _inFlightPages[key];
    if (existing != null) {
      _qcfPerfLog('loadPage page=$page cache=IN_FLIGHT');
      return existing;
    }

    final future = () async {
      final totalSw = !kReleaseMode ? (Stopwatch()..start()) : null;
      if (!kReleaseMode) {
        developer.Timeline.startSync('QCF.loadPage($page)');
      }
      try {
        int jsonReadUs = 0;
        int jsonParseUs = 0;
        final readSw = !kReleaseMode ? (Stopwatch()..start()) : null;
        final layoutBytes = await _loadPageBundleAndFonts(page);
        if (readSw != null) {
          readSw.stop();
          jsonReadUs = readSw.elapsedMicroseconds;
        }
        final parseSw = !kReleaseMode ? (Stopwatch()..start()) : null;
        final pageData = await _QcfParserWorker.parseBytes(
          layoutBytes,
          fontFamily: fontFamilyFor(page),
          onlySurahNumber: onlySurahNumber,
        );
        if (parseSw != null) {
          parseSw.stop();
          jsonParseUs = parseSw.elapsedMicroseconds;
        }

        if (_pageCache.length >= _maxCacheSize) {
          _pageCache.remove(_pageCache.keys.first);
        }
        _pageCache[key] = pageData;
        if (totalSw != null) {
          totalSw.stop();
          _qcfPerfLog(
            'loadPage page=$page origin=$origin cache=MISS total=${(totalSw.elapsedMicroseconds / 1000.0).toStringAsFixed(2)}ms (jsonRead=${(jsonReadUs / 1000.0).toStringAsFixed(2)}ms, jsonParse=${(jsonParseUs / 1000.0).toStringAsFixed(2)}ms)',
          );
        }
        return pageData;
      } finally {
        if (!kReleaseMode) {
          developer.Timeline.finishSync();
        }
      }
    }()
        .whenComplete(() {
      _inFlightPages.remove(key);
    });

    _inFlightPages[key] = future;
    return future;
  }

  static void prefetchAdjacentPages(
    int pageNumber, {
    int direction = 1,
    int? onlySurahNumber,
    List<int>? allowedPages,
  }) {
    final generation = ++_pagePrefetchGeneration;
    final readingDirection = direction < 0 ? -1 : 1;
    final targets = <int>[
      pageNumber + readingDirection,
      pageNumber - readingDirection,
    ];
    for (int step = 2; step <= _prefetchAheadPages; step++) {
      targets.add(pageNumber + (readingDirection * step));
      if (step <= _prefetchBehindPages) {
        targets.add(pageNumber - (readingDirection * step));
      }
    }

    _qcfPerfLog(
      'prefetchAdjacent scheduled center=$pageNumber dir=$readingDirection gen=$generation targets=$targets',
    );

    final allowedPageSet = allowedPages?.toSet();

    SchedulerBinding.instance.scheduleTask<void>(
      () async {
        final sw = !kReleaseMode ? (Stopwatch()..start()) : null;
        int loadedCount = 0;
        for (int i = 0; i < targets.length; i++) {
          final target = targets[i];
          if (target < 1 || target > 604) continue;
          if (allowedPageSet != null && !allowedPageSet.contains(target)) {
            continue;
          }
          if (getCachedPage(target, onlySurahNumber: onlySurahNumber) != null) {
            continue;
          }

          if (generation != _pagePrefetchGeneration) {
            _qcfPerfLog(
              'prefetchAdjacent cancelled gen=$generation after=$loadedCount before=$target',
            );
            return;
          }

          final aheadSteps = (target - pageNumber) * readingDirection;
          final isImmediateAdjacent =
              i < 2 || (aheadSteps > 0 && aheadSteps <= 3);
          if (isImmediateAdjacent) {
            await SchedulerBinding.instance.endOfFrame;
            await _waitForScrollIdle();
          } else {
            await _waitForSettledFrames();
          }
          if (generation != _pagePrefetchGeneration) {
            _qcfPerfLog(
              'prefetchAdjacent cancelled gen=$generation after=$loadedCount before=$target',
            );
            return;
          }

          try {
            await loadPage(
              target,
              onlySurahNumber: onlySurahNumber,
              origin: 'SPECULATIVE_PREFETCH',
            );
            loadedCount++;
          } catch (_) {
            // The visible page will retry normally if prefetching fails.
          }
        }
        if (sw != null) {
          sw.stop();
          _qcfPerfLog(
            'prefetchAdjacent completed center=$pageNumber gen=$generation loaded=$loadedCount total=${(sw.elapsedMicroseconds / 1000.0).toStringAsFixed(2)}ms',
          );
        }
      },
      Priority.idle,
      debugLabel: 'QCF adjacent page prefetch',
    );
  }

  static void prefetchPages(
    List<int> pages, {
    int? onlySurahNumber,
  }) {
    _qcfPerfLog('prefetchPages scheduled count=${pages.length}');
    SchedulerBinding.instance.scheduleTask<void>(
      () async {
        final sw = !kReleaseMode ? (Stopwatch()..start()) : null;
        int loadedCount = 0;
        for (final target in pages) {
          if (target < 1 || target > 604) continue;
          if (getCachedPage(target, onlySurahNumber: onlySurahNumber) != null) {
            continue;
          }
          await _waitForSettledFrames();
          try {
            await loadPage(
              target,
              onlySurahNumber: onlySurahNumber,
              origin: 'SPECULATIVE_PREFETCH',
            );
            loadedCount++;
          } catch (_) {
            // The visible page will retry normally if prefetching fails.
          }
        }
        if (sw != null) {
          sw.stop();
          _qcfPerfLog(
            'prefetchPages completed loaded=$loadedCount total=${(sw.elapsedMicroseconds / 1000.0).toStringAsFixed(2)}ms',
          );
        }
      },
      Priority.idle,
      debugLabel: 'QCF pages prefetch',
    );
  }

  static Future<void> _waitForSettledFrames() async {
    for (int attempt = 0; attempt < _maxSettleAttempts; attempt++) {
      await Future<void>.delayed(
        SchedulerBinding.instance.hasScheduledFrame
            ? _prefetchSettleDelay
            : _prefetchQuietCheckDelay,
      );
      if (!SchedulerBinding.instance.hasScheduledFrame && !_scrollActive) {
        return;
      }
    }
    await _waitForScrollIdle();
  }
}

class _QcfParseArgs {
  final TransferableTypedData? layoutTransferable;
  final Uint8List? layoutBytes;
  final String fontFamily;
  final int? onlySurahNumber;

  const _QcfParseArgs({
    this.layoutTransferable,
    this.layoutBytes,
    required this.fontFamily,
    this.onlySurahNumber,
  });
}

class _QcfParserWorker {
  static SendPort? _workerPort;
  static ReceivePort? _responsePort;
  static Future<SendPort?>? _booting;
  static int _nextRequestId = 0;
  static final Map<int, Completer<QcfMushafPageData>> _pending =
      <int, Completer<QcfMushafPageData>>{};

  static Future<SendPort?> _ensureStarted() {
    final existing = _workerPort;
    if (existing != null) {
      return Future<SendPort?>.value(existing);
    }
    return _booting ??= _spawnWorker();
  }

  static Future<SendPort?> _spawnWorker() async {
    if (kIsWeb) {
      _booting = null;
      return null;
    }
    try {
      final readyPort = ReceivePort();
      final responsePort = ReceivePort();
      _responsePort = responsePort;
      responsePort.listen((dynamic message) {
        if (message is List && message.length == 3) {
          final id = message[0] as int;
          final completer = _pending.remove(id);
          if (completer == null || completer.isCompleted) return;
          final error = message[2];
          if (error != null) {
            completer.completeError(error);
          } else {
            completer.complete(message[1] as QcfMushafPageData);
          }
        }
      });

      await Isolate.spawn<List<SendPort>>(
        _qcfWorkerEntrypoint,
        <SendPort>[readyPort.sendPort, responsePort.sendPort],
      );
      final workerPort = await readyPort.first as SendPort;
      readyPort.close();
      _workerPort = workerPort;
      return workerPort;
    } catch (_) {
      _responsePort?.close();
      _responsePort = null;
      _workerPort = null;
      _booting = null;
      return null;
    }
  }

  static Future<QcfMushafPageData> parseBytes(
    Uint8List layoutBytes, {
    required String fontFamily,
    int? onlySurahNumber,
  }) async {
    final port = await _ensureStarted();
    if (port == null) {
      return _parseQcfPageData(
        _QcfParseArgs(
          layoutBytes: layoutBytes,
          fontFamily: fontFamily,
          onlySurahNumber: onlySurahNumber,
        ),
      );
    }
    final args = _QcfParseArgs(
      layoutTransferable: TransferableTypedData.fromList(<Uint8List>[
        layoutBytes,
      ]),
      fontFamily: fontFamily,
      onlySurahNumber: onlySurahNumber,
    );
    final id = ++_nextRequestId;
    final completer = Completer<QcfMushafPageData>();
    _pending[id] = completer;
    port.send(<Object?>[id, args]);
    return completer.future;
  }
}

void _qcfWorkerEntrypoint(List<SendPort> ports) {
  final readyPort = ports[0];
  final responsePort = ports[1];
  final inbox = ReceivePort();
  readyPort.send(inbox.sendPort);
  inbox.listen((dynamic message) {
    if (message is List && message.length == 2) {
      final id = message[0] as int;
      final args = message[1] as _QcfParseArgs;
      try {
        final parsed = _parseQcfPageData(args);
        responsePort.send(<Object?>[id, parsed, null]);
      } catch (e) {
        responsePort.send(<Object?>[id, null, e.toString()]);
      }
    }
  });
}

QcfMushafPageData _parseQcfPageData(_QcfParseArgs args) {
  final bytes = args.layoutTransferable?.materialize().asUint8List() ??
      args.layoutBytes!;
  final layoutJson = utf8.decode(bytes);
  final decoded = jsonDecode(layoutJson) as Map<String, dynamic>;
  return QcfMushafPageData.fromJson(
    decoded,
    fontFamily: args.fontFamily,
    onlySurahNumber: args.onlySurahNumber,
  );
}
