import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';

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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: context.appCardGradient,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: allDone
              ? const Color(0xFF10B981)
              : gold.withValues(alpha: isDark ? 0.55 : 0.75),
          width: 1.35,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : gold).withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: gold.withValues(alpha: isDark ? 0.16 : 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: gold.withValues(alpha: 0.55),
                  ),
                ),
                child: Icon(
                  isSleep
                      ? Icons.bedtime_rounded
                      : (isMorning ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded),
                  color: isDark ? goldLight : const Color(0xFF78350F),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.cairo(
                        color: isDark ? goldLight : const Color(0xFF0F172A),
                        fontSize: 17.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (allDone) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFF10B981)),
                        ),
                        child: Text(
                          'مكتملة ✓',
                          style: GoogleFonts.cairo(
                            color: const Color(0xFF10B981),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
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
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : const Color(0xFFE2E8F0),
              color: allDone ? const Color(0xFF10B981) : gold,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${(progress * 100).toInt()}%',
                style: GoogleFonts.ibmPlexMono(
                  color: isDark ? goldLight : const Color(0xFF78350F),
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
              Text(
                '$totalCurrent / $totalTarget',
                style: GoogleFonts.ibmPlexMono(
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ],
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
    final targetLabel = isMorning ? 'أذكار المساء' : 'أذكار الصباح';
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
      message: 'الانتقال إلى $targetLabel',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onSwitchPeriod,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: borderColor, width: 1.15),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(targetIcon, size: 15, color: pillAccent),
                const SizedBox(width: 5),
                Text(
                  targetLabel,
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: pillAccent,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.swap_horiz_rounded,
                  size: 14,
                  color: pillAccent.withValues(alpha: 0.85),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
