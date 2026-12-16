import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/community/services/referral_verification_service.dart';
import '../models/dhikr_garden.dart';

class GardenShareCardRenderer {
  GardenShareCardRenderer._();

  static const double _width = 1080;
  static const double _height = 1350;
  static const Color _bgTop = Color(0xFF051C16);
  static const Color _bgMid = Color(0xFF0D3D30);
  static const Color _bgBottom = Color(0xFF061611);
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  static Future<File?> renderGardenCardPng(DhikrGardenProfile profile) async {
    ui.Picture? picture;
    ui.Image? image;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        const Rect.fromLTWH(0, 0, _width, _height),
      );

      _drawBackground(canvas);
      _drawContent(canvas, profile);

      picture = recorder.endRecording();
      image = await picture.toImage(_width.toInt(), _height.toInt());
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;

      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}/dhikr_garden_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
      return file;
    } catch (e) {
      debugPrint('GardenShareCardRenderer failed: $e');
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
          _gold.withValues(alpha: 0.16),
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
        ..color = _gold.withValues(alpha: 0.65),
    );
  }

  static void _drawContent(Canvas canvas, DhikrGardenProfile profile) {
    double cursorY = 96;

    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(_width / 2, cursorY + 32), width: 490, height: 64),
      const Radius.circular(32),
    );
    canvas.drawRRect(badgeRect, Paint()..color = _gold.withValues(alpha: 0.16));
    canvas.drawRRect(
      badgeRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _gold.withValues(alpha: 0.6),
    );

    _paintCenteredText(
      canvas,
      text: '🌴 بستان الذكر • ${profile.realmRankTitle}',
      y: cursorY + 13,
      maxWidth: 465,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 26,
        fontWeight: FontWeight.bold,
        color: _goldLight,
      ),
    );
    cursorY += 108;

    final namePainter = _paintCenteredText(
      canvas,
      text: 'بستان ${profile.displayName}',
      y: cursorY,
      maxWidth: _width - 160,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 46,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    );
    cursorY += namePainter.height + 16;

    if (profile.intentionBanner.trim().isNotEmpty) {
      final intPainter = _paintCenteredText(
        canvas,
        text: '🤍 ${profile.intentionBanner.trim()}',
        y: cursorY,
        maxWidth: _width - 180,
        maxLines: 2,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 27,
          fontWeight: FontWeight.w600,
          color: Colors.white.withValues(alpha: 0.9),
        ),
      );
      cursorY += intPainter.height + 24;
    }

    final tierPainter = _paintCenteredText(
      canvas,
      text: '🏰 ${profile.palaceTierTitle}',
      y: cursorY,
      maxWidth: _width - 180,
      style: const TextStyle(
        fontFamily: 'Amiri',
        fontSize: 38,
        fontWeight: FontWeight.bold,
        color: _goldLight,
      ),
    );
    cursorY += tierPainter.height + 36;

    final stats = [
      ('🌴 النخيل', profile.palmsCount),
      ('🌳 الأشجار', profile.treesCount),
      ('🌸 الورود', profile.salawatRosesCount),
      ('💎 الكنوز', profile.treasuresCount),
      ('🏰 القصور', profile.palacesCount),
      ('💧 الأنهار', profile.morningEveningCompletions),
    ];

    const cardW = 430.0;
    const cardH = 128.0;
    for (int i = 0; i < stats.length; i++) {
      final col = i % 2;
      final row = i ~/ 2;
      final x = col == 0 ? 96.0 : _width - 96.0 - cardW;
      final y = cursorY + row * (cardH + 22);
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, cardW, cardH),
        const Radius.circular(24),
      );
      canvas.drawRRect(r, Paint()..color = const Color(0xFF04140F).withValues(alpha: 0.78));
      canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = _gold.withValues(alpha: 0.42),
      );

      _paintCenteredText(
        canvas,
        text: stats[i].$1,
        y: y + 18,
        maxWidth: cardW - 24,
        centerX: x + cardW / 2,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: Colors.white.withValues(alpha: 0.85),
        ),
      );
      _paintCenteredText(
        canvas,
        text: QuranTextFormatter.toArabicDigits(stats[i].$2.toString()),
        y: y + 60,
        maxWidth: cardW - 24,
        centerX: x + cardW / 2,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 36,
          fontWeight: FontWeight.bold,
          color: _goldLight,
        ),
      );
    }

    final refCode =
        ReferralVerificationService.instance.profileNotifier.value?.referralCode.trim();
    if (refCode != null && refCode.isNotEmpty) {
      _paintCenteredText(
        canvas,
        text: '🔑 كود الدعوة: $refCode',
        y: _height - 235,
        maxWidth: _width - 160,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: _goldLight,
        ),
      );
    }

    canvas.drawLine(
      const Offset(150, _height - 178),
      const Offset(_width - 150, _height - 178),
      Paint()
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.18),
    );

    _paintCenteredText(
      canvas,
      text: '🌿 تطبيق رفيق المسلم • اغرس بستانك على Google Play',
      y: _height - 148,
      maxWidth: _width - 160,
      style: TextStyle(
        fontFamily: 'Cairo',
        fontSize: 25,
        fontWeight: FontWeight.bold,
        color: Colors.white.withValues(alpha: 0.88),
      ),
    );
  }

  static TextPainter _paintCenteredText(
    Canvas canvas, {
    required String text,
    required double y,
    required double maxWidth,
    required TextStyle style,
    double? centerX,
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
    final cx = centerX ?? (_width / 2);
    painter.paint(canvas, Offset(cx - painter.width / 2, y));
    return painter;
  }
}
