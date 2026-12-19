import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';

class TasbeehCounter extends StatefulWidget {
  final int count;
  final bool Function() onIncrement;
  final int Function()? cooldownRemainingMsProvider;
  final bool isCompleted;
  final bool requiresAuth;
  final int cycleSize;
  final Duration cooldownDuration;

  const TasbeehCounter({
    super.key,
    required this.count,
    required this.onIncrement,
    this.cooldownRemainingMsProvider,
    this.isCompleted = false,
    this.requiresAuth = false,
    this.cycleSize = 33,
    this.cooldownDuration = const Duration(milliseconds: 1200),
  });

  @override
  State<TasbeehCounter> createState() => _TasbeehCounterState();
}

class _TasbeehCounterState extends State<TasbeehCounter>
    with TickerProviderStateMixin {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  late final AnimationController _tapController;
  late final AnimationController _cooldownController;
  late final Animation<double> _scaleAnimation;
  bool _showSlowDownHint = false;

  @override
  void initState() {
    super.initState();
    _tapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
    );
    _cooldownController = AnimationController(
      vsync: this,
      duration: widget.cooldownDuration,
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _showSlowDownHint = false);
        }
      });
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.94).animate(
      CurvedAnimation(parent: _tapController, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didUpdateWidget(covariant TasbeehCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cooldownDuration != widget.cooldownDuration) {
      _cooldownController.duration = widget.cooldownDuration;
    }
  }

  @override
  void dispose() {
    _tapController.dispose();
    _cooldownController.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    if (widget.isCompleted) return;
    final accepted = widget.onIncrement();
    if (!accepted) {
      final remainingMs = widget.cooldownRemainingMsProvider?.call() ?? 0;
      if (!_cooldownController.isAnimating && remainingMs > 0) {
        _cooldownController.duration = Duration(milliseconds: remainingMs);
        _cooldownController.forward(from: 0.0);
      }
      if ((_cooldownController.isAnimating || remainingMs > 0) &&
          !_showSlowDownHint) {
        setState(() => _showSlowDownHint = true);
      }
      return;
    }
    if (_showSlowDownHint) {
      setState(() => _showSlowDownHint = false);
    }
    _cooldownController.duration = widget.cooldownDuration;
    _cooldownController.forward(from: 0.0);
    try {
      await _tapController.forward();
      if (mounted) {
        await _tapController.reverse();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emerald = context.primaryColor;
    final accent = widget.isCompleted
        ? Colors.grey
        : (isDark ? const Color(0xFF34D399) : emerald);
    final ringAccent = widget.isCompleted ? Colors.grey : _gold;

    final safeCycle = widget.cycleSize <= 0 ? 33 : widget.cycleSize;
    final int cycleStep = widget.count == 0
        ? 0
        : (widget.count % safeCycle == 0 ? safeCycle : widget.count % safeCycle);
    final double cycleProgress =
        widget.isCompleted ? 1.0 : (cycleStep / safeCycle).clamp(0.0, 1.0);
    final int completedCycles = widget.count ~/ safeCycle;

    final arabicCount =
        QuranTextFormatter.toArabicDigits(widget.count.toString());
    final arabicStep = QuranTextFormatter.toArabicDigits(cycleStep.toString());
    final arabicTarget =
        QuranTextFormatter.toArabicDigits(safeCycle.toString());
    final arabicCycles =
        QuranTextFormatter.toArabicDigits(completedCycles.toString());

    final innerSurface = isDark
        ? const [Color(0xFF0E2922), Color(0xFF071514)]
        : const [Color(0xFFFFFFFF), Color(0xFFECFDF5)];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.isCompleted ? null : _handleTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: SizedBox(
          width: 316,
          height: 316,
          child: Stack(
            alignment: Alignment.center,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  size: const Size(316, 316),
                  painter: _TasbeehMandalaPainter(
                    goldColor: _gold,
                    isDark: isDark,
                  ),
                ),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  size: const Size(236, 236),
                  painter: _TasbeehRingPainter(
                    progress: cycleProgress,
                    beadCount: safeCycle,
                    trackColor: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : emerald.withValues(alpha: 0.14),
                    progressColor: ringAccent,
                    glowColor: accent,
                    isDark: isDark,
                  ),
                ),
              ),
              Container(
                width: 194,
                height: 194,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.2, -0.25),
                    radius: 0.9,
                    colors: innerSurface,
                  ),
                  border: Border.all(
                    color: widget.isCompleted
                        ? Colors.grey.withValues(alpha: 0.4)
                        : _gold.withValues(alpha: isDark ? 0.55 : 0.7),
                    width: 1.5,
                  ),
                  boxShadow: [
                    if (!widget.isCompleted)
                      BoxShadow(
                        color: (isDark ? _gold : emerald)
                            .withValues(alpha: isDark ? 0.2 : 0.14),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: isDark ? 0.16 : 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _gold.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        widget.isCompleted
                            ? 'اكتمل الهدف ✓'
                            : (completedCycles > 0
                                ? '$arabicStep / $arabicTarget • دورة $arabicCycles'
                                : '$arabicStep / $arabicTarget'),
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? _goldLight : const Color(0xFF92400E),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          widget.isCompleted ? '١٬٠٠٠٬٠٠٠' : arabicCount,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: widget.isCompleted ? 32 : 54,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                            color: isDark ? Colors.white : emerald,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _cooldownController,
                        builder: (context, _) {
                          final waiting =
                              !widget.isCompleted &&
                              !widget.requiresAuth &&
                              _cooldownController.isAnimating;
                          if (waiting) {
                            final progress =
                                _cooldownController.value.clamp(0.0, 1.0);
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 112,
                                  height: 7,
                                  padding: const EdgeInsets.all(1),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.14)
                                        : emerald.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: FractionallySizedBox(
                                        widthFactor: progress,
                                        heightFactor: 1.0,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [accent, _gold],
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _showSlowDownHint
                                      ? 'تمهّل لحظة حتى يكتمل التحميل 🤍'
                                      : 'انتظر لحظة...',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 10.2,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? _goldLight : emerald,
                                  ),
                                ),
                              ],
                            );
                          }
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                widget.isCompleted
                                    ? Icons.emoji_events_rounded
                                    : (widget.requiresAuth
                                        ? Icons.lock_outline_rounded
                                        : Icons.touch_app_rounded),
                                size: 14,
                                color: widget.requiresAuth
                                    ? _gold
                                    : (isDark
                                        ? Colors.white54
                                        : Colors.black45),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  widget.isCompleted
                                      ? 'الهدف المليون'
                                      : (widget.requiresAuth
                                          ? 'اربط Gmail للتسبيح'
                                          : 'اضغط للتسبيح'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: widget.requiresAuth
                                        ? (isDark
                                            ? _goldLight
                                            : const Color(0xFF92400E))
                                        : (isDark
                                            ? Colors.white60
                                            : Colors.black54),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              IgnorePointer(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _cooldownController,
                    builder: (context, _) {
                      if (widget.isCompleted ||
                          widget.requiresAuth ||
                          !_cooldownController.isAnimating) {
                        return const SizedBox.shrink();
                      }
                      return SizedBox(
                        width: 194,
                        height: 194,
                        child: CircularProgressIndicator(
                          value: _cooldownController.value,
                          strokeWidth: 4.0,
                          backgroundColor: Colors.transparent,
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TasbeehMandalaPainter extends CustomPainter {
  final Color goldColor;
  final bool isDark;

  const _TasbeehMandalaPainter({
    required this.goldColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width / 2 - 4;
    final midRadius = outerRadius - 18;
    final innerRadius = outerRadius - 36;

    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          goldColor.withValues(alpha: isDark ? 0.12 : 0.08),
          goldColor.withValues(alpha: isDark ? 0.04 : 0.02),
          Colors.transparent,
        ],
        stops: const [0.45, 0.78, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: outerRadius));
    canvas.drawCircle(center, outerRadius, glowPaint);

    final ringPaint = Paint()
      ..color = goldColor.withValues(alpha: isDark ? 0.24 : 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawCircle(center, outerRadius - 6, ringPaint);
    canvas.drawCircle(center, innerRadius, ringPaint);

    final petalPaint = Paint()
      ..color = goldColor.withValues(alpha: isDark ? 0.34 : 0.36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    final dotPaint = Paint()
      ..color = goldColor.withValues(alpha: isDark ? 0.45 : 0.45);

    const int petals = 24;
    for (int i = 0; i < petals; i++) {
      final a1 = (2 * math.pi * i) / petals;
      final aMid = (2 * math.pi * (i + 0.5)) / petals;
      final a2 = (2 * math.pi * (i + 1)) / petals;

      final pStart = Offset(
        center.dx + innerRadius * math.cos(a1),
        center.dy + innerRadius * math.sin(a1),
      );
      final pTip = Offset(
        center.dx + (outerRadius - 7) * math.cos(aMid),
        center.dy + (outerRadius - 7) * math.sin(aMid),
      );
      final pEnd = Offset(
        center.dx + innerRadius * math.cos(a2),
        center.dy + innerRadius * math.sin(a2),
      );
      final ctrl1 = Offset(
        center.dx + midRadius * math.cos(a1 + (aMid - a1) * 0.35),
        center.dy + midRadius * math.sin(a1 + (aMid - a1) * 0.35),
      );
      final ctrl2 = Offset(
        center.dx + midRadius * math.cos(a2 - (a2 - aMid) * 0.35),
        center.dy + midRadius * math.sin(a2 - (a2 - aMid) * 0.35),
      );

      final path = Path()
        ..moveTo(pStart.dx, pStart.dy)
        ..quadraticBezierTo(ctrl1.dx, ctrl1.dy, pTip.dx, pTip.dy)
        ..quadraticBezierTo(ctrl2.dx, ctrl2.dy, pEnd.dx, pEnd.dy);
      canvas.drawPath(path, petalPaint);

      final dotPos = Offset(
        center.dx + (outerRadius - 1.5) * math.cos(aMid),
        center.dy + (outerRadius - 1.5) * math.sin(aMid),
      );
      canvas.drawCircle(dotPos, 1.4, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TasbeehMandalaPainter oldDelegate) {
    return oldDelegate.isDark != isDark || oldDelegate.goldColor != goldColor;
  }
}

class _TasbeehRingPainter extends CustomPainter {
  final double progress;
  final int beadCount;
  final Color trackColor;
  final Color progressColor;
  final Color glowColor;
  final bool isDark;

  const _TasbeehRingPainter({
    required this.progress,
    required this.beadCount,
    required this.trackColor,
    required this.progressColor,
    required this.glowColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringRadius = (size.width / 2) - 10;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5;
    canvas.drawCircle(center, ringRadius, trackPaint);

    if (progress > 0) {
      final rect = Rect.fromCircle(center: center, radius: ringRadius);
      final arcPaint = Paint()
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: 3 * math.pi / 2,
          colors: [
            glowColor,
            progressColor,
            progressColor,
          ],
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.0
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        arcPaint,
      );
    }

    final beadRadius = ringRadius + 8;
    final activeBeads = (progress * beadCount).round();
    for (int i = 0; i < beadCount; i++) {
      final angle = -math.pi / 2 + (2 * math.pi * i / beadCount);
      final pos = Offset(
        center.dx + beadRadius * math.cos(angle),
        center.dy + beadRadius * math.sin(angle),
      );
      final isFilled = i < activeBeads;
      final dotPaint = Paint()
        ..color = isFilled
            ? progressColor
            : (isDark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.1));
      canvas.drawCircle(pos, isFilled ? 2.1 : 1.3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TasbeehRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.beadCount != beadCount ||
        oldDelegate.isDark != isDark ||
        oldDelegate.progressColor != progressColor;
  }
}
