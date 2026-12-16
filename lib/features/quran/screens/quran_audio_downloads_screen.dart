import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/models/quran_reciter.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_surah_reader_screen.dart';
import 'package:religious_tasks_app/features/quran/services/quran_audio_service.dart';
import 'package:religious_tasks_app/features/quran/services/quran_surah_download_service.dart';
import 'package:religious_tasks_app/features/quran/widgets/quran_audio_mini_player.dart';

class QuranAudioDownloadsScreen extends StatefulWidget {
  final int? focusSurahNumber;

  const QuranAudioDownloadsScreen({
    super.key,
    this.focusSurahNumber,
  });

  @override
  State<QuranAudioDownloadsScreen> createState() =>
      _QuranAudioDownloadsScreenState();
}

class _QuranAudioDownloadsScreenState extends State<QuranAudioDownloadsScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  static const Color _emerald = Color(0xFF0F766E);
  static const Color _emeraldBright = Color(0xFF10B981);

  final QuranSurahDownloadService _downloadService =
      QuranSurahDownloadService.instance;
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    unawaited(_downloadService.ensureInitialized());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  SurahInfo _surahByNumber(int surahNumber) {
    return QuranData.surahs.firstWhere(
      (s) => s.number == surahNumber,
      orElse: () => QuranData.surahs.first,
    );
  }

  QuranSurahDownloadRecord? _findInProgressRecordForReciter(
    Map<String, QuranSurahDownloadRecord> records,
    String reciterId,
  ) {
    QuranSurahDownloadRecord? running;
    QuranSurahDownloadRecord? latestPaused;
    for (final rec in records.values) {
      if (rec.reciterId != reciterId) continue;
      if (rec.status == QuranSurahDownloadStatus.downloading) {
        return rec;
      }
      if (rec.status == QuranSurahDownloadStatus.queued && running == null) {
        running = rec;
      } else if (rec.canResume) {
        if (latestPaused == null ||
            rec.updatedAt.isAfter(latestPaused.updatedAt)) {
          latestPaused = rec;
        }
      }
    }
    return running ?? latestPaused;
  }

  Future<void> _openReciterSelector({
    QuranSurahDownloadRecord? activeRecordToConfirm,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentReciter = _downloadService.selectedReciter;
    final records = _downloadService.recordsNotifier.value;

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
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.record_voice_over_rounded,
                        color: _gold,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'اختر القارئ للتحميل والاستماع',
                            style: GoogleFonts.cairo(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            'كل قارئ يُحفظ له ملفه الصوتي بشكل مستقل',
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
                      final isSelected = reciter.id == currentReciter.id;
                      int completedCount = 0;
                      int bytes = 0;
                      for (final r in records.values) {
                        if (r.reciterId == reciter.id) {
                          if (r.isCompleted) completedCount++;
                          bytes += r.downloadedBytes;
                        }
                      }
                      final arabicCount = QuranTextFormatter.toArabicDigits(
                        completedCount.toString(),
                      );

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
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isSelected
                                    ? _gold
                                    : _gold.withValues(alpha: 0.3),
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.mic_none_rounded,
                                  color: isSelected
                                      ? (isDark ? _goldLight : _emerald)
                                      : (isDark
                                          ? Colors.white54
                                          : const Color(0xFF64748B)),
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        reciter.name,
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
                                if (completedCount > 0 || bytes > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _emerald.withValues(
                                        alpha: isDark ? 0.25 : 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '$arabicCount سورة • ${QuranSurahDownloadService.formatBytes(bytes)}',
                                      style: GoogleFonts.cairo(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? _goldLight
                                            : _emerald,
                                      ),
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

    final inProgress = activeRecordToConfirm ??
        _findInProgressRecordForReciter(
          _downloadService.recordsNotifier.value,
          currentReciter.id,
        );
    final sourceReciter = inProgress != null
        ? QuranReciters.byId(inProgress.reciterId)
        : currentReciter;

    if (picked.id == sourceReciter.id) {
      if (currentReciter.id != picked.id) {
        _downloadService.selectReciter(picked);
        await QuranAudioService.instance.setReciter(picked);
      }
      return;
    }

    if (inProgress != null && (inProgress.isActive || inProgress.canResume)) {
      final surah = _surahByNumber(inProgress.surahNumber);
      final doneDigits = QuranTextFormatter.toArabicDigits(
        inProgress.completedAyahs.toString(),
      );
      final totalDigits = QuranTextFormatter.toArabicDigits(
        inProgress.totalAyahs.toString(),
      );
      final isRunning = inProgress.isActive;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dlgCtx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor:
                isDark ? const Color(0xFF10221F) : const Color(0xFFFFFDF7),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: _gold.withValues(alpha: 0.6)),
            ),
            title: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.amber,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تغيير القارئ أثناء التحميل',
                    style: GoogleFonts.cairo(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
            content: Text(
              'يوجد تحميل ${isRunning ? 'جارٍ حالياً' : 'متوقف مؤقتاً'} لسورة ${surah.name} بصوت ${sourceReciter.name} ($doneDigits من $totalDigits آية).\n\nفي حال تغيير القارئ سيتم إلغاء وحذف ما تم تحميله من هذا التحميل وبدء تحميل سورة ${surah.name} من البداية بصوت ${picked.name}. هل تريد المتابعة؟',
              style: GoogleFonts.cairo(
                fontSize: 13,
                height: 1.6,
                color: isDark ? Colors.white70 : const Color(0xFF334155),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dlgCtx, false),
                child: Text(
                  'إلغاء',
                  style: GoogleFonts.cairo(
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dlgCtx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'إلغاء التحميل والبدء من جديد',
                  style: GoogleFonts.cairo(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

      if (confirmed != true || !mounted) return;
      await _downloadService.switchReciterAndRestart(
        oldReciterId: sourceReciter.id,
        surahNumber: inProgress.surahNumber,
        newReciter: picked,
      );
      return;
    }

    _downloadService.selectReciter(picked);
    await QuranAudioService.instance.setReciter(picked);
  }

  Future<void> _confirmDeleteSurah(
    SurahInfo surah,
    QuranReciter reciter, {
    required bool isPartial,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor:
              isDark ? const Color(0xFF10221F) : const Color(0xFFFFFDF7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: _gold.withValues(alpha: 0.55)),
          ),
          title: Text(
            isPartial ? 'إلغاء التحميل وحذف الملفات' : 'حذف السورة المحمّلة',
            style: GoogleFonts.cairo(
              fontSize: 15.5,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          content: Text(
            isPartial
                ? 'هل تريد إلغاء تحميل سورة ${surah.name} بصوت ${reciter.name} وحذف الأجزاء المحمّلة؟'
                : 'سيتم حذف ملفات الصوت المحمّلة لسورة ${surah.name} بصوت ${reciter.name} لتوفير مساحة التخزين.',
            style: GoogleFonts.cairo(
              fontSize: 13,
              color: isDark ? Colors.white70 : const Color(0xFF334155),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx, false),
              child: Text(
                'تراجع',
                style: GoogleFonts.cairo(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dlgCtx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                isPartial ? 'إلغاء وحذف' : 'حذف',
                style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await _downloadService.cancelAndDeleteDownload(reciter.id, surah.number);
    }
  }

  Future<void> _confirmDeleteAllForReciter(QuranReciter reciter) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor:
              isDark ? const Color(0xFF10221F) : const Color(0xFFFFFDF7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: _gold.withValues(alpha: 0.55)),
          ),
          title: Text(
            'حذف جميع تحميلات القارئ',
            style: GoogleFonts.cairo(
              fontSize: 15.5,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          content: Text(
            'هل تريد حذف كافة السور المحمّلة بصوت ${reciter.name}؟ يمكنك إعادة تحميلها في أي وقت.',
            style: GoogleFonts.cairo(
              fontSize: 13,
              color: isDark ? Colors.white70 : const Color(0xFF334155),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx, false),
              child: Text(
                'تراجع',
                style: GoogleFonts.cairo(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dlgCtx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'حذف الكل',
                style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await _downloadService.deleteAllForReciter(reciter.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgGradient = context.appBgGradient;
    final accent = context.primaryColor;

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
            child: ValueListenableBuilder<String>(
              valueListenable: _downloadService.selectedReciterIdNotifier,
              builder: (context, selectedReciterId, _) {
                final selectedReciter = QuranReciters.byId(selectedReciterId);

                return ValueListenableBuilder<
                    Map<String, QuranSurahDownloadRecord>>(
                  valueListenable: _downloadService.recordsNotifier,
                  builder: (context, records, _) {
                    final completedCount = _downloadService
                        .completedSurahsCountForReciter(selectedReciter.id);
                    final reciterBytes =
                        _downloadService.totalBytesForReciter(selectedReciter.id);
                    final activeStudioRecord = _findInProgressRecordForReciter(
                          records,
                          selectedReciter.id,
                        ) ??
                        _downloadService.activeOrPausedRecord;

                    final filteredSurahs = QuranData.surahs.where((surah) {
                      final matchesSearch = _searchQuery.isEmpty ||
                          surah.name.contains(_searchQuery) ||
                          surah.englishName
                              .toLowerCase()
                              .contains(_searchQuery.toLowerCase()) ||
                          surah.number.toString() == _searchQuery;
                      if (!matchesSearch) return false;

                      final rec = _downloadService.recordFor(
                        selectedReciter.id,
                        surah.number,
                      );
                      switch (_filter) {
                        case 'downloaded':
                          return rec.isCompleted;
                        case 'incomplete':
                          return rec.isActive || rec.canResume;
                        default:
                          return true;
                      }
                    }).toList(growable: false);

                    return Stack(
                      children: [
                        Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                              child: _buildHeader(
                                context,
                                isDark,
                                accent,
                                selectedReciter,
                                completedCount,
                                reciterBytes,
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 10, 12, 0),
                              child: _buildReciterBanner(
                                isDark: isDark,
                                accent: accent,
                                reciter: selectedReciter,
                                completedCount: completedCount,
                                totalBytes: reciterBytes,
                                activeRecord: activeStudioRecord,
                              ),
                            ),
                            if (activeStudioRecord != null)
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(12, 10, 12, 0),
                                child: RepaintBoundary(
                                  child: _buildActiveDownloadStudioCard(
                                    isDark: isDark,
                                    accent: accent,
                                    record: activeStudioRecord,
                                  ),
                                ),
                              ),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 10, 12, 8),
                              child: _buildSearchField(isDark, accent),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 0, 12, 8),
                              child: _buildFilterBar(
                                isDark: isDark,
                                completedCount: completedCount,
                                records: records,
                                reciterId: selectedReciter.id,
                              ),
                            ),
                            Expanded(
                              child: filteredSurahs.isEmpty
                                  ? Center(
                                      child: Text(
                                        _filter == 'downloaded'
                                            ? 'لا توجد سور محمّلة بعد بصوت ${selectedReciter.name}'
                                            : (_filter == 'incomplete'
                                                ? 'لا توجد تحميلات متوقفة أو جارية'
                                                : 'لا توجد نتائج مطابقة لبحثك'),
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.cairo(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.white70
                                              : const Color(0xFF475569),
                                        ),
                                      ),
                                    )
                                  : ListView.builder(
                                      physics: const BouncingScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        2,
                                        12,
                                        96,
                                      ),
                                      itemCount: filteredSurahs.length,
                                      itemBuilder: (context, index) {
                                        final surah = filteredSurahs[index];
                                        final rec = _downloadService.recordFor(
                                          selectedReciter.id,
                                          surah.number,
                                        );
                                        return _buildSurahDownloadRow(
                                          surah: surah,
                                          record: rec,
                                          reciter: selectedReciter,
                                          isDark: isDark,
                                          accent: accent,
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
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isDark,
    Color accent,
    QuranReciter reciter,
    int completedCount,
    int totalBytes,
  ) {
    final arabicCount = QuranTextFormatter.toArabicDigits(
      completedCount.toString(),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0A241D), Color(0xFF0F2D24)]
              : const [Color(0xFFFFFDF7), Color(0xFFF6EED9)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.5 : 0.7),
          width: 1.3,
        ),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.all(9),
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
                size: 18,
                color: isDark ? _goldLight : accent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مكتبة القرآن الصوتية (أوفلاين)',
                  style: GoogleFonts.cairo(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? _goldLight : context.primaryDarkColor,
                  ),
                ),
                Text(
                  '$arabicCount سورة جاهزة بدون نت • ${QuranSurahDownloadService.formatBytes(totalBytes)}',
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF78350F),
                  ),
                ),
              ],
            ),
          ),
          if (completedCount > 0 || totalBytes > 0)
            IconButton(
              tooltip: 'حذف تحميلات القارئ',
              onPressed: () => _confirmDeleteAllForReciter(reciter),
              icon: Icon(
                Icons.delete_sweep_rounded,
                color: isDark ? Colors.red.shade300 : Colors.red.shade700,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReciterBanner({
    required bool isDark,
    required Color accent,
    required QuranReciter reciter,
    required int completedCount,
    required int totalBytes,
    required QuranSurahDownloadRecord? activeRecord,
  }) {
    final arabicCompleted = QuranTextFormatter.toArabicDigits(
      completedCount.toString(),
    );
    return InkWell(
      onTap: () => _openReciterSelector(activeRecordToConfirm: activeRecord),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
            color: _gold.withValues(alpha: isDark ? 0.55 : 0.72),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: _gold.withValues(alpha: 0.16),
                shape: BoxShape.circle,
                border: Border.all(color: _gold.withValues(alpha: 0.5)),
              ),
              child: Icon(
                Icons.record_voice_over_rounded,
                color: isDark ? _goldLight : const Color(0xFFB45309),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'القارئ المختار للتحميل',
                    style: GoogleFonts.cairo(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? _goldLight : const Color(0xFF78350F),
                    ),
                  ),
                  Text(
                    reciter.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.cairo(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    '$arabicCompleted سورة محمّلة • ${QuranSurahDownloadService.formatBytes(totalBytes)}',
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      color: isDark ? Colors.white60 : const Color(0xFF475569),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? _gold : accent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'تغيير الشيخ',
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isDark ? const Color(0xFF041D16) : Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.swap_horiz_rounded,
                    size: 15,
                    color: isDark ? const Color(0xFF041D16) : Colors.white,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveDownloadStudioCard({
    required bool isDark,
    required Color accent,
    required QuranSurahDownloadRecord record,
  }) {
    final surah = _surahByNumber(record.surahNumber);
    final reciter = QuranReciters.byId(record.reciterId);
    final isDownloading = record.status == QuranSurahDownloadStatus.downloading;
    final isQueued = record.status == QuranSurahDownloadStatus.queued;
    final isError = record.status == QuranSurahDownloadStatus.error;

    final arabicPercent = QuranTextFormatter.toArabicDigits(
      record.percent.toString(),
    );
    final arabicDone = QuranTextFormatter.toArabicDigits(
      record.completedAyahs.toString(),
    );
    final arabicTotal = QuranTextFormatter.toArabicDigits(
      record.totalAyahs.toString(),
    );

    final statusLabel = isDownloading
        ? 'جاري التحميل...'
        : (isQueued
            ? 'في قائمة الانتظار'
            : (isError ? 'توقف بسبب الشبكة' : 'متوقف مؤقتاً'));

    final statusColor = isDownloading
        ? _emeraldBright
        : (isError ? Colors.amberAccent : _gold);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0E2B25), Color(0xFF091B1F)]
              : const [Color(0xFFFFFBEB), Color(0xFFF5EAD0)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.75),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isDownloading
                      ? Icons.downloading_rounded
                      : (isError
                          ? Icons.wifi_off_rounded
                          : Icons.pause_circle_outline_rounded),
                  color: statusColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'سورة ${surah.name}',
                          style: GoogleFonts.cairo(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            statusLabel,
                            style: GoogleFonts.cairo(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? statusColor
                                  : const Color(0xFF78350F),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      reciter.name,
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$arabicPercent٪',
                style: GoogleFonts.cairo(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? _goldLight : _emerald,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: record.progress,
              minHeight: 8,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(
                isError ? Colors.amber : _emeraldBright,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'تم تحميل $arabicDone من $arabicTotal آية',
                style: GoogleFonts.cairo(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : const Color(0xFF334155),
                ),
              ),
              Text(
                QuranSurahDownloadService.formatBytes(record.downloadedBytes),
                style: GoogleFonts.cairo(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? _goldLight : const Color(0xFF78350F),
                ),
              ),
            ],
          ),
          if (isError && record.errorMessage != null) ...[
            const SizedBox(height: 6),
            Text(
              record.errorMessage!,
              style: GoogleFonts.cairo(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.amberAccent : const Color(0xFFB45309),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    if (record.isActive) {
                      _downloadService.pauseDownload(
                        record.reciterId,
                        record.surahNumber,
                      );
                    } else {
                      _downloadService.startOrResumeDownload(
                        reciter: reciter,
                        surahNumber: record.surahNumber,
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: record.isActive
                        ? (isDark ? const Color(0xFF1E293B) : Colors.amber.shade700)
                        : _emerald,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Icon(
                    record.isActive
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 18,
                  ),
                  label: Text(
                    record.isActive ? 'إيقاف مؤقت' : 'استكمال من آية $arabicDone',
                    style: GoogleFonts.cairo(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () =>
                    _openReciterSelector(activeRecordToConfirm: record),
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark ? _goldLight : const Color(0xFF78350F),
                  side: BorderSide(color: _gold.withValues(alpha: 0.65)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'تغيير الشيخ',
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'إلغاء التحميل',
                onPressed: () => _confirmDeleteSurah(
                  surah,
                  reciter,
                  isPartial: true,
                ),
                icon: Icon(
                  Icons.close_rounded,
                  color: isDark ? Colors.red.shade300 : Colors.red.shade700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField(bool isDark, Color accent) {
    return Container(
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
          color: _gold.withValues(alpha: isDark ? 0.45 : 0.65),
          width: 1.1,
        ),
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _searchQuery = v.trim()),
        style: GoogleFonts.cairo(
          fontSize: 13,
          color: isDark ? Colors.white : const Color(0xFF0F172A),
        ),
        decoration: InputDecoration(
          hintText: 'ابحث عن سورة للتحميل أو التشغيل أوفلاين...',
          hintStyle: GoogleFonts.cairo(
            fontSize: 12,
            color: isDark ? Colors.white54 : const Color(0xFF64748B),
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
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 11,
          ),
        ),
      ),
    );
  }

  Widget _buildFilterBar({
    required bool isDark,
    required int completedCount,
    required Map<String, QuranSurahDownloadRecord> records,
    required String reciterId,
  }) {
    int incompleteCount = 0;
    for (final r in records.values) {
      if (r.reciterId == reciterId && (r.isActive || r.canResume)) {
        incompleteCount++;
      }
    }
    return Row(
      children: [
        _buildFilterPill(
          label: 'الكل (١١٤)',
          value: 'all',
          isDark: isDark,
        ),
        const SizedBox(width: 8),
        _buildFilterPill(
          label: 'المحمّلة (${QuranTextFormatter.toArabicDigits(completedCount.toString())})',
          value: 'downloaded',
          isDark: isDark,
        ),
        const SizedBox(width: 8),
        _buildFilterPill(
          label: 'غير مكتملة (${QuranTextFormatter.toArabicDigits(incompleteCount.toString())})',
          value: 'incomplete',
          isDark: isDark,
        ),
      ],
    );
  }

  Widget _buildFilterPill({
    required String label,
    required String value,
    required bool isDark,
  }) {
    final selected = _filter == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _filter = value),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(
                    colors: isDark
                        ? const [Color(0xFF92400E), Color(0xFFD4AF37)]
                        : const [Color(0xFFFDE68A), Color(0xFFE5B84B)],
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
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 11.5,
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

  Widget _buildSurahDownloadRow({
    required SurahInfo surah,
    required QuranSurahDownloadRecord record,
    required QuranReciter reciter,
    required bool isDark,
    required Color accent,
  }) {
    final isFocused = widget.focusSurahNumber == surah.number;
    final arabicNumber = QuranTextFormatter.toArabicDigits(
      surah.number.toString(),
    );
    final arabicAyahCount = QuranTextFormatter.toArabicDigits(
      surah.ayahCount.toString(),
    );
    final arabicPercent = QuranTextFormatter.toArabicDigits(
      record.percent.toString(),
    );
    final arabicDone = QuranTextFormatter.toArabicDigits(
      record.completedAyahs.toString(),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
          color: record.isCompleted
              ? _emeraldBright.withValues(alpha: 0.7)
              : (isFocused
                  ? _gold
                  : _gold.withValues(alpha: isDark ? 0.38 : 0.55)),
          width: isFocused || record.isCompleted ? 1.35 : 1.0,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: record.isCompleted
                      ? _emeraldBright.withValues(alpha: 0.18)
                      : _gold.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: record.isCompleted
                        ? _emeraldBright.withValues(alpha: 0.7)
                        : _gold.withValues(alpha: 0.55),
                  ),
                ),
                child: Center(
                  child: Text(
                    arabicNumber,
                    style: GoogleFonts.cairo(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: record.isCompleted
                          ? (isDark ? _emeraldBright : _emerald)
                          : (isDark ? _goldLight : const Color(0xFF78350F)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'سورة ${surah.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.cairo(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        if (record.isCompleted) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: _emeraldBright.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'أوفلاين',
                              style: GoogleFonts.cairo(
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: isDark ? _emeraldBright : _emerald,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      record.isCompleted
                          ? '$arabicAyahCount آية • ${QuranSurahDownloadService.formatBytes(record.downloadedBytes)}'
                          : (record.isActive || record.canResume
                              ? '$arabicDone / $arabicAyahCount آية ($arabicPercent٪) • ${QuranSurahDownloadService.formatBytes(record.downloadedBytes)}'
                              : '${surah.type} • $arabicAyahCount آية'),
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        color: isDark
                            ? Colors.white60
                            : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (record.isCompleted) ...[
                IconButton(
                  tooltip: 'فتح القراءة',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => QuranSurahReaderScreen(
                          surah: surah,
                          singleSurahOnly: true,
                        ),
                      ),
                    );
                  },
                  icon: Icon(
                    Icons.menu_book_rounded,
                    size: 20,
                    color: isDark ? _goldLight : accent,
                  ),
                ),
                InkWell(
                  onTap: () => QuranAudioService.instance.playSurah(
                    surahNumber: surah.number,
                    reciter: reciter,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _emerald,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          'تشغيل',
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'حذف السورة',
                  onPressed: () => _confirmDeleteSurah(
                    surah,
                    reciter,
                    isPartial: false,
                  ),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: isDark ? Colors.red.shade300 : Colors.red.shade700,
                  ),
                ),
              ] else if (record.isActive) ...[
                SizedBox(
                  width: 30,
                  height: 30,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: record.progress,
                        strokeWidth: 2.5,
                        color: _emeraldBright,
                        backgroundColor: _gold.withValues(alpha: 0.2),
                      ),
                      Text(
                        arabicPercent,
                        style: GoogleFonts.cairo(
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'إيقاف مؤقت',
                  onPressed: () => _downloadService.pauseDownload(
                    reciter.id,
                    surah.number,
                  ),
                  icon: Icon(
                    Icons.pause_circle_filled_rounded,
                    color: isDark ? _goldLight : Colors.amber.shade800,
                    size: 24,
                  ),
                ),
              ] else if (record.canResume) ...[
                InkWell(
                  onTap: () => _downloadService.startOrResumeDownload(
                    reciter: reciter,
                    surahNumber: surah.number,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade700,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                          size: 15,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'استكمال',
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إلغاء وحذف',
                  onPressed: () => _confirmDeleteSurah(
                    surah,
                    reciter,
                    isPartial: true,
                  ),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 19,
                    color: isDark ? Colors.red.shade300 : Colors.red.shade700,
                  ),
                ),
              ] else ...[
                InkWell(
                  onTap: () => _downloadService.startOrResumeDownload(
                    reciter: reciter,
                    surahNumber: surah.number,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: isDark ? 0.18 : 0.22),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _gold.withValues(alpha: 0.7)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.download_rounded,
                          size: 16,
                          color: isDark ? _goldLight : const Color(0xFF78350F),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'تحميل',
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? _goldLight
                                : const Color(0xFF78350F),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (record.isActive || record.canResume) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: record.progress,
                minHeight: 4,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation<Color>(
                  record.canResume ? Colors.amber : _emeraldBright,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
