import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/qcf_mushaf_repository.dart';
import 'package:religious_tasks_app/features/quran/widgets/mushaf_page_scroll_physics.dart';
import 'package:religious_tasks_app/features/quran/widgets/mushaf_section_start_toast.dart';
import 'package:religious_tasks_app/features/quran/widgets/qcf_mushaf_page_widget.dart';

class MushafPagedReader extends StatefulWidget {
  final PageController controller;
  final List<int>? pages;
  final int? onlySurahNumber;
  final bool isDark;
  final Color accentColor;
  final String loadingSourceName;
  final int? bookmarkedPage;
  final VoidCallback onToggleControls;
  final void Function(
    int pageIndex,
    int pageNumber,
    QcfMushafPageData? cachedPage,
  ) onPageChanged;
  final String? Function(int pageNumber, QcfMushafPageData pageData)
      highlightedVerseKeyBuilder;
  final ValueListenable<String?>? playbackHighlightListenable;
  final void Function(int pageNumber, int surahNumber, int ayahNumber)?
      onTapVerse;
  final void Function(int pageNumber, int surahNumber, int ayahNumber)?
      onLongPressVerse;
  final ValueNotifier<int> toastPageNotifier;
  final int toastPageIndexOffset;
  final String? Function(int page)? toastExtraTitleForPage;

  const MushafPagedReader({
    super.key,
    required this.controller,
    this.pages,
    this.onlySurahNumber,
    required this.isDark,
    required this.accentColor,
    required this.loadingSourceName,
    required this.bookmarkedPage,
    required this.onToggleControls,
    required this.onPageChanged,
    required this.highlightedVerseKeyBuilder,
    this.playbackHighlightListenable,
    this.onTapVerse,
    this.onLongPressVerse,
    required this.toastPageNotifier,
    this.toastPageIndexOffset = 0,
    this.toastExtraTitleForPage,
  });

  @override
  State<MushafPagedReader> createState() => _MushafPagedReaderState();
}

class _MushafPagedReaderState extends State<MushafPagedReader> {
  final ValueNotifier<List<int>> _warmUpPages =
      ValueNotifier<List<int>>(const <int>[]);
  Timer? _warmUpTimer;
  int _currentIndex = 0;
  int _readingDirection = 1;
  int _warmUpGeneration = 0;
  bool _isScrolling = false;
  TextScaler _textScaler = TextScaler.noScaling;
  List<int> _prepareQueue = const <int>[];
  bool _prepareScheduled = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.controller.initialPage;
    if (!kReleaseMode) {
      SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _queueProgressivePreparation();
        _scheduleWarmUp();
      }
    });
  }

  @override
  void didUpdateWidget(covariant MushafPagedReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isDark != widget.isDark ||
        oldWidget.onlySurahNumber != widget.onlySurahNumber ||
        oldWidget.pages?.length != widget.pages?.length) {
      _queueProgressivePreparation();
    }
  }

  @override
  void dispose() {
    _warmUpTimer?.cancel();
    _warmUpGeneration++;
    _warmUpPages.dispose();
    QcfMushafRepository.setScrollActive(false);
    if (!kReleaseMode) {
      SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    }
    super.dispose();
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (kReleaseMode) return;
    for (final timing in timings) {
      final buildMs = timing.buildDuration.inMicroseconds / 1000.0;
      final rasterMs = timing.rasterDuration.inMicroseconds / 1000.0;
      final totalMs = timing.totalSpan.inMicroseconds / 1000.0;
      final isSlow = buildMs > 16.67 || rasterMs > 16.67 || totalMs > 16.67;
      if (isSlow) {
        debugPrint(
          '[QCF_PERF] slowFrame ui=${buildMs.toStringAsFixed(2)}ms raster=${rasterMs.toStringAsFixed(2)}ms total=${totalMs.toStringAsFixed(2)}ms',
        );
      }
    }
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      _isScrolling = true;
      _warmUpTimer?.cancel();
      _warmUpGeneration++;
      QcfMushafRepository.setScrollActive(true);
      if (_warmUpPages.value.isNotEmpty) {
        _warmUpPages.value = const <int>[];
      }
    } else if (notification is ScrollEndNotification) {
      _isScrolling = false;
      QcfMushafRepository.setScrollActive(false);
      _scheduleWarmUp();
    }
    return false;
  }

  void _queueProgressivePreparation() {
    final pageList = widget.pages;
    final itemCount = pageList != null ? pageList.length : 604;
    final queue = <int>[];
    for (final step in const <int>[1, 2, 3, 4, 5, 6, 7, -1, -2, -3]) {
      final idx = _currentIndex + (_readingDirection * step);
      if (idx < 0 || idx >= itemCount) continue;
      queue.add(_pageAt(idx));
    }
    _prepareQueue = queue;
    _ensurePrepareTask();
  }

  void _ensurePrepareTask() {
    if (_prepareScheduled || !mounted) return;
    _prepareScheduled = true;
    SchedulerBinding.instance.scheduleTask<void>(
      _runPrepareSlice,
      Priority.animation,
      debugLabel: 'QCF progressive page preparation',
    );
  }

  void _runPrepareSlice() {
    _prepareScheduled = false;
    if (!mounted) return;
    for (final page in _prepareQueue) {
      final pageData = QcfMushafRepository.getCachedPage(
        page,
        onlySurahNumber: widget.onlySurahNumber,
      );
      if (pageData == null) {
        QcfMushafRepository.loadPage(
          page,
          onlySurahNumber: widget.onlySurahNumber,
          origin: 'PROGRESSIVE',
        ).then((_) {
          if (mounted) _ensurePrepareTask();
        }, onError: (_) {});
        continue;
      }
      final done = QcfMushafPageWidget.prepareInBackground(
        pageData: pageData,
        isDark: widget.isDark,
        textScaler: _textScaler,
      );
      if (!done) {
        _ensurePrepareTask();
        return;
      }
    }
  }

  void _scheduleWarmUp() {
    _warmUpTimer?.cancel();
    final generation = ++_warmUpGeneration;
    _warmUpTimer = Timer(
      const Duration(milliseconds: 250),
      () => _runWarmUp(generation),
    );
  }

  Future<void> _runWarmUp(int generation) async {
    if (!mounted || generation != _warmUpGeneration || _isScrolling) return;
    final pageList = widget.pages;
    final itemCount = pageList != null ? pageList.length : 604;
    final targets = <int>[];
    for (int step = 1; step <= 2; step++) {
      final idx = _currentIndex + (_readingDirection * step);
      if (idx < 0 || idx >= itemCount) continue;
      final page = _pageAt(idx);
      final pageData = QcfMushafRepository.getCachedPage(
        page,
        onlySurahNumber: widget.onlySurahNumber,
      );
      if (pageData == null) continue;
      if (!QcfMushafPageWidget.isPrepared(
        pageData: pageData,
        isDark: widget.isDark,
        textScaler: _textScaler,
      )) {
        continue;
      }
      targets.add(page);
    }
    if (targets.isEmpty) return;
    _warmUpPages.value = List<int>.unmodifiable(targets);
    await SchedulerBinding.instance.endOfFrame;
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted || generation != _warmUpGeneration) return;
    _warmUpPages.value = const <int>[];
  }

  Widget _buildWarmUpPage(int pageNumber, double topInset) {
    final pageData = QcfMushafRepository.getCachedPage(
      pageNumber,
      onlySurahNumber: widget.onlySurahNumber,
    );
    if (pageData == null) return const SizedBox.shrink();
    return QcfMushafPageWidget(
      key: ValueKey<String>(
        'qcf_warm_${widget.onlySurahNumber ?? 'all'}_$pageNumber',
      ),
      pageData: pageData,
      highlightedVerseKey: null,
      isPageBookmarked: false,
      topInset: topInset,
      isDark: widget.isDark,
      accentColor: widget.accentColor,
    );
  }

  int _pageAt(int index) {
    final list = widget.pages;
    return list != null ? list[index] : index + 1;
  }

  @override
  Widget build(BuildContext context) {
    _textScaler = MediaQuery.textScalerOf(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final pageList = widget.pages;
    final itemCount = pageList != null ? pageList.length : 604;

    return Stack(
      fit: StackFit.expand,
      children: [
        ValueListenableBuilder<List<int>>(
          valueListenable: _warmUpPages,
          builder: (context, warmPages, _) {
            if (warmPages.isEmpty) return const SizedBox.shrink();
            return IgnorePointer(
              child: ExcludeSemantics(
                child: TickerMode(
                  enabled: false,
                  child: SafeArea(
                    top: false,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final page in warmPages)
                          _buildWarmUpPage(page, topInset),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: widget.onToggleControls,
          child: SafeArea(
            top: false,
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleScrollNotification,
              child: PageView.builder(
                controller: widget.controller,
                allowImplicitScrolling: true,
                physics: const MushafPageScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                itemCount: itemCount,
                onPageChanged: (pageIndex) {
                  _readingDirection = pageIndex >= _currentIndex ? 1 : -1;
                  _currentIndex = pageIndex;
                  _warmUpGeneration++;
                  _queueProgressivePreparation();
                  final newPage = _pageAt(pageIndex);
                  final prevToastValue =
                      widget.toastPageNotifier.value + widget.toastPageIndexOffset;
                  final readingDirection = newPage.compareTo(prevToastValue);
                  final cached = QcfMushafRepository.getCachedPage(
                    newPage,
                    onlySurahNumber: widget.onlySurahNumber,
                  );
                  if (!kReleaseMode) {
                    debugPrint(
                      '[QCF_PERF] onPageChanged index=$pageIndex page=$newPage dir=$readingDirection cached=${cached != null}',
                    );
                  }
                  widget.onPageChanged(pageIndex, newPage, cached);
                  QcfMushafRepository.prefetchAdjacentPages(
                    newPage,
                    direction: readingDirection,
                    onlySurahNumber: widget.onlySurahNumber,
                    allowedPages: pageList,
                  );
                },
                itemBuilder: (context, index) {
                  final pageNumber = _pageAt(index);
                  if (!kReleaseMode) {
                    developer.Timeline.startSync('QCF.itemBuilder(idx:$index, page:$pageNumber)');
                  }
                  try {
                    return _MushafPageFutureSlot(
                      key: ValueKey<String>(
                        'qcf_slot_${widget.onlySurahNumber ?? 'all'}_$pageNumber',
                      ),
                      pageNumber: pageNumber,
                      onlySurahNumber: widget.onlySurahNumber,
                      isDark: widget.isDark,
                      accentColor: widget.accentColor,
                      loadingSourceName: widget.loadingSourceName,
                      isPageBookmarked: widget.bookmarkedPage == pageNumber,
                      topInset: topInset,
                      highlightedVerseKeyBuilder: widget.highlightedVerseKeyBuilder,
                      playbackHighlightListenable:
                          widget.playbackHighlightListenable,
                      onTapVerse: widget.onTapVerse,
                      onLongPressVerse: widget.onLongPressVerse,
                    );
                  } finally {
                    if (!kReleaseMode) {
                      developer.Timeline.finishSync();
                    }
                  }
                },
              ),
            ),
          ),
        ),
        MushafSectionStartToast(
          pageNotifier: widget.toastPageNotifier,
          isDark: widget.isDark,
          pageIndexOffset: widget.toastPageIndexOffset,
          extraTitleForPage: widget.toastExtraTitleForPage,
        ),
      ],
    );
  }
}

class _MushafPageFutureSlot extends StatefulWidget {
  final int pageNumber;
  final int? onlySurahNumber;
  final bool isDark;
  final Color accentColor;
  final String loadingSourceName;
  final bool isPageBookmarked;
  final double topInset;
  final String? Function(int pageNumber, QcfMushafPageData pageData)
      highlightedVerseKeyBuilder;
  final ValueListenable<String?>? playbackHighlightListenable;
  final void Function(int pageNumber, int surahNumber, int ayahNumber)?
      onTapVerse;
  final void Function(int pageNumber, int surahNumber, int ayahNumber)?
      onLongPressVerse;

  const _MushafPageFutureSlot({
    super.key,
    required this.pageNumber,
    required this.onlySurahNumber,
    required this.isDark,
    required this.accentColor,
    required this.loadingSourceName,
    required this.isPageBookmarked,
    required this.topInset,
    required this.highlightedVerseKeyBuilder,
    this.playbackHighlightListenable,
    this.onTapVerse,
    this.onLongPressVerse,
  });

  @override
  State<_MushafPageFutureSlot> createState() => _MushafPageFutureSlotState();
}

class _MushafPageFutureSlotState extends State<_MushafPageFutureSlot> {
  QcfMushafPageData? _cachedPage;
  Future<QcfMushafPageData>? _loadFuture;

  @override
  void initState() {
    super.initState();
    _resolvePageSource();
  }

  @override
  void didUpdateWidget(covariant _MushafPageFutureSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageNumber != widget.pageNumber ||
        oldWidget.onlySurahNumber != widget.onlySurahNumber) {
      _resolvePageSource();
    } else if (_cachedPage == null) {
      final refreshed = QcfMushafRepository.getCachedPage(
        widget.pageNumber,
        onlySurahNumber: widget.onlySurahNumber,
      );
      if (refreshed != null) {
        _cachedPage = refreshed;
        _loadFuture = null;
      }
    }
  }

  void _resolvePageSource() {
    final cached = QcfMushafRepository.getCachedPage(
      widget.pageNumber,
      onlySurahNumber: widget.onlySurahNumber,
    );
    _cachedPage = cached;
    _loadFuture = cached != null
        ? null
        : QcfMushafRepository.loadPage(
            widget.pageNumber,
            onlySurahNumber: widget.onlySurahNumber,
          );
  }

  Widget _buildQcfPage(QcfMushafPageData pageData) {
    final pageNumber = widget.pageNumber;
    return QcfMushafPageWidget(
      pageData: pageData,
      highlightedVerseKey:
          widget.highlightedVerseKeyBuilder(pageNumber, pageData),
      isPageBookmarked: widget.isPageBookmarked,
      topInset: widget.topInset,
      isDark: widget.isDark,
      accentColor: widget.accentColor,
      onTapVerse: widget.onTapVerse == null
          ? null
          : (sNum, aNum) => widget.onTapVerse!(pageNumber, sNum, aNum),
      onLongPressVerse: widget.onLongPressVerse == null
          ? null
          : (sNum, aNum) => widget.onLongPressVerse!(pageNumber, sNum, aNum),
    );
  }

  Widget _buildPageWidget(QcfMushafPageData pageData) {
    final listenable = widget.playbackHighlightListenable;
    if (listenable == null) {
      return _buildQcfPage(pageData);
    }
    return ValueListenableBuilder<String?>(
      valueListenable: listenable,
      builder: (_, __, ___) => _buildQcfPage(pageData),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!kReleaseMode) {
      developer.Timeline.startSync(
        'QCF.buildSlot(p${widget.pageNumber}, cached:${_cachedPage != null})',
      );
    }
    try {
      final cached = _cachedPage;
      if (cached != null) {
        return _buildPageWidget(cached);
      }

      return FutureBuilder<QcfMushafPageData>(
        future: _loadFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            final arabicPageNum = QuranTextFormatter.toArabicDigits(
              widget.pageNumber.toString(),
            );
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      color: widget.accentColor,
                      strokeWidth: 3,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'جاري فتح الصفحة $arabicPageNum من ${widget.loadingSourceName}...',
                    style: GoogleFonts.cairo(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color:
                          widget.isDark ? Colors.tealAccent : widget.accentColor,
                    ),
                  ),
                ],
              ),
            );
          }

          final pageData = snapshot.data!;
          _cachedPage = pageData;
          return _buildPageWidget(pageData);
        },
      );
    } finally {
      if (!kReleaseMode) {
        developer.Timeline.finishSync();
      }
    }
  }
}
