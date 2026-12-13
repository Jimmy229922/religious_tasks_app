import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import '../models/shared_dhikr_circle.dart';

class SharedCircleCardRenderer {
  SharedCircleCardRenderer._();

  static const double _width = 1080;
  static const double _height = 1350;
  static const Color _bgTop = Color(0xFF061E17);
  static const Color _bgMid = Color(0xFF0C3B2E);
  static const Color _bgBottom = Color(0xFF071A14);
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  static const Color _emerald = Color(0xFF10B981);

  static Future<File?> renderCircleCardPng(SharedDhikrCircle circle) async {
    ui.Picture? picture;
    ui.Image? image;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        const Rect.fromLTWH(0, 0, _width, _height),
      );

      _drawBackground(canvas);
      _drawContent(canvas, circle);

      picture = recorder.endRecording();
      image = await picture.toImage(_width.toInt(), _height.toInt());
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;

      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}/circle_${circle.shareCode}_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
      return file;
    } catch (e) {
      debugPrint('SharedCircleCardRenderer failed: $e');
      return null;
    } finally {
      image?.dispose();
      picture?.dispose();
    }
  }

  static void _drawBackground(Canvas canvas) {
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [_bgTop, _bgMid, _bgBottom],
      ).createShader(const Rect.fromLTWH(0, 0, _width, _height));
    canvas.drawRect(const Rect.fromLTWH(0, 0, _width, _height), bgPaint);

    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          _gold.withValues(alpha: 0.14),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: const Offset(540, 260), radius: 460),
      );
    canvas.drawCircle(const Offset(540, 260), 460, glowPaint);

    final outerRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(38, 38, _width - 76, _height - 76),
      const Radius.circular(42),
    );
    canvas.drawRRect(
      outerRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _gold.withValues(alpha: 0.6),
    );

    final innerRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(56, 56, _width - 112, _height - 112),
      const Radius.circular(32),
    );
    canvas.drawRRect(
      innerRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = _gold.withValues(alpha: 0.25),
    );
  }

  static void _drawContent(Canvas canvas, SharedDhikrCircle circle) {
    double cursorY = 104;

    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(_width / 2, cursorY + 32), width: 520, height: 64),
      const Radius.circular(32),
    );
    canvas.drawRRect(
      badgeRect,
      Paint()..color = _gold.withValues(alpha: 0.16),
    );
    canvas.drawRRect(
      badgeRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _gold.withValues(alpha: 0.55),
    );

    _paintCenteredText(
      canvas,
      text: '🤲 حلقة صدقة جارية وذكر جماعي',
      y: cursorY + 13,
      maxWidth: 500,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 27,
        fontWeight: FontWeight.bold,
        color: _goldLight,
      ),
    );
    cursorY += 108;

    final titlePainter = _paintCenteredText(
      canvas,
      text: circle.title,
      y: cursorY,
      maxWidth: _width - 160,
      maxLines: 2,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 44,
        fontWeight: FontWeight.bold,
        height: 1.35,
        color: Colors.white,
      ),
    );
    cursorY += titlePainter.height + 24;

    final intention = circle.intentionText.trim();
    if (intention.isNotEmpty) {
      final intPainter = _paintCenteredText(
        canvas,
        text: '🤍 $intention',
        y: cursorY,
        maxWidth: _width - 180,
        maxLines: 2,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 28,
          fontWeight: FontWeight.w600,
          height: 1.45,
          color: Colors.white.withValues(alpha: 0.88),
        ),
      );
      cursorY += intPainter.height + 28;
    }

    const boxTopPadding = 44.0;
    const boxBottomPadding = 44.0;
    final phrasePainter = _buildPainter(
      text: '« ${circle.dhikrPhrase} »',
      maxWidth: _width - 240,
      maxLines: 5,
      style: const TextStyle(
        fontFamily: 'Amiri',
        fontSize: 48,
        fontWeight: FontWeight.bold,
        height: 1.65,
        color: _goldLight,
      ),
    );

    final boxHeight =
        (phrasePainter.height + boxTopPadding + boxBottomPadding).clamp(210.0, 440.0);
    final boxRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(96, cursorY, _width - 192, boxHeight),
      const Radius.circular(32),
    );
    canvas.drawRRect(
      boxRect,
      Paint()..color = const Color(0xFF04130E).withValues(alpha: 0.72),
    );
    canvas.drawRRect(
      boxRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = _gold.withValues(alpha: 0.45),
    );

    final phraseY = cursorY + (boxHeight - phrasePainter.height) / 2;
    phrasePainter.paint(canvas, Offset((_width - phrasePainter.width) / 2, phraseY));
    cursorY += boxHeight + 36;

    final targetAr = QuranTextFormatter.toArabicDigits(circle.targetCount.toString());
    final currentAr = QuranTextFormatter.toArabicDigits(circle.currentCount.toString());
    final statsPainter = _paintCenteredText(
      canvas,
      text: '🎯 الهدف: $targetAr  •  الإنجاز الحالي: $currentAr',
      y: cursorY,
      maxWidth: _width - 180,
      style: TextStyle(
        fontFamily: 'Cairo',
        fontSize: 26,
        fontWeight: FontWeight.bold,
        color: _emerald.withValues(alpha: 0.95),
      ),
    );
    cursorY += statsPainter.height + 34;

    final codeBoxRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(_width / 2, cursorY + 46),
        width: 560,
        height: 92,
      ),
      const Radius.circular(24),
    );
    canvas.drawRRect(
      codeBoxRect,
      Paint()..color = _gold,
    );
    _paintCenteredText(
      canvas,
      text: '🔑 كود الحلقة: ${circle.shareCode}',
      y: cursorY + 21,
      maxWidth: 530,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 33,
        fontWeight: FontWeight.bold,
        color: Color(0xFF1A1405),
      ),
    );

    canvas.drawLine(
      const Offset(160, _height - 178),
      const Offset(_width - 160, _height - 178),
      Paint()
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.18),
    );

    _paintCenteredText(
      canvas,
      text: '🌿 تطبيق رفيق المسلم • متاح مجاناً على Google Play',
      y: _height - 150,
      maxWidth: _width - 160,
      style: TextStyle(
        fontFamily: 'Cairo',
        fontSize: 25,
        fontWeight: FontWeight.bold,
        color: Colors.white.withValues(alpha: 0.85),
      ),
    );
  }

  static TextPainter _buildPainter({
    required String text,
    required double maxWidth,
    required TextStyle style,
    int? maxLines,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.rtl,
      maxLines: maxLines,
      ellipsis: '...',
    );
    painter.layout(maxWidth: maxWidth);
    return painter;
  }

  static TextPainter _paintCenteredText(
    Canvas canvas, {
    required String text,
    required double y,
    required double maxWidth,
    required TextStyle style,
    int? maxLines,
  }) {
    final painter = _buildPainter(
      text: text,
      maxWidth: maxWidth,
      style: style,
      maxLines: maxLines,
    );
    painter.paint(canvas, Offset((_width - painter.width) / 2, y));
    return painter;
  }
}
