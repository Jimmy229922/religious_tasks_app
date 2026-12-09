import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/qcf_mushaf_repository.dart';
import 'package:religious_tasks_app/features/quran/services/baqarah_daily_khatmah_service.dart';
import 'package:religious_tasks_app/features/quran/services/quran_audio_service.dart';
import 'package:religious_tasks_app/features/quran/theme/mushaf_reader_theme.dart';
import 'package:religious_tasks_app/features/quran/widgets/mushaf_marks_guide_sheet.dart';
import 'package:religious_tasks_app/features/quran/widgets/quran_audio_mini_player.dart';

class BaqarahSectionReaderScreen extends StatefulWidget {
  final BaqarahSection section;
  final Set<int> completedSections;
  final Map<int, int> bookmarkedAyahs;
  final Future<void> Function(int sectionNumber, bool completed)
      onSectionCompletedChanged;
  final Future<void> Function(int sectionNumber, int? ayahNumber)
      onBookmarkChanged;

  const BaqarahSectionReaderScreen({
    super.key,
    required this.section,
    required this.completedSections,
    this.bookmarkedAyahs = const <int, int>{},
    required this.onSectionCompletedChanged,
    required this.onBookmarkChanged,
  });

  @override
  State<BaqarahSectionReaderScreen> createState() =>
      _BaqarahSectionReaderScreenState();
}

class _BaqarahSectionReaderScreenState
    extends State<BaqarahSectionReaderScreen> {
  static const Color _gold = Color(0xFFD4AF37);

  late BaqarahSection _section;
  late Set<int> _completedSections;
  late Map<int, int> _bookmarkedAyahs;
  List<BaqarahVerseItem> _verses = const <BaqarahVerseItem>[];
  String? _basmalaGlyph;
  bool _isLoading = true;
  bool _isUpdatingCompletion = false;
  double _fontSize = 22.0;

  final Map<int, GlobalKey> _verseKeys = <int, GlobalKey>{};
  int? _lastScrolledAyah;

  @override
  void initState() {
    super.initState();
    _section = widget.section;
    _completedSections = Set<int>.from(widget.completedSections);
    _bookmarkedAyahs = Map<int, int>.from(widget.bookmarkedAyahs);
    QuranAudioService.instance.activeVerseKeyNotifier
        .addListener(_onActiveVerseChanged);
    _loadInitialData();
  }

  @override
  void dispose() {
    QuranAudioService.instance.activeVerseKeyNotifier
        .removeListener(_onActiveVerseChanged);
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final results = await Future.wait<dynamic>([
      BaqarahDailyKhatmahService.loadSectionVerses(_section),
      BaqarahDailyKhatmahService.loadReaderFontSize(),
      if (_section.number == 1)
        BaqarahDailyKhatmahService.loadBaqarahBasmalaGlyph()
      else
        Future<String?>.value(null),
    ]);
    if (!mounted) return;
    final verses = results[0] as List<BaqarahVerseItem>;
    final fontSize = results[1] as double;
    final basmalaGlyph = results[2] as String?;
    _rebuildVerseKeys(verses);
    setState(() {
      _verses = verses;
      _fontSize = fontSize;
      _basmalaGlyph = basmalaGlyph;
      _isLoading = false;
    });
    _scrollToBookmarkedAyahAfterBuild();
  }

  Future<void> _switchToSection(BaqarahSection nextSection) async {
    final state = QuranAudioService.instance.currentState;
    if (state.isActive && state.surahNumber == 2) {
      unawaited(QuranAudioService.instance.stop());
    }
    setState(() {
      _section = nextSection;
      _isLoading = true;
      _lastScrolledAyah = null;
    });
    final results = await Future.wait<dynamic>([
      BaqarahDailyKhatmahService.loadSectionVerses(_section),
      if (_section.number == 1)
        BaqarahDailyKhatmahService.loadBaqarahBasmalaGlyph()
      else
        Future<String?>.value(null),
    ]);
    if (!mounted) return;
    final verses = results[0] as List<BaqarahVerseItem>;
    final basmalaGlyph = results[1] as String?;
    _rebuildVerseKeys(verses);
    setState(() {
      _verses = verses;
      _basmalaGlyph = basmalaGlyph;
      _isLoading = false;
    });
    _scrollToBookmarkedAyahAfterBuild();
  }

  void _rebuildVerseKeys(List<BaqarahVerseItem> verses) {
    _verseKeys.clear();
    for (final v in verses) {
      _verseKeys[v.number] = GlobalKey();
    }
  }

  void _scrollToBookmarkedAyahAfterBuild() {
    final targetAyah = _bookmarkedAyahs[_section.number];
    if (targetAyah == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToAyah(targetAyah, alignment: 0.16);
    });
  }

  void _scrollToAyah(int ayah, {double alignment = 0.25}) {
    final ctx = _verseKeys[ayah]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        alignment: alignment,
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onActiveVerseChanged() {
    final key = QuranAudioService.instance.activeVerseKeyNotifier.value;
    if (key == null || !key.startsWith('2:')) return;
    final ayah = int.tryParse(key.substring(2));
    if (ayah == null ||
        ayah < _section.startAyah ||
        ayah > _section.endAyah ||
        ayah == _lastScrolledAyah) {
      return;
    }
    _lastScrolledAyah = ayah;
    _scrollToAyah(ayah);
  }

  bool get _isSectionCompleted =>
      _completedSections.contains(_section.number);

  int? get _currentBookmarkAyah => _bookmarkedAyahs[_section.number];

  bool _isPlaybackInThisSection(QuranPlaybackState state) {
    return state.isActive &&
        state.surahNumber == 2 &&
        state.ayahNumber != null &&
        state.ayahNumber! >= _section.startAyah &&
        state.ayahNumber! <= _section.endAyah;
  }

  Future<void> _playSectionAudio({int? fromAyah}) async {
    HapticFeedback.selectionClick();
    final state = QuranAudioService.instance.currentState;
    if (fromAyah == null && _isPlaybackInThisSection(state)) {
      await QuranAudioService.instance.togglePlayPause();
      return;
    }
    await QuranAudioService.instance.playRange(
      surahNumber: 2,
      startAyah: _section.startAyah,
      endAyah: _section.endAyah,
      initialAyah: fromAyah ?? _section.startAyah,
    );
  }

  Future<void> _changeFontSize(double delta) async {
    final next = (_fontSize + delta).clamp(17.0, 32.0);
    if (next == _fontSize) return;
    setState(() => _fontSize = next);
    await BaqarahDailyKhatmahService.saveReaderFontSize(next);
  }

  Future<void> _toggleVerseBookmark(int ayahNumber) async {
    HapticFeedback.selectionClick();
    final alreadyBookmarked = _currentBookmarkAyah == ayahNumber;
    final int? nextAyah = alreadyBookmarked ? null : ayahNumber;

    await widget.onBookmarkChanged(_section.number, nextAyah);
    final latestState = await BaqarahDailyKhatmahService.loadState();
    if (!mounted) return;
    setState(() {
      _bookmarkedAyahs = Map<int, int>.from(latestState.bookmarkedAyahs);
    });

    final ayahAr = QuranTextFormatter.toArabicDigits(ayahNumber.toString());
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: Text(
          alreadyBookmarked
              ? 'تمت إزالة علامة الوقوف من الآية $ayahAr'
              : 'تم تحديد الوقوف عند الآية $ayahAr ✓',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Future<void> _handleCompleteAndProceed() async {
    if (_isUpdatingCompletion) return;
    setState(() => _isUpdatingCompletion = true);
    HapticFeedback.mediumImpact();
    try {
      await widget.onSectionCompletedChanged(_section.number, true);
      final latestState = await BaqarahDailyKhatmahService.loadState();
      if (!mounted) return;
      _completedSections = Set<int>.from(latestState.completedSections);
      _bookmarkedAyahs = Map<int, int>.from(latestState.bookmarkedAyahs);

      if (_section.number < BaqarahDailyKhatmahService.sections.length) {
        final nextSection =
            BaqarahDailyKhatmahService.sections[_section.number];
        await _switchToSection(nextSection);
      } else {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isUpdatingCompletion = false);
      }
    }
  }

  Future<void> _toggleCurrentCompletion() async {
    if (_isUpdatingCompletion) return;
    setState(() => _isUpdatingCompletion = true);
    HapticFeedback.selectionClick();
    final nextVal = !_isSectionCompleted;
    try {
      await widget.onSectionCompletedChanged(_section.number, nextVal);
      final latestState = await BaqarahDailyKhatmahService.loadState();
      if (!mounted) return;
      setState(() {
        _completedSections = Set<int>.from(latestState.completedSections);
        _bookmarkedAyahs = Map<int, int>.from(latestState.bookmarkedAyahs);
      });
    } finally {
      if (mounted) {
        setState(() => _isUpdatingCompletion = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final readerTheme = MushafReaderTheme.of(isDark);
    final emerald = context.primaryColor;
    final bgColor =
        isDark ? const Color(0xFF0E161E) : const Color(0xFFFAF5EA);
    final cardBg = isDark ? const Color(0xFF15202B) : Colors.white;

    final numAr =
        QuranTextFormatter.toArabicDigits(_section.number.toString());
    final startAr =
        QuranTextFormatter.toArabicDigits(_section.startAyah.toString());
    final endAr =
        QuranTextFormatter.toArabicDigits(_section.endAyah.toString());
    final countAr =
        QuranTextFormatter.toArabicDigits(_section.ayahCount.toString());

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: readerTheme.headerBackground,
          foregroundColor: readerTheme.primaryText,
          elevation: 0,
          titleSpacing: 4,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'الصفحة $numAr من ١٠ • سورة البقرة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: readerTheme.primaryText,
                ),
              ),
              Text(
                'الآيات $startAr – $endAr ($countAr آية)',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  color: readerTheme.secondaryText,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'تصغير الخط',
              icon: const Icon(Icons.text_decrease_rounded, size: 20),
              onPressed: () => _changeFontSize(-1.5),
            ),
            IconButton(
              tooltip: 'تكبير الخط',
              icon: const Icon(Icons.text_increase_rounded, size: 20),
              onPressed: () => _changeFontSize(1.5),
            ),
            IconButton(
              tooltip: 'دليل علامات الوقف',
              icon: const Icon(Icons.help_outline_rounded, size: 20),
              onPressed: () => showMushafMarksGuideSheet(
                context,
                isDark: isDark,
              ),
            ),
            IconButton(
              tooltip: 'اختيار القارئ',
              icon: const Icon(Icons.record_voice_over_rounded, size: 20),
              onPressed: () => showQuranReciterPickerSheet(
                context,
                isDark: isDark,
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(color: emerald),
                    )
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildSectionHeaderCard(
                            isDark: isDark,
                            readerTheme: readerTheme,
                            emerald: emerald,
                            cardBg: cardBg,
                          ),
                          ..._verses.map(
                            (verse) => RepaintBoundary(
                              child: _buildVerseTile(
                                verse: verse,
                                isDark: isDark,
                                readerTheme: readerTheme,
                                emerald: emerald,
                                cardBg: cardBg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            _buildBottomDock(
              isDark: isDark,
              readerTheme: readerTheme,
              emerald: emerald,
              numAr: numAr,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeaderCard({
    required bool isDark,
    required MushafReaderTheme readerTheme,
    required Color emerald,
    required Color cardBg,
  }) {
    final bookmarkAyah = _currentBookmarkAyah;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.35 : 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: emerald.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _section.title,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.tealAccent : emerald,
                  ),
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: _toggleCurrentCompletion,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: _isSectionCompleted
                        ? const Color(0xFF16A34A).withValues(alpha: 0.16)
                        : (isDark ? Colors.white10 : Colors.grey.shade100),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isSectionCompleted
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 16,
                        color: _isSectionCompleted
                            ? const Color(0xFF16A34A)
                            : readerTheme.secondaryText,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _isSectionCompleted ? 'مكتملة' : 'غير مكتملة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: _isSectionCompleted
                              ? const Color(0xFF16A34A)
                              : readerTheme.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _section.summary,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: readerTheme.secondaryText,
            ),
          ),
          if (bookmarkAyah != null) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () => _scrollToAyah(bookmarkAyah, alignment: 0.16),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _gold.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.bookmark_rounded, size: 16, color: _gold),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'توقفت عند الآية ${QuranTextFormatter.toArabicDigits(bookmarkAyah.toString())} • اضغط للانتقال',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.amber.shade200
                              : const Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          ValueListenableBuilder<QuranPlaybackState>(
            valueListenable: QuranAudioService.instance.stateNotifier,
            builder: (context, state, _) {
              final inThisSection = _isPlaybackInThisSection(state);
              final isPlaying =
                  inThisSection && state.status == QuranPlaybackStatus.playing;
              final isLoadingAudio =
                  inThisSection && state.status == QuranPlaybackStatus.loading;

              return Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _playSectionAudio(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isDark ? Colors.tealAccent : emerald,
                        side: BorderSide(
                          color: emerald.withValues(alpha: 0.55),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: isLoadingAudio
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: emerald,
                              ),
                            )
                          : Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 20,
                            ),
                      label: Text(
                        isPlaying
                            ? 'إيقاف التلاوة مؤقتاً'
                            : (inThisSection
                                ? 'استكمال الاستماع'
                                : 'تشغيل صوتي لهذا الجزء'),
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          if (_section.number == 1) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: _gold.withValues(alpha: isDark ? 0.1 : 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: (_basmalaGlyph != null &&
                      _verses.isNotEmpty &&
                      _verses.first.qcfTokens.isNotEmpty)
                  ? Text(
                      _basmalaGlyph!,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontFamily: QcfMushafRepository.basmalaFontFamily,
                        fontSize: 24,
                        height: 1.25,
                        color: readerTheme.primaryText,
                      ),
                    )
                  : Text(
                      'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: readerTheme.primaryText,
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVerseTile({
    required BaqarahVerseItem verse,
    required bool isDark,
    required MushafReaderTheme readerTheme,
    required Color emerald,
    required Color cardBg,
  }) {
    final arabicNum =
        QuranTextFormatter.toArabicDigits(verse.number.toString());
    final isBookmarked = _currentBookmarkAyah == verse.number;

    return ValueListenableBuilder<String?>(
      valueListenable: QuranAudioService.instance.activeVerseKeyNotifier,
      builder: (context, activeKey, _) {
        final isActive = activeKey == '2:${verse.number}';
        return Container(
          key: _verseKeys[verse.number],
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: isActive
                ? emerald.withValues(alpha: isDark ? 0.2 : 0.1)
                : (isBookmarked
                    ? _gold.withValues(alpha: isDark ? 0.12 : 0.09)
                    : cardBg),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isActive
                  ? emerald
                  : (isBookmarked
                      ? _gold
                      : (isDark
                          ? Colors.white.withValues(alpha: 0.07)
                          : readerTheme.divider.withValues(alpha: 0.55))),
              width: (isActive || isBookmarked) ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 12, 0),
                child: Row(
                  children: [
                    Text(
                      'آية $arabicNum',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: isBookmarked
                            ? (isDark
                                ? Colors.amber.shade200
                                : const Color(0xFF92400E))
                            : readerTheme.secondaryText,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: () => _toggleVerseBookmark(verse.number),
                      borderRadius: BorderRadius.circular(9),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isBookmarked
                              ? _gold.withValues(alpha: isDark ? 0.22 : 0.16)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isBookmarked
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              size: 16,
                              color: isBookmarked
                                  ? _gold
                                  : readerTheme.secondaryText,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isBookmarked ? 'وقفت هنا ✓' : 'تحديد الوقوف',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10.5,
                                fontWeight: isBookmarked
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                                color: isBookmarked
                                    ? (isDark
                                        ? Colors.amber.shade200
                                        : const Color(0xFF92400E))
                                    : readerTheme.secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(16),
                ),
                onTap: () => _playSectionAudio(fromAyah: verse.number),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                  child: _buildVerseRichText(
                    verse: verse,
                    arabicNum: arabicNum,
                    isDark: isDark,
                    isActive: isActive,
                    readerTheme: readerTheme,
                    emerald: emerald,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildVerseRichText({
    required BaqarahVerseItem verse,
    required String arabicNum,
    required bool isDark,
    required bool isActive,
    required MushafReaderTheme readerTheme,
    required Color emerald,
  }) {
    if (verse.qcfTokens.isEmpty) {
      return RichText(
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.right,
        text: TextSpan(
          style: TextStyle(
            fontFamily: 'Amiri',
            fontSize: _fontSize,
            height: 1.9,
            color: readerTheme.primaryText,
          ),
          children: [
            TextSpan(text: '${verse.text} '),
            TextSpan(
              text: '﴿$arabicNum﴾',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: _fontSize * 0.88,
                fontWeight: FontWeight.bold,
                color: isActive
                    ? (isDark ? Colors.tealAccent : emerald)
                    : readerTheme.indicatorAccent,
              ),
            ),
          ],
        ),
      );
    }

    final inkColor =
        isDark ? const Color(0xFFF3EFE4) : const Color(0xFF1A1610);
    final divineColor =
        isDark ? const Color(0xFFE05252) : const Color(0xFFA82020);
    final ornamentColor = isActive
        ? (isDark ? Colors.tealAccent : emerald)
        : (isDark ? const Color(0xFFE5C271) : const Color(0xFF6B4A20));

    final spans = <InlineSpan>[];
    final tokens = verse.qcfTokens;
    for (int i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      final baseStyle = TextStyle(
        fontFamily: token.fontFamily,
        fontSize: _fontSize + 2.5,
        height: 1.65,
        color: inkColor,
      );
      final wordStyle = token.isDivineReference
          ? baseStyle.copyWith(color: divineColor)
          : baseStyle;
      final ornamentStyle = baseStyle.copyWith(
        color: ornamentColor,
        fontWeight: FontWeight.w600,
      );

      if (token.isPureAyahOrnament) {
        spans.add(TextSpan(text: token.glyph, style: ornamentStyle));
      } else if (token.hasTrailingAyahOrnament &&
          token.glyph.lastIndexOf(' ') > 0) {
        final splitIdx = token.glyph.lastIndexOf(' ');
        final wordPart = token.glyph.substring(0, splitIdx);
        final ornamentPart = token.glyph.substring(splitIdx + 1);
        spans.add(TextSpan(text: wordPart, style: wordStyle));
        spans.add(TextSpan(text: ' ', style: baseStyle));
        spans.add(TextSpan(text: ornamentPart, style: ornamentStyle));
      } else {
        spans.add(TextSpan(text: token.glyph, style: wordStyle));
      }

      if (i < tokens.length - 1) {
        spans.add(TextSpan(text: ' ', style: baseStyle));
      }
    }

    return RichText(
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      text: TextSpan(children: spans),
    );
  }

  Widget _buildBottomDock({
    required bool isDark,
    required MushafReaderTheme readerTheme,
    required Color emerald,
    required String numAr,
  }) {
    final hasNext =
        _section.number < BaqarahDailyKhatmahService.sections.length;

    return Container(
      decoration: BoxDecoration(
        color: readerTheme.headerBackground,
        border: Border(
          top: BorderSide(color: readerTheme.divider.withValues(alpha: 0.7)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ValueListenableBuilder<QuranPlaybackState>(
                valueListenable: QuranAudioService.instance.stateNotifier,
                builder: (context, state, _) {
                  if (!_isPlaybackInThisSection(state)) {
                    return const SizedBox.shrink();
                  }
                  final ayahAr = QuranTextFormatter.toArabicDigits(
                    (state.ayahNumber ?? _section.startAyah).toString(),
                  );
                  final isPlaying = state.status == QuranPlaybackStatus.playing;
                  final isLoading = state.status == QuranPlaybackStatus.loading;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1A2836)
                          : Colors.white.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: emerald.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.skip_next_rounded),
                          tooltip: 'الآية السابقة',
                          onPressed: () =>
                              QuranAudioService.instance.previousAyah(),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              QuranAudioService.instance.togglePlayPause(),
                          icon: isLoading
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: emerald,
                                  ),
                                )
                              : Icon(
                                  isPlaying
                                      ? Icons.pause_circle_filled_rounded
                                      : Icons.play_circle_filled_rounded,
                                  size: 28,
                                  color: emerald,
                                ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.skip_previous_rounded),
                          tooltip: 'الآية التالية',
                          onPressed: () =>
                              QuranAudioService.instance.nextAyah(),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'الآية $ayahAr • ${state.reciter.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: readerTheme.primaryText,
                                ),
                              ),
                              if (state.status == QuranPlaybackStatus.error &&
                                  state.errorMessage != null)
                                Text(
                                  state.errorMessage!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10,
                                    color: Colors.redAccent,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.stop_rounded, size: 20),
                          tooltip: 'إيقاف',
                          onPressed: () => QuranAudioService.instance.stop(),
                        ),
                      ],
                    ),
                  );
                },
              ),
              ElevatedButton.icon(
                onPressed:
                    _isUpdatingCompletion ? null : _handleCompleteAndProceed,
                style: ElevatedButton.styleFrom(
                  backgroundColor: emerald,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: Icon(
                  hasNext
                      ? Icons.check_circle_rounded
                      : Icons.emoji_events_rounded,
                  size: 20,
                ),
                label: Text(
                  hasNext
                      ? 'تمت قراءة الصفحة $numAr • انتقل للتالية'
                      : 'أتممت الصفحة ١٠ • إنهاء ختمة البقرة ✓',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
