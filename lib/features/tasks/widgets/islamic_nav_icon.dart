import 'dart:math' as math;

import 'package:flutter/material.dart';

class IslamicNavIcon extends StatefulWidget {
  final int logicalIndex;
  final bool selected;
  final bool isDark;
  final double size;

  const IslamicNavIcon({
    super.key,
    required this.logicalIndex,
    required this.selected,
    required this.isDark,
    this.size = 24,
  });

  @override
  State<IslamicNavIcon> createState() => _IslamicNavIconState();
}

class _IslamicNavIconState extends State<IslamicNavIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: widget.selected ? 1.0 : 0.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void didUpdateWidget(covariant IslamicNavIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      _controller.forward(from: 0.0);
    } else if (!widget.selected && oldWidget.selected) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: _IslamicNavIconPainter(
            logicalIndex: widget.logicalIndex,
            isDark: widget.isDark,
            selected: widget.selected,
            progress: _curved,
          ),
        ),
      ),
    );
  }
}

class _IslamicNavIconPainter extends CustomPainter {
  final int logicalIndex;
  final bool isDark;
  final bool selected;
  final Animation<double> progress;

  _IslamicNavIconPainter({
    required this.logicalIndex,
    required this.isDark,
    required this.selected,
    required this.progress,
  }) : super(repaint: progress);

  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldBright = Color(0xFFFDE68A);

  Color _tint(Color full, double inactiveAlpha) {
    final t = progress.value;
    final alpha = inactiveAlpha + (1.0 - inactiveAlpha) * t;
    return full.withValues(alpha: alpha.clamp(0.0, 1.0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = progress.value;
    final inactiveAlpha = isDark ? 0.56 : 0.52;

    switch (logicalIndex) {
      case 0:
        _paintHomeMosque(canvas, w, h, t, inactiveAlpha);
      case 1:
        _paintTasbeehBeads(canvas, w, h, t, inactiveAlpha);
      case 2:
        _paintServicesStar(canvas, w, h, t, inactiveAlpha);
      case 3:
        _paintCommunityHeart(canvas, w, h, t, inactiveAlpha);
      case 4:
        _paintGardenPalm(canvas, w, h, t, inactiveAlpha);
      case 5:
        _paintVideosPlay(canvas, w, h, t, inactiveAlpha);
      default:
        _paintHomeMosque(canvas, w, h, t, inactiveAlpha);
    }
  }

  void _paintHomeMosque(
    Canvas canvas,
    double w,
    double h,
    double t,
    double inactiveAlpha,
  ) {
    final domeColor = _tint(
      isDark ? const Color(0xFF10B981) : const Color(0xFF059669),
      inactiveAlpha,
    );
    final baseColor = _tint(
      isDark ? const Color(0xFF0F766E) : const Color(0xFF047857),
      inactiveAlpha,
    );
    final goldColor = _tint(_goldBright, inactiveAlpha);
    final bounce = math.sin(t * math.pi) * (h * 0.06);

    final dome = Path()
      ..moveTo(w * 0.16, h * 0.58)
      ..cubicTo(w * 0.16, h * 0.34, w * 0.42, h * 0.30, w * 0.50, h * 0.22)
      ..cubicTo(w * 0.58, h * 0.30, w * 0.84, h * 0.34, w * 0.84, h * 0.58)
      ..close();
    canvas.drawPath(dome, Paint()..color = domeColor);

    final baseRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.14, h * 0.56, w * 0.72, h * 0.32),
      bottomLeft: Radius.circular(w * 0.12),
      bottomRight: Radius.circular(w * 0.12),
      topLeft: Radius.circular(w * 0.05),
      topRight: Radius.circular(w * 0.05),
    );
    canvas.drawRRect(baseRect, Paint()..color = baseColor);

    final arch = Path()
      ..moveTo(w * 0.38, h * 0.88)
      ..lineTo(w * 0.38, h * 0.70)
      ..quadraticBezierTo(w * 0.50, h * 0.59, w * 0.62, h * 0.70)
      ..lineTo(w * 0.62, h * 0.88)
      ..close();
    canvas.drawPath(arch, Paint()..color = goldColor);

    canvas.save();
    canvas.translate(0, -bounce);
    final crescentCenter = Offset(w * 0.50, h * 0.13);
    final crescentOuter = Path()
      ..addOval(Rect.fromCircle(center: crescentCenter, radius: w * 0.09));
    final crescentCut = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(w * 0.54, h * 0.11),
          radius: w * 0.08,
        ),
      );
    final crescent =
        Path.combine(PathOperation.difference, crescentOuter, crescentCut);
    canvas.drawPath(crescent, Paint()..color = _tint(_goldBright, inactiveAlpha));
    canvas.restore();
  }

  void _paintTasbeehBeads(
    Canvas canvas,
    double w,
    double h,
    double t,
    double inactiveAlpha,
  ) {
    final center = Offset(w * 0.50, h * 0.54);
    final radius = w * 0.30;
    final teal = _tint(
      isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488),
      inactiveAlpha,
    );
    final emerald = _tint(
      isDark ? const Color(0xFF10B981) : const Color(0xFF047857),
      inactiveAlpha,
    );
    final goldColor = _tint(_goldBright, inactiveAlpha);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = teal.withValues(alpha: teal.a * 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    const beadCount = 9;
    final angleShift = t * (2 * math.pi / beadCount);
    for (var i = 0; i < beadCount; i++) {
      final angle = -math.pi / 2 + (i * 2 * math.pi / beadCount) + angleShift;
      final bx = center.dx + math.cos(angle) * radius;
      final by = center.dy + math.sin(angle) * radius;
      final isLead = i == 0;
      canvas.drawCircle(
        Offset(bx, by),
        isLead ? w * 0.095 : w * 0.068,
        Paint()..color = isLead ? goldColor : (i.isEven ? teal : emerald),
      );
    }

    final tasselStem = Paint()
      ..color = goldColor
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(w * 0.50, h * 0.24),
      Offset(w * 0.50, h * 0.08),
      tasselStem,
    );
    canvas.drawCircle(Offset(w * 0.50, h * 0.08), w * 0.055, Paint()..color = _tint(_gold, inactiveAlpha));
  }

  void _paintServicesStar(
    Canvas canvas,
    double w,
    double h,
    double t,
    double inactiveAlpha,
  ) {
    final center = Offset(w * 0.50, h * 0.50);
    final blue = _tint(
      isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
      inactiveAlpha,
    );
    final indigo = _tint(
      isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
      inactiveAlpha,
    );
    final goldColor = _tint(_goldBright, inactiveAlpha);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(t * (math.pi / 4));

    final squareA = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w * 0.56, height: h * 0.56),
      Radius.circular(w * 0.09),
    );
    canvas.drawRRect(squareA, Paint()..color = indigo);

    canvas.save();
    canvas.rotate(math.pi / 4);
    final squareB = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w * 0.56, height: h * 0.56),
      Radius.circular(w * 0.09),
    );
    canvas.drawRRect(squareB, Paint()..color = blue);
    canvas.restore();

    canvas.drawCircle(Offset.zero, w * 0.16, Paint()..color = goldColor);
    canvas.drawCircle(
      Offset.zero,
      w * 0.075,
      Paint()..color = isDark ? const Color(0xFF0C261F) : Colors.white,
    );
    canvas.restore();
  }

  void _paintCommunityHeart(
    Canvas canvas,
    double w,
    double h,
    double t,
    double inactiveAlpha,
  ) {
    final rose = _tint(
      isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48),
      inactiveAlpha,
    );
    final coral = _tint(
      isDark ? const Color(0xFFFDA4AF) : const Color(0xFFFB7185),
      inactiveAlpha,
    );
    final goldColor = _tint(_goldBright, inactiveAlpha);
    final pulse = 1.0 + math.sin(t * math.pi) * 0.10;

    canvas.save();
    canvas.translate(w * 0.50, h * 0.50);
    canvas.scale(pulse);
    canvas.translate(-w * 0.50, -h * 0.50);

    final heart = Path()
      ..moveTo(w * 0.50, h * 0.84)
      ..cubicTo(w * 0.14, h * 0.62, w * 0.10, h * 0.28, w * 0.34, h * 0.24)
      ..cubicTo(w * 0.43, h * 0.22, w * 0.48, h * 0.28, w * 0.50, h * 0.34)
      ..cubicTo(w * 0.52, h * 0.28, w * 0.57, h * 0.22, w * 0.66, h * 0.24)
      ..cubicTo(w * 0.90, h * 0.28, w * 0.86, h * 0.62, w * 0.50, h * 0.84)
      ..close();
    canvas.drawPath(heart, Paint()..color = rose);

    final shine = Path()
      ..addOval(Rect.fromCircle(center: Offset(w * 0.34, h * 0.39), radius: w * 0.08));
    canvas.drawPath(shine, Paint()..color = coral);

    if (t > 0.02) {
      final spark = Path()
        ..moveTo(w * 0.50, h * 0.08)
        ..lineTo(w * 0.53, h * 0.15)
        ..lineTo(w * 0.60, h * 0.18)
        ..lineTo(w * 0.53, h * 0.21)
        ..lineTo(w * 0.50, h * 0.28)
        ..lineTo(w * 0.47, h * 0.21)
        ..lineTo(w * 0.40, h * 0.18)
        ..lineTo(w * 0.47, h * 0.15)
        ..close();
      canvas.drawPath(spark, Paint()..color = goldColor.withValues(alpha: t));
    }
    canvas.restore();
  }

  void _paintGardenPalm(
    Canvas canvas,
    double w,
    double h,
    double t,
    double inactiveAlpha,
  ) {
    final trunkColor = _tint(
      isDark ? const Color(0xFFD97706) : const Color(0xFFB45309),
      inactiveAlpha,
    );
    final leafMain = _tint(
      isDark ? const Color(0xFF34D399) : const Color(0xFF16A34A),
      inactiveAlpha,
    );
    final leafLight = _tint(
      isDark ? const Color(0xFF6EE7B7) : const Color(0xFF22C55E),
      inactiveAlpha,
    );
    final dropColor = _tint(
      isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
      inactiveAlpha,
    );
    final sway = math.sin(t * math.pi) * 0.09;

    final trunk = Path()
      ..moveTo(w * 0.45, h * 0.88)
      ..quadraticBezierTo(w * 0.47, h * 0.64, w * 0.48, h * 0.44)
      ..lineTo(w * 0.54, h * 0.44)
      ..quadraticBezierTo(w * 0.55, h * 0.64, w * 0.59, h * 0.88)
      ..close();
    canvas.drawPath(trunk, Paint()..color = trunkColor);

    canvas.save();
    canvas.translate(w * 0.51, h * 0.45);
    canvas.rotate(sway);
    canvas.translate(-w * 0.51, -h * 0.45);

    void drawFrond(double endX, double endY, double ctrlX, double ctrlY, Color c) {
      final path = Path()
        ..moveTo(w * 0.51, h * 0.45)
        ..quadraticBezierTo(ctrlX, ctrlY, endX, endY)
        ..quadraticBezierTo(
          (ctrlX + w * 0.51) / 2,
          ctrlY + h * 0.06,
          w * 0.51,
          h * 0.45,
        )
        ..close();
      canvas.drawPath(path, Paint()..color = c);
    }

    drawFrond(w * 0.14, h * 0.44, w * 0.26, h * 0.22, leafMain);
    drawFrond(w * 0.88, h * 0.44, w * 0.76, h * 0.22, leafMain);
    drawFrond(w * 0.24, h * 0.20, w * 0.36, h * 0.14, leafLight);
    drawFrond(w * 0.78, h * 0.20, w * 0.66, h * 0.14, leafLight);
    drawFrond(w * 0.51, h * 0.12, w * 0.43, h * 0.24, leafMain);
    canvas.restore();

    final dropY = h * 0.14 + (t * h * 0.10);
    final drop = Path()
      ..moveTo(w * 0.82, dropY)
      ..quadraticBezierTo(w * 0.90, dropY + h * 0.11, w * 0.82, dropY + h * 0.15)
      ..quadraticBezierTo(w * 0.74, dropY + h * 0.11, w * 0.82, dropY)
      ..close();
    canvas.drawPath(drop, Paint()..color = dropColor);
  }

  void _paintVideosPlay(
    Canvas canvas,
    double w,
    double h,
    double t,
    double inactiveAlpha,
  ) {
    final screenColor = _tint(
      isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706),
      inactiveAlpha,
    );
    final innerColor = _tint(
      isDark ? const Color(0xFF0C261F) : const Color(0xFFFFFBEB),
      inactiveAlpha,
    );
    final playColor = _tint(
      isDark ? const Color(0xFFFDE68A) : const Color(0xFF047857),
      inactiveAlpha,
    );
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.12, h * 0.22, w * 0.76, h * 0.56),
      Radius.circular(w * 0.18),
    );
    canvas.drawRRect(rect, Paint()..color = screenColor);

    final inner = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.19, h * 0.29, w * 0.62, h * 0.42),
      Radius.circular(w * 0.12),
    );
    canvas.drawRRect(inner, Paint()..color = innerColor);

    final scale = 1.0 + math.sin(t * math.pi) * 0.16;
    canvas.save();
    canvas.translate(w * 0.50, h * 0.50);
    canvas.scale(scale);
    canvas.translate(-w * 0.50, -h * 0.50);
    final play = Path()
      ..moveTo(w * 0.43, h * 0.37)
      ..lineTo(w * 0.63, h * 0.50)
      ..lineTo(w * 0.43, h * 0.63)
      ..close();
    canvas.drawPath(play, Paint()..color = playColor);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _IslamicNavIconPainter oldDelegate) {
    return oldDelegate.logicalIndex != logicalIndex ||
        oldDelegate.isDark != isDark ||
        oldDelegate.selected != selected ||
        oldDelegate.progress != progress;
  }
}
