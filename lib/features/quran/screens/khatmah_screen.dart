import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';
import 'package:religious_tasks_app/features/quran/data/quran_repository.dart';
import 'package:religious_tasks_app/features/quran/screens/baqarah_section_reader_screen.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_index_screen.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_surah_reader_screen.dart';
import 'package:religious_tasks_app/features/quran/services/baqarah_daily_khatmah_service.dart';
import 'package:religious_tasks_app/features/quran/services/khatmah_planner_service.dart';
import 'package:religious_tasks_app/features/quran/services/quran_audio_service.dart';
import 'package:religious_tasks_app/features/quran/widgets/khatmah_activity_tab.dart';
import 'package:religious_tasks_app/features/quran/widgets/khatmah_baqarah_tab.dart';
import 'package:religious_tasks_app/features/quran/widgets/khatmah_completion_dialog.dart';
import 'package:religious_tasks_app/features/quran/widgets/khatmah_manual_juz_tab.dart';
import 'package:religious_tasks_app/features/quran/widgets/khatmah_plan_tab.dart';
import 'package:religious_tasks_app/features/quran/widgets/khatmah_planner_sheet.dart';
import 'package:religious_tasks_app/features/quran/widgets/quran_audio_mini_player.dart';
import 'package:religious_tasks_app/features/tasks/providers/tasks_view_model.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';

class KhatmahScreen extends StatefulWidget {
  const KhatmahScreen({super.key});

  @override
  State<KhatmahScreen> createState() => _KhatmahScreenState();
}

class _KhatmahScreenState extends State<KhatmahScreen>
    with WidgetsBindingObserver {
  Color get _emerald => context.primaryColor;
  Color get _emeraldDark => context.primaryDarkColor;
  static const Color _gold = Color(0xFFD4AF37);
  static const List<int> _juzStartPages = [
    1, 22, 42, 62, 82, 102, 121, 142, 162, 182,
    201, 222, 242, 262, 282, 302, 322, 342, 362, 382,
    402, 422, 442, 462, 482, 502, 522, 542, 562, 582,
  ];
  static const List<int> _hizbStartPages = [
    1, 11, 22, 32, 42, 51, 62, 72, 82, 92,
    102, 112, 121, 132, 142, 151, 162, 173, 182, 192,
    201, 212, 222, 231, 242, 252, 262, 272, 282, 292,
    302, 312, 322, 332, 342, 352, 362, 371, 382, 392,
    402, 413, 422, 431, 442, 451, 462, 472, 482, 491,
    502, 513, 522, 531, 542, 553, 562, 572, 582, 591,
  ];

  late TextEditingController _pageController;
  SurahInfo _selectedSurah = QuranData.surahs.first;
  KhatmahManualMode _manualMode = KhatmahManualMode.pageNumber;
  int _selectedTabIndex = 0;
  int _selectedManualJuz = 1;
  int _selectedManualHizb = 1;

  KhatmahPosition _position = const KhatmahPosition();
  KhatmahPlan? _plan;
  Set<String> _todayPrayerChecks = <String>{};
  KhatmahDailyLog _dailyLog = const KhatmahDailyLog(
    dailyPagesRead: <String, int>{},
    currentStreak: 0,
    todayPages: 0,
  );
  List<KhatmahCompletionRecord> _completedKhatmahs = const [];
  KhatmahReminderSettings _reminderSettings = const KhatmahReminderSettings();
  BaqarahDailyState _baqarahDailyState = const BaqarahDailyState(
    dateKey: '',
    completedSections: <int>{},
    totalCompletedCount: 0,
  );

  bool _isSavingManual = false;
  String _todayRangeKey = '';
  String _todayBoundaryLabel = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageController = TextEditingController(text: '1');
    QuranRepository.loadQuran();
    QuranRepository.loadPageMapping();
    _loadKhatmahState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshBaqarahDailyState();
    }
  }

  Future<void> _loadKhatmahState() async {
    final plan = await KhatmahPlannerService.loadPlan();
    final results = await Future.wait<dynamic>([
      KhatmahPlannerService.loadKhatmahPosition(
        fallbackStartPage: plan?.startPage ?? 1,
      ),
      KhatmahPlannerService.loadTodayPrayerChecks(),
      KhatmahPlannerService.loadDailyLog(),
      KhatmahPlannerService.loadCompletedKhatmahs(),
      KhatmahPlannerService.loadReminderSettings(),
      BaqarahDailyKhatmahService.loadState(),
    ]);
    if (!mounted) return;

    final pos = results[0] as KhatmahPosition;
    var checks = results[1] as Set<String>;
    final dailyLog = results[2] as KhatmahDailyLog;
    final history = results[3] as List<KhatmahCompletionRecord>;
    final reminder = results[4] as KhatmahReminderSettings;
    final baqarahState = results[5] as BaqarahDailyState;

    if (plan != null) {
      checks = await KhatmahPlannerService.syncPrayerChecksWithPage(
        pos.savedPage,
        plan,
      );
      if (!mounted) return;
      _resolveTodayRangeBoundary(plan);
    } else {
      _todayRangeKey = '';
      _todayBoundaryLabel = '';
    }

    final resolvedSurah = QuranData.surahs.firstWhere(
      (s) => s.number == pos.surahNumber,
      orElse: () => QuranData.surahs.first,
    );
    final pageStr = pos.savedPage.toString();
    if (_pageController.text != pageStr) {
      _pageController.text = pageStr;
    }

    setState(() {
      _plan = plan;
      _position = pos;
      _selectedSurah = resolvedSurah;
      _selectedManualJuz = QuranPageMapping.getJuzForPage(pos.savedPage);
      _selectedManualHizb = QuranPageMapping.getHizbForPage(pos.savedPage);
      _todayPrayerChecks = checks;
      _dailyLog = dailyLog;
      _completedKhatmahs = history;
      _reminderSettings = reminder;
      _baqarahDailyState = baqarahState;
    });
  }

  Future<void> _refreshBaqarahDailyState() async {
    final nextState = await BaqarahDailyKhatmahService.loadState();
    if (!mounted) return;
    setState(() => _baqarahDailyState = nextState);
  }

  Future<void> _toggleBaqarahSection(
    int sectionNumber,
    bool completed,
  ) async {
    final res = await BaqarahDailyKhatmahService.setSectionCompleted(
      sectionNumber,
      completed,
    );
    if (!mounted) return;
    setState(() => _baqarahDailyState = res.state);
    if (res.justCompletedKhatmah) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF16A34A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Text(
            'ما شاء الله! أتممت ختمة سورة البقرة في يوم واحد (الختمة رقم ${QuranTextFormatter.toArabicDigits(res.state.totalCompletedCount.toString())})',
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
  }

  Future<void> _setBaqarahBookmark(int sectionNumber, int? ayahNumber) async {
    final nextState = await BaqarahDailyKhatmahService.setSectionBookmark(
      sectionNumber,
      ayahNumber,
    );
    if (!mounted) return;
    setState(() => _baqarahDailyState = nextState);
  }

  Future<void> _openBaqarahSection(BaqarahSection section) async {
    await _refreshBaqarahDailyState();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BaqarahSectionReaderScreen(
          section: section,
          completedSections: _baqarahDailyState.completedSections,
          bookmarkedAyahs: _baqarahDailyState.bookmarkedAyahs,
          onSectionCompletedChanged: _toggleBaqarahSection,
          onBookmarkChanged: _setBaqarahBookmark,
        ),
      ),
    );
    if (mounted) {
      await _refreshBaqarahDailyState();
    }
  }

  Future<void> _playBaqarahSectionAudio(BaqarahSection section) async {
    HapticFeedback.selectionClick();
    final state = QuranAudioService.instance.currentState;
    if (state.isPlayingRange(2, section.startAyah, section.endAyah)) {
      await QuranAudioService.instance.togglePlayPause();
      return;
    }
    await QuranAudioService.instance.playRange(
      surahNumber: 2,
      startAyah: section.startAyah,
      endAyah: section.endAyah,
    );
  }

  Future<void> _resetBaqarahToday() async {
    HapticFeedback.selectionClick();
    await BaqarahDailyKhatmahService.resetTodayAttempt();
    await _refreshBaqarahDailyState();
  }

  Future<void> _resolveTodayRangeBoundary(KhatmahPlan plan) async {
    final range = plan.getTodayRange();
    if (range.isCompleted) return;
    final key = '${range.firstPage}-${range.lastPage}';
    if (_todayRangeKey == key && _todayBoundaryLabel.isNotEmpty) return;
    _todayRangeKey = key;

    try {
      final results = await Future.wait([
        QuranRepository.getPageContent(range.firstPage),
        QuranRepository.getPageContent(range.lastPage),
      ]);
      if (!mounted || _todayRangeKey != key) return;
      final startContent = results[0];
      final endContent = results[1];
      if (startContent.sections.isNotEmpty && endContent.sections.isNotEmpty) {
        final firstSec = startContent.sections.first;
        final lastSec = endContent.sections.last;
        final startAyahAr = QuranTextFormatter.toArabicDigits(
          firstSec.verseStart.toString(),
        );
        final endAyahAr = QuranTextFormatter.toArabicDigits(
          lastSec.verseEnd.toString(),
        );
        setState(() {
          _todayBoundaryLabel =
              'من ${firstSec.surahName} $startAyahAr إلى ${lastSec.surahName} $endAyahAr';
        });
      }
    } catch (_) {}
  }

  Future<void> _saveKhatmahPagePosition({
    required TasksViewModel vm,
    required int page,
    int? surahNumber,
    String? surahName,
    bool recordProgress = true,
  }) async {
    final clampedPage = page.clamp(1, 604);
    final updatedPos = await KhatmahPlannerService.saveKhatmahPosition(
      clampedPage,
      surahNumber: surahNumber,
      surahName: surahName,
      alsoUpdateLastRead: true,
      recordProgress: recordProgress,
    );
    if (!mounted) return;
    await _loadKhatmahState();
    if (!mounted) return;
    _checkAutoCompleteDailyWird(vm, updatedPos.savedPage);
    await vm.syncHomeWidgetsNow();
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: _gold.withValues(alpha: 0.5)),
        ),
        content: Row(
          children: [
            const Icon(Icons.bookmark_added_rounded,
                color: Colors.amberAccent, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'تم حفظ موضع الختمة: ص ${QuranTextFormatter.toArabicDigits(updatedPos.savedPage.toString())} • سورة ${updatedPos.surahName}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveManualPosition(TasksViewModel vm) async {
    if (_isSavingManual) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSavingManual = true);

    try {
      final int targetPage;
      int? surahNum;
      String? surahName;

      if (_manualMode == KhatmahManualMode.pageNumber) {
        final parsed =
            QuranTextFormatter.parseVerseNumber(_pageController.text) ?? 1;
        targetPage = parsed.clamp(1, 604);
      } else if (_manualMode == KhatmahManualMode.surahStart) {
        targetPage =
            (QuranPageMapping.surahStartPage[_selectedSurah.number] ?? 1)
                .clamp(1, 604);
        surahNum = _selectedSurah.number;
        surahName = _selectedSurah.name;
      } else {
        targetPage = _hizbStartPages[(_selectedManualHizb - 1).clamp(0, 59)];
      }

      if (surahNum == null) {
        final pageContent = await QuranRepository.getPageContent(targetPage);
        if (pageContent.sections.isNotEmpty) {
          surahNum = pageContent.sections.first.surahNumber;
          surahName = pageContent.sections.first.surahName;
        }
      }

      await _saveKhatmahPagePosition(
        vm: vm,
        page: targetPage,
        surahNumber: surahNum,
        surahName: surahName,
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingManual = false);
      }
    }
  }

  void _checkAutoCompleteDailyWird(TasksViewModel vm, int savedPage) {
    final plan = _plan;
    if (plan == null) return;
    final range = plan.getTodayRange();
    final slices = plan.getPrayerSlices();
    final allSlicesChecked = slices.isNotEmpty &&
        slices.every((s) => _todayPrayerChecks.contains(s.key));
    if ((!range.isCompleted && savedPage >= range.lastPage) ||
        allSlicesChecked) {
      vm.setQuranWirdCompleted(true);
    }
  }

  Future<void> _openKhatmahReader(int targetPage, TasksViewModel vm) async {
    final clampedPage = targetPage.clamp(1, 604);
    final range = QuranPageMapping.getPageRange(clampedPage);
    final surah = QuranData.surahs.firstWhere(
      (s) => s.number == range.startSurah,
      orElse: () => QuranData.surahs.first,
    );

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuranSurahReaderScreen(
          surah: surah,
          initialPage: clampedPage,
          khatmahMode: true,
        ),
      ),
    );
    if (!mounted) return;
    await _loadKhatmahState();
    if (!mounted) return;
    _checkAutoCompleteDailyWird(vm, _position.savedPage);
    await vm.syncHomeWidgetsNow();
  }

  Future<void> _syncReminderSchedule([KhatmahReminderSettings? settings]) async {
    try {
      await AppNotificationService().scheduleKhatmahDailyReminder(
        settings: settings,
      );
    } catch (_) {}
  }

  Future<void> _handleCompleteKhatmah(TasksViewModel vm) async {
    HapticFeedback.heavyImpact();
    final activePlan = _plan;
    final updatedRecords = await KhatmahPlannerService.completeKhatmah(
      startPage: activePlan?.startPage ?? 1,
      startDateMillis: activePlan?.startDateMillis,
    );
    if (!mounted) return;
    vm.setQuranWirdCompleted(true);
    await _syncReminderSchedule();
    if (!mounted) return;

    final latest = updatedRecords.first;
    setState(() {
      _completedKhatmahs = updatedRecords;
      _plan = null;
    });

    await showKhatmahCompletionDialog(
      context,
      khatmahNumber: latest.index,
      daysTaken: latest.totalDays,
      onStartNewKhatmah: () {
        _saveKhatmahPagePosition(
          vm: vm,
          page: 1,
          surahNumber: 1,
          surahName: QuranData.surahs.first.name,
          recordProgress: false,
        );
      },
    );
  }

  Future<void> _toggleReminder(bool enabled) async {
    final next = _reminderSettings.copyWith(enabled: enabled);
    await KhatmahPlannerService.saveReminderSettings(next);
    await _syncReminderSchedule(next);
    if (!mounted) return;
    setState(() {
      _reminderSettings = next;
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          enabled
              ? 'تم تفعيل تذكير ورد الختمة اليومي ✓'
              : 'تم إيقاف تذكير ورد الختمة',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _reminderSettings.hour,
        minute: _reminderSettings.minute,
      ),
    );
    if (picked == null || !mounted) return;
    final next = _reminderSettings.copyWith(
      enabled: true,
      hour: picked.hour,
      minute: picked.minute,
    );
    await KhatmahPlannerService.saveReminderSettings(next);
    await _syncReminderSchedule(next);
    if (!mounted) return;
    setState(() {
      _reminderSettings = next;
    });
  }

  void _showRebalanceDialog(int savedPage, KhatmahPlan plan) {
    final preview = plan.previewRebalance(savedPage);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final remPagesAr =
        QuranTextFormatter.toArabicDigits(preview.remainingPages.toString());
    final remDaysAr =
        QuranTextFormatter.toArabicDigits(preview.remainingDays.toString());
    final fitDailyAr = QuranTextFormatter.toArabicDigits(
      preview.fitRemainingDaysDaily.toString(),
    );
    final extendDaysAr = QuranTextFormatter.toArabicDigits(
      preview.extendDurationDays.toString(),
    );
    final extendDailyAr = QuranTextFormatter.toArabicDigits(
      preview.extendDailyPages.toString(),
    );

    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: isDark ? const Color(0xFF162130) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Row(
            children: [
              Icon(Icons.auto_fix_high_rounded, color: _gold),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'إعادة جدولة الختمة بذكاء',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    fontSize: 16.5,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'المتبقي لك $remPagesAr صفحة من موضعك المحفوظ (ص ${QuranTextFormatter.toArabicDigits(savedPage.toString())}). اختر طريقة التوزيع الأنسب:',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                  color: isDark ? Colors.white70 : Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 14),
              _buildRebalanceOptionCard(
                isDark: isDark,
                recommended: !preview.shouldSuggestExtension,
                title: 'على الأيام المتبقية ($remDaysAr يوماً)',
                subtitle: 'الورد الجديد: $fitDailyAr صفحة يومياً',
                icon: Icons.event_available_rounded,
                onTap: () async {
                  Navigator.pop(ctx);
                  await KhatmahPlannerService.rebalancePlan(
                    savedPage,
                    extendDuration: false,
                  );
                  await _syncReminderSchedule();
                  await _loadKhatmahState();
                },
              ),
              const SizedBox(height: 10),
              _buildRebalanceOptionCard(
                isDark: isDark,
                recommended: preview.shouldSuggestExtension,
                title: 'تمديد المدة بنفس وتيرتك ($extendDaysAr يوماً)',
                subtitle: 'ورد مريح: $extendDailyAr صفحة يومياً',
                icon: Icons.more_time_rounded,
                onTap: () async {
                  Navigator.pop(ctx);
                  await KhatmahPlannerService.rebalancePlan(
                    savedPage,
                    extendDuration: true,
                  );
                  await _syncReminderSchedule();
                  await _loadKhatmahState();
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'إلغاء',
                style: TextStyle(fontFamily: 'Cairo'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRebalanceOptionCard({
    required bool isDark,
    required bool recommended,
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: recommended
              ? _emerald.withValues(alpha: isDark ? 0.22 : 0.1)
              : (isDark ? const Color(0xFF1E2B3C) : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: recommended
                ? _emerald
                : (isDark ? Colors.white12 : Colors.grey.shade300),
            width: recommended ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: recommended ? _gold : _emerald, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (recommended) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: _gold.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'موصى به',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.amberAccent
                                  : const Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      color: isDark ? Colors.white70 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSurahPickerSheet(bool isDark) {
    final searchCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final query = searchCtrl.text.trim();
            final filtered = QuranData.surahs.where((s) {
              if (query.isEmpty) return true;
              return s.name.contains(query) ||
                  s.englishName.toLowerCase().contains(query.toLowerCase()) ||
                  s.number.toString() == query;
            }).toList();

            return Directionality(
              textDirection: TextDirection.rtl,
              child: Container(
                height: MediaQuery.of(ctx).size.height * 0.72,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF131D2B) : Colors.white,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(26)),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Row(
                        children: [
                          Icon(Icons.menu_book_rounded, color: _emerald),
                          const SizedBox(width: 8),
                          const Text(
                            'اختر السورة',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        controller: searchCtrl,
                        onChanged: (_) => setSheetState(() {}),
                        decoration: InputDecoration(
                          hintText: 'ابحث باسم السورة أو رقمها...',
                          hintStyle: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                          ),
                          prefixIcon:
                              Icon(Icons.search_rounded, color: _emerald),
                          filled: true,
                          fillColor: isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFF1F5F9),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 6),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (_, index) {
                          final surah = filtered[index];
                          final isSelected =
                              surah.number == _selectedSurah.number;
                          final startP =
                              QuranPageMapping.surahStartPage[surah.number] ??
                                  1;
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              setState(() {
                                _selectedSurah = surah;
                              });
                              Navigator.pop(ctx);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? _emerald.withValues(alpha: 0.14)
                                    : (isDark
                                        ? const Color(0xFF1B2738)
                                        : const Color(0xFFF8FAFC)),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? _emerald
                                      : Colors.transparent,
                                  width: 1.4,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? _emerald
                                          : _emerald.withValues(alpha: 0.12),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text(
                                        QuranTextFormatter.toArabicDigits(
                                            surah.number.toString()),
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: isSelected
                                              ? Colors.white
                                              : _emerald,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'سورة ${surah.name}',
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          'تبدأ من صفحة ${QuranTextFormatter.toArabicDigits(startP.toString())}',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 11.5,
                                            color: isDark
                                                ? Colors.white54
                                                : Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(Icons.check_circle_rounded,
                                        color: _emerald),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() => searchCtrl.dispose());
  }

  void _showPlannerDialog(int currentSavedPage) {
    final messenger = ScaffoldMessenger.of(context);
    showKhatmahPlannerSheet(
      context,
      emerald: _emerald,
      emeraldDark: _emeraldDark,
      gold: _gold,
      existingPlan: _plan,
      currentSavedPage: currentSavedPage,
      onSavePlan: (days, startPage) async {
        await KhatmahPlannerService.savePlan(days, startPage: startPage);
        await _syncReminderSchedule();
        await _loadKhatmahState();
        if (!mounted) return;
        await Provider.of<TasksViewModel>(context, listen: false)
            .syncHomeWidgetsNow();
        if (!mounted) return;
        messenger.showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'تم اعتماد خطة الختمة الذكية بنجاح',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      },
      onClearPlan: () async {
        await KhatmahPlannerService.clearPlan();
        await _syncReminderSchedule();
        await _loadKhatmahState();
        if (!mounted) return;
        await Provider.of<TasksViewModel>(context, listen: false)
            .syncHomeWidgetsNow();
        if (!mounted) return;
        messenger.showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'تم إيقاف خطة الختمة',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
      },
    );
  }

  Future<void> _activateQuickPlan(int days) async {
    final messenger = ScaffoldMessenger.of(context);
    final vm = Provider.of<TasksViewModel>(context, listen: false);
    await KhatmahPlannerService.savePlan(days, startPage: 1);
    await _syncReminderSchedule();
    await _loadKhatmahState();
    await vm.syncHomeWidgetsNow();
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'تم تفعيل خطة ${QuranTextFormatter.toArabicDigits(days.toString())} يوماً بنجاح',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgGradient = isDark
        ? const [Color(0xFF0B131E), Color(0xFF132030)]
        : const [Color(0xFFF3F8F6), Color(0xFFE7F2EE)];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Consumer<TasksViewModel>(
        builder: (context, tasksVm, _) {
          final savedPage = _position.savedPage;
          final savedJuz = QuranPageMapping.getJuzForPage(savedPage);
          final progressRatio = (savedPage / 604.0).clamp(0.0, 1.0);
          final progressPercent = (progressRatio * 100).toStringAsFixed(1);
          final remainingPages = (604 - savedPage).clamp(0, 604);

          return Scaffold(
            resizeToAvoidBottomInset: true,
            backgroundColor:
                isDark ? const Color(0xFF0B131E) : const Color(0xFFF3F8F6),
            appBar: AppBar(
              elevation: 0,
              centerTitle: true,
              backgroundColor:
                  isDark ? const Color(0xFF0B131E) : _emerald,
              foregroundColor: Colors.white,
              systemOverlayStyle: SystemUiOverlayStyle.light,
              title: const Text(
                'متابع ومخطط الختمة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.emoji_events_rounded),
                  tooltip: 'سجل الختمات ودعاء الختم',
                  onPressed: () => showKhatmahArchiveSheet(
                    context,
                    records: _completedKhatmahs,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.menu_book_rounded),
                  tooltip: 'فهرس المصحف الشريف',
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const QuranIndexScreen(),
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.tune_rounded),
                  tooltip: 'المنظم الذكي للختمة',
                  onPressed: () => _showPlannerDialog(savedPage),
                ),
              ],
            ),
            body: Container(
              width: double.infinity,
              height: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: bgGradient,
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 34).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildHeroPositionCard(
                                  context: context,
                                  isDark: isDark,
                                  vm: tasksVm,
                                  savedPage: savedPage,
                                  savedJuz: savedJuz,
                                  progressRatio: progressRatio,
                                  progressPercent: progressPercent,
                                  remainingPages: remainingPages,
                                ),
                                const SizedBox(height: 12),
                                _buildQuickKpiStrip(isDark: isDark),
                                const SizedBox(height: 14),
                                _buildSegmentedTabBar(isDark: isDark),
                                const SizedBox(height: 14),
                                if (_selectedTabIndex == 0)
                                  KhatmahPlanTab(
                                    isDark: isDark,
                                    emerald: _emerald,
                                    emeraldDark: _emeraldDark,
                                    gold: _gold,
                                    plan: _plan,
                                    currentPage: savedPage,
                                    todayBoundaryLabel: _todayBoundaryLabel,
                                    todayPrayerChecks: _todayPrayerChecks,
                                    reminderSettings: _reminderSettings,
                                    onOpenPlanner: () =>
                                        _showPlannerDialog(savedPage),
                                    onOpenRebalance: () {
                                      if (_plan != null) {
                                        _showRebalanceDialog(
                                            savedPage, _plan!);
                                      }
                                    },
                                    onTogglePrayerSlice:
                                        (key, val, slices) async {
                                      final next = await KhatmahPlannerService
                                          .setPrayerCheck(
                                        key,
                                        val,
                                      );
                                      if (!mounted) return;
                                      setState(() {
                                        _todayPrayerChecks = next;
                                      });
                                      final allDone = slices
                                          .every((s) => next.contains(s.key));
                                      tasksVm.setQuranWirdCompleted(allDone);
                                    },
                                    onOpenTodayWird: (targetPage) =>
                                        _openKhatmahReader(targetPage, tasksVm),
                                    onToggleReminder: _toggleReminder,
                                    onPickReminderTime: _pickReminderTime,
                                    onQuickStartPlan: _activateQuickPlan,
                                    onJumpToManualTab: () =>
                                        setState(() => _selectedTabIndex = 1),
                                    onOpenArchive: () => showKhatmahArchiveSheet(
                                      context,
                                      records: _completedKhatmahs,
                                    ),
                                    onOpenDua: () =>
                                        showKhatmahCompletionDialog(
                                      context,
                                      khatmahNumber: _completedKhatmahs.length,
                                      daysTaken: 0,
                                      isDuaOnlyView: true,
                                    ),
                                  )
                                else if (_selectedTabIndex == 1)
                                  KhatmahManualJuzTab(
                                    isDark: isDark,
                                    emerald: _emerald,
                                    gold: _gold,
                                    manualMode: _manualMode,
                                    selectedSurah: _selectedSurah,
                                    pageController: _pageController,
                                    selectedManualJuz: _selectedManualJuz,
                                    selectedManualHizb: _selectedManualHizb,
                                    currentJuz: savedJuz,
                                    currentPage: savedPage,
                                    isSavingManual: _isSavingManual,
                                    juzStartPages: _juzStartPages,
                                    hizbStartPages: _hizbStartPages,
                                    onModeChanged: (mode) =>
                                        setState(() => _manualMode = mode),
                                    onPickSurah: () =>
                                        _showSurahPickerSheet(isDark),
                                    onPageStep: (val) => setState(
                                      () => _pageController.text =
                                          val.toString(),
                                    ),
                                    onPageTextChanged: () => setState(() {}),
                                    onJuzChanged: (val) => setState(() {
                                      _selectedManualJuz = val;
                                      _selectedManualHizb = (val - 1) * 2 + 1;
                                    }),
                                    onHizbChanged: (val) => setState(() {
                                      _selectedManualHizb = val;
                                      _selectedManualJuz =
                                          ((val - 1) ~/ 2) + 1;
                                    }),
                                    onSaveManual: () =>
                                        _saveManualPosition(tasksVm),
                                    onOpenJuzStartPage: (startPage) =>
                                        _openKhatmahReader(startPage, tasksVm),
                                  )
                                else if (_selectedTabIndex == 2)
                                  KhatmahActivityTab(
                                    isDark: isDark,
                                    emerald: _emerald,
                                    gold: _gold,
                                    dailyLog: _dailyLog,
                                    completedKhatmahs: _completedKhatmahs,
                                    onOpenArchive: () =>
                                        showKhatmahArchiveSheet(
                                      context,
                                      records: _completedKhatmahs,
                                    ),
                                    onOpenDua: () =>
                                        showKhatmahCompletionDialog(
                                      context,
                                      khatmahNumber: _completedKhatmahs.length,
                                      daysTaken: 0,
                                      isDuaOnlyView: true,
                                    ),
                                  )
                                else
                                  KhatmahBaqarahTab(
                                    isDark: isDark,
                                    emerald: _emerald,
                                    emeraldDark: _emeraldDark,
                                    gold: _gold,
                                    dailyState: _baqarahDailyState,
                                    onOpenSection: _openBaqarahSection,
                                    onToggleSection: _toggleBaqarahSection,
                                    onPlaySectionAudio:
                                        _playBaqarahSectionAudio,
                                    onPickReciter: () =>
                                        showQuranReciterPickerSheet(
                                      context,
                                      isDark: isDark,
                                    ),
                                    onResetToday: _resetBaqarahToday,
                                  ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: _buildInspirationFooter(isDark: isDark),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildQuickKpiStrip({required bool isDark}) {
    final streakAr =
        QuranTextFormatter.toArabicDigits(_dailyLog.currentStreak.toString());
    final todayAr =
        QuranTextFormatter.toArabicDigits(_dailyLog.todayPages.toString());
    final countAr = QuranTextFormatter.toArabicDigits(
      _completedKhatmahs.length.toString(),
    );

    return Row(
      children: [
        Expanded(
          child: _buildKpiTile(
            isDark: isDark,
            icon: Icons.local_fire_department_rounded,
            iconColor: Colors.orange,
            label: 'الاستمرارية',
            value: '$streakAr يوم',
            onTap: () => setState(() => _selectedTabIndex = 2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildKpiTile(
            isDark: isDark,
            icon: Icons.auto_stories_rounded,
            iconColor: _emerald,
            label: 'قراءة اليوم',
            value: '$todayAr صفحة',
            onTap: () => setState(() => _selectedTabIndex = 2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildKpiTile(
            isDark: isDark,
            icon: Icons.emoji_events_rounded,
            iconColor: _gold,
            label: 'الختمات',
            value: '$countAr ختمة',
            onTap: () => showKhatmahArchiveSheet(
              context,
              records: _completedKhatmahs,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildKpiTile({
    required bool isDark,
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF172231) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : _emerald.withValues(alpha: 0.14),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: iconColor),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 10,
                      color: isDark ? Colors.white54 : Colors.grey.shade600,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentedTabBar({required bool isDark}) {
    const tabs = <({String label, IconData icon})>[
      (label: 'الخطة', icon: Icons.today_rounded),
      (label: 'الأجزاء', icon: Icons.grid_view_rounded),
      (label: 'النشاط', icon: Icons.bar_chart_rounded),
      (label: 'ختمة البقرة', icon: Icons.auto_stories_rounded),
    ];

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : _emerald.withValues(alpha: 0.14),
        ),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final selected = _selectedTabIndex == i;
          final tab = tabs[i];
          return Expanded(
            child: InkWell(
              onTap: () {
                if (_selectedTabIndex == i) return;
                HapticFeedback.selectionClick();
                setState(() => _selectedTabIndex = i);
                if (i == 3) {
                  _refreshBaqarahDailyState();
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                decoration: BoxDecoration(
                  color: selected ? _emerald : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        tab.icon,
                        size: 15,
                        color: selected
                            ? Colors.white
                            : (isDark ? Colors.white60 : Colors.grey.shade700),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        tab.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: selected
                              ? Colors.white
                              : (isDark
                                  ? Colors.white70
                                  : Colors.grey.shade700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildHeroPositionCard({
    required BuildContext context,
    required bool isDark,
    required TasksViewModel vm,
    required int savedPage,
    required int savedJuz,
    required double progressRatio,
    required String progressPercent,
    required int remainingPages,
  }) {
    final arabicSavedPage =
        QuranTextFormatter.toArabicDigits(savedPage.toString());
    final arabicJuz = QuranTextFormatter.toArabicDigits(savedJuz.toString());
    final arabicPercent = QuranTextFormatter.toArabicDigits(progressPercent);
    final arabicRemaining =
        QuranTextFormatter.toArabicDigits(remainingPages.toString());
    final arabicLastBrowse = QuranTextFormatter.toArabicDigits(
      _position.lastReadPage.toString(),
    );
    final hasBrowseAhead = _position.hasUncommittedBrowse;

    final plan = _plan;
    final planPercent = plan != null && plan.startPage > 1
        ? QuranTextFormatter.toArabicDigits(
            (plan.planProgressRatio(savedPage) * 100).toStringAsFixed(0),
          )
        : null;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0E2926), Color(0xFF132234)]
              : [_emerald, _emeraldDark],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.45 : 0.6),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : _emerald).withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _gold.withValues(alpha: 0.5)),
                  ),
                  child: const Icon(
                    Icons.bookmark_rounded,
                    color: Colors.amberAccent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'موقفك المحفوظ في الختمة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'منفصل تماماً عن القرآن الرئيسي • المتابعة بالصفحة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _gold.withValues(alpha: 0.65)),
                  ),
                  child: Text(
                    '$arabicPercent٪',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.amberAccent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: Row(
                children: [
                  _buildHeroStatItem('الصفحة المحفوظة', 'ص $arabicSavedPage',
                      flex: 3),
                  _buildStatDivider(),
                  _buildHeroStatItem('السورة', _position.surahName, flex: 3),
                  _buildStatDivider(),
                  _buildHeroStatItem('الجزء', arabicJuz, flex: 2),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: progressRatio,
                minHeight: 7,
                backgroundColor: Colors.white.withValues(alpha: 0.16),
                valueColor:
                    const AlwaysStoppedAnimation<Color>(Color(0xFFFBBF24)),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'صفحة $arabicSavedPage من ٦٠٤',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                Text(
                  remainingPages == 0
                      ? 'أتممت قراءة المصحف بحمد الله'
                      : 'متبقي $arabicRemaining صفحة${planPercent != null ? ' • خطتك $planPercent٪' : ''}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.amberAccent,
                  ),
                ),
              ],
            ),
            if (hasBrowseAhead) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: _gold.withValues(alpha: 0.45)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.menu_book_rounded,
                        size: 17, color: Colors.amberAccent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'آخر تصفح لك: ص $arabicLastBrowse (موضع الختمة ما زال محفوظاً عند ص $arabicSavedPage)',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: 0.92),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () =>
                        _openKhatmahReader(_position.lastReadPage, vm),
                    icon: const Icon(Icons.menu_book_rounded, size: 20),
                    label: Text(
                      hasBrowseAhead
                          ? 'متابعة التصفح (ص $arabicLastBrowse)'
                          : 'متابعة القراءة (ص $arabicSavedPage)',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: const Color(0xFF0F172A),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                if (hasBrowseAhead) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => _openKhatmahReader(savedPage, vm),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      'المحفوظ ص $arabicSavedPage',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
                if (savedPage >= 590) ...[
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _handleCompleteKhatmah(vm),
                    icon: const Icon(Icons.workspace_premium_rounded,
                        size: 19),
                    label: const Text(
                      'أتممت الختمة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroStatItem(String label, String value, {int flex = 1}) {
    return Expanded(
      flex: flex,
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 10.5,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatDivider() {
    return Container(
      width: 1,
      height: 26,
      color: Colors.white.withValues(alpha: 0.16),
    );
  }

  Widget _buildInspirationFooter({required bool isDark}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: (isDark ? const Color(0xFF172231) : Colors.white)
            .withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.25 : 0.3),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.auto_awesome_rounded, size: 15, color: _gold),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '﴿ وَرَتِّلِ الْقُرْآنَ تَرْتِيلًا ﴾ • المداومة على القليل خير من الكثير المنقطع',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.grey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
