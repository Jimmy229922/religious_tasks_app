import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_repository.dart';
import 'package:religious_tasks_app/features/quran/models/quran_reciter.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_audio_downloads_screen.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_surah_reader_screen.dart';
import 'package:religious_tasks_app/features/quran/services/quran_audio_service.dart';
import 'package:religious_tasks_app/features/quran/services/quran_surah_download_service.dart';
import 'package:religious_tasks_app/features/quran/widgets/quran_audio_mini_player.dart';

class QuranIndexScreen extends StatefulWidget {
  final bool openLastReadOnStart;

  const QuranIndexScreen({
    super.key,
    this.openLastReadOnStart = false,
  });

  @override
  State<QuranIndexScreen> createState() => _QuranIndexScreenState();
}

class _QuranIndexScreenState extends State<QuranIndexScreen> {
  String _searchQuery = "";
  String _selectedFilter = "all"; // 'all', 'مكية', 'مدنية'
  final TextEditingController _searchController = TextEditingController();

  int? _lastReadSurahNum;
  String? _lastReadSurahName;
  String? _lastReadVerseNum;
  int? _lastReadPageNum;

  int? _savedPageBookmark;
  int? _savedPageSurahNum;
  String? _savedPageSurahName;

  int? _savedVersePage;
  String? _savedVerseNum;
  int? _savedVerseSurahNum;
  String? _savedVerseSurahName;

  @override
  void initState() {
    super.initState();
    QuranRepository.loadQuran();
    unawaited(QuranSurahDownloadService.instance.ensureInitialized());
    _loadLastReadBookmark();
    if (widget.openLastReadOnStart) {
      _tryAutoOpenLastReadPage();
    }
  }

  void _openDownloadsScreen({int? focusSurahNumber}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuranAudioDownloadsScreen(
          focusSurahNumber: focusSurahNumber,
        ),
      ),
    );
  }

  void _tryAutoOpenLastReadPage() {
    final prefs = StorageService.instance.prefs;
    final lastPage = prefs.getInt('last_read_page_number');
    if (lastPage == null || lastPage < 1 || lastPage > 604) return;
    final lastSurahNum = prefs.getInt('last_read_surah_number') ?? 1;
    final targetSurah = QuranData.surahs.firstWhere(
      (s) => s.number == lastSurahNum,
      orElse: () => QuranData.surahs.first,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => QuranSurahReaderScreen(
            surah: targetSurah,
            initialPage: lastPage,
          ),
        ),
      ).then((_) {
        if (mounted) _loadLastReadBookmark();
      });
    });
  }

  void _loadLastReadBookmark() {
    final prefs = StorageService.instance.prefs;
    final pageBm = prefs.getInt('quran_page_bookmark_number');
    final pageBmSurahNum = prefs.getInt('quran_page_bookmark_surah_number');
    final pageBmSurahName = prefs.getString('quran_page_bookmark_surah_name');

    final verseBmPage = prefs.getInt('quran_verse_bookmark_page');
    final verseBmNum = prefs.getString('quran_verse_bookmark_verse');
    final verseBmSurahNum = prefs.getInt('quran_verse_bookmark_surah_number');
    final verseBmSurahName = prefs.getString('quran_verse_bookmark_surah_name');

    final globalSurahNum = prefs.getInt('quran_global_bookmark_surah_number');
    final globalSurahName = prefs.getString('quran_global_bookmark_surah_name');
    final globalVerse = prefs.getString('quran_global_bookmark_verse');
    final globalPage = prefs.getInt('quran_global_bookmark_page');

    setState(() {
      _savedPageBookmark = pageBm;
      _savedPageSurahNum = pageBmSurahNum;
      _savedPageSurahName = pageBmSurahName;

      _savedVersePage = verseBmPage;
      _savedVerseNum = verseBmNum;
      _savedVerseSurahNum = verseBmSurahNum;
      _savedVerseSurahName = verseBmSurahName;

      _lastReadSurahNum = pageBmSurahNum ?? verseBmSurahNum ?? globalSurahNum;
      _lastReadSurahName = pageBmSurahName ?? verseBmSurahName ?? globalSurahName;
      _lastReadVerseNum = globalVerse;
      _lastReadPageNum = globalPage;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgGradient = context.appBgGradient;

    final accent = context.primaryColor;

    final filteredSurahs = QuranData.surahs.where((surah) {
      final matchesSearch = surah.name.contains(_searchQuery) ||
          surah.englishName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          surah.number.toString() == _searchQuery;

      final matchesType = _selectedFilter == "all" || surah.type == _selectedFilter;

      return matchesSearch && matchesType;
    }).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: context.appScaffoldBg,
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: bgGradient,
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                      child: _buildQuranDomeHeader(context, isDark, accent),
                    ),
                if (_savedPageBookmark != null ||
                    (_savedVersePage != null && _savedVerseNum != null))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(
                      children: [
                        if (_savedPageBookmark != null)
                          Expanded(
                            child: _buildSavedBookmarkCard(
                              context: context,
                              isDark: isDark,
                              accent: accent,
                              icon: Icons.menu_book_rounded,
                              iconColor: isDark
                                  ? Colors.tealAccent
                                  : Colors.teal.shade700,
                              label: "الصفحة المحفوظة",
                              subtitle:
                                  "${_savedPageSurahName != null ? '$_savedPageSurahName • ' : ''}ص ${QuranTextFormatter.toArabicDigits(_savedPageBookmark!.toString())}",
                              actionLabel: "فتح",
                              compact: _savedVersePage != null &&
                                  _savedVerseNum != null,
                              onTap: () {
                                final surah = QuranData.surahs.firstWhere(
                                  (s) => s.number == (_savedPageSurahNum ?? 1),
                                  orElse: () => QuranData.surahs.first,
                                );
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => QuranSurahReaderScreen(
                                      surah: surah,
                                      initialPage: _savedPageBookmark,
                                    ),
                                  ),
                                ).then((_) => _loadLastReadBookmark());
                              },
                            ),
                          ),
                        if (_savedPageBookmark != null &&
                            _savedVersePage != null &&
                            _savedVerseNum != null)
                          const SizedBox(width: 8),
                        if (_savedVersePage != null && _savedVerseNum != null)
                          Expanded(
                            child: _buildSavedBookmarkCard(
                              context: context,
                              isDark: isDark,
                              accent: accent,
                              icon: Icons.format_quote_rounded,
                              iconColor:
                                  isDark ? _goldLight : const Color(0xFFB45309),
                              label: "الآية المحفوظة",
                              subtitle:
                                  "${_savedVerseSurahName != null ? '$_savedVerseSurahName • ' : ''}ص ${QuranTextFormatter.toArabicDigits(_savedVersePage!.toString())} • آية ${QuranTextFormatter.toArabicDigits(_savedVerseNum!)}",
                              actionLabel: "فتح",
                              compact: _savedPageBookmark != null,
                              onTap: () {
                                final surah = QuranData.surahs.firstWhere(
                                  (s) => s.number == (_savedVerseSurahNum ?? 1),
                                  orElse: () => QuranData.surahs.first,
                                );
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => QuranSurahReaderScreen(
                                      surah: surah,
                                      initialPage: _savedVersePage,
                                    ),
                                  ),
                                ).then((_) => _loadLastReadBookmark());
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_savedPageBookmark == null &&
                    (_savedVersePage == null || _savedVerseNum == null) &&
                    _lastReadSurahNum != null &&
                    _lastReadSurahName != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: _buildSavedBookmarkCard(
                      context: context,
                      isDark: isDark,
                      accent: accent,
                      icon: Icons.bookmark_rounded,
                      iconColor: isDark ? _goldLight : const Color(0xFFB45309),
                      label: "موقف القراءة الحالي لجميع المصحف",
                      subtitle:
                          "سورة $_lastReadSurahName ${_lastReadPageNum != null ? '• ص (${QuranTextFormatter.toArabicDigits(_lastReadPageNum!.toString())})' : ''} ${_lastReadVerseNum != null ? '• الآية (${QuranTextFormatter.toArabicDigits(_lastReadVerseNum!)})' : ''}",
                      actionLabel: "متابعة",
                      onTap: () {
                        final surah = QuranData.surahs.firstWhere(
                          (s) => s.number == _lastReadSurahNum,
                          orElse: () => QuranData.surahs.first,
                        );
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => QuranSurahReaderScreen(
                              surah: surah,
                              initialPage: _lastReadPageNum,
                            ),
                          ),
                        ).then((_) => _loadLastReadBookmark());
                      },
                    ),
                  ),

                // Search Input Box
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? const [Color(0xFF0E211E), Color(0xFF0A171C)]
                            : const [Color(0xFFFFFDF8), Color(0xFFF8F0DB)],
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _gold.withValues(alpha: isDark ? 0.45 : 0.65),
                        width: 1.2,
                      ),
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) {
                        setState(() {
                          _searchQuery = val.trim();
                        });
                      },
                      style: GoogleFonts.cairo(
                        fontSize: 13.5,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                      decoration: InputDecoration(
                        hintText: "ابحث برقم السورة أو اسمها (مثل: الكهف، يس، 18)...",
                        hintStyle: GoogleFonts.cairo(
                          color: isDark ? Colors.white54 : const Color(0xFF64748B),
                          fontSize: 12.5,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: isDark ? _goldLight : accent,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: Icon(
                                  Icons.clear_rounded,
                                  size: 18,
                                  color: isDark ? _goldLight : const Color(0xFF64748B),
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = "");
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),
                ),

                // Filter Pills (الكل / مكية / مدنية)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: Row(
                    children: [
                      _buildQuranFilterPill("الكل (١١٤)", "all", isDark),
                      const SizedBox(width: 8),
                      _buildQuranFilterPill("مكية (٨٦)", "مكية", isDark),
                      const SizedBox(width: 8),
                      _buildQuranFilterPill("مدنية (٢٨)", "مدنية", isDark),
                    ],
                  ),
                ),

                _buildActiveDownloadMiniBanner(isDark, accent),

                // Surah List
                Expanded(
                  child: filteredSurahs.isEmpty
                      ? Center(
                          child: Text(
                            "لم نجد سورة مطابقة لـ \"$_searchQuery\"",
                            style: GoogleFonts.cairo(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white70
                                  : const Color(0xFF475569),
                            ),
                          ),
                        )
                      : ValueListenableBuilder<String>(
                          valueListenable: QuranSurahDownloadService
                              .instance.selectedReciterIdNotifier,
                          builder: (context, selectedReciterId, _) {
                            return ValueListenableBuilder<
                                Map<String, QuranSurahDownloadRecord>>(
                              valueListenable: QuranSurahDownloadService
                                  .instance.recordsNotifier,
                              builder: (context, _, __) {
                                final reciter =
                                    QuranReciters.byId(selectedReciterId);
                                return ListView.builder(
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(
                                      14, 6, 14, 90),
                                  itemCount: filteredSurahs.length,
                                  itemBuilder: (context, index) {
                                    final surah = filteredSurahs[index];
                                    final record = QuranSurahDownloadService
                                        .instance
                                        .recordFor(reciter.id, surah.number);
                                    return _buildSurahCard(
                                      context,
                                      surah,
                                      isDark,
                                      accent,
                                      reciter: reciter,
                                      downloadRecord: record,
                                    );
                                  },
                                );
                              },
                            );
                          },
                        ),
                ),
                  ],
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: QuranAudioMiniPlayer(
                    isDark: isDark,
                    accentColor: accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSavedBookmarkCard({
    required BuildContext context,
    required bool isDark,
    required Color accent,
    required IconData icon,
    required Color iconColor,
    required String label,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? const [Color(0xFF0E211E), Color(0xFF0A171C)]
                : const [Color(0xFFFFFDF8), Color(0xFFF8F0DB)],
            begin: Alignment.centerRight,
            end: Alignment.centerLeft,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _gold.withValues(alpha: isDark ? 0.6 : 0.75),
            width: 1.25,
          ),
          boxShadow: [
            BoxShadow(
              color: _gold.withValues(alpha: 0.14),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(compact ? 6 : 8),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.16),
                shape: BoxShape.circle,
                border: Border.all(
                  color: iconColor.withValues(alpha: 0.55),
                ),
              ),
              child: Icon(
                icon,
                color: iconColor,
                size: compact ? 15 : 18,
              ),
            ),
            SizedBox(width: compact ? 8 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.cairo(
                      fontSize: compact ? 9.5 : 10.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? _goldLight : const Color(0xFF78350F),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.cairo(
                      fontSize: compact ? 11.5 : 13,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (!compact)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? _gold : accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  actionLabel,
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isDark ? const Color(0xFF041D16) : Colors.white,
                  ),
                ),
              )
            else
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: _gold,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuranDomeHeader(
    BuildContext context,
    bool isDark,
    Color accent,
  ) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0A241D), Color(0xFF0F2D24)]
              : const [Color(0xFFFFFDF7), Color(0xFFF6EED9)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(32),
          bottom: Radius.circular(22),
        ),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.5 : 0.7),
          width: 1.4,
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _QuranArchLatticePainter(
                color: _gold.withValues(alpha: isDark ? 0.12 : 0.2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              children: [
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.07)
                          : Colors.white.withValues(alpha: 0.9),
                      border: Border.all(
                        color: _gold.withValues(alpha: isDark ? 0.45 : 0.6),
                      ),
                    ),
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                      color: isDark ? _goldLight : accent,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "فهرس المصحف الشريف",
                        style: GoogleFonts.cairo(
                          fontSize: 19.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? _goldLight : context.primaryDarkColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        "١١٤ سورة مباركة",
                        style: GoogleFonts.cairo(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : const Color(0xFF78350F),
                        ),
                      ),
                    ],
                  ),
                ),
                ValueListenableBuilder<
                    Map<String, QuranSurahDownloadRecord>>(
                  valueListenable:
                      QuranSurahDownloadService.instance.recordsNotifier,
                  builder: (context, _, __) {
                    final service = QuranSurahDownloadService.instance;
                    final reciterId = service.selectedReciterIdNotifier.value;
                    final downloadedCount =
                        service.completedSurahsCountForReciter(reciterId);
                    final isDownloading =
                        service.activeRunningRecord != null;
                    return InkWell(
                      onTap: () => _openDownloadsScreen(),
                      borderRadius: BorderRadius.circular(999),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.07)
                                  : Colors.white.withValues(alpha: 0.9),
                              border: Border.all(
                                color: isDownloading
                                    ? const Color(0xFF10B981)
                                    : _gold.withValues(
                                        alpha: isDark ? 0.45 : 0.6),
                              ),
                            ),
                            child: Icon(
                              isDownloading
                                  ? Icons.downloading_rounded
                                  : Icons.library_music_rounded,
                              size: 20,
                              color: isDownloading
                                  ? const Color(0xFF10B981)
                                  : (isDark ? _goldLight : accent),
                            ),
                          ),
                          if (downloadedCount > 0)
                            Positioned(
                              top: -3,
                              left: -3,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F766E),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: _goldLight,
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  QuranTextFormatter.toArabicDigits(
                                    downloadedCount.toString(),
                                  ),
                                  style: GoogleFonts.cairo(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuranFilterPill(String label, String value, bool isDark) {
    final selected = _selectedFilter == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedFilter = value),
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(
                    colors: isDark
                        ? const [Color(0xFF92400E), Color(0xFFD4AF37)]
                        : const [Color(0xFFFDE68A), Color(0xFFE5B84B)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  )
                : null,
            color: selected
                ? null
                : (isDark ? const Color(0xFF0E211E) : const Color(0xFFFFFDF8)),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? _gold
                  : _gold.withValues(alpha: isDark ? 0.35 : 0.55),
              width: selected ? 1.3 : 1.0,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: selected
                  ? (isDark ? Colors.white : const Color(0xFF451A03))
                  : (isDark ? Colors.white70 : const Color(0xFF334155)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveDownloadMiniBanner(bool isDark, Color accent) {
    return ValueListenableBuilder<Map<String, QuranSurahDownloadRecord>>(
      valueListenable: QuranSurahDownloadService.instance.recordsNotifier,
      builder: (context, _, __) {
        final active = QuranSurahDownloadService.instance.activeOrPausedRecord;
        if (active == null || active.isCompleted) {
          return const SizedBox.shrink();
        }
        final surah = QuranData.surahs.firstWhere(
          (s) => s.number == active.surahNumber,
          orElse: () => QuranData.surahs.first,
        );
        final reciter = QuranReciters.byId(active.reciterId);
        final arabicDone = QuranTextFormatter.toArabicDigits(
          active.completedAyahs.toString(),
        );
        final arabicTotal = QuranTextFormatter.toArabicDigits(
          active.totalAyahs.toString(),
        );
        final arabicPercent = QuranTextFormatter.toArabicDigits(
          active.percent.toString(),
        );
        final isRunning = active.isActive;

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: InkWell(
            onTap: () =>
                _openDownloadsScreen(focusSurahNumber: active.surahNumber),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0E2923)
                    : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isRunning
                      ? const Color(0xFF10B981).withValues(alpha: 0.7)
                      : Colors.amber.withValues(alpha: 0.7),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        isRunning
                            ? Icons.downloading_rounded
                            : Icons.pause_circle_outline_rounded,
                        size: 18,
                        color: isRunning
                            ? const Color(0xFF10B981)
                            : Colors.amber.shade700,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${isRunning ? 'جاري تحميل' : 'متوقف:'} سورة ${surah.name} (${reciter.name})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$arabicDone/$arabicTotal • $arabicPercent٪',
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? _goldLight : accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: active.progress,
                      minHeight: 4,
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.1)
                          : Colors.black.withValues(alpha: 0.08),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isRunning
                            ? const Color(0xFF10B981)
                            : Colors.amber.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSurahCard(
    BuildContext context,
    SurahInfo surah,
    bool isDark,
    Color accent, {
    required QuranReciter reciter,
    required QuranSurahDownloadRecord downloadRecord,
  }) {
    final isCurrentSurah = _lastReadSurahNum == surah.number;
    final arabicNumber = QuranTextFormatter.toArabicDigits(surah.number.toString());
    final arabicAyahCount = QuranTextFormatter.toArabicDigits(surah.ayahCount.toString());

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: isCurrentSurah
            ? LinearGradient(
                colors: isDark
                    ? const [Color(0xFF1F2410), Color(0xFF141A0B)]
                    : const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
              )
            : LinearGradient(
                colors: isDark
                    ? const [Color(0xFF0E211E), Color(0xFF0A171C)]
                    : const [Color(0xFFFFFDF8), Color(0xFFF8F0DB)],
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
              ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isCurrentSurah
              ? _gold
              : _gold.withValues(alpha: isDark ? 0.42 : 0.6),
          width: isCurrentSurah ? 1.6 : 1.15,
        ),
      ),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => QuranSurahReaderScreen(
                surah: surah,
                initialPage: isCurrentSurah ? _lastReadPageNum : null,
              ),
            ),
          ).then((_) => _loadLastReadBookmark());
        },
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isCurrentSurah
                      ? _gold
                      : _gold.withValues(alpha: isDark ? 0.16 : 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _gold.withValues(alpha: 0.65),
                  ),
                ),
                child: Center(
                  child: Text(
                    arabicNumber,
                    style: GoogleFonts.cairo(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: isCurrentSurah
                          ? (isDark ? const Color(0xFF041D16) : Colors.white)
                          : (isDark ? _goldLight : const Color(0xFF78350F)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          "سورة ${surah.name}",
                          style: GoogleFonts.cairo(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        if (isCurrentSurah) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: _gold,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              "موقفك الحالي",
                              style: GoogleFonts.cairo(
                                color: const Color(0xFF041D16),
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "${surah.type} • $arabicAyahCount آية",
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildSurahDownloadAction(
                surah: surah,
                reciter: reciter,
                record: downloadRecord,
                isDark: isDark,
                accent: accent,
              ),
              const SizedBox(width: 8),
              _SurahRevelationBadge(
                isMakki: surah.type == "مكية",
              ),
              const SizedBox(width: 10),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 15,
                color: _gold.withValues(alpha: isCurrentSurah ? 1.0 : 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showIndexReciterDownloadModal(
    SurahInfo surah,
    bool isDark,
    Color accent,
  ) async {
    final service = QuranSurahDownloadService.instance;
    await service.ensureInitialized();
    if (!mounted) return;

    final currentReciterId = service.selectedReciterIdNotifier.value;
    final arabicAyahCount = QuranTextFormatter.toArabicDigits(
      surah.ayahCount.toString(),
    );

    final picked = await showModalBottomSheet<QuranReciter>(
      context: context,
      isScrollControlled: true,
      backgroundColor:
          isDark ? const Color(0xFF0E1D1B) : const Color(0xFFFFFDF7),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _gold.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Icon(
                        Icons.download_for_offline_rounded,
                        color: isDark ? _goldLight : accent,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تحميل سورة ${surah.name}',
                            style: GoogleFonts.cairo(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            '$arabicAyahCount آية • اختر صوت القارئ لبدء التحميل',
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              color: isDark
                                  ? Colors.white60
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: Icon(
                        Icons.close_rounded,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
                Divider(
                  color: _gold.withValues(alpha: 0.35),
                  height: 18,
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: QuranReciters.all.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final reciter = QuranReciters.all[index];
                      final isSelected = reciter.id == currentReciterId;
                      final rec = service.recordFor(reciter.id, surah.number);
                      final estimatedBytes =
                          QuranSurahDownloadService.estimateSurahBytes(
                        reciter: reciter,
                        surahNumber: surah.number,
                      );
                      final sizeText = rec.isCompleted
                          ? QuranSurahDownloadService.formatBytes(
                              rec.downloadedBytes,
                            )
                          : '~${QuranSurahDownloadService.formatBytes(estimatedBytes)}';

                      return Material(
                        color: isSelected
                            ? _gold.withValues(alpha: isDark ? 0.16 : 0.18)
                            : (isDark
                                ? const Color(0xFF132623)
                                : const Color(0xFFF9F3E3)),
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.pop(ctx, reciter),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: rec.isCompleted
                                    ? const Color(0xFF10B981)
                                        .withValues(alpha: 0.65)
                                    : (isSelected
                                        ? _gold
                                        : _gold.withValues(alpha: 0.3)),
                                width: isSelected || rec.isCompleted ? 1.4 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  rec.isCompleted
                                      ? Icons.check_circle_rounded
                                      : Icons.record_voice_over_rounded,
                                  color: rec.isCompleted
                                      ? const Color(0xFF10B981)
                                      : (isSelected
                                          ? (isDark ? _goldLight : accent)
                                          : (isDark
                                              ? Colors.white60
                                              : const Color(0xFF64748B))),
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        reciter.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.cairo(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.white
                                              : const Color(0xFF0F172A),
                                        ),
                                      ),
                                      Text(
                                        reciter.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.cairo(
                                          fontSize: 11,
                                          color: isDark
                                              ? Colors.white60
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (rec.isCompleted)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981)
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      'تشغيل ✓ • $sizeText',
                                      style: GoogleFonts.cairo(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? const Color(0xFF34D399)
                                            : const Color(0xFF047857),
                                      ),
                                    ),
                                  )
                                else if (rec.canResume || rec.isActive)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.amber.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${QuranTextFormatter.toArabicDigits(rec.percent.toString())}٪ • $sizeText',
                                      style: GoogleFonts.cairo(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? Colors.amberAccent
                                            : Colors.amber.shade900,
                                      ),
                                    ),
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _gold.withValues(
                                        alpha: isDark ? 0.14 : 0.18,
                                      ),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: _gold.withValues(alpha: 0.45),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          sizeText,
                                          style: GoogleFonts.cairo(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                            color: isDark
                                                ? _goldLight
                                                : const Color(0xFF78350F),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.download_rounded,
                                          size: 15,
                                          color: isDark ? _goldLight : accent,
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (picked == null || !mounted) return;
    service.selectReciter(picked);
    if (!QuranAudioService.instance.currentState.isActive) {
      unawaited(QuranAudioService.instance.setReciter(picked));
    }

    final pickedRecord = service.recordFor(picked.id, surah.number);
    if (pickedRecord.isCompleted) {
      unawaited(
        QuranAudioService.instance.playSurah(
          surahNumber: surah.number,
          reciter: picked,
        ),
      );
      return;
    }

    unawaited(
      service.startOrResumeDownload(
        reciter: picked,
        surahNumber: surah.number,
      ),
    );
    _openDownloadsScreen(focusSurahNumber: surah.number);
  }

  Widget _buildSurahDownloadAction({
    required SurahInfo surah,
    required QuranReciter reciter,
    required QuranSurahDownloadRecord record,
    required bool isDark,
    required Color accent,
  }) {
    if (record.isCompleted) {
      return Tooltip(
        message: 'تشغيل السورة بدون نت (${reciter.name})',
        child: InkWell(
          onTap: () => QuranAudioService.instance.playSurah(
            surahNumber: surah.number,
            reciter: reciter,
          ),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.75),
              ),
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              size: 18,
              color: isDark
                  ? const Color(0xFF34D399)
                  : const Color(0xFF047857),
            ),
          ),
        ),
      );
    }

    if (record.isActive) {
      final arabicPct = QuranTextFormatter.toArabicDigits(
        record.percent.toString(),
      );
      return Tooltip(
        message: 'جاري التحميل ($arabicPct٪) — اضغط لعرض شاشة التحميل',
        child: InkWell(
          onTap: () => _openDownloadsScreen(focusSurahNumber: surah.number),
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            width: 30,
            height: 30,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: record.progress,
                  strokeWidth: 2.3,
                  color: const Color(0xFF10B981),
                  backgroundColor: _gold.withValues(alpha: 0.2),
                ),
                Text(
                  arabicPct,
                  style: GoogleFonts.cairo(
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (record.canResume) {
      return Tooltip(
        message: 'استكمال التحميل من حيث توقف',
        child: InkWell(
          onTap: () {
            unawaited(
              QuranSurahDownloadService.instance.startOrResumeDownload(
                reciter: reciter,
                surahNumber: surah.number,
              ),
            );
            _openDownloadsScreen(focusSurahNumber: surah.number);
          },
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.amber.shade700),
            ),
            child: Icon(
              Icons.refresh_rounded,
              size: 17,
              color: isDark ? Colors.amberAccent : Colors.amber.shade800,
            ),
          ),
        ),
      );
    }

    return Tooltip(
      message: 'تحميل السورة كاملة',
      child: InkWell(
        onTap: () => _showIndexReciterDownloadModal(surah, isDark, accent),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: _gold.withValues(alpha: isDark ? 0.12 : 0.15),
            shape: BoxShape.circle,
            border: Border.all(
              color: _gold.withValues(alpha: isDark ? 0.45 : 0.65),
            ),
          ),
          child: Icon(
            Icons.download_rounded,
            size: 17,
            color: isDark ? _goldLight : accent,
          ),
        ),
      ),
    );
  }
}

class _SurahRevelationBadge extends StatelessWidget {
  final bool isMakki;

  const _SurahRevelationBadge({
    required this.isMakki,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isMakki ? "سورة مكية" : "سورة مدنية",
      child: Image.asset(
        isMakki
            ? 'assets/images/makkah_icon.webp'
            : 'assets/images/madinah_icon.webp',
        width: 38,
        height: 38,
        cacheWidth: 96,
        cacheHeight: 96,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

class _QuranArchLatticePainter extends CustomPainter {
  final Color color;
  const _QuranArchLatticePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    const step = 28.0;
    for (double x = 0; x <= size.width + step; x += step) {
      for (double y = 0; y <= size.height + step; y += step) {
        final path = Path()
          ..moveTo(x, y - 9)
          ..lineTo(x + 9, y)
          ..lineTo(x, y + 9)
          ..lineTo(x - 9, y)
          ..close();
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QuranArchLatticePainter oldDelegate) =>
      oldDelegate.color != color;
}
