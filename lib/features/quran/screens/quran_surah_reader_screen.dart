import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/islamic_card_generator_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';
import 'package:religious_tasks_app/features/quran/data/quran_repository.dart';
import 'package:religious_tasks_app/features/quran/data/qcf_mushaf_repository.dart';
import 'package:religious_tasks_app/features/quran/models/quran_reciter.dart';
import 'package:religious_tasks_app/features/quran/services/khatmah_planner_service.dart';
import 'package:religious_tasks_app/features/quran/services/quran_audio_service.dart';
import 'package:religious_tasks_app/features/quran/theme/mushaf_reader_theme.dart';
import 'package:religious_tasks_app/features/quran/widgets/ayah_tafsir_sheet.dart';
import 'package:religious_tasks_app/features/quran/widgets/mushaf_marks_guide_sheet.dart';
import 'package:religious_tasks_app/features/quran/widgets/mushaf_page_side_indicator.dart';
import 'package:religious_tasks_app/features/quran/widgets/mushaf_paged_reader.dart';
import 'package:religious_tasks_app/features/quran/widgets/quran_audio_mini_player.dart';
import 'package:religious_tasks_app/features/tasks/providers/tasks_view_model.dart';

class QuranSurahReaderScreen extends StatefulWidget {
  final SurahInfo surah;
  final int? initialPage;
  final int? initialHighlightStartAyah;
  final int? initialHighlightEndAyah;
  final bool singleSurahOnly;
  final bool khatmahMode;
  final bool isCompleted;
  final VoidCallback? onMarkCompleted;

  const QuranSurahReaderScreen({
    super.key,
    required this.surah,
    this.initialPage,
    this.initialHighlightStartAyah,
    this.initialHighlightEndAyah,
    this.singleSurahOnly = false,
    this.khatmahMode = false,
    this.isCompleted = false,
    this.onMarkCompleted,
  });

  @override
  State<QuranSurahReaderScreen> createState() => _QuranSurahReaderScreenState();
}

class _QuranSurahReaderScreenState extends State<QuranSurahReaderScreen> {
  static final Map<int, SurahInfo> _surahByNumber = <int, SurahInfo>{
    for (final s in QuranData.surahs) s.number: s,
  };

  late int _currentPage;
  late PageController _pageController;
  late List<int> _surahPages;
  late bool _isCompleted;

  bool _showControls = false;
  final ValueNotifier<bool> _showControlsNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> _currentPageNotifier = ValueNotifier<int>(1);
  final ValueNotifier<String> _currentSurahNameNotifier =
      ValueNotifier<String>("");
  Timer? _saveLastReadDebounce;
  int? _pendingLastReadPage;
  int? _pendingLastReadSurahNum;
  String? _pendingLastReadSurahName;

  int? _savedPageBookmark;
  String? _savedPageSurahName;
  int? _savedPageSurahNumber;

  int? _savedVerseBookmarkPage;
  String? _savedVerseBookmarkVerse;
  String? _savedVerseBookmarkSurahName;
  int? _savedVerseBookmarkSurahNumber;

  int? _selectedPage;
  int? _selectedSurahNumber;
  int? _selectedAyahNumber;

  String? _inspectingVerse;
  int? _inspectingPage;
  int? _inspectingSurahNumber;

  int? _tempHighlightPage;
  Set<String> _tempHighlightKeys = const <String>{};
  Timer? _tempHighlightTimer;

  String _currentSurahName = "";
  KhatmahPlan? _khatmahPlan;
  bool _showKhatmahTargetBanner = false;
  bool _khatmahBannerDismissedForToday = false;

  final QuranAudioService _audioService = QuranAudioService.instance;
  String? _lastAutoScrolledVerseKey;

  int? get _onlySurahFilter =>
      widget.singleSurahOnly ? widget.surah.number : null;

  @override
  void initState() {
    super.initState();
    final prefs = StorageService.instance.prefs;
    final savedPage = prefs.getInt('quran_global_bookmark_page');
    final savedSurahNum = prefs.getInt('quran_global_bookmark_surah_number');
    _isCompleted = widget.isCompleted;

    if (widget.singleSurahOnly) {
      _currentPage = (widget.initialPage ??
              QuranPageMapping.surahStartPage[widget.surah.number] ??
              1)
          .clamp(1, 604);
      _surahPages = [_currentPage];
      _pageController = PageController(initialPage: 0);
      _loadSingleSurahPages();
    } else {
      if (widget.initialPage != null) {
        _currentPage = widget.initialPage!.clamp(1, 604);
      } else if (savedPage != null && savedSurahNum == widget.surah.number) {
        _currentPage = savedPage.clamp(1, 604);
      } else {
        _currentPage =
            QuranPageMapping.surahStartPage[widget.surah.number] ?? 1;
      }
      _surahPages = const [];
      _pageController = PageController(initialPage: _currentPage - 1);
      QcfMushafRepository.prefetchAdjacentPages(_currentPage);
    }

    _currentSurahName = widget.surah.name;
    if (!widget.singleSurahOnly) {
      final range = QuranPageMapping.getPageRange(_currentPage);
      final meta = QuranData.surahs.firstWhere(
        (s) => s.number == range.startSurah,
        orElse: () => widget.surah,
      );
      _currentSurahName = meta.name;
      if (!widget.khatmahMode) {
        final prefs = StorageService.instance.prefs;
        prefs.setInt('last_read_page_number', _currentPage);
        prefs.setInt('last_read_surah_number', meta.number);
        prefs.setString('last_read_surah_name', meta.name);
      }
    }
    _currentPageNotifier.value = _currentPage;
    _currentSurahNameNotifier.value = _currentSurahName;
    _initTemporaryDuaHighlight();
    _loadGlobalBookmark();
    if (widget.khatmahMode) {
      _loadKhatmahPlan();
    }
    _audioService.stateNotifier.addListener(_onAudioStateChanged);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  Future<void> _loadSingleSurahPages() async {
    final pages = await QuranRepository.getSurahPages(widget.surah.number);
    if (!mounted || pages.isEmpty) return;
    final initialIndex = pages.indexOf(_currentPage);
    setState(() {
      _surahPages = pages;
      if (initialIndex == -1) {
        _currentPage = pages.first;
      }
    });
    _currentPageNotifier.value = _currentPage;
    if (initialIndex > 0 && _pageController.hasClients) {
      _pageController.jumpToPage(initialIndex);
    }
    QcfMushafRepository.prefetchAdjacentPages(
      _currentPage,
      onlySurahNumber: widget.surah.number,
      allowedPages: _surahPages,
    );
  }

  void _initTemporaryDuaHighlight() {
    final start = widget.initialHighlightStartAyah;
    if (start == null || start <= 0) return;
    final rawEnd = widget.initialHighlightEndAyah ?? start;
    final end = rawEnd < start ? start : rawEnd;
    final keys = <String>{
      for (int a = start; a <= end; a++) '${widget.surah.number}:$a',
    };
    _tempHighlightPage = _currentPage;
    _tempHighlightKeys = keys;
    _tempHighlightTimer?.cancel();
    _tempHighlightTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      _clearTemporaryDuaHighlight();
    });
  }

  void _clearTemporaryDuaHighlight({bool notify = true}) {
    _tempHighlightTimer?.cancel();
    _tempHighlightTimer = null;
    if (_tempHighlightKeys.isEmpty && _tempHighlightPage == null) return;
    if (notify && mounted) {
      setState(() {
        _tempHighlightPage = null;
        _tempHighlightKeys = const <String>{};
      });
    } else {
      _tempHighlightPage = null;
      _tempHighlightKeys = const <String>{};
    }
  }

  @override
  void dispose() {
    _tempHighlightTimer?.cancel();
    _audioService.stateNotifier.removeListener(_onAudioStateChanged);
    unawaited(_audioService.stop());
    _saveLastReadDebounce?.cancel();
    if (_pendingLastReadPage != null && !widget.singleSurahOnly) {
      if (widget.khatmahMode) {
        KhatmahPlannerService.saveKhatmahLastReadPage(_pendingLastReadPage!);
      } else {
        final prefs = StorageService.instance.prefs;
        prefs.setInt('last_read_page_number', _pendingLastReadPage!);
        if (_pendingLastReadSurahNum != null) {
          prefs.setInt('last_read_surah_number', _pendingLastReadSurahNum!);
        }
        if (_pendingLastReadSurahName != null) {
          prefs.setString('last_read_surah_name', _pendingLastReadSurahName!);
        }
      }
    }
    _showControlsNotifier.dispose();
    _currentPageNotifier.dispose();
    _currentSurahNameNotifier.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _onAudioStateChanged() async {
    final state = _audioService.currentState;
    if (!state.isActive ||
        state.surahNumber == null ||
        state.ayahNumber == null) {
      _lastAutoScrolledVerseKey = null;
      return;
    }
    if (state.status != QuranPlaybackStatus.loading &&
        state.status != QuranPlaybackStatus.playing) {
      return;
    }
    final key = state.verseKey;
    if (key == null || key == _lastAutoScrolledVerseKey) return;
    _lastAutoScrolledVerseKey = key;

    final targetPage = await QuranRepository.getPageForAyah(
      state.surahNumber!,
      state.ayahNumber!,
    );
    if (!mounted || _audioService.currentState.verseKey != key) return;
    if (targetPage != _currentPage) {
      if (!widget.singleSurahOnly || _surahPages.contains(targetPage)) {
        _jumpToPage(targetPage);
      }
    }
  }

  Future<void> _playCurrentPageFromStart() async {
    if (_audioService.currentState.isActive) {
      await _audioService.togglePlayPause();
      return;
    }
    final isDark =
        Provider.of<ThemeProvider>(context, listen: false).isQuranDark(context);
    final chosen = await showQuranPlaybackOptionsSheet(
      context,
      isDark: isDark,
      pageNumber: _currentPage,
      isLiveUpdate: false,
      allowSingleAyahMode: false,
    );
    if (chosen == null || !mounted) return;

    final pageData = QcfMushafRepository.getCachedPage(
          _currentPage,
          onlySurahNumber: _onlySurahFilter,
        ) ??
        await QcfMushafRepository.loadPage(
          _currentPage,
          onlySurahNumber: _onlySurahFilter,
        );
    int? startSurah;
    int? startAyah;
    for (final line in pageData.lines) {
      if (line.type == 'text' && line.words.isNotEmpty) {
        startSurah = line.words.first.surahNumber;
        startAyah = line.words.first.ayahNumber;
        break;
      }
    }
    startSurah ??= widget.singleSurahOnly
        ? widget.surah.number
        : QuranPageMapping.getPageRange(_currentPage).startSurah;
    startAyah ??= 1;

    await _audioService.playVerse(
      surahNumber: startSurah,
      ayahNumber: startAyah,
      continuous: chosen.scope != QuranPlaybackScope.singleAyah,
      scope: chosen.scope,
      singleSurahOnly: widget.singleSurahOnly,
      ayahRepeatTarget: chosen.ayahRepeat,
      pageRepeatTarget: chosen.pageRepeat,
      loopPageNumber:
          chosen.scope == QuranPlaybackScope.pageLoop ? _currentPage : null,
    );
  }

  bool _pageContainsVerse(QcfMushafPageData pageData, String verseKey) {
    for (final line in pageData.lines) {
      for (final word in line.words) {
        if (word.verseKey == verseKey) return true;
      }
    }
    return false;
  }

  void _toggleControls() {
    final next = !_showControls;
    _showControls = next;
    _showControlsNotifier.value = next;
    SystemChrome.setEnabledSystemUIMode(
      next ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    );
  }

  void _loadGlobalBookmark() {
    if (widget.khatmahMode) {
      KhatmahPlannerService.loadKhatmahPosition().then((pos) {
        if (!mounted) return;
        setState(() {
          _savedPageBookmark = pos.savedPage;
          _savedPageSurahName = pos.surahName;
          _savedPageSurahNumber = pos.surahNumber;
          _savedVerseBookmarkPage = null;
          _savedVerseBookmarkVerse = null;
          _savedVerseBookmarkSurahName = null;
          _savedVerseBookmarkSurahNumber = null;
        });
        _evaluateKhatmahTargetArrival(_currentPage);
      });
      return;
    }

    final prefs = StorageService.instance.prefs;
    int? pageBm = prefs.getInt('quran_page_bookmark_number');
    String? pageSurahName = prefs.getString('quran_page_bookmark_surah_name');
    int? pageSurahNum = prefs.getInt('quran_page_bookmark_surah_number');

    int? verseBmPage = prefs.getInt('quran_verse_bookmark_page');
    String? verseBmNum = prefs.getString('quran_verse_bookmark_verse');
    String? verseBmSurahName =
        prefs.getString('quran_verse_bookmark_surah_name');
    int? verseBmSurahNum = prefs.getInt('quran_verse_bookmark_surah_number');

    final legacyPage = prefs.getInt('quran_global_bookmark_page');
    final legacyVerse = prefs.getString('quran_global_bookmark_verse');
    final legacySurahName = prefs.getString('quran_global_bookmark_surah_name');
    final legacySurahNum = prefs.getInt('quran_global_bookmark_surah_number');
    final legacyType = prefs.getString('quran_global_bookmark_type') ??
        (legacyVerse != null && legacyVerse.isNotEmpty ? 'verse' : 'page');

    if (pageBm == null && legacyPage != null && legacyType == 'page') {
      pageBm = legacyPage;
      pageSurahName = legacySurahName;
      pageSurahNum = legacySurahNum;
    }
    if (verseBmNum == null && legacyVerse != null && legacyVerse.isNotEmpty) {
      verseBmPage = legacyPage;
      verseBmNum = legacyVerse;
      verseBmSurahName = legacySurahName;
      verseBmSurahNum = legacySurahNum;
    }

    setState(() {
      _savedPageBookmark = pageBm;
      _savedPageSurahName = pageSurahName;
      _savedPageSurahNumber = pageSurahNum;
      _savedVerseBookmarkPage = verseBmPage;
      _savedVerseBookmarkVerse = verseBmNum;
      _savedVerseBookmarkSurahName = verseBmSurahName;
      _savedVerseBookmarkSurahNumber = verseBmSurahNum;
    });
  }

  Future<void> _loadKhatmahPlan() async {
    final plan = await KhatmahPlannerService.loadPlan();
    if (!mounted) return;
    setState(() {
      _khatmahPlan = plan;
    });
    _evaluateKhatmahTargetArrival(_currentPage);
  }

  void _evaluateKhatmahTargetArrival(int page) {
    if (!widget.khatmahMode || _khatmahPlan == null) return;
    final todayRange = _khatmahPlan!.getTodayRange();
    if (todayRange.isCompleted) return;
    final targetEnd = todayRange.lastPage;
    final reachedTarget = page >= targetEnd || page >= 604;
    final alreadySavedTodayTarget =
        _savedPageBookmark != null && _savedPageBookmark! >= targetEnd;
    if (reachedTarget &&
        !_khatmahBannerDismissedForToday &&
        !alreadySavedTodayTarget &&
        !_showKhatmahTargetBanner) {
      HapticFeedback.lightImpact();
      setState(() {
        _showKhatmahTargetBanner = true;
      });
    }
  }

  String? _khatmahMilestoneLabelForPage(int page) {
    if (!widget.khatmahMode || _khatmahPlan == null) return null;
    final todayRange = _khatmahPlan!.getTodayRange();
    if (!todayRange.isCompleted && page == todayRange.lastPage) {
      return 'نهاية ورد اليوم';
    }
    final slices = _khatmahPlan!.getPrayerSlices();
    for (final slice in slices) {
      if (page == slice.endPage) {
        return 'نهاية ورد صلاة ${slice.label}';
      }
    }
    return null;
  }

  void _showStatusToast(String message,
      {IconData icon = Icons.bookmark_added_rounded}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        dismissDirection: DismissDirection.horizontal,
        elevation: 4,
        backgroundColor: const Color(0xFF0F172A),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: Colors.amber.withValues(alpha: 0.45),
            width: 1,
          ),
        ),
        content: Row(
          children: [
            Icon(icon, color: Colors.amberAccent, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.cairo(
                  fontSize: 12,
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

  Future<void> _toggleVerseSelection(
    int tappedPage,
    int surahNumber,
    int ayahNumber,
  ) async {
    final verseNum = ayahNumber.toString();
    _clearTemporaryDuaHighlight(notify: false);
    final isAlreadySelected = (_selectedPage == tappedPage &&
            _selectedSurahNumber == surahNumber &&
            _selectedAyahNumber == ayahNumber) ||
        (_savedVerseBookmarkPage == tappedPage &&
            _savedVerseBookmarkVerse == verseNum);

    if (isAlreadySelected) {
      setState(() {
        _selectedPage = null;
        _selectedSurahNumber = null;
        _selectedAyahNumber = null;
      });
      await _clearVerseBookmark();
      final arabicAyah = QuranTextFormatter.toArabicDigits(verseNum);
      _showStatusToast(
        "تم إلغاء تحديد وحفظ الآية ($arabicAyah)",
        icon: Icons.bookmark_remove_rounded,
      );
    } else {
      setState(() {
        _selectedPage = tappedPage;
        _selectedSurahNumber = surahNumber;
        _selectedAyahNumber = ayahNumber;
      });
      await _saveVerseBookmark(tappedPage, surahNumber, ayahNumber);
    }
  }

  Future<void> _savePageBookmark(int pageNumber) async {
    final cached = QcfMushafRepository.getCachedPage(
      pageNumber,
      onlySurahNumber: _onlySurahFilter,
    );
    final surahNum = cached?.surahNumber ??
        QuranPageMapping.getPageRange(pageNumber).startSurah;
    final surahName = cached?.surahName ??
        QuranData.surahs
            .firstWhere(
              (s) => s.number == surahNum,
              orElse: () => QuranData.surahs.first,
            )
            .name;

    setState(() {
      _savedPageBookmark = pageNumber;
      _savedPageSurahName = surahName;
      _savedPageSurahNumber = surahNum;
    });

    if (widget.khatmahMode) {
      await KhatmahPlannerService.saveKhatmahPosition(
        pageNumber,
        surahNumber: surahNum,
        surahName: surahName,
        alsoUpdateLastRead: true,
      );
      if (!mounted) return;
      final todayRange = _khatmahPlan?.getTodayRange();
      final reachedTodayGoal = todayRange != null &&
          !todayRange.isCompleted &&
          pageNumber >= todayRange.lastPage;
      if (reachedTodayGoal || pageNumber >= 604) {
        try {
          Provider.of<TasksViewModel>(context, listen: false)
              .setQuranWirdCompleted(true);
        } catch (_) {}
        setState(() {
          _showKhatmahTargetBanner = false;
          _khatmahBannerDismissedForToday = true;
        });
      }
      try {
        await Provider.of<TasksViewModel>(context, listen: false)
            .syncHomeWidgetsNow();
      } catch (_) {}
      _showStatusToast(
        reachedTodayGoal || pageNumber >= 604
            ? "ما شاء الله! تم حفظ ص (${QuranTextFormatter.toArabicDigits(pageNumber.toString())}) وإتمام ورد اليوم"
            : "تم حفظ موضع الختمة: ص (${QuranTextFormatter.toArabicDigits(pageNumber.toString())}) • سورة $surahName",
      );
      return;
    }

    final tasksVm = Provider.of<TasksViewModel>(context, listen: false);
    final prefs = StorageService.instance.prefs;
    await prefs.setInt('quran_page_bookmark_number', pageNumber);
    await prefs.setString('quran_page_bookmark_surah_name', surahName);
    await prefs.setInt('quran_page_bookmark_surah_number', surahNum);

    await prefs.remove('quran_global_bookmark_verse');
    await prefs.remove('quran_global_bookmark_snippet');
    await prefs.remove('quran_global_bookmark_full_text');
    await prefs.setInt('quran_global_bookmark_page', pageNumber);
    await prefs.setString('quran_global_bookmark_surah_name', surahName);
    await prefs.setInt('quran_global_bookmark_surah_number', surahNum);
    await prefs.setString('quran_global_bookmark_type', 'page');

    await tasksVm.updateQuranProgress(
      surahName,
      1,
      surahNumber: surahNum,
      page: pageNumber,
      verseText: '',
      hasBookmark: true,
    );

    _showStatusToast(
      "تم حفظ الصفحة الحالية: ص (${QuranTextFormatter.toArabicDigits(pageNumber.toString())}) • سورة $surahName",
    );
  }

  Future<void> _saveVerseBookmark(
    int tappedPage,
    int surahNumber,
    int ayahNumber,
  ) async {
    final verseNum = ayahNumber.toString();
    final surahName = QuranData.surahs
        .firstWhere(
          (s) => s.number == surahNumber,
          orElse: () => QuranData.surahs.first,
        )
        .name;

    final arabicNum = QuranTextFormatter.toArabicDigits(verseNum);
    final fullVerseText =
        await QuranRepository.getVerseText(surahNumber, ayahNumber) ?? '';
    final words = fullVerseText.split(RegExp(r'\s+'));
    final snippet =
        words.length <= 7 ? fullVerseText : '${words.take(7).join(' ')} ...';

    if (!mounted) return;
    final tasksVm = Provider.of<TasksViewModel>(context, listen: false);

    setState(() {
      _savedVerseBookmarkVerse = verseNum;
      _savedVerseBookmarkPage = tappedPage;
      _savedVerseBookmarkSurahName = surahName;
      _savedVerseBookmarkSurahNumber = surahNumber;
      _currentSurahName = surahName;
    });

    final prefs = StorageService.instance.prefs;
    await prefs.setInt('quran_verse_bookmark_page', tappedPage);
    await prefs.setString('quran_verse_bookmark_verse', verseNum);
    await prefs.setString('quran_verse_bookmark_surah_name', surahName);
    await prefs.setInt('quran_verse_bookmark_surah_number', surahNumber);

    await prefs.setString('quran_global_bookmark_verse', verseNum);
    await prefs.setInt('quran_global_bookmark_page', tappedPage);
    await prefs.setString('quran_global_bookmark_surah_name', surahName);
    await prefs.setInt('quran_global_bookmark_surah_number', surahNumber);
    await prefs.setString('quran_global_bookmark_snippet', snippet);
    await prefs.setString('quran_global_bookmark_full_text', fullVerseText);
    await prefs.setString('quran_global_bookmark_type', 'verse');

    await tasksVm.updateQuranProgress(
      surahName,
      ayahNumber,
      surahNumber: surahNumber,
      page: tappedPage,
      verseText: fullVerseText,
      hasBookmark: true,
    );

    _showStatusToast(
      "تم حفظ الآية المحددة: سورة $surahName • ص (${QuranTextFormatter.toArabicDigits(tappedPage.toString())}) • آية ($arabicNum)",
    );
  }

  Future<void> _clearPageBookmark() async {
    final tasksVm = Provider.of<TasksViewModel>(context, listen: false);
    setState(() {
      _savedPageBookmark = null;
      _savedPageSurahName = null;
      _savedPageSurahNumber = null;
    });
    final prefs = StorageService.instance.prefs;
    await prefs.remove('quran_page_bookmark_number');
    await prefs.remove('quran_page_bookmark_surah_name');
    await prefs.remove('quran_page_bookmark_surah_number');
    if (_savedVerseBookmarkPage != null && _savedVerseBookmarkVerse != null) {
      await prefs.setInt(
          'quran_global_bookmark_page', _savedVerseBookmarkPage!);
      await prefs.setString(
          'quran_global_bookmark_verse', _savedVerseBookmarkVerse!);
      if (_savedVerseBookmarkSurahName != null) {
        await prefs.setString(
            'quran_global_bookmark_surah_name', _savedVerseBookmarkSurahName!);
      }
      if (_savedVerseBookmarkSurahNumber != null) {
        await prefs.setInt('quran_global_bookmark_surah_number',
            _savedVerseBookmarkSurahNumber!);
      }
      await prefs.setString('quran_global_bookmark_type', 'verse');
    } else {
      await _clearLegacyGlobalBookmark(prefs, tasksVm);
    }
  }

  Future<void> _clearVerseBookmark() async {
    final tasksVm = Provider.of<TasksViewModel>(context, listen: false);
    setState(() {
      _savedVerseBookmarkPage = null;
      _savedVerseBookmarkVerse = null;
      _savedVerseBookmarkSurahName = null;
      _savedVerseBookmarkSurahNumber = null;
    });
    final prefs = StorageService.instance.prefs;
    await prefs.remove('quran_verse_bookmark_page');
    await prefs.remove('quran_verse_bookmark_verse');
    await prefs.remove('quran_verse_bookmark_surah_name');
    await prefs.remove('quran_verse_bookmark_surah_number');
    if (_savedPageBookmark != null) {
      await prefs.remove('quran_global_bookmark_verse');
      await prefs.remove('quran_global_bookmark_snippet');
      await prefs.remove('quran_global_bookmark_full_text');
      await prefs.setInt('quran_global_bookmark_page', _savedPageBookmark!);
      if (_savedPageSurahName != null) {
        await prefs.setString(
            'quran_global_bookmark_surah_name', _savedPageSurahName!);
      }
      if (_savedPageSurahNumber != null) {
        await prefs.setInt(
            'quran_global_bookmark_surah_number', _savedPageSurahNumber!);
      }
      await prefs.setString('quran_global_bookmark_type', 'page');
    } else {
      await _clearLegacyGlobalBookmark(prefs, tasksVm);
    }
  }

  Future<void> _clearLegacyGlobalBookmark(
    dynamic prefs,
    TasksViewModel tasksVm,
  ) async {
    await prefs.remove('quran_global_bookmark_verse');
    await prefs.remove('quran_global_bookmark_page');
    await prefs.remove('quran_global_bookmark_surah_name');
    await prefs.remove('quran_global_bookmark_surah_number');
    await prefs.remove('quran_global_bookmark_snippet');
    await prefs.remove('quran_global_bookmark_full_text');
    await prefs.remove('quran_global_bookmark_type');
    await tasksVm.clearQuranBookmark();
  }

  void _showBookmarkOptionsSheet(BuildContext context, bool isDark) {
    final hasSelectedVerse = _selectedPage == _currentPage &&
        _selectedSurahNumber != null &&
        _selectedAyahNumber != null;
    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtitleColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final disabledTitleColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark ? const Color(0xFF15202B) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
                Text(
                  widget.khatmahMode ? "حفظ موضع الختمة" : "حفظ موضع القراءة",
                  style: GoogleFonts.cairo(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 10),
                ListTile(
                  leading: const Icon(Icons.bookmark_add_rounded,
                      color: Colors.amber),
                  title: Text(
                    widget.khatmahMode
                        ? "حفظ هذه الصفحة لموضع الختمة"
                        : "حفظ الصفحة الحالية",
                    style: GoogleFonts.cairo(
                      fontWeight: FontWeight.bold,
                      color: titleColor,
                    ),
                  ),
                  subtitle: Text(
                    "صفحة ${QuranTextFormatter.toArabicDigits(_currentPage.toString())}",
                    style: GoogleFonts.cairo(
                      fontSize: 12,
                      color: subtitleColor,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _savePageBookmark(_currentPage);
                  },
                ),
                if (!widget.khatmahMode)
                  ListTile(
                    leading: Icon(
                      Icons.format_quote_rounded,
                      color: hasSelectedVerse ? Colors.amber : Colors.grey,
                    ),
                    title: Text(
                      "حفظ الآية المحددة",
                      style: GoogleFonts.cairo(
                        fontWeight: FontWeight.bold,
                        color:
                            hasSelectedVerse ? titleColor : disabledTitleColor,
                      ),
                    ),
                    subtitle: Text(
                      hasSelectedVerse
                          ? "آية ${QuranTextFormatter.toArabicDigits(_selectedAyahNumber.toString())}"
                          : "اضغط مطولاً على أي آية واختر تحديد الآية أولاً",
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        color: subtitleColor,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (hasSelectedVerse) {
                        _saveVerseBookmark(
                          _selectedPage!,
                          _selectedSurahNumber!,
                          _selectedAyahNumber!,
                        );
                      } else {
                        _showStatusToast(
                          "اضغط مطولاً على الآية واختر تحديد الآية أولاً",
                          icon: Icons.touch_app_rounded,
                        );
                      }
                    },
                  ),
                if (_savedPageBookmark != null ||
                    (!widget.khatmahMode &&
                        _savedVerseBookmarkPage != null &&
                        _savedVerseBookmarkVerse != null)) ...[
                  const Divider(),
                  if (_savedPageBookmark != null)
                    ListTile(
                      leading: const Icon(Icons.menu_book_rounded,
                          color: Colors.teal),
                      title: Text(
                        widget.khatmahMode
                            ? "الانتقال لصفحة الختمة المحفوظة"
                            : "الانتقال للصفحة المحفوظة",
                        style: GoogleFonts.cairo(
                          fontWeight: FontWeight.bold,
                          color: titleColor,
                        ),
                      ),
                      subtitle: Text(
                        "صفحة ${QuranTextFormatter.toArabicDigits(_savedPageBookmark.toString())} • سورة ${_savedPageSurahName ?? ''}",
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          color: subtitleColor,
                        ),
                      ),
                      trailing: widget.khatmahMode
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.delete_outline_rounded,
                                  color: Colors.redAccent),
                              onPressed: () {
                                Navigator.pop(ctx);
                                _clearPageBookmark();
                              },
                            ),
                      onTap: () {
                        final target = _savedPageBookmark!;
                        Navigator.pop(ctx);
                        _jumpToPage(target);
                      },
                    ),
                  if (!widget.khatmahMode &&
                      _savedVerseBookmarkPage != null &&
                      _savedVerseBookmarkVerse != null)
                    ListTile(
                      leading: const Icon(Icons.my_location_rounded,
                          color: Colors.amber),
                      title: Text(
                        "الانتقال للآية المحفوظة",
                        style: GoogleFonts.cairo(
                          fontWeight: FontWeight.bold,
                          color: titleColor,
                        ),
                      ),
                      subtitle: Text(
                        "سورة ${_savedVerseBookmarkSurahName ?? ''} • ص ${QuranTextFormatter.toArabicDigits(_savedVerseBookmarkPage.toString())} • آية ${QuranTextFormatter.toArabicDigits(_savedVerseBookmarkVerse!)}",
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          color: subtitleColor,
                        ),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: Colors.redAccent),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _clearVerseBookmark();
                        },
                      ),
                      onTap: () {
                        final target = _savedVerseBookmarkPage!;
                        Navigator.pop(ctx);
                        _jumpToPage(target);
                      },
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onVerseLongPressed(
    int tappedPage,
    int surahNumber,
    int ayahNumber,
  ) async {
    HapticFeedback.mediumImpact();
    final verseNum = ayahNumber.toString();
    final surahName = QuranData.surahs
        .firstWhere(
          (s) => s.number == surahNumber,
          orElse: () => QuranData.surahs.first,
        )
        .name;
    final arabicAyah = QuranTextFormatter.toArabicDigits(verseNum);
    final isAlreadySelected = (_selectedPage == tappedPage &&
            _selectedSurahNumber == surahNumber &&
            _selectedAyahNumber == ayahNumber) ||
        (_savedVerseBookmarkPage == tappedPage &&
            _savedVerseBookmarkVerse == verseNum);
    final isDark =
        Provider.of<ThemeProvider>(context, listen: false).isQuranDark(context);

    setState(() {
      _inspectingVerse = verseNum;
      _inspectingPage = tappedPage;
      _inspectingSurahNumber = surahNumber;
    });

    final sheetTitleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final readerTheme = MushafReaderTheme.of(isDark);
    int selectedAyahRepeat = _audioService.currentState.isActive
        ? _audioService.currentState.ayahRepeatTarget
        : 1;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: isDark ? const Color(0xFF15202B) : Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: StatefulBuilder(
            builder: (ctx, setSheetState) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          "سورة $surahName • آية $arabicAyah",
                          style: GoogleFonts.cairo(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: sheetTitleColor,
                          ),
                        ),
                      ),
                      ValueListenableBuilder<QuranReciter>(
                        valueListenable: _audioService.reciterNotifier,
                        builder: (_, reciter, __) => InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => showQuranReciterPickerSheet(
                            ctx,
                            isDark: isDark,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.record_voice_over_rounded,
                                  size: 13,
                                  color: Color(0xFF10B981),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  reciter.name.replaceFirst('الشيخ ', ''),
                                  style: GoogleFonts.cairo(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF10B981),
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_drop_down_rounded,
                                  size: 16,
                                  color: Color(0xFF10B981),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: readerTheme.chipUnselectedBackground,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: readerTheme.divider.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "تكرار الآية",
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: readerTheme.secondaryText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        buildQuranRepeatChipRow(
                          theme: readerTheme,
                          selected: selectedAyahRepeat,
                          compact: true,
                          onSelected: (val) =>
                              setSheetState(() => selectedAyahRepeat = val),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  ListTile(
                    leading: const Icon(
                      Icons.volume_up_rounded,
                      color: Color(0xFF10B981),
                    ),
                    title: Text(
                      "استماع لهذه الآية",
                      style: GoogleFonts.cairo(
                        fontWeight: FontWeight.bold,
                        color: sheetTitleColor,
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, 'play_single'),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.auto_stories_rounded,
                      color: Color(0xFFD97706),
                    ),
                    title: Text(
                      "تكرار هذه الصفحة من هنا",
                      style: GoogleFonts.cairo(
                        fontWeight: FontWeight.bold,
                        color: sheetTitleColor,
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, 'play_page_loop'),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.play_circle_filled_rounded,
                      color: Color(0xFF0EA5E9),
                    ),
                    title: Text(
                      "تلاوة متواصلة من هنا",
                      style: GoogleFonts.cairo(
                        fontWeight: FontWeight.bold,
                        color: sheetTitleColor,
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, 'play_continuous'),
                  ),
                  if (!widget.khatmahMode)
                    ListTile(
                      leading: Icon(
                        isAlreadySelected
                            ? Icons.bookmark_remove_rounded
                            : Icons.highlight_alt_rounded,
                        color: Colors.amber,
                      ),
                      title: Text(
                        isAlreadySelected ? "إلغاء تحديد الآية" : "تحديد الآية",
                        style: GoogleFonts.cairo(
                          fontWeight: FontWeight.bold,
                          color: sheetTitleColor,
                        ),
                      ),
                      onTap: () => Navigator.pop(ctx, 'select'),
                    ),
                  ListTile(
                    leading:
                        const Icon(Icons.menu_book_rounded, color: Colors.teal),
                    title: Text(
                      "تفسير الآية",
                      style: GoogleFonts.cairo(
                        fontWeight: FontWeight.bold,
                        color: sheetTitleColor,
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, 'tafsir'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (!mounted) return;
    if (action == 'play_single' || action == 'play_continuous') {
      setState(() {
        _inspectingVerse = null;
        _inspectingPage = null;
        _inspectingSurahNumber = null;
      });
      unawaited(
        _audioService.playVerse(
          surahNumber: surahNumber,
          ayahNumber: ayahNumber,
          continuous: action == 'play_continuous',
          scope: action == 'play_continuous'
              ? QuranPlaybackScope.continuous
              : QuranPlaybackScope.singleAyah,
          singleSurahOnly: widget.singleSurahOnly,
          ayahRepeatTarget: selectedAyahRepeat,
        ),
      );
      return;
    }

    if (action == 'play_page_loop') {
      setState(() {
        _inspectingVerse = null;
        _inspectingPage = null;
        _inspectingSurahNumber = null;
      });
      final chosen = await showQuranPlaybackOptionsSheet(
        context,
        isDark: isDark,
        pageNumber: tappedPage,
        isLiveUpdate: false,
        allowSingleAyahMode: false,
        initialScope: QuranPlaybackScope.pageLoop,
        initialAyahRepeat: selectedAyahRepeat,
      );
      if (chosen == null || !mounted) return;
      unawaited(
        _audioService.playVerse(
          surahNumber: surahNumber,
          ayahNumber: ayahNumber,
          continuous: chosen.scope != QuranPlaybackScope.singleAyah,
          scope: chosen.scope,
          singleSurahOnly: widget.singleSurahOnly,
          ayahRepeatTarget: chosen.ayahRepeat,
          pageRepeatTarget: chosen.pageRepeat,
          loopPageNumber:
              chosen.scope == QuranPlaybackScope.pageLoop ? tappedPage : null,
        ),
      );
      return;
    }

    if (action == 'select') {
      setState(() {
        _inspectingVerse = null;
        _inspectingPage = null;
        _inspectingSurahNumber = null;
      });
      _toggleVerseSelection(tappedPage, surahNumber, ayahNumber);
      return;
    }

    if (action == 'tafsir') {
      final fullVerseText =
          await QuranRepository.getVerseText(surahNumber, ayahNumber) ?? '';
      if (!mounted) return;
      await showAyahTafsirSheet(
        context: context,
        surahNumber: surahNumber,
        surahName: surahName,
        ayahNumber: ayahNumber,
        ayahText: fullVerseText,
      );
    }

    if (!mounted) return;
    setState(() {
      _inspectingVerse = null;
      _inspectingPage = null;
      _inspectingSurahNumber = null;
    });
  }

  void _jumpToPage(int page) {
    final targetPage = page.clamp(1, 604);
    if (widget.singleSurahOnly) {
      final idx = _surahPages.indexOf(targetPage);
      if (idx == -1) return;
      final currentIdx = _surahPages.indexOf(_currentPage);
      if (currentIdx != -1 && (idx - currentIdx).abs() > 3) {
        _pageController.jumpToPage(idx);
      } else {
        _pageController.animateToPage(
          idx,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOutCubic,
        );
      }
    } else {
      if ((targetPage - _currentPage).abs() > 3) {
        _pageController.jumpToPage(targetPage - 1);
      } else {
        _pageController.animateToPage(
          targetPage - 1,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOutCubic,
        );
      }
    }
  }

  void _showJumpToPageDialog(BuildContext context) {
    final controller = TextEditingController(text: _currentPage.toString());
    String? errorText;

    void submit(BuildContext ctx, StateSetter setDialogState) {
      final normalized =
          QuranTextFormatter.toEnglishDigits(controller.text.trim());
      final p = int.tryParse(normalized);
      if (p != null && p >= 1 && p <= 604) {
        Navigator.pop(ctx);
        _jumpToPage(p);
      } else {
        setDialogState(() {
          errorText = "أدخل رقماً صحيحاً بين ١ و ٦٠٤";
        });
      }
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Text(
              "الانتقال إلى صفحة 📖",
              style: GoogleFonts.cairo(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "أدخل رقم الصفحة (من 1 إلى 604):",
                    style: GoogleFonts.cairo(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.go,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    onSubmitted: (_) => submit(ctx, setDialogState),
                    onChanged: (_) {
                      if (errorText != null) {
                        setDialogState(() => errorText = null);
                      }
                    },
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      hintText: "مثال: 293",
                      errorText: errorText,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("إلغاء"),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.primaryColor,
                ),
                onPressed: () => submit(ctx, setDialogState),
                child: const Text(
                  "انتقال 🎯",
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.dispose();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = themeProvider.isQuranDark(context);

    final accent = context.primaryColor;
    final paperColor =
        isDark ? const Color(0xFF121820) : const Color(0xFFFBF7EE);
    final readerTheme = MushafReaderTheme.of(isDark);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: readerTheme.statusBarOverlayStyle,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          backgroundColor: paperColor,
          body: Stack(
            children: [
              MushafPagedReader(
                controller: _pageController,
                pages: widget.singleSurahOnly ? _surahPages : null,
                onlySurahNumber: _onlySurahFilter,
                isDark: isDark,
                accentColor: accent,
                loadingSourceName: 'المصحف',
                bookmarkedPage: _savedPageBookmark,
                onToggleControls: _toggleControls,
                toastPageNotifier: _currentPageNotifier,
                toastExtraTitleForPage:
                    widget.khatmahMode ? _khatmahMilestoneLabelForPage : null,
                onPageChanged: (_, newPage, cached) {
                  final range = QuranPageMapping.getPageRange(newPage);
                  final meta =
                      _surahByNumber[range.startSurah] ?? QuranData.surahs.first;
                  final nextSurahName = widget.singleSurahOnly
                      ? widget.surah.name
                      : (cached?.surahName ?? meta.name);
                  _currentPage = newPage;
                  _currentSurahName = nextSurahName;
                  _currentPageNotifier.value = newPage;
                  _currentSurahNameNotifier.value = nextSurahName;
                  if (_tempHighlightPage != null &&
                      _tempHighlightPage != newPage) {
                    _clearTemporaryDuaHighlight();
                  }
                  if (!widget.singleSurahOnly) {
                    _pendingLastReadPage = newPage;
                    _pendingLastReadSurahNum = meta.number;
                    _pendingLastReadSurahName = nextSurahName;
                    _saveLastReadDebounce?.cancel();
                    _saveLastReadDebounce =
                        Timer(const Duration(milliseconds: 500), () {
                      if (widget.khatmahMode) {
                        KhatmahPlannerService.saveKhatmahLastReadPage(newPage);
                      } else {
                        final prefs = StorageService.instance.prefs;
                        prefs.setInt('last_read_page_number', newPage);
                        prefs.setInt('last_read_surah_number', meta.number);
                        prefs.setString('last_read_surah_name', nextSurahName);
                      }
                      _pendingLastReadPage = null;
                    });
                  }
                  if (widget.khatmahMode) {
                    _evaluateKhatmahTargetArrival(newPage);
                  }
                  if (cached == null && !widget.singleSurahOnly) {
                    QcfMushafRepository.loadPage(
                      newPage,
                      onlySurahNumber: _onlySurahFilter,
                    ).then((content) {
                      if (mounted &&
                          _currentPage == newPage &&
                          _currentSurahName != content.surahName) {
                        _currentSurahName = content.surahName;
                        _currentSurahNameNotifier.value = content.surahName;
                        _pendingLastReadSurahName = content.surahName;
                      }
                    });
                  }
                },
                highlightedVerseKeyBuilder: (pageNumber, pageData) {
                  if (_inspectingPage == pageNumber &&
                      _inspectingSurahNumber != null &&
                      _inspectingVerse != null) {
                    return '$_inspectingSurahNumber:$_inspectingVerse';
                  }
                  final playbackKey =
                      _audioService.activeVerseKeyNotifier.value;
                  if (playbackKey != null &&
                      _pageContainsVerse(pageData, playbackKey)) {
                    return playbackKey;
                  }
                  if (_selectedPage == pageNumber &&
                      _selectedSurahNumber != null &&
                      _selectedAyahNumber != null) {
                    return '$_selectedSurahNumber:$_selectedAyahNumber';
                  }
                  if (_savedVerseBookmarkPage == pageNumber &&
                      _savedVerseBookmarkVerse != null) {
                    final surahNum =
                        _savedVerseBookmarkSurahNumber ?? pageData.surahNumber;
                    final ayahInt = QuranTextFormatter.parseVerseNumber(
                      _savedVerseBookmarkVerse!,
                    );
                    if (ayahInt != null) {
                      return '$surahNum:$ayahInt';
                    }
                  }
                  return null;
                },
                highlightedVerseKeysBuilder: (pageNumber, pageData) {
                  if (_tempHighlightPage == pageNumber &&
                      _tempHighlightKeys.isNotEmpty) {
                    return _tempHighlightKeys;
                  }
                  return null;
                },
                playbackHighlightListenable:
                    _audioService.activeVerseKeyNotifier,
                onLongPressVerse: _onVerseLongPressed,
              ),
              ValueListenableBuilder<bool>(
                valueListenable: _showControlsNotifier,
                builder: (_, showControls, __) {
                  if (!showControls) return const SizedBox.shrink();
                  return ValueListenableBuilder<int>(
                    valueListenable: _currentPageNotifier,
                    builder: (_, currentPage, __) {
                      final currentJuz =
                          QuranPageMapping.getJuzForPage(currentPage);
                      final arabicPageNum = QuranTextFormatter.toArabicDigits(
                        currentPage.toString(),
                      );
                      final arabicJuzNum = QuranTextFormatter.toArabicDigits(
                        currentJuz.toString(),
                      );
                      final singleSurahIdx = _surahPages.indexOf(currentPage);
                      final todayRange = widget.khatmahMode
                          ? _khatmahPlan?.getTodayRange()
                          : null;
                      final arabicTargetPage =
                          todayRange != null && !todayRange.isCompleted
                              ? QuranTextFormatter.toArabicDigits(
                                  todayRange.lastPage.toString(),
                                )
                              : null;
                      final subtitleText = widget.singleSurahOnly
                          ? "الجزء $arabicJuzNum • صفحة $arabicPageNum (${QuranTextFormatter.toArabicDigits(((singleSurahIdx == -1 ? 0 : singleSurahIdx) + 1).toString())} من ${QuranTextFormatter.toArabicDigits(_surahPages.length.toString())})"
                          : widget.khatmahMode
                              ? arabicTargetPage != null
                                  ? "وضع الختمة • الجزء $arabicJuzNum • ص $arabicPageNum • هدف اليوم: ص $arabicTargetPage"
                                  : "وضع الختمة • الجزء $arabicJuzNum • صفحة $arabicPageNum من ٦٠٤"
                              : "الجزء $arabicJuzNum • الصفحة $arabicPageNum من ٦٠٤";
                      return Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Material(
                              color: readerTheme.headerBackground,
                              elevation: 0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: readerTheme.divider,
                                      width: 1,
                                    ),
                                  ),
                                ),
                                child: SafeArea(
                                  bottom: false,
                                  child: SizedBox(
                                    height: kToolbarHeight,
                                    child: Row(
                                      children: [
                                        IconButton(
                                          icon: Icon(
                                            Icons.arrow_back_ios_new_rounded,
                                            color: readerTheme.actionIcon,
                                            size: 20,
                                          ),
                                          onPressed: () =>
                                              Navigator.pop(context),
                                        ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: AlignmentDirectional
                                                    .centerStart,
                                                child: ValueListenableBuilder<
                                                    String>(
                                                  valueListenable:
                                                      _currentSurahNameNotifier,
                                                  builder: (_, surahName, __) =>
                                                      Text(
                                                    "سورة ${surahName.isNotEmpty ? surahName : widget.surah.name}",
                                                    maxLines: 1,
                                                    style: GoogleFonts.cairo(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 15.5,
                                                      color: readerTheme
                                                          .primaryText,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: AlignmentDirectional
                                                    .centerStart,
                                                child: Text(
                                                  subtitleText,
                                                  maxLines: 1,
                                                  style: GoogleFonts.cairo(
                                                    fontSize: 11,
                                                    color: readerTheme
                                                        .secondaryText,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        ValueListenableBuilder<
                                            QuranPlaybackState>(
                                          valueListenable:
                                              _audioService.stateNotifier,
                                          builder: (_, audioState, __) =>
                                              IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                              minWidth: 34,
                                              minHeight: 34,
                                            ),
                                            icon: Icon(
                                              audioState.isActive
                                                  ? (audioState.status ==
                                                          QuranPlaybackStatus
                                                              .playing
                                                      ? Icons.pause_circle_filled_rounded
                                                      : Icons.play_circle_filled_rounded)
                                                  : Icons.play_circle_outline_rounded,
                                              color: audioState.isActive
                                                  ? readerTheme.activeBookmark
                                                  : readerTheme.actionIcon,
                                            ),
                                            tooltip: audioState.isActive
                                                ? "إيقاف أو متابعة التلاوة"
                                                : "الاستماع لتلاوة الصفحة",
                                            onPressed:
                                                _playCurrentPageFromStart,
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            isDark
                                                ? Icons.wb_sunny_rounded
                                                : Icons.dark_mode_rounded,
                                            color: readerTheme.actionIcon,
                                          ),
                                          tooltip: isDark
                                              ? "تغيير إلى الوضع الفاتح للقرآن"
                                              : "تغيير إلى الوضع الداكن للقرآن",
                                          onPressed: () {
                                            themeProvider.toggleQuranTheme(context);
                                          },
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            (_savedPageBookmark != null ||
                                                    _savedVerseBookmarkPage !=
                                                        null)
                                                ? Icons.bookmark_rounded
                                                : Icons.bookmark_add_outlined,
                                            color: (_savedPageBookmark !=
                                                        null ||
                                                    _savedVerseBookmarkPage !=
                                                        null)
                                                ? readerTheme.activeBookmark
                                                : readerTheme.actionIcon,
                                          ),
                                          tooltip: "حفظ موضع القراءة",
                                          onPressed: () =>
                                              _showBookmarkOptionsSheet(
                                                  context, isDark),
                                        ),
                                        if (!widget.singleSurahOnly)
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            icon: Icon(
                                              Icons.menu_book_rounded,
                                              color: readerTheme.actionIcon,
                                            ),
                                            tooltip: "الانتقال لصفحة",
                                            onPressed: () =>
                                                _showJumpToPageDialog(context),
                                          ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            Icons.style_rounded,
                                            color: readerTheme.actionIcon,
                                          ),
                                          tooltip: "صانع البطاقات الإيمانية",
                                          onPressed: () async {
                                            final pageContent =
                                                await QuranRepository
                                                    .getPageContent(
                                              _currentPage,
                                              onlySurahNumber: _onlySurahFilter,
                                            );
                                            if (!context.mounted) return;
                                            final pageSurahNames = pageContent
                                                .sections
                                                .map((section) => QuranData
                                                    .surahs
                                                    .firstWhere(
                                                      (s) =>
                                                          s.number ==
                                                          section.surahNumber,
                                                      orElse: () =>
                                                          widget.surah,
                                                    )
                                                    .name)
                                                .toSet()
                                                .map((name) => "سورة $name")
                                                .join(' • ');
                                            showDialog(
                                              context: context,
                                              builder: (_) =>
                                                  IslamicCardGeneratorDialog(
                                                title: pageSurahNames.isNotEmpty
                                                    ? pageSurahNames
                                                    : "سورة ${widget.surah.name}",
                                                content:
                                                    pageContent.contentText,
                                                subtitle:
                                                    "صفحة ${QuranTextFormatter.toArabicDigits(pageContent.pageNumber.toString())} • الجزء ${QuranTextFormatter.toArabicDigits(pageContent.juz.toString())}",
                                              ),
                                            );
                                          },
                                        ),
                                        MushafMarksGuideButton(
                                          isDark: isDark,
                                          iconColor: readerTheme.actionIcon,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            MushafPageSideIndicator(
                              pageNumber: currentPage,
                              isDark: isDark,
                              pageController: widget.singleSurahOnly
                                  ? null
                                  : _pageController,
                              pageIndexOffset: 1,
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
              if (widget.khatmahMode && _showKhatmahTargetBanner)
                ValueListenableBuilder<bool>(
                  valueListenable: _showControlsNotifier,
                  builder: (_, showControls, __) {
                    return ValueListenableBuilder<int>(
                      valueListenable: _currentPageNotifier,
                      builder: (_, currentPage, __) {
                        final todayRange = _khatmahPlan?.getTodayRange();
                        final targetPage = todayRange != null &&
                                !todayRange.isCompleted
                            ? todayRange.lastPage
                            : currentPage;
                        final arabicTarget = QuranTextFormatter.toArabicDigits(
                          targetPage.toString(),
                        );
                        final isWholeQuranEnd = currentPage >= 604;
                        return Positioned(
                          left: 16,
                          right: 16,
                          bottom: showControls ? 108 : 20,
                          child: SafeArea(
                            top: false,
                            child: Material(
                              color: Colors.transparent,
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF0F172A)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: const Color(0xFF10B981)
                                        .withValues(alpha: 0.5),
                                    width: 1.4,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.22),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF10B981)
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: const Icon(
                                            Icons.auto_awesome_rounded,
                                            color: Color(0xFF10B981),
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                isWholeQuranEnd
                                                    ? 'ما شاء الله! وصلت لختام المصحف الشريف (ص ٦٠٤)'
                                                    : 'ما شاء الله! وصلت لنهاية ورد اليوم (ص $arabicTarget)',
                                                style: GoogleFonts.cairo(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.bold,
                                                  color:
                                                      readerTheme.primaryText,
                                                ),
                                              ),
                                              Text(
                                                'احفظ الصفحة لإتمام ورد اليوم في خطة الختمة أو واصل القراءة بحرية.',
                                                style: GoogleFonts.cairo(
                                                  fontSize: 11.5,
                                                  color: readerTheme
                                                      .secondaryText,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: ElevatedButton.icon(
                                            onPressed: () {
                                              HapticFeedback.mediumImpact();
                                              _savePageBookmark(currentPage);
                                            },
                                            icon: const Icon(
                                              Icons.check_circle_rounded,
                                              size: 18,
                                            ),
                                            label: Text(
                                              'حفظ وإتمام ورد اليوم',
                                              style: GoogleFonts.cairo(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF10B981),
                                              foregroundColor: Colors.white,
                                              elevation: 0,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 10,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        TextButton(
                                          onPressed: () {
                                            setState(() {
                                              _showKhatmahTargetBanner = false;
                                              _khatmahBannerDismissedForToday =
                                                  true;
                                            });
                                          },
                                          child: Text(
                                            'مواصلة القراءة',
                                            style: GoogleFonts.cairo(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: readerTheme.secondaryText,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              if (widget.khatmahMode)
                ValueListenableBuilder<bool>(
                  valueListenable: _showControlsNotifier,
                  builder: (_, showControls, __) {
                    if (!showControls) return const SizedBox.shrink();
                    return ValueListenableBuilder<int>(
                      valueListenable: _currentPageNotifier,
                      builder: (_, currentPage, __) {
                        final isSavedHere = _savedPageBookmark == currentPage;
                        final arabicPage = QuranTextFormatter.toArabicDigits(
                          currentPage.toString(),
                        );
                        final todayRange = _khatmahPlan?.getTodayRange();
                        final hasGoal =
                            todayRange != null && !todayRange.isCompleted;
                        final reachedGoal = hasGoal &&
                            (currentPage >= todayRange.lastPage ||
                                currentPage >= 604);
                        final arabicGoalPage = hasGoal
                            ? QuranTextFormatter.toArabicDigits(
                                todayRange.lastPage.toString(),
                              )
                            : '';
                        final remainingToGoal = hasGoal && !reachedGoal
                            ? (todayRange.lastPage - currentPage).clamp(0, 604)
                            : 0;
                        final arabicRemaining =
                            QuranTextFormatter.toArabicDigits(
                          remainingToGoal.toString(),
                        );
                        return Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : Colors.white,
                              border: Border(
                                top: BorderSide(
                                  color: isDark
                                      ? Colors.white12
                                      : accent.withValues(alpha: 0.2),
                                ),
                              ),
                            ),
                            child: SafeArea(
                              top: false,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (hasGoal)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            reachedGoal
                                                ? Icons.verified_rounded
                                                : Icons.flag_rounded,
                                            size: 15,
                                            color: reachedGoal
                                                ? const Color(0xFF10B981)
                                                : accent,
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              reachedGoal
                                                  ? 'وصلت لهدف اليوم (ص $arabicGoalPage) — احفظ لإتمام الورد'
                                                  : 'هدف اليوم: ص $arabicGoalPage • متبقي $arabicRemaining صفحة',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.cairo(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: reachedGoal
                                                    ? const Color(0xFF10B981)
                                                    : readerTheme.secondaryText,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        HapticFeedback.mediumImpact();
                                        _savePageBookmark(currentPage);
                                      },
                                      icon: Icon(
                                        isSavedHere
                                            ? Icons.bookmark_added_rounded
                                            : Icons.bookmark_add_rounded,
                                        size: 20,
                                      ),
                                      label: Text(
                                        isSavedHere
                                            ? 'هذه هي صفحة الختمة المحفوظة (ص $arabicPage) ✓'
                                            : reachedGoal
                                                ? 'حفظ وإتمام ورد اليوم (ص $arabicPage) ✓'
                                                : 'حفظ هذه الصفحة لموضع الختمة (ص $arabicPage)',
                                        style: GoogleFonts.cairo(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            isSavedHere || reachedGoal
                                                ? const Color(0xFF10B981)
                                                : accent,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 13,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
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
                  },
                ),
              if (widget.singleSurahOnly && widget.onMarkCompleted != null)
                ValueListenableBuilder<bool>(
                  valueListenable: _showControlsNotifier,
                  builder: (_, showControls, child) =>
                      showControls ? child! : const SizedBox.shrink(),
                  child: Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : Colors.white,
                        border: Border(
                          top: BorderSide(
                            color: isDark
                                ? Colors.white12
                                : accent.withValues(alpha: 0.2),
                          ),
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              if (!_isCompleted) {
                                widget.onMarkCompleted?.call();
                                setState(() {
                                  _isCompleted = true;
                                });
                              }
                              Navigator.pop(context, true);
                            },
                            icon: Icon(
                              _isCompleted
                                  ? Icons.check_circle_rounded
                                  : Icons.task_alt_rounded,
                              size: 20,
                            ),
                            label: Text(
                              _isCompleted
                                  ? "تمت قراءة سورة ${widget.surah.name} بحمد الله ✓"
                                  : "أتممت قراءة سورة ${widget.surah.name} ✓",
                              style: GoogleFonts.cairo(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isCompleted
                                  ? const Color(0xFF10B981)
                                  : accent,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ValueListenableBuilder<bool>(
                valueListenable: _showControlsNotifier,
                builder: (_, showControls, __) {
                  final hasBottomActionBar = showControls &&
                      (widget.khatmahMode ||
                          (widget.singleSurahOnly &&
                              widget.onMarkCompleted != null));
                  final bottomOffset = hasBottomActionBar
                      ? (widget.khatmahMode ? 108.0 : 78.0)
                      : 12.0;
                  return Positioned(
                    left: 0,
                    right: 0,
                    bottom: bottomOffset,
                    child: SafeArea(
                      top: false,
                      child: ValueListenableBuilder<int>(
                        valueListenable: _currentPageNotifier,
                        builder: (_, visiblePage, __) => QuranAudioMiniPlayer(
                          isDark: isDark,
                          accentColor: accent,
                          currentPage: visiblePage,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
