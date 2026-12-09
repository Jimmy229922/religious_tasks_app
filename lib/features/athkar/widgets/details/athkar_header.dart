import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';

class AthkarHeader extends StatelessWidget {
  final String title;
  final bool isMorning;
  final bool isSleep;
  final int totalTarget;
  final int totalCurrent;
  final double progress;
  final bool allDone;
  final VoidCallback? onSwitchPeriod;

  const AthkarHeader({
    super.key,
    required this.title,
    required this.isMorning,
    this.isSleep = false,
    required this.totalTarget,
    required this.totalCurrent,
    required this.progress,
    required this.allDone,
    this.onSwitchPeriod,
  });

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    const emeraldDone = Color(0xFF10B981);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final clampedProgress = progress.clamp(0.0, 1.0);
    final percentText =
        QuranTextFormatter.toArabicDigits('${(clampedProgress * 100).round()}');
    final currentText =
        QuranTextFormatter.toArabicDigits(totalCurrent.toString());
    final targetText =
        QuranTextFormatter.toArabicDigits(totalTarget.toString());

    final subtitleText = allDone
        ? 'تم إتمام الورد بحمد الله ✓ • $percentText٪'
        : 'أنجزت $currentText من $targetText • $percentText٪';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: allDone
              ? (isDark
                  ? const [Color(0xFF0A2E25), Color(0xFF07211A)]
                  : const [Color(0xFFECFDF5), Color(0xFFD1FAE5)])
              : context.appCardGradient,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: allDone
              ? emeraldDone.withValues(alpha: 0.7)
              : gold.withValues(alpha: isDark ? 0.45 : 0.65),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (allDone ? emeraldDone : (isDark ? Colors.black : gold))
                .withValues(alpha: isDark ? 0.2 : 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: allDone
                        ? [
                            emeraldDone.withValues(alpha: 0.25),
                            emeraldDone.withValues(alpha: 0.12),
                          ]
                        : [
                            gold.withValues(alpha: isDark ? 0.24 : 0.2),
                            gold.withValues(alpha: isDark ? 0.1 : 0.08),
                          ],
                  ),
                  border: Border.all(
                    color: allDone
                        ? emeraldDone.withValues(alpha: 0.6)
                        : gold.withValues(alpha: 0.55),
                  ),
                ),
                child: Icon(
                  allDone
                      ? Icons.verified_rounded
                      : (isSleep
                          ? Icons.bedtime_rounded
                          : (isMorning
                              ? Icons.wb_sunny_rounded
                              : Icons.nights_stay_rounded)),
                  size: 20,
                  color: allDone
                      ? emeraldDone
                      : (isDark ? goldLight : const Color(0xFF78350F)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        color: allDone
                            ? (isDark
                                ? const Color(0xFF6EE7B7)
                                : const Color(0xFF065F46))
                            : (isDark ? goldLight : const Color(0xFF0F172A)),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        color: allDone
                            ? emeraldDone
                            : (isDark
                                ? Colors.white70
                                : const Color(0xFF475569)),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isSleep && onSwitchPeriod != null) ...[
                const SizedBox(width: 8),
                _buildPeriodSwitchPill(
                  isDark: isDark,
                  gold: gold,
                  goldLight: goldLight,
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 6,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : const Color(0xFFE2E8F0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: clampedProgress),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  builder: (_, val, __) => FractionallySizedBox(
                    widthFactor: val,
                    heightFactor: 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          colors: allDone
                              ? const [Color(0xFF10B981), Color(0xFF34D399)]
                              : const [Color(0xFFD4AF37), Color(0xFFF59E0B)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSwitchPill({
    required bool isDark,
    required Color gold,
    required Color goldLight,
  }) {
    final targetLabel = isMorning ? 'المساء' : 'الصباح';
    final targetIcon =
        isMorning ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded;
    final pillAccent = isMorning
        ? (isDark ? const Color(0xFF93C5FD) : const Color(0xFF1E3A8A))
        : (isDark ? goldLight : const Color(0xFF92400E));
    final pillBg = isMorning
        ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF6FF))
        : (isDark ? const Color(0xFF271E0F) : const Color(0xFFFFFBEB));
    final borderColor = isMorning
        ? (isDark
            ? const Color(0xFF60A5FA).withValues(alpha: 0.45)
            : const Color(0xFF93C5FD))
        : gold.withValues(alpha: isDark ? 0.55 : 0.7);

    return Tooltip(
      message: isMorning ? 'الانتقال إلى أذكار المساء' : 'الانتقال إلى أذكار الصباح',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onSwitchPeriod,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: borderColor, width: 1.1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(targetIcon, size: 14, color: pillAccent),
                const SizedBox(width: 4),
                Text(
                  targetLabel,
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: pillAccent,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.swap_horiz_rounded,
                  size: 13,
                  color: pillAccent.withValues(alpha: 0.8),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
