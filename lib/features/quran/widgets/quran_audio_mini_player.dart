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

class QuranAudioMiniPlayer extends StatelessWidget {
  final bool isDark;
  final Color accentColor;

  const QuranAudioMiniPlayer({
    super.key,
    required this.isDark,
    required this.accentColor,
  });

  String _surahNameFor(int? surahNumber) {
    if (surahNumber == null) return '';
    for (final s in QuranData.surahs) {
      if (s.number == surahNumber) return s.name;
    }
    return '';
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
                                  onTap: () => QuranAudioService.instance
                                      .setContinuous(!state.continuous),
                                  child: Container(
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
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      state.continuous ? 'متواصل' : 'آية',
                                      style: GoogleFonts.cairo(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: state.continuous
                                            ? theme.indicatorAccent
                                            : theme.secondaryText,
                                      ),
                                    ),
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
