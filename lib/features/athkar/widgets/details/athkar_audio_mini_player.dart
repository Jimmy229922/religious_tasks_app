import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/athkar/services/athkar_audio_service.dart';

class AthkarAudioMiniPlayer extends StatelessWidget {
  final bool isMorning;
  final bool isSleep;
  final bool isDark;
  final VoidCallback? onTapTrack;

  const AthkarAudioMiniPlayer({
    super.key,
    required this.isMorning,
    required this.isSleep,
    required this.isDark,
    this.onTapTrack,
  });

  Color _accentColor() {
    if (isDark) return const Color(0xFF2DD4BF);
    if (isSleep) return const Color(0xFF3949AB);
    if (isMorning) return const Color(0xFF2E7D32);
    return const Color(0xFF3949AB);
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentColor();
    final surface = isDark ? const Color(0xFF141A1E) : Colors.white;
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? Colors.white70 : const Color(0xFF475569);
    final borderColor = isDark
        ? accent.withValues(alpha: 0.35)
        : accent.withValues(alpha: 0.25);

    return ValueListenableBuilder<AthkarPlaybackState>(
      valueListenable: AthkarAudioService.instance.stateNotifier,
      builder: (context, state, _) {
        if (!state.isActive) return const SizedBox.shrink();

        final isLoading = state.status == AthkarPlaybackStatus.loading;
        final isPlaying = state.status == AthkarPlaybackStatus.playing;
        final isError = state.status == AthkarPlaybackStatus.error;
        final hasPrev = AthkarAudioService.instance.hasPreviousDhikr;
        final hasNext = AthkarAudioService.instance.hasNextDhikr;

        final curRep = QuranTextFormatter.toArabicDigits(
          state.currentRepeat.toString(),
        );
        final totRep = QuranTextFormatter.toArabicDigits(
          state.totalRepeats.toString(),
        );

        return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            top: false,
            child: Material(
              color: Colors.transparent,
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
                decoration: BoxDecoration(
                  color: surface.withValues(alpha: 0.97),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isError
                        ? Colors.redAccent.withValues(alpha: 0.65)
                        : borderColor,
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: isDark ? 0.48 : 0.14),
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
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: onTapTrack,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  state.audioTitle ??
                                      state.categoryTitle ??
                                      'أذكار المسلم',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.cairo(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: primaryText,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'التكرار $curRep من $totRep',
                                        style: GoogleFonts.cairo(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () => AthkarAudioService.instance
                                          .setContinuous(!state.continuous),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: state.continuous
                                              ? accent.withValues(alpha: 0.16)
                                              : secondaryText.withValues(
                                                  alpha: 0.12,
                                                ),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          state.continuous ? 'متواصل' : 'ذكر',
                                          style: GoogleFonts.cairo(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                            color: state.continuous
                                                ? accent
                                                : secondaryText,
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
                        const SizedBox(width: 6),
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
                                tooltip: 'الذكر السابق',
                                onPressed: hasPrev
                                    ? () => AthkarAudioService.instance
                                        .previousDhikr()
                                    : null,
                                icon: Icon(
                                  Icons.skip_previous_rounded,
                                  color: hasPrev
                                      ? primaryText
                                      : secondaryText.withValues(alpha: 0.35),
                                  size: 22,
                                ),
                              ),
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: accent,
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
                                            : (isPlaying
                                                ? 'إيقاف مؤقت'
                                                : 'تشغيل'),
                                        onPressed: () => AthkarAudioService
                                            .instance
                                            .togglePlayPause(),
                                        icon: Icon(
                                          isError
                                              ? Icons.refresh_rounded
                                              : (isPlaying
                                                  ? Icons.pause_rounded
                                                  : Icons.play_arrow_rounded),
                                          color: isDark
                                              ? const Color(0xFF0A1412)
                                              : Colors.white,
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
                                tooltip: 'الذكر التالي',
                                onPressed: hasNext
                                    ? () =>
                                        AthkarAudioService.instance.nextDhikr()
                                    : null,
                                icon: Icon(
                                  Icons.skip_next_rounded,
                                  color: hasNext
                                      ? primaryText
                                      : secondaryText.withValues(alpha: 0.35),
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
                          onPressed: () => AthkarAudioService.instance.stop(),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 19,
                            color: secondaryText,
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
                            onPressed: () =>
                                AthkarAudioService.instance.retry(),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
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
                                color: accent,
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
          ),
        );
      },
    );
  }
}
