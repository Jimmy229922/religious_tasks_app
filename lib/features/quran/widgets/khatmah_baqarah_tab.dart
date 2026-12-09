import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/models/quran_reciter.dart';
import 'package:religious_tasks_app/features/quran/services/baqarah_daily_khatmah_service.dart';
import 'package:religious_tasks_app/features/quran/services/quran_audio_service.dart';

class KhatmahBaqarahTab extends StatelessWidget {
  final bool isDark;
  final Color emerald;
  final Color emeraldDark;
  final Color gold;
  final BaqarahDailyState dailyState;
  final void Function(BaqarahSection section) onOpenSection;
  final Future<void> Function(int sectionNumber, bool nextValue) onToggleSection;
  final Future<void> Function(BaqarahSection section) onPlaySectionAudio;
  final VoidCallback onPickReciter;
  final VoidCallback onResetToday;

  const KhatmahBaqarahTab({
    super.key,
    required this.isDark,
    required this.emerald,
    required this.emeraldDark,
    required this.gold,
    required this.dailyState,
    required this.onOpenSection,
    required this.onToggleSection,
    required this.onPlaySectionAudio,
    required this.onPickReciter,
    required this.onResetToday,
  });

  String _remainingTodayLabel() {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    final diff = midnight.difference(now);
    final hours = diff.inHours;
    final mins = diff.inMinutes.remainder(60);
    final hAr = QuranTextFormatter.toArabicDigits(hours.toString());
    final mAr = QuranTextFormatter.toArabicDigits(mins.toString());
    return 'متبقي على انتهاء اليوم: $hAr س و $mAr د';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeroCard(),
        const SizedBox(height: 12),
        _buildActiveAudioStrip(),
        ...BaqarahDailyKhatmahService.sections.map(
          (section) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildSectionCard(section),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCard() {
    final completedAr = QuranTextFormatter.toArabicDigits(
      dailyState.completedCount.toString(),
    );
    final totalSectionsAr = QuranTextFormatter.toArabicDigits(
      BaqarahDailyKhatmahService.sections.length.toString(),
    );
    final percentInt = (dailyState.progressRatio * 100).round();
    final percentAr = QuranTextFormatter.toArabicDigits(percentInt.toString());
    final khatmahsAr = QuranTextFormatter.toArabicDigits(
      dailyState.totalCompletedCount.toString(),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: emerald.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.auto_stories_rounded,
                  color: isDark ? Colors.tealAccent : emerald,
                  size: 22,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ختمة سورة البقرة في يوم',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '١٠ صفحات متوازنة • ٢٨٦ آية • تتجدد يومياً',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: gold.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: gold.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.emoji_events_rounded, size: 14, color: gold),
                    const SizedBox(width: 4),
                    Text(
                      '$khatmahsAr ختمة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? Colors.amber.shade200
                            : const Color(0xFF92400E),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                'إنجاز اليوم: $completedAr من $totalSectionsAr صفحات',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Text(
                '$percentAr٪',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.tealAccent : emerald,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: dailyState.progressRatio,
              minHeight: 8,
              backgroundColor:
                  isDark ? Colors.white10 : emerald.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(
                dailyState.isTodayCompleted
                    ? const Color(0xFF16A34A)
                    : emerald,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E2B3C)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 15,
                        color: isDark ? Colors.white60 : Colors.grey.shade700,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _remainingTodayLabel(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            color:
                                isDark ? Colors.white70 : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<QuranReciter>(
                valueListenable: QuranAudioService.instance.reciterNotifier,
                builder: (context, reciter, _) {
                  return InkWell(
                    onTap: onPickReciter,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: emerald.withValues(alpha: isDark ? 0.18 : 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: emerald.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.record_voice_over_rounded,
                            size: 14,
                            color: isDark ? Colors.tealAccent : emerald,
                          ),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 105),
                            child: Text(
                              reciter.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.tealAccent : emerald,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          if (dailyState.isTodayCompleted) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A)
                    .withValues(alpha: isDark ? 0.18 : 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    color: Color(0xFF16A34A),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'تقبل الله! أتممت ختمة سورة البقرة في يوم واحد ✓',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onResetToday,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'ختمة جديدة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.tealAccent : emeraldDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (dailyState.missedYesterdayCount != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: isDark ? 0.16 : 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.orange.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.refresh_rounded,
                    color: Colors.orange,
                    size: 19,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'لم تكتمل محاولة أمس (أنجزت ${QuranTextFormatter.toArabicDigits(dailyState.missedYesterdayCount.toString())} من ١٠) — تصفّر العداد لبدء تحدي اليوم من جديد',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.orange.shade200
                            : const Color(0xFF9A3412),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveAudioStrip() {
    return ValueListenableBuilder<QuranPlaybackState>(
      valueListenable: QuranAudioService.instance.stateNotifier,
      builder: (context, state, _) {
        if (!state.isActive || state.surahNumber != 2) {
          return const SizedBox.shrink();
        }
        final ayahAr = QuranTextFormatter.toArabicDigits(
          (state.ayahNumber ?? 1).toString(),
        );
        final isPlaying = state.status == QuranPlaybackStatus.playing;
        final isLoading = state.status == QuranPlaybackStatus.loading;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF152635) : const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: emerald.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => QuranAudioService.instance.previousAyah(),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => QuranAudioService.instance.togglePlayPause(),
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
                onPressed: () => QuranAudioService.instance.nextAyah(),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'سورة البقرة • الآية $ayahAr',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      state.status == QuranPlaybackStatus.error &&
                              state.errorMessage != null
                          ? state.errorMessage!
                          : state.reciter.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        color: state.status == QuranPlaybackStatus.error
                            ? Colors.redAccent
                            : (isDark ? Colors.white70 : Colors.grey.shade700),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.stop_rounded, size: 20),
                onPressed: () => QuranAudioService.instance.stop(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSectionCard(BaqarahSection section) {
    final isDone = dailyState.completedSections.contains(section.number);
    final stoppedAyah = dailyState.bookmarkedAyahs[section.number];
    final numAr = QuranTextFormatter.toArabicDigits(section.number.toString());
    final startAr =
        QuranTextFormatter.toArabicDigits(section.startAyah.toString());
    final endAr =
        QuranTextFormatter.toArabicDigits(section.endAyah.toString());
    final countAr =
        QuranTextFormatter.toArabicDigits(section.ayahCount.toString());

    return Container(
      decoration: BoxDecoration(
        color: isDone
            ? (isDark ? const Color(0xFF132620) : const Color(0xFFF0FDF4))
            : (isDark ? const Color(0xFF172231) : Colors.white),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDone
              ? const Color(0xFF16A34A).withValues(alpha: 0.45)
              : (stoppedAyah != null
                  ? gold.withValues(alpha: 0.65)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : emerald.withValues(alpha: 0.14))),
          width: (isDone || stoppedAyah != null) ? 1.25 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => onOpenSection(section),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isDone
                          ? const Color(0xFF16A34A)
                          : emerald.withValues(alpha: isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: isDone
                        ? const Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: Colors.white,
                          )
                        : Text(
                            numAr,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.tealAccent : emerald,
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'الصفحة $numAr • ${section.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: gold.withValues(
                                  alpha: isDark ? 0.16 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$startAr – $endAr ($countAr آية)',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.amber.shade200
                                      : const Color(0xFF92400E),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          section.summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            color: isDark
                                ? Colors.white60
                                : Colors.grey.shade600,
                          ),
                        ),
                        if (!isDone && stoppedAyah != null) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: gold.withValues(
                                alpha: isDark ? 0.18 : 0.14,
                              ),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: gold.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bookmark_rounded,
                                  size: 13.5,
                                  color: gold,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'توقفت عند الآية ${QuranTextFormatter.toArabicDigits(stoppedAyah.toString())}',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.amber.shade200
                                        : const Color(0xFF92400E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => onOpenSection(section),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isDark ? Colors.tealAccent : emerald,
                        side: BorderSide(
                          color: emerald.withValues(alpha: 0.4),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.menu_book_rounded, size: 16),
                      label: const Text(
                        'قراءة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ValueListenableBuilder<QuranPlaybackState>(
                      valueListenable: QuranAudioService.instance.stateNotifier,
                      builder: (context, playback, _) {
                        final isThisRange = playback.isPlayingRange(
                          2,
                          section.startAyah,
                          section.endAyah,
                        );
                        final isPlaying = isThisRange &&
                            playback.status == QuranPlaybackStatus.playing;
                        final isLoadingAudio = isThisRange &&
                            playback.status == QuranPlaybackStatus.loading;

                        return OutlinedButton.icon(
                          onPressed: () => onPlaySectionAudio(section),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isThisRange
                                ? Colors.white
                                : (isDark
                                    ? Colors.amber.shade200
                                    : const Color(0xFF92400E)),
                            backgroundColor:
                                isThisRange ? emerald : Colors.transparent,
                            side: BorderSide(
                              color: isThisRange
                                  ? emerald
                                  : gold.withValues(alpha: 0.5),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                          icon: isLoadingAudio
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.volume_up_rounded,
                                  size: 16,
                                ),
                          label: Text(
                            isPlaying ? 'إيقاف' : 'استماع',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onToggleSection(section.number, !isDone);
                      },
                      borderRadius: BorderRadius.circular(11),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isDone
                              ? const Color(0xFF16A34A)
                              : (isDark
                                  ? const Color(0xFF1E2B3C)
                                  : const Color(0xFFF1F5F9)),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: isDone
                                ? const Color(0xFF16A34A)
                                : (isDark
                                    ? Colors.white12
                                    : Colors.grey.shade300),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              isDone
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 16,
                              color: isDone
                                  ? Colors.white
                                  : (isDark
                                      ? Colors.white70
                                      : Colors.grey.shade700),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isDone ? 'تمت ✓' : 'تأشير تم',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isDone
                                    ? Colors.white
                                    : (isDark
                                        ? Colors.white
                                        : Colors.grey.shade800),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: isDark ? const Color(0xFF172231) : Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : emerald.withValues(alpha: 0.14),
      ),
    );
  }
}
