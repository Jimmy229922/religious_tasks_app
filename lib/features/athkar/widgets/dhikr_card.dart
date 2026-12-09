import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/core/widgets/islamic_card_generator_dialog.dart';

import '../models/dhikr_item.dart';

class DhikrCard extends StatelessWidget {
  final DhikrItem item;
  final int index;
  final int? displayNumber;
  final int totalCount;
  final bool isFocus;
  final bool isMorning;
  final bool isSleep;
  final bool trueBlackMode;
  final double fontScale;
  final String fallbackReward;
  final Function(int) onIncrement;
  final VoidCallback? onOpenAction;
  final String? actionLabel;
  final bool isAudioPlaying;
  final bool isAudioLoading;
  final VoidCallback? onPlayAudio;

  const DhikrCard({
    super.key,
    required this.item,
    required this.index,
    this.displayNumber,
    required this.totalCount,
    required this.isFocus,
    required this.isMorning,
    this.isSleep = false,
    required this.trueBlackMode,
    required this.fontScale,
    required this.fallbackReward,
    required this.onIncrement,
    this.onOpenAction,
    this.actionLabel,
    this.isAudioPlaying = false,
    this.isAudioLoading = false,
    this.onPlayAudio,
  });

  double _scaled(double size) => size * fontScale;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    const emeraldDone = Color(0xFF10B981);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? goldLight : context.primaryColor;

    final isDone = item.current >= item.count;
    final activeAudio = isAudioPlaying || isAudioLoading;
    final progress = item.count == 0 ? 0.0 : item.current / item.count;
    final remainingCount = (item.count - item.current).clamp(0, item.count);
    final arabicRemaining =
        QuranTextFormatter.toArabicDigits(remainingCount.toString());

    final cardColors = isDone
        ? (isDark
            ? const [Color(0xFF0A2E25), Color(0xFF07211A)]
            : const [Color(0xFFECFDF5), Color(0xFFD1FAE5)])
        : context.appCardGradient;

    final border = isDone
        ? emeraldDone
        : (activeAudio
            ? accent
            : gold.withValues(alpha: isDark ? 0.5 : 0.7));

    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? Colors.white70 : const Color(0xFF475569);
    final rewardColor = isDark ? Colors.white70 : const Color(0xFF334155);

    final rewardText =
        item.reward.trim().isEmpty ? fallbackReward : item.reward;
    final double textSize = _scaled(isFocus ? 22 : 18);
    final double rewardSize = _scaled(isFocus ? 13 : 12);

    return InkWell(
      onTap: () {
        if (onOpenAction != null) {
          HapticFeedback.selectionClick();
          onOpenAction!();
          return;
        }
        if (!isDone) {
          HapticFeedback.lightImpact();
          onIncrement(index);
        } else {
          HapticFeedback.mediumImpact();
        }
      },
      onLongPress: () async {
        final shareText =
            '${item.text}\n\n${item.reward.isNotEmpty ? item.reward : ""}';
        SharePlus.instance.share(ShareParams(text: shareText.trim()));
        await Clipboard.setData(ClipboardData(text: item.text));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم نسخ الذكر وفتح المشاركة')),
          );
        }
      },
      borderRadius: BorderRadius.circular(22),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: cardColors,
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: border,
            width: (isDone || activeAudio) ? 1.9 : 1.25,
          ),
          boxShadow: [
            BoxShadow(
              color: (isDone
                      ? emeraldDone
                      : (activeAudio ? accent : gold))
                  .withValues(alpha: activeAudio ? 0.22 : 0.12),
              blurRadius: activeAudio ? 16 : 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(isFocus ? 20 : 16),
          child: Column(
            children: [
              // Header Row: Category Badge + Status Badge + Card Generator Button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        isSleep
                            ? Icons.bedtime_rounded
                            : (isMorning
                                ? Icons.wb_sunny_rounded
                                : Icons.nights_stay_rounded),
                        color: accent,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      if (isDone) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF10B981), width: 1),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_rounded,
                                  color: Color(0xFF10B981), size: 14),
                              const SizedBox(width: 4),
                              Text(
                                "تم بحمد الله",
                                style: GoogleFonts.cairo(
                                  color: const Color(0xFF10B981),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        Text(
                          "الذكر ${displayNumber ?? (index + 1)} من $totalCount",
                          style: GoogleFonts.cairo(
                            color: textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (item.isOptional) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.amber.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Text(
                              "إضافي",
                              style: GoogleFonts.cairo(
                                color: isDark
                                    ? Colors.amber.shade200
                                    : Colors.amber.shade900,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ] else if (item.isCustom) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              "ذكري",
                              style: GoogleFonts.cairo(
                                color: accent,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (item.hasAudio && onPlayAudio != null) ...[
                        Material(
                          color: activeAudio
                              ? accent.withValues(alpha: 0.16)
                              : accent.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: onPlayAudio,
                            child: Tooltip(
                              message: isAudioPlaying
                                  ? 'إيقاف الصوت مؤقتاً'
                                  : 'استماع للذكر',
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                child: isAudioLoading
                                    ? SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: accent,
                                        ),
                                      )
                                    : Icon(
                                        isAudioPlaying
                                            ? Icons.pause_rounded
                                            : Icons.volume_up_rounded,
                                        color: accent,
                                        size: 18,
                                      ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: Icon(Icons.style_rounded, color: accent, size: 20),
                        tooltip: "صانع البطاقات الإيمانية",
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (_) => IslamicCardGeneratorDialog(
                              title: isSleep
                                  ? "أذكار النوم 🌙"
                                  : (isMorning
                                      ? "أذكار الصباح 🌅"
                                      : "أذكار المساء 🌌"),
                              content: item.text,
                              subtitle: item.reward,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),

              Divider(height: 20, color: accent.withValues(alpha: 0.15)),

              // Dhikr Main Text with Amiri font style
              _buildDhikrText(item.text, textPrimary, accent, textSize),

              const SizedBox(height: 16),

              if (onOpenAction != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: onOpenAction,
                    icon: const Icon(Icons.menu_book_rounded, size: 19),
                    label: Text(
                      actionLabel ?? 'فتح في المصحف 📖',
                      style: GoogleFonts.cairo(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDone
                          ? const Color(0xFF10B981)
                          : accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              _DhikrRingCounter(
                progress: progress,
                isDone: isDone,
                isDark: isDark,
                trueBlackMode: trueBlackMode,
                accent: accent,
                gold: gold,
                goldLight: goldLight,
                arabicRemaining: arabicRemaining,
                onTap: () {
                  if (!isDone) {
                    onIncrement(index);
                  }
                },
              ),

              if (rewardText.isNotEmpty) ...[
                const SizedBox(height: 16),
                InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _showVirtueDetailsDialog(
                      context,
                      rewardText: rewardText,
                      accent: accent,
                      isDark: isDark,
                    );
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: trueBlackMode
                          ? Colors.white10
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : accent.withValues(alpha: 0.07)),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? Colors.white10
                            : accent.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded,
                            color: Colors.amber, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            rewardText,
                            style: GoogleFonts.cairo(
                              color: rewardColor,
                              fontSize: rewardSize,
                              height: 1.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.open_in_new_rounded,
                          size: 15,
                          color: isDark ? Colors.amber.shade200 : accent,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDhikrText(
    String text,
    Color textPrimary,
    Color accent,
    double fontSize,
  ) {
    final baseStyle = GoogleFonts.amiri(
      fontSize: fontSize,
      height: 1.85,
      fontWeight: FontWeight.w600,
      color: textPrimary,
    );

    final unifiedText = text
        .replaceAll(RegExp(r'\r\n?'), '\n')
        .replaceAll(RegExp(r'[\v\f\t\u2028\u2029\u0085]+'), ' ')
        .replaceAll(RegExp(r' {2,}'), ' ')
        .replaceAll(RegExp(r' *\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();

    if (unifiedText.contains('﴿') ||
        unifiedText.contains('۝') ||
        unifiedText.contains('«')) {
      return QuranTextFormatter.buildFormattedQuranText(
        unifiedText,
        baseStyle: baseStyle,
        badgeColor: const Color(0xFFD4AF37),
      );
    }

    return Text(
      unifiedText,
      textAlign: TextAlign.center,
      style: baseStyle,
      strutStyle: StrutStyle(
        fontSize: fontSize,
        height: 1.85,
        forceStrutHeight: true,
      ),
    );
  }

  void _showVirtueDetailsDialog(
    BuildContext context, {
    required String rewardText,
    required Color accent,
    required bool isDark,
  }) {
    final details = item.virtueDetails.trim().isNotEmpty
        ? item.virtueDetails.trim()
        : rewardText;
    final source = item.source.trim();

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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: Colors.amber,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "فضل الذكر وتخريجه",
                        style: GoogleFonts.cairo(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    rewardText,
                    style: GoogleFonts.cairo(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.amber.shade200 : accent,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  details,
                  style: GoogleFonts.cairo(
                    fontSize: 13.5,
                    height: 1.7,
                    color: isDark ? Colors.white.withValues(alpha: 0.9) : const Color(0xFF334155),
                  ),
                ),
                if (source.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.menu_book_rounded,
                          size: 16,
                          color: isDark ? Colors.amber.shade200 : accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            "المرجع: $source",
                            style: GoogleFonts.cairo(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : const Color(0xFF475569),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
                      "إغلاق",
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
}

class _DhikrRingCounter extends StatefulWidget {
  final double progress;
  final bool isDone;
  final bool isDark;
  final bool trueBlackMode;
  final Color accent;
  final Color gold;
  final Color goldLight;
  final String arabicRemaining;
  final VoidCallback onTap;

  const _DhikrRingCounter({
    required this.progress,
    required this.isDone,
    required this.isDark,
    required this.trueBlackMode,
    required this.accent,
    required this.gold,
    required this.goldLight,
    required this.arabicRemaining,
    required this.onTap,
  });

  @override
  State<_DhikrRingCounter> createState() => _DhikrRingCounterState();
}

class _DhikrRingCounterState extends State<_DhikrRingCounter> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    const emeraldDone = Color(0xFF10B981);
    final ringStartColor = widget.isDone ? emeraldDone : widget.gold;
    final ringEndColor =
        widget.isDone ? const Color(0xFF34D399) : widget.accent;
    final trackColor = widget.trueBlackMode
        ? Colors.white12
        : (widget.isDark
            ? Colors.white.withValues(alpha: 0.1)
            : widget.gold.withValues(alpha: 0.18));
    final innerColors = widget.isDone
        ? const [Color(0xFF10B981), Color(0xFF059669)]
        : (widget.isDark
            ? const [Color(0xFF172724), Color(0xFF0E1B1A)]
            : const [Color(0xFFFFFDF8), Color(0xFFF6EDD4)]);
    final primaryNumberColor = widget.isDone
        ? Colors.white
        : (widget.isDark ? widget.goldLight : const Color(0xFF78350F));

    return RepaintBoundary(
      child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapCancel: () => setState(() => _pressed = false),
            onTapUp: (_) => setState(() => _pressed = false),
            onTap: () {
              if (!widget.isDone) {
                HapticFeedback.lightImpact();
                widget.onTap();
              } else {
                HapticFeedback.mediumImpact();
              }
            },
            child: AnimatedScale(
              scale: _pressed ? 0.93 : 1.0,
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOutCubic,
              child: SizedBox(
                width: 88,
                height: 88,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: widget.progress),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  builder: (context, animatedProgress, child) {
                    return CustomPaint(
                      painter: _DhikrProgressRingPainter(
                        progress: animatedProgress,
                        trackColor: trackColor,
                        startColor: ringStartColor,
                        endColor: ringEndColor,
                        haloColor: widget.isDone
                            ? emeraldDone.withValues(alpha: 0.35)
                            : widget.gold.withValues(alpha: 0.35),
                      ),
                      child: child,
                    );
                  },
                  child: Center(
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: innerColors,
                        ),
                        border: Border.all(
                          color: widget.isDone
                              ? emeraldDone
                              : widget.gold.withValues(
                                  alpha: widget.isDark ? 0.55 : 0.7),
                          width: 1.3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (widget.isDone ? emeraldDone : widget.gold)
                                .withValues(alpha: 0.2),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Center(
                        child: widget.isDone
                            ? const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 32,
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    widget.arabicRemaining,
                                    style: GoogleFonts.cairo(
                                      color: primaryNumberColor,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 21,
                                      height: 1.05,
                                    ),
                                  ),
                                  Text(
                                    'متبقي',
                                    style: GoogleFonts.cairo(
                                      color: primaryNumberColor.withValues(
                                          alpha: 0.8),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 10,
                                      height: 1.1,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
  }
}

class _DhikrProgressRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color startColor;
  final Color endColor;
  final Color haloColor;

  const _DhikrProgressRingPainter({
    required this.progress,
    required this.trackColor,
    required this.startColor,
    required this.endColor,
    required this.haloColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = (math.min(size.width, size.height) / 2) - 1.5;
    final ringRadius = outerRadius - 4.5;

    final haloPaint = Paint()
      ..color = haloColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, outerRadius, haloPaint);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0;
    canvas.drawCircle(center, ringRadius, trackPaint);

    final clamped = progress.clamp(0.0, 1.0);
    if (clamped <= 0) return;

    final rect = Rect.fromCircle(center: center, radius: ringRadius);
    final sweepAngle = 2 * math.pi * clamped;
    const startAngle = -math.pi / 2;

    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        colors: [startColor, endColor, startColor],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5.2;

    canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);

    if (clamped < 1.0) {
      final tipAngle = startAngle + sweepAngle;
      final tipCenter = Offset(
        center.dx + ringRadius * math.cos(tipAngle),
        center.dy + ringRadius * math.sin(tipAngle),
      );
      final dotPaint = Paint()..color = endColor;
      canvas.drawCircle(tipCenter, 3.3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DhikrProgressRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.startColor != startColor ||
      oldDelegate.endColor != endColor ||
      oldDelegate.haloColor != haloColor;
}
