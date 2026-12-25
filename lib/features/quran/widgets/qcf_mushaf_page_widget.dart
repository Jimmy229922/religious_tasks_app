import 'dart:collection';
import 'dart:developer' as developer;
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/qcf_mushaf_repository.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';
import 'package:religious_tasks_app/features/quran/widgets/qcf_opening_page_frame.dart';

class QcfMushafPageWidget extends StatefulWidget {
  final QcfMushafPageData pageData;
  final String? highlightedVerseKey;
  final Set<String>? highlightedVerseKeys;
  final bool isPageBookmarked;
  final double topInset;
  final bool isDark;
  final Color accentColor;
  final void Function(int surahNumber, int ayahNumber)? onTapVerse;
  final void Function(int surahNumber, int ayahNumber)? onLongPressVerse;

  const QcfMushafPageWidget({
    super.key,
    required this.pageData,
    required this.highlightedVerseKey,
    this.highlightedVerseKeys,
    this.isPageBookmarked = false,
    this.topInset = 0.0,
    required this.isDark,
    required this.accentColor,
    this.onTapVerse,
    this.onLongPressVerse,
  });

  static bool prepareInBackground({
    required QcfMushafPageData pageData,
    required bool isDark,
    required TextScaler textScaler,
    Duration budget = const Duration(milliseconds: 3),
  }) {
    return _PreparedPageCache.prepareIncrementally(
      pageData: pageData,
      isDark: isDark,
      textScaler: textScaler,
      budget: budget,
    );
  }

  static bool isPrepared({
    required QcfMushafPageData pageData,
    required bool isDark,
    required TextScaler textScaler,
  }) {
    return _PreparedPageCache.contains(
      _PreparedPageCache.keyFor(pageData, isDark, textScaler),
    );
  }

  static bool hasRasterReady({
    required QcfMushafPageData pageData,
    required bool isDark,
    required TextScaler textScaler,
  }) {
    if (pageData.pageNumber == 1 || pageData.pageNumber == 2) return true;
    return _PreparedPageCache.hasRasterReady(
      pageData: pageData,
      isDark: isDark,
      textScaler: textScaler,
    );
  }

  static Future<void> rasterizeInBackground({
    required QcfMushafPageData pageData,
    required bool isDark,
    required TextScaler textScaler,
  }) {
    if (pageData.pageNumber == 1 || pageData.pageNumber == 2) {
      return Future<void>.value();
    }
    return _PreparedPageCache.rasterizeCachedIfPossible(
      pageData: pageData,
      isDark: isDark,
      textScaler: textScaler,
    );
  }

  static void clearRasterCache() {
    _PreparedPageCache.clearAllRasters();
  }

  static List<QcfMushafLine> _renderableLines(QcfMushafPageData pageData) {
    final pageNumber = pageData.pageNumber;
    if (pageNumber == 1 || pageNumber == 2) {
      return pageData.lines
          .where((l) => l.type != 'surah-header')
          .toList(growable: false);
    }
    return pageData.lines;
  }

  static final TextStyle _headerMetaBaseStyle = GoogleFonts.cairo(
    fontSize: 11.5,
    fontWeight: FontWeight.w700,
  );
  static final TextStyle _pageFooterBaseStyle = GoogleFonts.cairo(
    fontSize: 12,
    fontWeight: FontWeight.w700,
  );

  static Color _inkColorFor(bool isDark) =>
      isDark ? const Color(0xFFF3EFE4) : const Color(0xFF1A1610);

  static Color _divineColorFor(bool isDark) =>
      isDark ? const Color(0xFFE05252) : const Color(0xFFA82020);

  @override
  State<QcfMushafPageWidget> createState() => _QcfMushafPageWidgetState();
}

class _QcfMushafPageWidgetState extends State<QcfMushafPageWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _highlightFadeController;
  _PreparedPageEntry? _preparedEntry;
  Set<String> _renderedHighlightKeys = const <String>{};

  Set<String> _resolveKeys(QcfMushafPageWidget w) {
    final multi = w.highlightedVerseKeys;
    if (multi != null && multi.isNotEmpty) return multi;
    final single = w.highlightedVerseKey;
    if (single != null && single.isNotEmpty) return <String>{single};
    return const <String>{};
  }

  @override
  void initState() {
    super.initState();
    _renderedHighlightKeys = _resolveKeys(widget);
    _highlightFadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 480),
      value: _renderedHighlightKeys.isNotEmpty ? 1.0 : 0.0,
    );
    _highlightFadeController.addStatusListener((status) {
      if (status == AnimationStatus.dismissed &&
          mounted &&
          _resolveKeys(widget).isEmpty &&
          _renderedHighlightKeys.isNotEmpty) {
        setState(() {
          _renderedHighlightKeys = const <String>{};
        });
      }
    });
    if (widget.highlightedVerseKeys != null &&
        widget.highlightedVerseKeys!.isNotEmpty) {
      _highlightFadeController.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant QcfMushafPageWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextKeys = _resolveKeys(widget);
    final prevKeys = _resolveKeys(oldWidget);
    if (!setEquals(nextKeys, prevKeys)) {
      if (nextKeys.isNotEmpty) {
        _renderedHighlightKeys = nextKeys;
        _highlightFadeController.forward(from: 0.0);
      } else if (_renderedHighlightKeys.isNotEmpty) {
        _highlightFadeController.reverse();
      }
    }
  }

  void _releasePreparedEntry() {
    final existing = _preparedEntry;
    if (existing != null) {
      _PreparedPageCache.release(existing);
    }
    _preparedEntry = null;
  }

  List<_PreparedQcfLine> _ensureLinesPrepared({
    required List<QcfMushafLine> lines,
    required Color inkColor,
    required Color divineNameColor,
    required bool isDark,
    required TextScaler textScaler,
  }) {
    final key = _PreparedPageCache.keyFor(widget.pageData, isDark, textScaler);
    final current = _preparedEntry;
    if (current != null && current.key == key) {
      return current.lines;
    }
    _releasePreparedEntry();
    final entry = _PreparedPageCache.acquire(key, () {
      final finished = _PreparedPageCache.takePartialAndFinish(key);
      if (finished != null) return finished;
      final sw = !kReleaseMode ? (Stopwatch()..start()) : null;
      if (!kReleaseMode) {
        developer.Timeline.startSync(
          'QCF.ensureLinesPrepared(p${widget.pageData.pageNumber})',
        );
      }
      int totalTextLayoutUs = 0;
      try {
        final built = List<_PreparedQcfLine>.generate(
          lines.length,
          (i) => _PreparedQcfLine.prepare(
            line: lines[i],
            fontFamily: widget.pageData.fontFamily,
            inkColor: inkColor,
            divineNameColor: divineNameColor,
            isDark: isDark,
            textScaler: textScaler,
            onLayoutUs: !kReleaseMode
                ? (layoutUs) {
                    totalTextLayoutUs += layoutUs;
                  }
                : null,
          ),
          growable: false,
        );
        if (sw != null) {
          sw.stop();
          debugPrint(
            '[QCF_PERF] ensureLinesPrepared page=${widget.pageData.pageNumber} lines=${lines.length} total=${(sw.elapsedMicroseconds / 1000.0).toStringAsFixed(2)}ms (textLayout=${(totalTextLayoutUs / 1000.0).toStringAsFixed(2)}ms)',
          );
        }
        return built;
      } finally {
        if (!kReleaseMode) {
          developer.Timeline.finishSync();
        }
      }
    });
    _preparedEntry = entry;
    return entry.lines;
  }

  @override
  void dispose() {
    _releasePreparedEntry();
    _highlightFadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kReleaseMode) {
      developer.Timeline.startSync('QCF.buildPageWidget(p${widget.pageData.pageNumber})');
    }
    try {
      final isDark = widget.isDark;
      final paperColor =
          isDark ? const Color(0xFF121820) : const Color(0xFFFBF7EE);
    final inkColor = QcfMushafPageWidget._inkColorFor(isDark);
    final divineNameColor = QcfMushafPageWidget._divineColorFor(isDark);
    final metaColor =
        isDark ? const Color(0xFFD4AF37) : const Color(0xFF78552B);
    final headerMetaStyle =
        QcfMushafPageWidget._headerMetaBaseStyle.copyWith(color: metaColor);
    final footerPageStyle =
        QcfMushafPageWidget._pageFooterBaseStyle.copyWith(color: metaColor);
    final dividerColor =
        (isDark ? const Color(0xFFD4AF37) : const Color(0xFFB5945B))
            .withValues(alpha: 0.32);
    final highlightBg =
        isDark ? const Color(0x4DF59E0B) : const Color(0x55FDE68A);
    final highlightBorderColor =
        isDark ? const Color(0x80F59E0B) : const Color(0x80C9A23A);
    final pageEdgeDividerColor =
        isDark ? const Color(0xFF2B3440) : const Color(0xFFA79B87);
    final pageEdgeShadowColor = isDark
        ? Colors.black.withValues(alpha: 0.25)
        : const Color(0x1E4A3B24);

    final pageNumber = widget.pageData.pageNumber;
    final arabicPage = QuranTextFormatter.toArabicDigits(pageNumber.toString());
    final arabicJuz = QuranTextFormatter.toArabicDigits(
      widget.pageData.juz.toString(),
    );
    final arabicHizb = QuranTextFormatter.toArabicDigits(
      QuranPageMapping.getHizbForPage(pageNumber).toString(),
    );

    final isOpeningPage = pageNumber == 1 || pageNumber == 2;
    final lines = QcfMushafPageWidget._renderableLines(widget.pageData);
    final isCompactPage = lines.length < 13;

    final textScaler = MediaQuery.textScalerOf(context);
    final preparedLines = _ensureLinesPrepared(
      lines: lines,
      inkColor: inkColor,
      divineNameColor: divineNameColor,
      isDark: isDark,
      textScaler: textScaler,
    );

    Widget buildCompactVerses() {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final prepared in preparedLines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: prepared.isHeader
                      ? SizedBox(
                          width: 340,
                          child: MushafSurahHeaderBanner(
                            surahName: prepared.cleanHeaderName,
                            fontSize: 18,
                            accentColor: widget.accentColor,
                            isDark: isDark,
                          ),
                        )
                      : _QcfCompactLineCanvas(
                          line: prepared,
                          isDark: isDark,
                          highlightedVerseKeys: _renderedHighlightKeys,
                          highlightColor: highlightBg,
                          highlightBorderColor: highlightBorderColor,
                          highlightFade: _highlightFadeController,
                          onTapVerse: widget.onTapVerse,
                          onLongPressVerse: widget.onLongPressVerse,
                        ),
                ),
            ],
          ),
        ),
      );
    }

    final surahMeta = isOpeningPage
        ? QuranData.surahs.firstWhere(
            (s) => s.number == widget.pageData.surahNumber,
            orElse: () => QuranData.surahs.first,
          )
        : null;

    return RepaintBoundary(
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(top: widget.topInset),
            child: Container(
              decoration: BoxDecoration(
                color: paperColor,
                border: Border(
                  left: BorderSide(color: pageEdgeDividerColor, width: 1.2),
                  right: BorderSide(
                    color: pageEdgeDividerColor.withValues(alpha: 0.35),
                    width: 0.5,
                  ),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'سورة ${widget.pageData.surahName}',
                          overflow: TextOverflow.ellipsis,
                          style: headerMetaStyle,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          'الجزء $arabicJuz | الحزب $arabicHizb',
                          overflow: TextOverflow.ellipsis,
                          style: headerMetaStyle,
                        ),
                      ),
                    ],
                  ),
                  Divider(height: 8, thickness: 0.8, color: dividerColor),
                  Expanded(
                    child: isOpeningPage
                        ? QcfOpeningPageFrame(
                            pageNumber: pageNumber,
                            surahName: surahMeta!.name,
                            ayahCount: surahMeta.ayahCount,
                            isDark: isDark,
                            versesChild: buildCompactVerses(),
                          )
                        : (isCompactPage
                            ? buildCompactVerses()
                            : _QcfStandardVersesSheet(
                                entry: _preparedEntry!,
                                lines: preparedLines,
                                isDark: isDark,
                                accentColor: widget.accentColor,
                                highlightedVerseKeys: _renderedHighlightKeys,
                                highlightColor: highlightBg,
                                highlightBorderColor: highlightBorderColor,
                                highlightFade: _highlightFadeController,
                                onTapVerse: widget.onTapVerse,
                                onLongPressVerse: widget.onLongPressVerse,
                              )),
                  ),
                  Divider(height: 8, thickness: 0.8, color: dividerColor),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      arabicPage,
                      textAlign: TextAlign.center,
                      style: footerPageStyle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.isPageBookmarked)
            Positioned(
              top: 0,
              left: 38,
              child: MushafBookmarkRibbon(
                isDark: isDark,
                height: widget.topInset + 130,
              ),
            ),
          Positioned(
            top: widget.topInset,
            bottom: 0,
            left: 1.2,
            width: 6,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      pageEdgeShadowColor,
                      pageEdgeShadowColor.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    } finally {
      if (!kReleaseMode) {
        developer.Timeline.finishSync();
      }
    }
  }
}

class _AyahRef {
  final int surah;
  final int ayah;

  const _AyahRef(this.surah, this.ayah);
}

class _PreparedPageEntry {
  final String key;
  final List<_PreparedQcfLine> lines;
  int refCount = 0;
  ui.Picture? _cachedStaticPicture;
  Size? _cachedStaticSize;
  bool? _cachedStaticIsDark;
  ui.Image? _cachedRasterImage;
  Size? _cachedRasterSize;
  double? _cachedRasterDpr;
  bool? _cachedRasterIsDark;
  bool _isRasterizing = false;

  _PreparedPageEntry({required this.key, required this.lines});

  bool hasMatchingRaster(Size size, double dpr, bool isDark) {
    final img = _cachedRasterImage;
    if (img == null) return false;
    final sz = _cachedRasterSize;
    final cachedDpr = _cachedRasterDpr;
    if (sz == null || cachedDpr == null) return false;
    return _cachedRasterIsDark == isDark &&
        (sz.width - size.width).abs() < 0.5 &&
        (sz.height - size.height).abs() < 0.5 &&
        (cachedDpr - dpr).abs() < 0.05;
  }

  void ensureStaticPicture(Size size, bool isDark) {
    if (lines.isEmpty || size.width <= 0 || size.height <= 0) return;
    if (_cachedStaticPicture == null ||
        _cachedStaticSize != size ||
        _cachedStaticIsDark != isDark) {
      _cachedStaticPicture?.dispose();
      final recorder = ui.PictureRecorder();
      final recordingCanvas = Canvas(recorder);
      _QcfStaticLinesPainter.drawLines(recordingCanvas, size, lines, isDark);
      _cachedStaticPicture = recorder.endRecording();
      _cachedStaticSize = size;
      _cachedStaticIsDark = isDark;
    }
  }

  void drawStaticOrRaster(
    Canvas canvas,
    Size size,
    double dpr,
    bool isDark,
  ) {
    if (lines.isEmpty || size.width <= 0 || size.height <= 0) return;
    final img = _cachedRasterImage;
    if (img != null && hasMatchingRaster(size, dpr, isDark)) {
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(0, 0, size.width, size.height),
        _QcfStaticLinesPainter._rasterBlitPaint,
      );
      return;
    }
    ensureStaticPicture(size, isDark);
    final pic = _cachedStaticPicture;
    if (pic != null) {
      canvas.drawPicture(pic);
    }
  }

  Future<void> rasterizeAsync(Size size, double dpr, bool isDark) async {
    if (lines.isEmpty ||
        size.width <= 0 ||
        size.height <= 0 ||
        _isRasterizing ||
        hasMatchingRaster(size, dpr, isDark)) {
      return;
    }
    _isRasterizing = true;
    try {
      final safeDpr = dpr.clamp(1.0, 3.0);
      final maxScaleW = 1600.0 / size.width;
      final maxScaleH = 2600.0 / size.height;
      final effectiveScale = math.min(safeDpr, math.min(maxScaleW, maxScaleH));
      final pxW = (size.width * effectiveScale).round().clamp(1, 1600);
      final pxH = (size.height * effectiveScale).round().clamp(1, 2600);

      final recorder = ui.PictureRecorder();
      final recordingCanvas = Canvas(recorder);
      recordingCanvas.scale(pxW / size.width, pxH / size.height);
      _QcfStaticLinesPainter.drawLines(recordingCanvas, size, lines, isDark);
      final pic = recorder.endRecording();
      try {
        final rasterGen = _PreparedPageCache._rasterGeneration;
        final image = await pic.toImage(pxW, pxH);
        if (!_PreparedPageCache.isEntryLive(this, rasterGen)) {
          image.dispose();
          return;
        }
        _cachedRasterImage?.dispose();
        _cachedRasterImage = image;
        _cachedRasterSize = size;
        _cachedRasterDpr = dpr;
        _cachedRasterIsDark = isDark;
        _cachedStaticPicture?.dispose();
        _cachedStaticPicture = null;
        _cachedStaticSize = null;
        _cachedStaticIsDark = null;
        _PreparedPageCache.trackRasterEntry(this);
      } finally {
        pic.dispose();
      }
    } catch (_) {
    } finally {
      _isRasterizing = false;
    }
  }

  void disposeRasterOnly() {
    _cachedRasterImage?.dispose();
    _cachedRasterImage = null;
    _cachedRasterSize = null;
    _cachedRasterDpr = null;
    _cachedRasterIsDark = null;
  }

  void disposeLines() {
    disposeRasterOnly();
    _cachedStaticPicture?.dispose();
    _cachedStaticPicture = null;
    _cachedStaticSize = null;
    _cachedStaticIsDark = null;
    for (final line in lines) {
      line.dispose();
    }
  }
}

class _PreparedPageCache {
  static const int _capacity = 24;
  static const int _maxPartials = 3;
  static const int _maxRasters = 7;
  static final LinkedHashMap<String, _PreparedPageEntry> _entries =
      LinkedHashMap<String, _PreparedPageEntry>();
  static final LinkedHashMap<String, _PartialPagePreparation> _partials =
      LinkedHashMap<String, _PartialPagePreparation>();
  static final LinkedHashMap<String, _PreparedPageEntry> _rasterLru =
      LinkedHashMap<String, _PreparedPageEntry>();
  static Size? _lastSheetSize;
  static double? _lastSheetDpr;
  static int _rasterGeneration = 0;

  static bool isEntryLive(_PreparedPageEntry entry, int rasterGen) =>
      _rasterGeneration == rasterGen && identical(_entries[entry.key], entry);

  static void recordViewportMetrics(Size size, double dpr) {
    if (size.width <= 0 || size.height <= 0 || dpr <= 0) return;
    _lastSheetSize = size;
    _lastSheetDpr = dpr;
  }

  static void trackRasterEntry(_PreparedPageEntry entry) {
    _rasterLru.remove(entry.key);
    _rasterLru[entry.key] = entry;
    while (_rasterLru.length > _maxRasters) {
      final oldestKey = _rasterLru.keys.first;
      final oldest = _rasterLru.remove(oldestKey);
      if (oldest != null && !identical(oldest, entry)) {
        oldest.disposeRasterOnly();
      }
    }
  }

  static void clearAllRasters() {
    _rasterGeneration++;
    for (final entry in _rasterLru.values) {
      entry.disposeRasterOnly();
    }
    _rasterLru.clear();
  }

  static String keyFor(
    QcfMushafPageData pageData,
    bool isDark,
    TextScaler textScaler,
  ) =>
      '${pageData.pageNumber}_${pageData.surahNumber}_${pageData.lines.length}_${isDark}_${textScaler.scale(100).toStringAsFixed(1)}';

  static bool contains(String key) => _entries.containsKey(key);

  static bool hasRasterReady({
    required QcfMushafPageData pageData,
    required bool isDark,
    required TextScaler textScaler,
  }) {
    final size = _lastSheetSize;
    final dpr = _lastSheetDpr;
    if (size == null || dpr == null) return true;
    final key = keyFor(pageData, isDark, textScaler);
    final entry = _entries[key];
    if (entry == null) return false;
    return entry.hasMatchingRaster(size, dpr, isDark);
  }

  static Future<void> rasterizeCachedIfPossible({
    required QcfMushafPageData pageData,
    required bool isDark,
    required TextScaler textScaler,
  }) async {
    final size = _lastSheetSize;
    final dpr = _lastSheetDpr;
    if (size == null || dpr == null) return;
    final key = keyFor(pageData, isDark, textScaler);
    final entry = _entries[key];
    if (entry == null) return;
    await entry.rasterizeAsync(size, dpr, isDark);
  }

  static bool prepareIncrementally({
    required QcfMushafPageData pageData,
    required bool isDark,
    required TextScaler textScaler,
    required Duration budget,
  }) {
    final key = keyFor(pageData, isDark, textScaler);
    if (_entries.containsKey(key)) return true;
    final partial = _partials.remove(key) ??
        _PartialPagePreparation(
          lines: QcfMushafPageWidget._renderableLines(pageData),
          fontFamily: pageData.fontFamily,
          isDark: isDark,
          textScaler: textScaler,
        );
    final sw = Stopwatch()..start();
    do {
      partial.prepareNext();
    } while (!partial.isComplete && sw.elapsed < budget);
    if (partial.isComplete) {
      _entries[key] = _PreparedPageEntry(key: key, lines: partial.takeLines());
      _trim();
      return true;
    }
    _partials[key] = partial;
    while (_partials.length > _maxPartials) {
      final oldestKey = _partials.keys.first;
      _partials.remove(oldestKey)?.dispose();
    }
    return false;
  }

  static List<_PreparedQcfLine>? takePartialAndFinish(String key) {
    final partial = _partials.remove(key);
    if (partial == null) return null;
    while (!partial.isComplete) {
      partial.prepareNext();
    }
    return partial.takeLines();
  }

  static _PreparedPageEntry acquire(
    String key,
    List<_PreparedQcfLine> Function() build,
  ) {
    final entry =
        _entries.remove(key) ?? _PreparedPageEntry(key: key, lines: build());
    _entries[key] = entry;
    entry.refCount++;
    _trim();
    return entry;
  }

  static void release(_PreparedPageEntry entry) {
    entry.refCount--;
    _trim();
  }

  static void _trim() {
    if (_entries.length <= _capacity) return;
    final removable =
        _entries.values.where((e) => e.refCount <= 0).toList(growable: false);
    for (final e in removable) {
      if (_entries.length <= _capacity) break;
      _entries.remove(e.key);
      _rasterLru.remove(e.key);
      e.disposeLines();
    }
  }
}

class _PartialPagePreparation {
  final List<QcfMushafLine> lines;
  final String fontFamily;
  final bool isDark;
  final TextScaler textScaler;
  final List<_PreparedQcfLine> _built = <_PreparedQcfLine>[];

  _PartialPagePreparation({
    required this.lines,
    required this.fontFamily,
    required this.isDark,
    required this.textScaler,
  });

  bool get isComplete => _built.length >= lines.length;

  void prepareNext() {
    if (isComplete) return;
    _built.add(
      _PreparedQcfLine.prepare(
        line: lines[_built.length],
        fontFamily: fontFamily,
        inkColor: QcfMushafPageWidget._inkColorFor(isDark),
        divineNameColor: QcfMushafPageWidget._divineColorFor(isDark),
        isDark: isDark,
        textScaler: textScaler,
      ),
    );
  }

  List<_PreparedQcfLine> takeLines() =>
      List<_PreparedQcfLine>.of(_built, growable: false);

  void dispose() {
    for (final line in _built) {
      line.dispose();
    }
    _built.clear();
  }
}

class _PreparedQcfLine {
  static final RegExp _surahPrefixRegex = RegExp(r'^سورة\s+');
  static final Paint _lightOrnamentPaint = Paint()
    ..color = const Color(0xFFFFFFFF);
  static final Paint _darkOrnamentFillPaint = Paint()
    ..color = const Color(0xFF1A222C);
  static final Paint _darkOrnamentRingPaint = Paint()
    ..color = const Color(0x38C9A354)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  static final Paint _highlightFillPaint = Paint();
  static final Paint _highlightBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9;
  static final Paint _sajdahLinePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.45
    ..strokeCap = StrokeCap.round;
  static final Paint _sajdahOrnamentPaint = Paint()
    ..style = PaintingStyle.fill;
  static final Path _sajdahDiamondPath = Path();

  final QcfMushafLine rawLine;
  final TextPainter? textPainter;
  final List<Rect> ornamentRects;
  final Rect? sajdahRect;
  final Map<String, ({int start, int end})> verseCharRanges;
  final List<_AyahRef?> _charToAyah;
  final Map<String, RRect?> _highlightCache = <String, RRect?>{};

  _PreparedQcfLine._({
    required this.rawLine,
    required this.textPainter,
    required this.ornamentRects,
    required this.sajdahRect,
    required this.verseCharRanges,
    required List<_AyahRef?> charToAyah,
  }) : _charToAyah = charToAyah;

  bool get isHeader => rawLine.type == 'surah-header';

  String get cleanHeaderName {
    final cleaned = rawLine.text.replaceFirst(_surahPrefixRegex, '').trim();
    return cleaned.isNotEmpty ? cleaned : rawLine.text;
  }

  double get naturalWidth => textPainter?.width ?? 0.0;
  double get naturalHeight => textPainter?.height ?? 0.0;

  static _PreparedQcfLine prepare({
    required QcfMushafLine line,
    required String fontFamily,
    required Color inkColor,
    required Color divineNameColor,
    required bool isDark,
    required TextScaler textScaler,
    void Function(int layoutUs)? onLayoutUs,
  }) {
    if (line.type == 'surah-header') {
      return _PreparedQcfLine._(
        rawLine: line,
        textPainter: null,
        ornamentRects: const <Rect>[],
        sajdahRect: null,
        verseCharRanges: const <String, ({int start, int end})>{},
        charToAyah: const <_AyahRef?>[],
      );
    }

    if (line.type == 'basmala') {
      final bsmlGlyph = line.qpcV1;
      final hasQcfBasmala = bsmlGlyph != null && bsmlGlyph.isNotEmpty;
      final tp = TextPainter(
        text: TextSpan(
          text: hasQcfBasmala
              ? bsmlGlyph
              : 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
          style: hasQcfBasmala
              ? TextStyle(
                  fontFamily: QcfMushafRepository.basmalaFontFamily,
                  fontSize: 24,
                  height: 1.25,
                  color: inkColor,
                )
              : GoogleFonts.amiri(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: inkColor,
                ),
        ),
        textDirection: hasQcfBasmala ? TextDirection.ltr : TextDirection.rtl,
        textAlign: TextAlign.center,
        maxLines: 1,
        textScaler: textScaler,
      );
      if (!kReleaseMode && onLayoutUs != null) {
        final sw = Stopwatch()..start();
        tp.layout();
        sw.stop();
        onLayoutUs(sw.elapsedMicroseconds);
      } else {
        tp.layout();
      }

      return _PreparedQcfLine._(
        rawLine: line,
        textPainter: tp,
        ornamentRects: const <Rect>[],
        sajdahRect: null,
        verseCharRanges: const <String, ({int start, int end})>{},
        charToAyah: const <_AyahRef?>[],
      );
    }

    final baseStyle = TextStyle(
      fontFamily: fontFamily,
      fontSize: 28,
      height: 1.35,
      color: inkColor,
    );
    final divineStyle = baseStyle.copyWith(color: divineNameColor);
    final ornamentColor =
        isDark ? const Color(0xFFE5C271) : const Color(0xFF6B4A20);
    final ornamentStyle = baseStyle.copyWith(
      color: ornamentColor,
      fontWeight: FontWeight.w600,
    );

    final spans = <InlineSpan>[];
    final ornamentRanges = <({int start, int end})>[];
    final verseCharRanges = <String, ({int start, int end})>{};
    final charToAyah = <_AyahRef?>[];
    int charOffset = 0;
    ({int start, int end})? sajdahRange;
    StringBuffer? pendingText;
    TextStyle? pendingStyle;

    void flushSpan() {
      if (pendingText != null && pendingText!.isNotEmpty) {
        spans.add(TextSpan(text: pendingText!.toString(), style: pendingStyle));
        pendingText = null;
        pendingStyle = null;
      }
    }

    void appendChars(String text, TextStyle style, _AyahRef? ref) {
      if (text.isEmpty) return;
      if (identical(pendingStyle, style)) {
        pendingText!.write(text);
      } else {
        flushSpan();
        pendingStyle = style;
        pendingText = StringBuffer(text);
      }
      for (int c = 0; c < text.length; c++) {
        charToAyah.add(ref);
      }
      charOffset += text.length;
    }

    for (int i = 0; i < line.words.length; i++) {
      final word = line.words[i];
      final wordStart = charOffset;
      final ref = _AyahRef(word.surahNumber, word.ayahNumber);
      final wordStyle = word.isDivineReference ? divineStyle : baseStyle;

      if (word.isPureAyahOrnament) {
        final ornStart = charOffset;
        appendChars(word.glyph, ornamentStyle, ref);
        ornamentRanges.add((start: ornStart, end: charOffset));
      } else if (word.hasTrailingAyahOrnament) {
        final splitIdx = word.glyph.lastIndexOf(' ');
        final wordPart = word.glyph.substring(0, splitIdx);
        final ornamentPart = word.glyph.substring(splitIdx + 1);
        if (word.isSajdahWord) {
          sajdahRange = (start: charOffset, end: charOffset + wordPart.length);
        }
        appendChars(wordPart, wordStyle, ref);
        appendChars(' ', baseStyle, ref);
        final ornStart = charOffset;
        appendChars(ornamentPart, ornamentStyle, ref);
        ornamentRanges.add((start: ornStart, end: charOffset));
      } else {
        if (word.isSajdahWord) {
          sajdahRange =
              (start: charOffset, end: charOffset + word.glyph.length);
        }
        appendChars(word.glyph, wordStyle, ref);
      }

      final verseKey = word.verseKey;
      final existingRange = verseCharRanges[verseKey];
      verseCharRanges[verseKey] = (
        start: existingRange != null ? existingRange.start : wordStart,
        end: charOffset,
      );

      if (i < line.words.length - 1) {
        final nextWord = line.words[i + 1];
        final sameAyah = nextWord.surahNumber == word.surahNumber &&
            nextWord.ayahNumber == word.ayahNumber;
        appendChars(' ', baseStyle, sameAyah ? ref : null);
      }
    }
    flushSpan();

    final tp = TextPainter(
      text: TextSpan(children: spans),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
      maxLines: 1,
      textScaler: textScaler,
    );
    if (!kReleaseMode) {
      developer.Timeline.startSync('QCF.lineLayout(line:${line.lineNumber})');
    }
    try {
      if (!kReleaseMode && onLayoutUs != null) {
        final sw = Stopwatch()..start();
        tp.layout();
        sw.stop();
        onLayoutUs(sw.elapsedMicroseconds);
      } else {
        tp.layout();
      }
    } finally {
      if (!kReleaseMode) {
        developer.Timeline.finishSync();
      }
    }

    final lineHeight = tp.height;
    final ornamentRects = <Rect>[];
    for (final range in ornamentRanges) {
      final boxes = tp.getBoxesForSelection(
        TextSelection(baseOffset: range.start, extentOffset: range.end),
      );
      if (boxes.isEmpty) continue;
      var left = boxes.first.left;
      var right = boxes.first.right;
      for (final b in boxes.skip(1)) {
        if (b.left < left) left = b.left;
        if (b.right > right) right = b.right;
      }
      ornamentRects.add(Rect.fromLTRB(left, 0.0, right, lineHeight));
    }

    Rect? sajdahRect;
    if (sajdahRange != null) {
      final boxes = tp.getBoxesForSelection(
        TextSelection(
          baseOffset: sajdahRange.start,
          extentOffset: sajdahRange.end,
        ),
      );
      if (boxes.isNotEmpty) {
        sajdahRect = boxes.first.toRect();
      }
    }

    return _PreparedQcfLine._(
      rawLine: line,
      textPainter: tp,
      ornamentRects: ornamentRects,
      sajdahRect: sajdahRect,
      verseCharRanges: verseCharRanges,
      charToAyah: charToAyah,
    );
  }

  RRect? highlightRRectFor(String? verseKey) {
    if (verseKey == null || textPainter == null) return null;
    final range = verseCharRanges[verseKey];
    if (range == null) return null;
    if (_highlightCache.containsKey(verseKey)) {
      return _highlightCache[verseKey];
    }
    final boxes = textPainter!.getBoxesForSelection(
      TextSelection(baseOffset: range.start, extentOffset: range.end),
    );
    if (boxes.isEmpty) {
      _highlightCache[verseKey] = null;
      return null;
    }
    var bounds = boxes.first.toRect();
    for (final box in boxes.skip(1)) {
      bounds = bounds.expandToInclude(box.toRect());
    }
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        bounds.left - 4,
        bounds.top + 1,
        bounds.right + 4,
        bounds.bottom - 1,
      ),
      const Radius.circular(9),
    );
    _highlightCache[verseKey] = rrect;
    return rrect;
  }

  _AyahRef? hitTestUnscaled(Offset localPos) {
    final tp = textPainter;
    if (tp == null || _charToAyah.isEmpty) return null;
    if (localPos.dx < -6 ||
        localPos.dx > tp.width + 6 ||
        localPos.dy < -4 ||
        localPos.dy > tp.height + 4) {
      return null;
    }
    final clamped = Offset(
      localPos.dx.clamp(0.0, tp.width),
      localPos.dy.clamp(0.0, tp.height),
    );
    final rawOffset = tp.getPositionForOffset(clamped).offset;
    final idx = rawOffset.clamp(0, _charToAyah.length - 1);
    return _charToAyah[idx] ??
        (idx > 0 ? _charToAyah[idx - 1] : null) ??
        (idx + 1 < _charToAyah.length ? _charToAyah[idx + 1] : null);
  }

  void paintStaticContent(Canvas canvas, bool isDark) {
    final tp = textPainter;
    if (tp == null) return;

    if (isDark) {
      for (final rect in ornamentRects) {
        final radius = math.min(rect.width - 6.0, rect.height - 12.0) / 2.0;
        if (radius <= 0.5) continue;
        final innerRadius = radius * 0.72;
        canvas.drawCircle(rect.center, innerRadius, _darkOrnamentFillPaint);
        canvas.drawCircle(rect.center, innerRadius + 0.8, _darkOrnamentRingPaint);
      }
    } else {
      for (final rect in ornamentRects) {
        final diameter = math.min(rect.width - 8.0, rect.height - 18.0);
        final radius = diameter / 2.0;
        if (radius <= 0.5) continue;
        canvas.drawCircle(rect.center, radius, _lightOrnamentPaint);
      }
    }

    tp.paint(canvas, Offset.zero);

    final sajdah = sajdahRect;
    if (sajdah != null) {
      _paintSajdahIndicator(canvas, sajdah, isDark);
    }
  }

  static void paintHighlightRRect(
    Canvas canvas,
    RRect rrect,
    Color fillColor,
    Color borderColor,
    double opacity,
  ) {
    final clampedOpacity = opacity.clamp(0.0, 1.0);
    _highlightFillPaint.color =
        fillColor.withValues(alpha: fillColor.a * clampedOpacity);
    canvas.drawRRect(rrect, _highlightFillPaint);
    _highlightBorderPaint.color =
        borderColor.withValues(alpha: borderColor.a * clampedOpacity);
    canvas.drawRRect(rrect, _highlightBorderPaint);
  }

  static void _paintSajdahIndicator(
    Canvas canvas,
    Rect wordRect,
    bool isDark,
  ) {
    final left = wordRect.left;
    final right = wordRect.right;
    final width = wordRect.width;
    if (width <= 4) return;

    final centerX = wordRect.center.dx;
    final padding = (width * 0.08).clamp(2.0, 5.0);
    final lineStartX = left + padding;
    final lineEndX = right - padding;
    if (lineEndX <= lineStartX) return;

    final lineY = wordRect.bottom - 2.0;
    final lineColor =
        isDark ? const Color(0xFFD4A84B) : const Color(0xFF6B4A20);
    final ornamentColor =
        isDark ? const Color(0xFFE5C271) : const Color(0xFF4A2D0C);

    _sajdahLinePaint.color = lineColor;

    const centerGap = 3.2;
    if (centerX - centerGap > lineStartX) {
      canvas.drawLine(
        Offset(lineStartX, lineY),
        Offset(centerX - centerGap, lineY),
        _sajdahLinePaint,
      );
    }
    if (lineEndX > centerX + centerGap) {
      canvas.drawLine(
        Offset(centerX + centerGap, lineY),
        Offset(lineEndX, lineY),
        _sajdahLinePaint,
      );
    }

    const r = 2.4;
    _sajdahDiamondPath
      ..reset()
      ..moveTo(centerX, lineY - r)
      ..lineTo(centerX + r, lineY)
      ..lineTo(centerX, lineY + r)
      ..lineTo(centerX - r, lineY)
      ..close();

    _sajdahOrnamentPaint.color = ornamentColor;
    canvas.drawPath(_sajdahDiamondPath, _sajdahOrnamentPaint);
  }

  void dispose() {
    textPainter?.dispose();
  }
}

class _QcfStandardVersesSheet extends StatelessWidget {
  final _PreparedPageEntry entry;
  final List<_PreparedQcfLine> lines;
  final bool isDark;
  final Color accentColor;
  final Set<String> highlightedVerseKeys;
  final Color highlightColor;
  final Color highlightBorderColor;
  final Animation<double> highlightFade;
  final void Function(int surahNumber, int ayahNumber)? onTapVerse;
  final void Function(int surahNumber, int ayahNumber)? onLongPressVerse;

  const _QcfStandardVersesSheet({
    required this.entry,
    required this.lines,
    required this.isDark,
    required this.accentColor,
    required this.highlightedVerseKeys,
    required this.highlightColor,
    required this.highlightBorderColor,
    required this.highlightFade,
    required this.onTapVerse,
    required this.onLongPressVerse,
  });

  _AyahRef? _hitTest(Offset localPos, Size areaSize) {
    if (lines.isEmpty || areaSize.width <= 0 || areaSize.height <= 0) {
      return null;
    }
    final slotH = areaSize.height / lines.length;
    if (slotH <= 0) return null;
    final slotIndex = (localPos.dy / slotH).floor();
    if (slotIndex < 0 || slotIndex >= lines.length) return null;

    final line = lines[slotIndex];
    if (line.isHeader || line.naturalWidth <= 0 || line.naturalHeight <= 0) {
      return null;
    }

    final scale = math.min(
      1.0,
      math.min(areaSize.width / line.naturalWidth, slotH / line.naturalHeight),
    );
    final dx = (areaSize.width - line.naturalWidth * scale) / 2.0;
    final dy =
        (slotIndex * slotH) + (slotH - line.naturalHeight * scale) / 2.0;

    return line.hitTestUnscaled(
      Offset((localPos.dx - dx) / scale, (localPos.dy - dy) / scale),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final activeKeys = highlightedVerseKeys;
    final hasHighlight = activeKeys.isNotEmpty &&
        lines.any(
          (l) => activeKeys.any((k) => l.verseCharRanges.containsKey(k)),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final areaSize = Size(constraints.maxWidth, constraints.maxHeight);
        _PreparedPageCache.recordViewportMetrics(areaSize, dpr);
        final slotH =
            lines.isEmpty ? 0.0 : constraints.maxHeight / lines.length;

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: onTapVerse == null
              ? null
              : (details) {
                  final hit = _hitTest(details.localPosition, areaSize);
                  if (hit != null) {
                    onTapVerse!(hit.surah, hit.ayah);
                  }
                },
          onLongPressStart: onLongPressVerse == null
              ? null
              : (details) {
                  final hit = _hitTest(details.localPosition, areaSize);
                  if (hit != null) {
                    onLongPressVerse!(hit.surah, hit.ayah);
                  }
                },
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasHighlight)
                IgnorePointer(
                  child: CustomPaint(
                    size: areaSize,
                    painter: _QcfPageHighlightPainter(
                      lines: lines,
                      verseKeys: activeKeys,
                      fillColor: highlightColor,
                      borderColor: highlightBorderColor,
                      fade: highlightFade,
                    ),
                  ),
                ),
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: areaSize,
                    isComplex: true,
                    willChange: false,
                    painter: _QcfStaticLinesPainter(
                      entry: entry,
                      dpr: dpr,
                      isDark: isDark,
                    ),
                  ),
                ),
              ),
              for (int i = 0; i < lines.length; i++)
                if (lines[i].isHeader)
                  Positioned(
                    top: i * slotH,
                    left: 0,
                    right: 0,
                    height: slotH,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.center,
                        child: SizedBox(
                          width: 340,
                          child: MushafSurahHeaderBanner(
                            surahName: lines[i].cleanHeaderName,
                            fontSize: 18,
                            accentColor: accentColor,
                            isDark: isDark,
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _QcfStaticLinesPainter extends CustomPainter {
  static final Paint _rasterBlitPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..isAntiAlias = false;

  final _PreparedPageEntry entry;
  final double dpr;
  final bool isDark;

  const _QcfStaticLinesPainter({
    required this.entry,
    required this.dpr,
    required this.isDark,
  });

  static void drawLines(
    Canvas canvas,
    Size size,
    List<_PreparedQcfLine> lines,
    bool isDark,
  ) {
    if (lines.isEmpty || size.width <= 0 || size.height <= 0) return;
    if (!kReleaseMode) {
      developer.Timeline.startSync('QCF.paintStaticLines(count:${lines.length})');
    }
    try {
      final slotH = size.height / lines.length;
      if (slotH <= 0) return;

      for (int i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.isHeader || line.naturalWidth <= 0 || line.naturalHeight <= 0) {
          continue;
        }
        final scale = math.min(
          1.0,
          math.min(size.width / line.naturalWidth, slotH / line.naturalHeight),
        );
        final dx = (size.width - line.naturalWidth * scale) / 2.0;
        final dy = (i * slotH) + (slotH - line.naturalHeight * scale) / 2.0;

        canvas.save();
        canvas.translate(dx, dy);
        if (scale != 1.0) {
          canvas.scale(scale);
        }
        line.paintStaticContent(canvas, isDark);
        canvas.restore();
      }
    } finally {
      if (!kReleaseMode) {
        developer.Timeline.finishSync();
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    entry.drawStaticOrRaster(canvas, size, dpr, isDark);
  }

  @override
  bool shouldRepaint(covariant _QcfStaticLinesPainter oldDelegate) {
    return !identical(oldDelegate.entry, entry) ||
        oldDelegate.isDark != isDark ||
        (oldDelegate.dpr - dpr).abs() >= 0.05;
  }
}

class _QcfPageHighlightPainter extends CustomPainter {
  final List<_PreparedQcfLine> lines;
  final Set<String> verseKeys;
  final Color fillColor;
  final Color borderColor;
  final Animation<double> fade;

  _QcfPageHighlightPainter({
    required this.lines,
    required this.verseKeys,
    required this.fillColor,
    required this.borderColor,
    required this.fade,
  }) : super(repaint: fade);

  @override
  void paint(Canvas canvas, Size size) {
    if (lines.isEmpty ||
        verseKeys.isEmpty ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    if (!kReleaseMode) {
      developer.Timeline.startSync('QCF.paintHighlight(${verseKeys.length})');
    }
    try {
      final slotH = size.height / lines.length;
      if (slotH <= 0) return;

      for (int i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.naturalWidth <= 0 || line.naturalHeight <= 0) {
          continue;
        }
        final scale = math.min(
          1.0,
          math.min(size.width / line.naturalWidth, slotH / line.naturalHeight),
        );
        final dx = (size.width - line.naturalWidth * scale) / 2.0;
        final dy = (i * slotH) + (slotH - line.naturalHeight * scale) / 2.0;

        bool saved = false;
        for (final key in verseKeys) {
          final rrect = line.highlightRRectFor(key);
          if (rrect == null) continue;
          if (!saved) {
            canvas.save();
            canvas.translate(dx, dy);
            if (scale != 1.0) {
              canvas.scale(scale);
            }
            saved = true;
          }
          _PreparedQcfLine.paintHighlightRRect(
            canvas,
            rrect,
            fillColor,
            borderColor,
            fade.value,
          );
        }
        if (saved) {
          canvas.restore();
        }
      }
    } finally {
      if (!kReleaseMode) {
        developer.Timeline.finishSync();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QcfPageHighlightPainter oldDelegate) {
    return !identical(oldDelegate.lines, lines) ||
        !setEquals(oldDelegate.verseKeys, verseKeys) ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.fade != fade;
  }
}

class _QcfCompactLineCanvas extends StatelessWidget {
  final _PreparedQcfLine line;
  final bool isDark;
  final Set<String> highlightedVerseKeys;
  final Color highlightColor;
  final Color highlightBorderColor;
  final Animation<double> highlightFade;
  final void Function(int surahNumber, int ayahNumber)? onTapVerse;
  final void Function(int surahNumber, int ayahNumber)? onLongPressVerse;

  const _QcfCompactLineCanvas({
    required this.line,
    required this.isDark,
    required this.highlightedVerseKeys,
    required this.highlightColor,
    required this.highlightBorderColor,
    required this.highlightFade,
    required this.onTapVerse,
    required this.onLongPressVerse,
  });

  @override
  Widget build(BuildContext context) {
    final matchingKeys = highlightedVerseKeys.isEmpty
        ? const <String>{}
        : highlightedVerseKeys
            .where((k) => line.verseCharRanges.containsKey(k))
            .toSet();
    final hasLineHighlight = matchingKeys.isNotEmpty;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: onTapVerse == null
          ? null
          : (details) {
              final hit = line.hitTestUnscaled(details.localPosition);
              if (hit != null) {
                onTapVerse!(hit.surah, hit.ayah);
              }
            },
      onLongPressStart: onLongPressVerse == null
          ? null
          : (details) {
              final hit = line.hitTestUnscaled(details.localPosition);
              if (hit != null) {
                onLongPressVerse!(hit.surah, hit.ayah);
              }
            },
      child: CustomPaint(
        size: Size(line.naturalWidth, line.naturalHeight),
        painter: _QcfCompactLinePainter(
          line: line,
          isDark: isDark,
          verseKeys: matchingKeys,
          fillColor: highlightColor,
          borderColor: highlightBorderColor,
          fade: hasLineHighlight ? highlightFade : null,
        ),
      ),
    );
  }
}

class _QcfCompactLinePainter extends CustomPainter {
  final _PreparedQcfLine line;
  final bool isDark;
  final Set<String> verseKeys;
  final Color fillColor;
  final Color borderColor;
  final Animation<double>? fade;

  _QcfCompactLinePainter({
    required this.line,
    required this.isDark,
    required this.verseKeys,
    required this.fillColor,
    required this.borderColor,
    required this.fade,
  }) : super(repaint: fade);

  @override
  void paint(Canvas canvas, Size size) {
    final fadeValue = fade?.value ?? 1.0;
    for (final key in verseKeys) {
      final rrect = line.highlightRRectFor(key);
      if (rrect != null) {
        _PreparedQcfLine.paintHighlightRRect(
          canvas,
          rrect,
          fillColor,
          borderColor,
          fadeValue,
        );
      }
    }
    line.paintStaticContent(canvas, isDark);
  }

  @override
  bool shouldRepaint(covariant _QcfCompactLinePainter oldDelegate) {
    return !identical(oldDelegate.line, line) ||
        oldDelegate.isDark != isDark ||
        !setEquals(oldDelegate.verseKeys, verseKeys) ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.fade != fade;
  }
}

class MushafBookmarkRibbon extends StatelessWidget {
  final bool isDark;
  final double height;

  const MushafBookmarkRibbon({
    super.key,
    required this.isDark,
    this.height = 155,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(26, height),
          painter: _MushafBookmarkRibbonPainter(isDark: isDark),
        ),
      ),
    );
  }
}

class _MushafBookmarkRibbonPainter extends CustomPainter {
  static final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  static final Path _ribbonPath = Path();

  final bool isDark;

  const _MushafBookmarkRibbonPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    _ribbonPath
      ..reset()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h)
      ..lineTo(w / 2, h - 12)
      ..lineTo(0, h)
      ..close();

    _fillPaint.color = isDark
        ? const Color(0xFFE57373).withValues(alpha: 0.38)
        : const Color(0xFFD9534F).withValues(alpha: 0.42);

    canvas.drawPath(_ribbonPath, _fillPaint);
  }

  @override
  bool shouldRepaint(covariant _MushafBookmarkRibbonPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
