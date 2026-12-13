import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../data/athkar_data.dart';
import '../models/dhikr_item.dart';
import '../providers/athkar_view_model.dart';
import '../services/athkar_audio_service.dart';
import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/core/services/athkar_tracking_service.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/shared/services/growth/in_app_review_service.dart';
import 'package:religious_tasks_app/shared/widgets/completion_growth_banner.dart';
import 'package:religious_tasks_app/features/athkar/models/athkar_time_helper.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_surah_reader_screen.dart';
import 'package:religious_tasks_app/features/tasks/providers/tasks_view_model.dart';
import '../widgets/dhikr_card.dart';
import '../widgets/details/athkar_header.dart';
import '../widgets/details/athkar_controls.dart';
import '../widgets/details/athkar_empty_state.dart';
import '../widgets/details/athkar_audio_mini_player.dart';
import '../widgets/details/athkar_focus_navigator.dart';

class AthkarDetailsScreen extends StatefulWidget {
  final String title;
  final bool isMorning;

  const AthkarDetailsScreen({
    super.key,
    required this.title,
    required this.isMorning,
  });

  @override
  State<AthkarDetailsScreen> createState() => _AthkarDetailsScreenState();
}

class _AthkarDetailsScreenState extends State<AthkarDetailsScreen> {
  static const Duration _removeDuration = Duration(milliseconds: 500);
  static const String _fontScaleKey = 'athkar_font_scale';
  static const double _minFontScale = 0.85;
  static const double _maxFontScale = 1.45;

  final ScrollController _scrollController = ScrollController();
  List<DhikrItem> _allAthkar = [];
  List<DhikrItem> _visibleAthkar = [];
  final Set<DhikrItem> _removingItems = {};
  bool _isLoading = true;
  bool _showCompleted = false;
  bool _focusMode = false;
  bool _isNightMode = false;
  bool _manualThemeOverride = false;
  bool _hasCelebrated = false;
  bool _isSwitchingPeriod = false;
  ThemeData? _cachedTheme;
  Color? _cachedSeed;
  int _focusIndex = 0;
  double _fontScale = 1.0;
  late final String _progressKey;
  late final String _dateKey;
  late final String _celebratedDateKey;

  bool get _isSleepAthkar => widget.title == "أذكار النوم";

  @override
  void initState() {
    super.initState();

    if (_isSleepAthkar) {
      _progressKey = 'athkar_sleep_progress';
      _dateKey = 'athkar_sleep_date';
    } else {
      _progressKey = widget.isMorning
          ? 'athkar_morning_progress'
          : 'athkar_evening_progress';
      _dateKey =
          widget.isMorning ? 'athkar_morning_date' : 'athkar_evening_date';
    }
    _celebratedDateKey = '${_progressKey}_celebrated_date';

    _loadProgress();
    AthkarAudioService.instance.counterIncrementNotifier.addListener(
      _onAudioCounterIncrement,
    );
    AthkarAudioService.instance.activeItemNotifier.addListener(
      _onActiveAudioItemChanged,
    );
  }

  String get _audioCategoryKey => AthkarAudioService.categoryKeyFrom(
        isMorning: widget.isMorning,
        title: widget.title,
      );

  void _onAudioCounterIncrement() {
    final event = AthkarAudioService.instance.counterIncrementNotifier.value;
    if (!mounted || event == null || event.categoryKey != _audioCategoryKey) {
      return;
    }
    if (event.allIndex < 0 || event.allIndex >= _allAthkar.length) return;
    final item = _allAthkar[event.allIndex];
    if (item.current >= event.current) return;
    if (_removingItems.contains(item)) return;

    HapticFeedback.lightImpact();
    setState(() {
      item.current = event.current.clamp(0, item.count);
    });

    if (item.current >= item.count) {
      HapticFeedback.mediumImpact();
      if (!_showCompleted) {
        _scheduleRemovalSequence(item);
      }
    }

    _checkCelebration();
  }

  void _onActiveAudioItemChanged() {
    if (!mounted || !_focusMode) return;
    final active = AthkarAudioService.instance.activeItemNotifier.value;
    if (active == null || active.categoryKey != _audioCategoryKey) return;
    if (active.allIndex < 0 || active.allIndex >= _allAthkar.length) return;
    final visIdx = _visibleAthkar.indexOf(_allAthkar[active.allIndex]);
    if (visIdx != -1 && visIdx != _focusIndex) {
      setState(() {
        _focusIndex = visIdx;
      });
    }
  }

  void _jumpToActiveAudioCard() {
    final active = AthkarAudioService.instance.activeItemNotifier.value;
    if (active == null || active.categoryKey != _audioCategoryKey) return;
    if (active.allIndex < 0 || active.allIndex >= _allAthkar.length) return;
    final item = _allAthkar[active.allIndex];
    final visIdx = _visibleAthkar.indexOf(item);
    if (visIdx == -1) return;
    if (_focusMode) {
      if (visIdx != _focusIndex) {
        setState(() {
          _focusIndex = visIdx;
        });
      }
      return;
    }
    if (_scrollController.hasClients && _visibleAthkar.isNotEmpty) {
      final maxScroll = _scrollController.position.maxScrollExtent;
      final ratio = visIdx / _visibleAthkar.length;
      _scrollController.animateTo(
        (maxScroll * ratio).clamp(0.0, maxScroll),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _togglePlayContinuousAudio() {
    if (_isLoading || _allAthkar.isEmpty) return;
    final state = AthkarAudioService.instance.state;
    if (state.isActive && state.categoryKey == _audioCategoryKey) {
      if (state.status == AthkarPlaybackStatus.playing ||
          state.status == AthkarPlaybackStatus.paused ||
          state.status == AthkarPlaybackStatus.error) {
        AthkarAudioService.instance.togglePlayPause();
        return;
      }
    }
    int? startIndex;
    if (_focusMode &&
        _focusIndex >= 0 &&
        _focusIndex < _visibleAthkar.length &&
        _visibleAthkar[_focusIndex].hasAudio) {
      final idx = _allAthkar.indexOf(_visibleAthkar[_focusIndex]);
      if (idx != -1) startIndex = idx;
    }
    AthkarAudioService.instance.playContinuous(
      categoryKey: _audioCategoryKey,
      categoryTitle: widget.title,
      items: _allAthkar,
      startIndex: startIndex,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final globalIsDark = Theme.of(context).brightness == Brightness.dark;
    final themeProvider = Provider.of<ThemeProvider>(context);
    if (!_manualThemeOverride &&
        (_cachedTheme == null || _isNightMode != globalIsDark)) {
      _isNightMode = globalIsDark;
      _updateCachedTheme();
    } else if (_cachedTheme != null &&
        themeProvider.getDynamicSeedColor(
              DateTime.now().hour,
              isDark: _isNightMode,
            ) !=
            _cachedSeed) {
      _updateCachedTheme();
    }
  }

  void _updateCachedTheme() {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);
    final seedColor = themeProvider.getDynamicSeedColor(
      DateTime.now().hour,
      isDark: _isNightMode,
    );
    _cachedSeed = seedColor;
    final baseTheme = _isNightMode
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);
    _cachedTheme = baseTheme.copyWith(
      colorScheme: ColorScheme.fromSeed(
        seedColor: seedColor,
        primary: seedColor,
        brightness: _isNightMode ? Brightness.dark : Brightness.light,
      ),
      textTheme: GoogleFonts.cairoTextTheme(baseTheme.textTheme),
      scaffoldBackgroundColor:
          _isNightMode ? Colors.black : const Color(0xFFF6F7FB),
      cardTheme: CardThemeData(
        color: _isNightMode ? const Color(0xFF141A1E) : Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: _isNightMode ? const Color(0xFF18181B) : Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: _isNightMode ? const Color(0xFF18181B) : Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: _isNightMode ? Colors.black : null,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
    );
  }

  @override
  void dispose() {
    AthkarAudioService.instance.counterIncrementNotifier.removeListener(
      _onAudioCounterIncrement,
    );
    AthkarAudioService.instance.activeItemNotifier.removeListener(
      _onActiveAudioItemChanged,
    );
    _scrollController.dispose();
    super.dispose();
  }

  String _todayKey() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

  void _loadProgress() {
    final prefs = StorageService.isInitialized ? StorageService.instance.prefs : null;
    final today = _todayKey();
    final savedDate = prefs?.getString(_dateKey);
    final savedScale = prefs?.getDouble(_fontScaleKey);

    List<DhikrItem> list;
    if (_isSleepAthkar) {
      list = buildSleepAthkar();
    } else {
      list = widget.isMorning ? buildMorningAthkar() : buildEveningAthkar();
    }

    if (savedDate == today) {
      final saved = prefs?.getString(_progressKey);
      if (saved != null) {
        try {
          final decoded = jsonDecode(saved);
          if (decoded is List) {
            for (int i = 0; i < list.length && i < decoded.length; i++) {
              final value = decoded[i];
              if (value is int) {
                final capped = value < 0
                    ? 0
                    : (value > list[i].count ? list[i].count : value);
                list[i].current = capped;
              }
            }
          }
        } catch (_) {}
      }
    } else if (prefs != null) {
      unawaited(prefs.setString(_dateKey, today));
      unawaited(prefs.remove(_progressKey));
      unawaited(prefs.remove(_celebratedDateKey));
    }

    final fontScale = _clampFontScale(savedScale ?? _fontScale);
    final visible = _filterVisible(list);

    _allAthkar = list;
    _hasCelebrated = (prefs?.getString(_celebratedDateKey) == today) || _allDone;
    _visibleAthkar = visible;
    _fontScale = fontScale;
    _focusIndex = _clampFocusIndex(_focusIndex, visible.length);
    _isLoading = false;
  }

  Future<void> _saveProgress() async {
    final prefs = StorageService.instance.prefs;
    final counts =
        _allAthkar.map((item) => item.current).toList(growable: false);
    await prefs.setString(_progressKey, jsonEncode(counts));
  }

  double _clampFontScale(double value) {
    return value.clamp(_minFontScale, _maxFontScale).toDouble();
  }

  int _clampFocusIndex(int value, int length) {
    if (length <= 0) return 0;
    if (value < 0) return 0;
    if (value >= length) return length - 1;
    return value;
  }

  List<DhikrItem> _filterVisible(List<DhikrItem> source) {
    if (_showCompleted) {
      return List<DhikrItem>.from(source);
    }
    return source.where((item) => item.current < item.count).toList();
  }

  Future<void> _saveFontScale() async {
    final prefs = StorageService.instance.prefs;
    await prefs.setDouble(_fontScaleKey, _fontScale);
  }

  void _setFontScale(double value) {
    final clamped = _clampFontScale(value);
    if (clamped == _fontScale) return;
    setState(() {
      _fontScale = clamped;
    });
    _saveFontScale();
  }

  void _stepFont(double delta) {
    _setFontScale(_fontScale + delta);
  }

  void _toggleShowCompleted(bool value) {
    if (_showCompleted == value) return;
    setState(() {
      _showCompleted = value;
      _removingItems.clear();
      _visibleAthkar = _filterVisible(_allAthkar);
      _focusIndex = _clampFocusIndex(_focusIndex, _visibleAthkar.length);
    });
    _maybeScrollToTop(force: true);
  }

  void _toggleFocusMode(bool value) {
    if (_focusMode == value) return;
    setState(() {
      _focusMode = value;
      _focusIndex = _clampFocusIndex(_focusIndex, _visibleAthkar.length);
    });
    if (value) {
      _maybeScrollToTop(force: true);
    }
  }

  void _goFocusNext() {
    if (_focusIndex + 1 >= _visibleAthkar.length) return;
    setState(() {
      _focusIndex++;
    });
  }

  void _goFocusPrev() {
    if (_focusIndex <= 0) return;
    setState(() {
      _focusIndex--;
    });
  }

  void _maybeScrollToTop({bool force = false}) {
    if (!_scrollController.hasClients) return;
    if (!force && _scrollController.offset > 120) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  void _checkCelebration() {
    if (_allDone && !_hasCelebrated) {
      _hasCelebrated = true;
      if (StorageService.isInitialized) {
        unawaited(
          StorageService.instance.prefs.setString(
            _celebratedDateKey,
            _todayKey(),
          ),
        );
      }
      final streakType =
          _isSleepAthkar ? 'sleep' : (widget.isMorning ? 'morning' : 'evening');
      AthkarTrackingService.syncStreakWithStorage(streakType);
      if (!_isSleepAthkar) {
        AthkarTrackingService.markCompleted(isMorning: widget.isMorning);
      }
      InAppReviewService.instance.recordPositiveMoment();

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.emoji_events_rounded,
                  color: Colors.amber, size: 32),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  "هنيئاً لك الإتمام! 🎉",
                  style: GoogleFonts.cairo(
                      fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "أتممت أذكار ${widget.title} بحمد الله وتوفيقه ✨",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                      fontSize: 14, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "وسام حافظ الأذكار 🎖️\n«أَفَلا أُنَبِّئُكُمْ بِخَيْرِ أَعْمَالِكُمْ وَأَزْكَاهَا عِنْدَ مَلِيكِكُمْ... ذِكْرُ اللَّهِ»",
                    textAlign: TextAlign.center,
                    style: GoogleFonts.amiri(
                        fontSize: 14, height: 1.6, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 12),
                CompletionGrowthActions(
                  achievementTitle: 'وسام حافظ الأذكار 🎖️',
                  achievementContent:
                      'أتممت بحمد الله أذكار ${widget.title} اليوم\n«أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ»',
                  achievementSubtitle: 'ذكّر غيرك بالأذكار • تطبيق رفيق المسلم',
                ),
              ],
            ),
          ),
          actions: [
            Center(
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                child: const Text("الحمد لله 🤲",
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      );
    }
  }

  void _increment(int index) {
    if (index < 0 || index >= _visibleAthkar.length) return;
    final item = _visibleAthkar[index];
    if (item.current >= item.count) return;

    HapticFeedback.lightImpact();

    if (_removingItems.contains(item)) return;

    setState(() {
      item.current++;
    });
    _saveProgress();
    final allIdx = _allAthkar.indexOf(item);
    if (allIdx != -1) {
      AthkarAudioService.instance.syncItemProgress(
        _audioCategoryKey,
        allIdx,
        item.current,
      );
    }

    if (item.current >= item.count) {
      HapticFeedback.mediumImpact();
      if (!_showCompleted) {
        _scheduleRemovalSequence(item);
      }
    }

    _checkCelebration();
  }

  void _scheduleRemovalSequence(DhikrItem item) async {
    if (_focusMode) {
      await Future.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;
      setState(() {
        _visibleAthkar.remove(item);
        _focusIndex = _clampFocusIndex(_focusIndex, _visibleAthkar.length);
      });
      return;
    }

    if (!mounted) return;

    setState(() {
      _removingItems.add(item);
    });

    await Future.delayed(_removeDuration);
    if (!mounted) return;

    setState(() {
      _visibleAthkar.remove(item);
      _removingItems.remove(item);
      _focusIndex = _clampFocusIndex(_focusIndex, _visibleAthkar.length);
    });
    _maybeScrollToTop();
  }

  bool get _allDone {
    final mandatory = _allAthkar.where((item) => !item.isOptional).toList();
    final targetList = mandatory.isNotEmpty ? mandatory : _allAthkar;
    return targetList.isNotEmpty &&
        targetList.every((item) => item.current >= item.count);
  }

  int get _totalTarget => _allAthkar
      .where((item) => !item.isOptional)
      .fold(0, (sum, item) => sum + item.count);

  int get _totalCurrent => _allAthkar
      .where((item) => !item.isOptional)
      .fold(0, (sum, item) => sum + item.current.clamp(0, item.count));

  double get _overallProgress {
    final total = _totalTarget;
    if (total == 0) return 0;
    return _totalCurrent / total;
  }

  String get _fallbackReward => _isSleepAthkar
      ? 'ذكر من أذكار النوم'
      : widget.isMorning
          ? 'ذكر عظيم من أذكار الصباح'
          : 'ذكر عظيم من أذكار المساء';

  Future<void> _syncCurrentAthkarCompletion() async {
    if (_allDone) {
      final streakType =
          _isSleepAthkar ? 'sleep' : (widget.isMorning ? 'morning' : 'evening');
      await AthkarTrackingService.syncStreakWithStorage(streakType);
      if (!_isSleepAthkar) {
        await AthkarTrackingService.markCompleted(isMorning: widget.isMorning);
      }
      if (mounted && !_isSleepAthkar) {
        try {
          final tasksVm = Provider.of<TasksViewModel>(context, listen: false);
          final taskTitle = widget.isMorning ? kAthkarMorning : kAthkarEvening;
          final idx = tasksVm.tasks.indexWhere((t) => t.name == taskTitle);
          if (idx != -1) {
            tasksVm.toggleTask(idx, completionValue: true);
          }
        } catch (_) {}
      }
    }
    if (!mounted) return;
    try {
      await Provider.of<AthkarViewModel>(context, listen: false)
          .loadDailyData();
    } catch (_) {}
  }

  Future<void> _switchAthkarPeriod() async {
    if (_isSleepAthkar || _isSwitchingPeriod) return;
    _isSwitchingPeriod = true;
    HapticFeedback.selectionClick();
    await _syncCurrentAthkarCompletion();
    if (!mounted) {
      _isSwitchingPeriod = false;
      return;
    }
    final nextIsMorning = !widget.isMorning;
    final nextTitle = nextIsMorning ? kAthkarMorning : kAthkarEvening;

    Navigator.pushReplacement(
      context,
      PageRouteBuilder<bool>(
        pageBuilder: (_, __, ___) => _AthkarPeriodTransitionScreen(
          nextTitle: nextTitle,
          nextIsMorning: nextIsMorning,
          isDark: _isNightMode,
        ),
        transitionDuration: const Duration(milliseconds: 220),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: animation,
          child: child,
        ),
      ),
    );
  }

  Future<void> _exitScreen() async {
    await _syncCurrentAthkarCompletion();
    if (!mounted) return;
    Navigator.of(context).pop(_allDone);
  }

  void _toggleTheme() {
    setState(() {
      _manualThemeOverride = true;
      _isNightMode = !_isNightMode;
      _updateCachedTheme();
    });
  }

  bool _isSurahMulkItem(DhikrItem item) =>
      _isSleepAthkar && item.text.contains('الْمُلْكِ');

  void _markItemCompleted(DhikrItem item) {
    if (item.current >= item.count) return;
    HapticFeedback.mediumImpact();
    setState(() {
      item.current = item.count;
    });
    _saveProgress();
    final allIdx = _allAthkar.indexOf(item);
    if (allIdx != -1) {
      AthkarAudioService.instance.syncItemProgress(
        _audioCategoryKey,
        allIdx,
        item.current,
      );
    }
    if (!_showCompleted) {
      _scheduleRemovalSequence(item);
    }
    _checkCelebration();
  }

  void _openSurahMulkReader(DhikrItem item) {
    final surahMulk = QuranData.surahs.firstWhere(
      (s) => s.number == 67,
      orElse: () => QuranData.surahs.first,
    );
    final startPage = QuranPageMapping.surahStartPage[67] ?? 562;
    Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => QuranSurahReaderScreen(
          surah: surahMulk,
          initialPage: startPage,
          singleSurahOnly: true,
          isCompleted: item.current >= item.count,
          onMarkCompleted: () => _markItemCompleted(item),
        ),
      ),
    );
  }

  Widget _buildDhikrCard(
    DhikrItem item,
    int visibleIndex, {
    required bool isFocus,
  }) {
    final isSurahMulk = _isSurahMulkItem(item);
    final allIndex = _allAthkar.indexOf(item);
    final VoidCallback? openAction =
        isSurahMulk ? () => _openSurahMulkReader(item) : null;
    final String? actionLabel =
        isSurahMulk ? 'اقرأ سورة الملك في المصحف 📖' : null;

    if (!item.hasAudio || allIndex == -1) {
      return DhikrCard(
        item: item,
        index: visibleIndex,
        displayNumber: allIndex + 1,
        totalCount: _allAthkar.length,
        isFocus: isFocus,
        isMorning: widget.isMorning,
        isSleep: _isSleepAthkar,
        trueBlackMode: _isNightMode,
        fontScale: _fontScale,
        fallbackReward: _fallbackReward,
        onIncrement: _increment,
        onOpenAction: openAction,
        actionLabel: actionLabel,
      );
    }

    return ValueListenableBuilder<AthkarPlaybackState>(
      valueListenable: AthkarAudioService.instance.stateNotifier,
      builder: (context, playback, _) {
        final isSameTrack = playback.categoryKey == _audioCategoryKey &&
            playback.allIndex == allIndex;
        final isPlaying = isSameTrack &&
            playback.status == AthkarPlaybackStatus.playing;
        final isLoading = isSameTrack &&
            playback.status == AthkarPlaybackStatus.loading;

        return DhikrCard(
          item: item,
          index: visibleIndex,
          displayNumber: allIndex + 1,
          totalCount: _allAthkar.length,
          isFocus: isFocus,
          isMorning: widget.isMorning,
          isSleep: _isSleepAthkar,
          trueBlackMode: _isNightMode,
          fontScale: _fontScale,
          fallbackReward: _fallbackReward,
          onIncrement: _increment,
          onOpenAction: openAction,
          actionLabel: actionLabel,
          isAudioPlaying: isPlaying,
          isAudioLoading: isLoading,
          onPlayAudio: () => AthkarAudioService.instance.playSingle(
            categoryKey: _audioCategoryKey,
            categoryTitle: widget.title,
            items: _allAthkar,
            allIndex: allIndex,
          ),
        );
      },
    );
  }

  Widget _buildAnimatedItem(BuildContext context, DhikrItem item, int index) {
    final isRemoving = _removingItems.contains(item);
    return AnimatedSwitcher(
      key: ObjectKey(item),
      duration: _removeDuration,
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeInBack,
      transitionBuilder: (child, animation) {
        return SizeTransition(
          sizeFactor: animation,
          alignment: AlignmentDirectional.topStart,
          child: FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(1.0, 0.0),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
        );
      },
      child: isRemoving
          ? const SizedBox.shrink(key: ValueKey('removed'))
          : KeyedSubtree(
              key: ObjectKey(item),
              child: _buildDhikrCard(item, index, isFocus: false),
            ),
    );
  }

  Widget _buildFocusSection(BuildContext context) {
    if (_visibleAthkar.isEmpty) {
      return AthkarEmptyState(
        isMorning: widget.isMorning,
        isNightMode: _isNightMode,
        showCompleted: _showCompleted,
        onShowCompleted: () => _toggleShowCompleted(true),
      );
    }

    final item = _visibleAthkar[_focusIndex];
    final isRemoving = _removingItems.contains(item);

    return Column(
      children: [
        AnimatedSwitcher(
          duration: _removeDuration,
          switchInCurve: Curves.easeOutBack,
          switchOutCurve: Curves.easeInBack,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: SizeTransition(
                sizeFactor: animation,
                alignment: AlignmentDirectional.topStart,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.8, end: 1.0).animate(animation),
                  child: child,
                ),
              ),
            );
          },
              child: isRemoving
              ? SizedBox.shrink(key: ValueKey('removed_${item.hashCode}'))
              : KeyedSubtree(
                  key: ObjectKey(item),
                  child: _buildDhikrCard(item, _focusIndex, isFocus: true),
                ),
        ),
        const SizedBox(height: 12),
        AthkarFocusNavigator(
          isMorning: widget.isMorning,
          isNightMode: _isNightMode,
          currentIndex: _focusIndex,
          totalCount: _visibleAthkar.length,
          onPrev: _focusIndex > 0 ? _goFocusPrev : null,
          onNext: _focusIndex + 1 < _visibleAthkar.length ? _goFocusNext : null,
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_focusMode) {
      return ListView(
        controller: _scrollController,
        padding: const EdgeInsets.all(12),
        children: [
          _buildTimeWindowBannerIfNeeded(),
          AthkarHeader(
            title: widget.title,
            isMorning: widget.isMorning,
            isSleep: _isSleepAthkar,
            totalTarget: _totalTarget,
            totalCurrent: _totalCurrent,
            progress: _overallProgress,
            allDone: _allDone,
            onSwitchPeriod: _isSleepAthkar ? null : _switchAthkarPeriod,
          ),
          AthkarControls(
            isMorning: widget.isMorning,
            isNightMode: _isNightMode,
            showCompleted: _showCompleted,
            focusMode: _focusMode,
            fontScale: _fontScale,
            minFontScale: _minFontScale,
            maxFontScale: _maxFontScale,
            onToggleShowCompleted: _toggleShowCompleted,
            onToggleFocusMode: () => _toggleFocusMode(!_focusMode),
            onFontScaleChanged: _setFontScale,
            onStepFont: _stepFont,
          ),
          _buildFocusSection(context),
        ],
      );
    }

    if (_visibleAthkar.isEmpty) {
      return ListView(
        controller: _scrollController,
        padding: const EdgeInsets.all(12),
        children: [
          _buildTimeWindowBannerIfNeeded(),
          AthkarHeader(
            title: widget.title,
            isMorning: widget.isMorning,
            isSleep: _isSleepAthkar,
            totalTarget: _totalTarget,
            totalCurrent: _totalCurrent,
            progress: _overallProgress,
            allDone: _allDone,
            onSwitchPeriod: _isSleepAthkar ? null : _switchAthkarPeriod,
          ),
          AthkarControls(
            isMorning: widget.isMorning,
            isNightMode: _isNightMode,
            showCompleted: _showCompleted,
            focusMode: _focusMode,
            fontScale: _fontScale,
            minFontScale: _minFontScale,
            maxFontScale: _maxFontScale,
            onToggleShowCompleted: _toggleShowCompleted,
            onToggleFocusMode: () => _toggleFocusMode(!_focusMode),
            onFontScaleChanged: _setFontScale,
            onStepFont: _stepFont,
          ),
          AthkarEmptyState(
            isMorning: widget.isMorning,
            isNightMode: _isNightMode,
            showCompleted: _showCompleted,
            onShowCompleted: () => _toggleShowCompleted(true),
          ),
        ],
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(12),
      itemCount: _visibleAthkar.length + 2,
      addAutomaticKeepAlives: true,
      addRepaintBoundaries: true,
      itemBuilder: (context, index) {
        if (index == 0) {
          return AthkarHeader(
            title: widget.title,
            isMorning: widget.isMorning,
            isSleep: _isSleepAthkar,
            totalTarget: _totalTarget,
            totalCurrent: _totalCurrent,
            progress: _overallProgress,
            allDone: _allDone,
            onSwitchPeriod: _isSleepAthkar ? null : _switchAthkarPeriod,
          );
        }
        if (index == 1) {
          return AthkarControls(
            isMorning: widget.isMorning,
            isNightMode: _isNightMode,
            showCompleted: _showCompleted,
            focusMode: _focusMode,
            fontScale: _fontScale,
            minFontScale: _minFontScale,
            maxFontScale: _maxFontScale,
            onToggleShowCompleted: _toggleShowCompleted,
            onToggleFocusMode: () => _toggleFocusMode(!_focusMode),
            onFontScaleChanged: _setFontScale,
            onStepFont: _stepFont,
          );
        }
        final dhikrIndex = index - 2;
        return _buildAnimatedItem(
          context,
          _visibleAthkar[dhikrIndex],
          dhikrIndex,
        );
      },
    );
  }

  Widget _buildTimeWindowBannerIfNeeded() {
    final now = DateTime.now();
    final isActive = widget.isMorning
        ? AthkarTimeHelper.isMorningWindow(now)
        : AthkarTimeHelper.isEveningWindow(now);

    if (isActive) return const SizedBox.shrink();

    final text = widget.isMorning
        ? 'تنويه: تصفح أذكار الصباح خارج وقتها المخصص (موعدها الفجر - الظهر)'
        : 'تنويه: تصفح أذكار المساء خارج وقتها المخصص (موعدها العصر - الليل)';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: Colors.amber, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: _isNightMode
                    ? Colors.amber.shade200
                    : Colors.amber.shade900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _resetProgress() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("إعادة البدء"),
        content: const Text("هل تريد تصفير العدادات والبدء من جديد؟"),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text("إلغاء")),
          ElevatedButton(
            onPressed: () {
              setState(() {
                for (var item in _allAthkar) {
                  item.current = 0;
                }
                _hasCelebrated = false;
                _removingItems.clear();
                _visibleAthkar = _filterVisible(_allAthkar);
                _focusIndex = 0;
              });
              _saveProgress();
              if (StorageService.isInitialized) {
                unawaited(
                  StorageService.instance.prefs.remove(_celebratedDateKey),
                );
              }
              AthkarAudioService.instance.syncAllProgress(
                _audioCategoryKey,
                _allAthkar,
              );
              if (AthkarAudioService.instance.state.categoryKey ==
                  _audioCategoryKey) {
                AthkarAudioService.instance.stop();
              }
              Navigator.pop(ctx);
            },
            child: const Text("تأكيد"),
          ),
        ],
      ),
    );
  }

  void _showTipsDialog(BuildContext context) {
    final isDark = _isNightMode;
    final accent = isDark
        ? const Color(0xFF2DD4BF)
        : (widget.isMorning && !_isSleepAthkar
            ? const Color(0xFF2E7D32)
            : const Color(0xFF3949AB));

    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          backgroundColor: isDark ? const Color(0xFF141A1E) : Colors.white,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.info_outline_rounded,
                        color: accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "دليل المزايا والاختصارات",
                        style: GoogleFonts.cairo(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildTipRow(
                  icon: Icons.touch_app_rounded,
                  accent: accent,
                  isDark: isDark,
                  title: "ضغطة مطوّلة على أي ذكر",
                  subtitle: "ينسخ نص الذكر تلقائياً ويفتح لك نافذة المشاركة النصية فوراً.",
                ),
                const SizedBox(height: 12),
                _buildTipRow(
                  icon: Icons.style_rounded,
                  accent: accent,
                  isDark: isDark,
                  title: "أيقونة البطاقات عند كل ذكر",
                  subtitle: "تحوّل الذكر إلى بطاقة إيمانية مصممة يمكنك حفظها ومشاركتها كصورة.",
                ),
                const SizedBox(height: 12),
                _buildTipRow(
                  icon: Icons.check_circle_outline_rounded,
                  accent: accent,
                  isDark: isDark,
                  title: "الضغط العادي على البطاقة",
                  subtitle: "يزيد عداد الذكر، وعند اكتمال العدد يختفي تلقائياً (ويمكنك إظهاره من الأعلى).",
                ),
                const SizedBox(height: 12),
                _buildTipRow(
                  icon: Icons.info_outline_rounded,
                  accent: Colors.amber.shade700,
                  isDark: isDark,
                  title: "الضغط على شريط الفضل الأصفر",
                  subtitle: "يعرض لك الشرح التفصيلي لفضل الذكر والمرجع الديني الموثق الخاص به.",
                ),
                const SizedBox(height: 12),
                _buildTipRow(
                  icon: Icons.center_focus_strong_rounded,
                  accent: accent,
                  isDark: isDark,
                  title: "وضع التركيز وتكبير الخط",
                  subtitle: "من شريط التحكم يمكنك عرض ذكر واحد بتركيز كامل أو تعديل حجم الخط.",
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      "فهمت، شكراً",
                      style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTipRow({
    required IconData icon,
    required Color accent,
    required bool isDark,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.cairo(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  height: 1.45,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _cachedTheme ?? ThemeData(),
      child: Builder(builder: (context) {
        final isDark = _isNightMode;

        final appBarColor =
            isDark ? context.appHeaderBg : context.primaryColor;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            _exitScreen();
          },
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              backgroundColor: context.appScaffoldBg,
              appBar: AppBar(
                title: Text(
                  widget.title,
                  style: GoogleFonts.cairo(
                    fontWeight: FontWeight.bold,
                    color: isDark ? const Color(0xFFFDE68A) : Colors.white,
                  ),
                ),
                backgroundColor: appBarColor,
                foregroundColor:
                    isDark ? const Color(0xFFFDE68A) : Colors.white,
                systemOverlayStyle: SystemUiOverlayStyle.light,
                elevation: 0,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _exitScreen,
                ),
                actions: [
                  ValueListenableBuilder<AthkarPlaybackState>(
                    valueListenable: AthkarAudioService.instance.stateNotifier,
                    builder: (context, playback, _) {
                      final isSameCategory = playback.isActive &&
                          playback.categoryKey == _audioCategoryKey;
                      final isPlaying = isSameCategory &&
                          playback.status == AthkarPlaybackStatus.playing;
                      final isLoading = isSameCategory &&
                          playback.status == AthkarPlaybackStatus.loading;
                      return IconButton(
                        icon: isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                isPlaying
                                    ? Icons.pause_circle_outline_rounded
                                    : Icons.headphones_rounded,
                              ),
                        tooltip: isPlaying
                            ? "إيقاف التشغيل المتواصل"
                            : "تشغيل الأذكار متواصلة",
                        onPressed:
                            _isLoading ? null : _togglePlayContinuousAudio,
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.info_outline_rounded),
                    tooltip: "دليل المزايا",
                    onPressed: () => _showTipsDialog(context),
                  ),
                  IconButton(
                    icon: const Icon(Icons.restart_alt),
                    tooltip: "إعادة البدء",
                    onPressed: _resetProgress,
                  ),
                  IconButton(
                    icon: Icon(isDark
                        ? Icons.wb_sunny_outlined
                        : Icons.nights_stay_outlined),
                    tooltip: "تبديل الوضع",
                    onPressed: _toggleTheme,
                  ),
                ],
              ),
              body: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: context.appBgGradient,
                        ),
                      ),
                      child: Column(
                        children: [
                          Expanded(child: _buildContent(context)),
                          AthkarAudioMiniPlayer(
                            isMorning: widget.isMorning,
                            isSleep: _isSleepAthkar,
                            isDark: _isNightMode,
                            onTapTrack: _jumpToActiveAudioCard,
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        );
      }),
    );
  }
}

class _AthkarPeriodTransitionScreen extends StatefulWidget {
  final String nextTitle;
  final bool nextIsMorning;
  final bool isDark;

  const _AthkarPeriodTransitionScreen({
    required this.nextTitle,
    required this.nextIsMorning,
    required this.isDark,
  });

  @override
  State<_AthkarPeriodTransitionScreen> createState() =>
      _AthkarPeriodTransitionScreenState();
}

class _AthkarPeriodTransitionScreenState
    extends State<_AthkarPeriodTransitionScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..forward();
    _navigationTimer = Timer(const Duration(milliseconds: 2000), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        PageRouteBuilder<bool>(
          pageBuilder: (_, __, ___) => AthkarDetailsScreen(
            title: widget.nextTitle,
            isMorning: widget.nextIsMorning,
          ),
          transitionDuration: const Duration(milliseconds: 350),
          transitionsBuilder: (_, animation, __, child) => FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: child,
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    final isMorning = widget.nextIsMorning;
    final isDark = widget.isDark;

    final screenColors = isMorning
        ? (isDark
            ? const [Color(0xFF1F1608), Color(0xFF11181C)]
            : const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)])
        : (isDark
            ? const [Color(0xFF070D19), Color(0xFF0F1E2E)]
            : const [Color(0xFF0F172A), Color(0xFF1E3A5F)]);
    final titleColor = isMorning
        ? (isDark ? goldLight : const Color(0xFF78350F))
        : Colors.white;
    final subtitleColor = isMorning
        ? (isDark ? Colors.white70 : const Color(0xFF92400E))
        : Colors.white70;
    final emblemColor = isMorning
        ? (isDark ? goldLight : const Color(0xFFD97706))
        : const Color(0xFF93C5FD);
    final haloColor = isMorning
        ? gold.withValues(alpha: 0.25)
        : const Color(0xFF60A5FA).withValues(alpha: 0.22);

    return PopScope(
      canPop: false,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: screenColors,
              ),
            ),
            child: Center(
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1.04).animate(
                  CurvedAnimation(
                    parent: _controller,
                    curve: Curves.easeOutCubic,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 118,
                      height: 118,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: haloColor,
                        border: Border.all(
                          color: emblemColor.withValues(alpha: 0.6),
                          width: 1.6,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: haloColor,
                            blurRadius: 30,
                            spreadRadius: 8,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Container(
                          width: 86,
                          height: 86,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: emblemColor.withValues(alpha: 0.16),
                          ),
                          child: Icon(
                            isMorning
                                ? Icons.wb_sunny_rounded
                                : Icons.nights_stay_rounded,
                            color: emblemColor,
                            size: 48,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      isMorning ? 'أذكار الصباح' : 'أذكار المساء',
                      style: GoogleFonts.cairo(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isMorning
                          ? 'إشراق ويقين بذكر الله'
                          : 'سكينة المساء وحفظ الرحمن',
                      style: GoogleFonts.cairo(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: subtitleColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
