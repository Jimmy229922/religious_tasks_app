import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/models/quran_reciter.dart';
import 'package:religious_tasks_app/features/quran/services/quran_audio_service.dart';
import 'package:religious_tasks_app/features/quran/theme/mushaf_reader_theme.dart';

Future<void> showQuranReciterPickerSheet(
  BuildContext context, {
  required bool isDark,
}) async {
  final theme = MushafReaderTheme.of(isDark);
  final surface = isDark ? const Color(0xFF15202B) : const Color(0xFFFFFBF2);
  final current = QuranAudioService.instance.currentReciter;

  final selected = await showModalBottomSheet<QuranReciter>(
    context: context,
    backgroundColor: surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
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
                  Icon(
                    Icons.record_voice_over_rounded,
                    color: theme.indicatorAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'اختر قارئ التلاوة',
                      style: GoogleFonts.cairo(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: theme.primaryText,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: theme.secondaryText),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              Divider(color: theme.divider, height: 14),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: QuranReciters.all.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, index) {
                    final reciter = QuranReciters.all[index];
                    final isSelected = reciter.id == current.id;
                    return Material(
                      color: isSelected
                          ? theme.indicatorAccent.withValues(alpha: 0.14)
                          : theme.chipUnselectedBackground,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.pop(ctx, reciter),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? theme.indicatorAccent
                                  : theme.divider.withValues(alpha: 0.7),
                              width: isSelected ? 1.4 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.volume_up_rounded,
                                color: isSelected
                                    ? theme.indicatorAccent
                                    : theme.secondaryText,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      reciter.name,
                                      style: GoogleFonts.cairo(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: theme.primaryText,
                                      ),
                                    ),
                                    Text(
                                      reciter.subtitle,
                                      style: GoogleFonts.cairo(
                                        fontSize: 11,
                                        color: theme.secondaryText,
                                      ),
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

  if (selected != null) {
    await QuranAudioService.instance.setReciter(selected);
  }
}

const List<int> kQuranRepeatOptions = <int>[1, 2, 3, 5, 0];

String formatQuranRepeatLabel(int target, {bool compact = false}) {
  if (target <= 0) return compact ? '∞' : 'دائم ∞';
  final digits = QuranTextFormatter.toArabicDigits(target.toString());
  if (compact) return '$digits×';
  switch (target) {
    case 1:
      return 'مرة';
    case 2:
      return 'مرتين';
    default:
      return '$digits مرات';
  }
}

Widget buildQuranRepeatChipRow({
  required MushafReaderTheme theme,
  required int selected,
  required ValueChanged<int> onSelected,
  bool compact = false,
}) {
  return Wrap(
    spacing: 6,
    runSpacing: 6,
    children: kQuranRepeatOptions.map((value) {
      final isSelected = selected == value;
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onSelected(value),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 9 : 11,
            vertical: compact ? 5 : 6,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? theme.indicatorAccent.withValues(alpha: 0.16)
                : theme.chipUnselectedBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? theme.indicatorAccent
                  : theme.divider.withValues(alpha: 0.75),
              width: isSelected ? 1.3 : 1,
            ),
          ),
          child: Text(
            formatQuranRepeatLabel(value, compact: compact),
            style: GoogleFonts.cairo(
              fontSize: compact ? 11.5 : 12,
              fontWeight: FontWeight.bold,
              color: isSelected ? theme.indicatorAccent : theme.primaryText,
            ),
          ),
        ),
      );
    }).toList(growable: false),
  );
}

Future<({QuranPlaybackScope scope, int ayahRepeat, int pageRepeat})?>
    showQuranPlaybackOptionsSheet(
  BuildContext context, {
  required bool isDark,
  required int pageNumber,
  bool isLiveUpdate = false,
  bool allowSingleAyahMode = false,
  QuranPlaybackScope initialScope = QuranPlaybackScope.continuous,
  int initialAyahRepeat = 1,
  int initialPageRepeat = 1,
}) {
  final theme = MushafReaderTheme.of(isDark);
  final surface = isDark ? const Color(0xFF15202B) : const Color(0xFFFFFBF2);
  QuranPlaybackScope selectedScope = (!allowSingleAyahMode &&
          initialScope == QuranPlaybackScope.singleAyah)
      ? QuranPlaybackScope.continuous
      : initialScope;
  int selectedAyahRepeat = initialAyahRepeat;
  int selectedPageRepeat = initialPageRepeat;
  final arabicPage = QuranTextFormatter.toArabicDigits(pageNumber.toString());

  Widget buildScopeChip({
    required QuranPlaybackScope value,
    required String label,
    required IconData icon,
    required void Function(VoidCallback) setSheetState,
  }) {
    final isSelected = selectedScope == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setSheetState(() => selectedScope = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? theme.indicatorAccent.withValues(alpha: 0.16)
                : theme.chipUnselectedBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? theme.indicatorAccent
                  : theme.divider.withValues(alpha: 0.75),
              width: isSelected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? theme.indicatorAccent : theme.secondaryText,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color:
                        isSelected ? theme.indicatorAccent : theme.primaryText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<
      ({QuranPlaybackScope scope, int ayahRepeat, int pageRepeat})>(
    context: context,
    backgroundColor: surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheetState) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.repeat_rounded,
                      color: theme.indicatorAccent,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isLiveUpdate
                            ? 'تعديل التكرار ونظام التلاوة'
                            : 'خيارات الاستماع والحفظ (ص $arabicPage)',
                        style: GoogleFonts.cairo(
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                          color: theme.primaryText,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: theme.secondaryText,
                      ),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                Divider(color: theme.divider, height: 14),
                Text(
                  'نظام التلاوة',
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: theme.secondaryText,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (allowSingleAyahMode) ...[
                      buildScopeChip(
                        value: QuranPlaybackScope.singleAyah,
                        label: 'آية',
                        icon: Icons.audiotrack_rounded,
                        setSheetState: setSheetState,
                      ),
                      const SizedBox(width: 6),
                    ],
                    buildScopeChip(
                      value: QuranPlaybackScope.pageLoop,
                      label: 'تكرار الصفحة',
                      icon: Icons.auto_stories_rounded,
                      setSheetState: setSheetState,
                    ),
                    const SizedBox(width: 6),
                    buildScopeChip(
                      value: QuranPlaybackScope.continuous,
                      label: 'متواصلة',
                      icon: Icons.all_inclusive_rounded,
                      setSheetState: setSheetState,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  selectedScope == QuranPlaybackScope.singleAyah
                      ? 'تكرار الآية'
                      : 'تكرار كل آية قبل الانتقال للتالية',
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: theme.secondaryText,
                  ),
                ),
                const SizedBox(height: 8),
                buildQuranRepeatChipRow(
                  theme: theme,
                  selected: selectedAyahRepeat,
                  onSelected: (val) =>
                      setSheetState(() => selectedAyahRepeat = val),
                ),
                if (selectedScope == QuranPlaybackScope.pageLoop) ...[
                  const SizedBox(height: 14),
                  Text(
                    'تكرار الصفحة بالكامل (ص $arabicPage)',
                    style: GoogleFonts.cairo(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: theme.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  buildQuranRepeatChipRow(
                    theme: theme,
                    selected: selectedPageRepeat,
                    onSelected: (val) =>
                        setSheetState(() => selectedPageRepeat = val),
                  ),
                ],
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(
                      ctx,
                      (
                        scope: selectedScope,
                        ayahRepeat: selectedAyahRepeat,
                        pageRepeat: selectedPageRepeat,
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.indicatorAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: Icon(
                    isLiveUpdate
                        ? Icons.check_rounded
                        : Icons.play_arrow_rounded,
                  ),
                  label: Text(
                    isLiveUpdate ? 'تطبيق الآن' : 'ابدأ التلاوة الآن',
                    style: GoogleFonts.cairo(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class QuranAudioMiniPlayer extends StatelessWidget {
  final bool isDark;
  final Color accentColor;
  final int? currentPage;

  const QuranAudioMiniPlayer({
    super.key,
    required this.isDark,
    required this.accentColor,
    this.currentPage,
  });

  String _surahNameFor(int? surahNumber) {
    if (surahNumber == null) return '';
    for (final s in QuranData.surahs) {
      if (s.number == surahNumber) return s.name;
    }
    return '';
  }

  String _scopeChipText(QuranPlaybackState state) {
    switch (state.scope) {
      case QuranPlaybackScope.singleAyah:
        return 'آية';
      case QuranPlaybackScope.continuous:
        return 'متواصل';
      case QuranPlaybackScope.pageLoop:
        if (state.pageRepeatTarget <= 0) return 'صفحة ∞';
        if (state.pageRepeatTarget == 1) return 'صفحة';
        final cur = QuranTextFormatter.toArabicDigits(
          state.currentPageRepeat.toString(),
        );
        final tot = QuranTextFormatter.toArabicDigits(
          state.pageRepeatTarget.toString(),
        );
        return 'صفحة $cur/$tot';
    }
  }

  String _ayahRepeatChipText(QuranPlaybackState state) {
    if (state.ayahRepeatTarget <= 0) {
      if (state.currentAyahRepeat > 1) {
        final cur = QuranTextFormatter.toArabicDigits(
          state.currentAyahRepeat.toString(),
        );
        return '$cur ∞';
      }
      return '∞';
    }
    if (state.ayahRepeatTarget == 1) {
      return '${QuranTextFormatter.toArabicDigits('1')}×';
    }
    final cur = QuranTextFormatter.toArabicDigits(
      state.currentAyahRepeat.toString(),
    );
    final tot = QuranTextFormatter.toArabicDigits(
      state.ayahRepeatTarget.toString(),
    );
    return '$cur/$tot×';
  }

  @override
  Widget build(BuildContext context) {
    final theme = MushafReaderTheme.of(isDark);
    return ValueListenableBuilder<QuranPlaybackState>(
      valueListenable: QuranAudioService.instance.stateNotifier,
      builder: (context, state, _) {
        if (!state.isActive) return const SizedBox.shrink();

        final surahName = _surahNameFor(state.surahNumber);
        final arabicAyah = state.ayahNumber != null
            ? QuranTextFormatter.toArabicDigits(state.ayahNumber.toString())
            : '';
        final isLoading = state.status == QuranPlaybackStatus.loading;
        final isPlaying = state.status == QuranPlaybackStatus.playing;
        final isError = state.status == QuranPlaybackStatus.error;

        final hasPrevious = state.surahNumber != null &&
            state.ayahNumber != null &&
            QuranAudioService.previousAyahCoordinates(
                  state.surahNumber!,
                  state.ayahNumber!,
                  singleSurahOnly: state.singleSurahOnly,
                ) !=
                null;
        final hasNext = state.surahNumber != null &&
            state.ayahNumber != null &&
            QuranAudioService.nextAyahCoordinates(
                  state.surahNumber!,
                  state.ayahNumber!,
                  singleSurahOnly: state.singleSurahOnly,
                ) !=
                null;

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Material(
            color: Colors.transparent,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 14),
              padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
              decoration: BoxDecoration(
                color: theme.indicatorBackground.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isError
                      ? Colors.redAccent.withValues(alpha: 0.65)
                      : theme.indicatorBorder,
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.16),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              surahName.isNotEmpty
                                  ? 'سورة $surahName • آية $arabicAyah'
                                  : 'جاري تجهيز التلاوة...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.cairo(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: theme.primaryText,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Flexible(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => showQuranReciterPickerSheet(
                                      context,
                                      isDark: isDark,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 2,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.record_voice_over_rounded,
                                            size: 13,
                                            color: theme.indicatorAccent,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              state.reciter.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.cairo(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: theme.indicatorAccent,
                                              ),
                                            ),
                                          ),
                                          Icon(
                                            Icons.arrow_drop_down_rounded,
                                            size: 16,
                                            color: theme.indicatorAccent,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () async {
                                    final resolvedPage = currentPage ??
                                        state.loopPageNumber ??
                                        ((state.surahNumber != null &&
                                                state.ayahNumber != null)
                                            ? QuranAudioService.pageForVerse(
                                                state.surahNumber!,
                                                state.ayahNumber!,
                                              )
                                            : 1);
                                    final chosen =
                                        await showQuranPlaybackOptionsSheet(
                                      context,
                                      isDark: isDark,
                                      pageNumber: resolvedPage,
                                      isLiveUpdate: true,
                                      allowSingleAyahMode: true,
                                      initialScope: state.scope,
                                      initialAyahRepeat: state.ayahRepeatTarget,
                                      initialPageRepeat: state.pageRepeatTarget,
                                    );
                                    if (chosen != null) {
                                      QuranAudioService.instance
                                          .updatePlaybackOptions(
                                        scope: chosen.scope,
                                        ayahRepeatTarget: chosen.ayahRepeat,
                                        pageRepeatTarget: chosen.pageRepeat,
                                        currentPage: resolvedPage,
                                      );
                                    }
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: state.continuous
                                              ? theme.indicatorAccent
                                                  .withValues(alpha: 0.16)
                                              : theme.divider
                                                  .withValues(alpha: 0.25),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          _scopeChipText(state),
                                          style: GoogleFonts.cairo(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: state.continuous
                                                ? theme.indicatorAccent
                                                : theme.secondaryText,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: state.ayahRepeatTarget != 1
                                              ? theme.indicatorAccent
                                                  .withValues(alpha: 0.16)
                                              : theme.divider
                                                  .withValues(alpha: 0.25),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          _ayahRepeatChipText(state),
                                          style: GoogleFonts.cairo(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: state.ayahRepeatTarget != 1
                                                ? theme.indicatorAccent
                                                : theme.secondaryText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              tooltip: 'الآية السابقة',
                              onPressed: hasPrevious
                                  ? () => QuranAudioService.instance
                                      .previousAyah()
                                  : null,
                              icon: Icon(
                                Icons.skip_previous_rounded,
                                color: hasPrevious
                                    ? theme.actionIcon
                                    : theme.secondaryText.withValues(alpha: 0.4),
                                size: 22,
                              ),
                            ),
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: theme.indicatorAccent,
                                shape: BoxShape.circle,
                              ),
                              child: isLoading
                                  ? const Padding(
                                      padding: EdgeInsets.all(9),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : IconButton(
                                      padding: EdgeInsets.zero,
                                      tooltip: isError
                                          ? 'إعادة المحاولة'
                                          : (isPlaying ? 'إيقاف مؤقت' : 'تشغيل'),
                                      onPressed: () => QuranAudioService
                                          .instance
                                          .togglePlayPause(),
                                      icon: Icon(
                                        isError
                                            ? Icons.refresh_rounded
                                            : (isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded),
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              tooltip: 'الآية التالية',
                              onPressed: hasNext
                                  ? () => QuranAudioService.instance.nextAyah()
                                  : null,
                              icon: Icon(
                                Icons.skip_next_rounded,
                                color: hasNext
                                    ? theme.actionIcon
                                    : theme.secondaryText.withValues(alpha: 0.4),
                                size: 22,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 30,
                          minHeight: 30,
                        ),
                        tooltip: 'إغلاق المشغل',
                        onPressed: () => QuranAudioService.instance.stop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 19,
                          color: theme.secondaryText,
                        ),
                      ),
                    ],
                  ),
                  if (isError && state.errorMessage != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 14,
                          color: Colors.redAccent,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            state.errorMessage!,
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.redAccent,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => QuranAudioService.instance.retry(),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'إعادة المحاولة',
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: theme.indicatorAccent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
