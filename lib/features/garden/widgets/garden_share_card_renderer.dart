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

  static Future<File?> renderGardenCardPng(
    DhikrGardenProfile profile, {
    ui.Image? sceneImage,
    int activeRealm = 1,
  }) async {
    ui.Picture? picture;
    ui.Image? image;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        const Rect.fromLTWH(0, 0, _width, _height),
      );

      _drawBackground(canvas);
      _drawContent(
        canvas,
        profile,
        sceneImage: sceneImage,
        activeRealm: activeRealm,
      );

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

  static String _ar(int value) =>
      QuranTextFormatter.toArabicDigits(value.toString());

  static void _drawContent(
    Canvas canvas,
    DhikrGardenProfile profile, {
    ui.Image? sceneImage,
    int activeRealm = 1,
  }) {
    final safeRealm = activeRealm.clamp(1, profile.unlockedRealmsCount);
    final realmProfile = profile.forRealm(safeRealm);
    final realmTitle = DhikrGardenProfile.realmTitleFor(safeRealm);

    if (sceneImage != null) {
      _drawSceneShowcaseContent(
        canvas,
        profile,
        realmProfile,
        realmTitle,
        sceneImage,
      );
    } else {
      _drawFallbackStatsContent(canvas, profile, realmProfile, realmTitle);
    }
    _drawFooter(canvas);
  }

  static void _drawSceneShowcaseContent(
    Canvas canvas,
    DhikrGardenProfile profile,
    DhikrGardenProfile realmProfile,
    String realmTitle,
    ui.Image sceneImage,
  ) {
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(_width / 2, 85), width: 760, height: 54),
      const Radius.circular(27),
    );
    canvas.drawRRect(pillRect, Paint()..color = _gold.withValues(alpha: 0.16));
    canvas.drawRRect(
      pillRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _gold.withValues(alpha: 0.62),
    );
    _paintCenteredText(
      canvas,
      text: '🌴 بستان الذكر • $realmTitle',
      y: 66,
      maxWidth: 720,
      maxLines: 1,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 23,
        fontWeight: FontWeight.bold,
        color: _goldLight,
      ),
    );

    _paintCenteredText(
      canvas,
      text: 'بستان ${profile.displayName}  •  ${profile.realmRankTitle}',
      y: 122,
      maxWidth: _width - 130,
      maxLines: 1,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 28,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    );

    final intention = profile.intentionBanner.trim();
    final hasIntention = intention.isNotEmpty;
    final double sceneHeight = hasIntention ? 556.0 : 592.0;
    final sceneRect = Rect.fromLTWH(58, 176, _width - 116, sceneHeight);
    final sceneRRect = RRect.fromRectAndRadius(
      sceneRect,
      const Radius.circular(30),
    );

    canvas.drawRRect(
      sceneRRect.shift(const Offset(0, 8)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.42)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );

    canvas.save();
    canvas.clipRRect(sceneRRect);
    final srcSize = Size(
      sceneImage.width.toDouble(),
      sceneImage.height.toDouble(),
    );
    final fitted = applyBoxFit(BoxFit.cover, srcSize, sceneRect.size);
    final srcRect = Alignment.center.inscribe(
      fitted.source,
      Offset.zero & srcSize,
    );
    final dstRect = Alignment.center.inscribe(fitted.destination, sceneRect);
    canvas.drawImageRect(
      sceneImage,
      srcRect,
      dstRect,
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        sceneRect.left,
        sceneRect.bottom - 84,
        sceneRect.width,
        84,
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            const Color(0xFF04140F).withValues(alpha: 0.45),
          ],
        ).createShader(
          Rect.fromLTWH(
            sceneRect.left,
            sceneRect.bottom - 84,
            sceneRect.width,
            84,
          ),
        ),
    );
    canvas.restore();

    canvas.drawRRect(
      sceneRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..color = _gold.withValues(alpha: 0.78),
    );

    double cursorY = sceneRect.bottom + 16;
    final tierPainter = _paintCenteredText(
      canvas,
      text: '🏰 ${realmProfile.palaceTierTitle}',
      y: cursorY,
      maxWidth: _width - 140,
      maxLines: 1,
      style: const TextStyle(
        fontFamily: 'Amiri',
        fontSize: 31,
        fontWeight: FontWeight.bold,
        color: _goldLight,
      ),
    );
    cursorY += tierPainter.height + 6;

    if (hasIntention) {
      final intPainter = _paintCenteredText(
        canvas,
        text: '🤍 $intention',
        y: cursorY,
        maxWidth: _width - 150,
        maxLines: 1,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: Colors.white.withValues(alpha: 0.9),
        ),
      );
      cursorY += intPainter.height + 10;
    } else {
      cursorY += 6;
    }

    final gridBottomY = _drawStatsGrid(
      canvas,
      stats: _statsForProfile(realmProfile),
      startY: cursorY,
      columns: 3,
      cardWidth: 298,
      cardHeight: 98,
      colGap: 18,
      rowGap: 14,
      labelFontSize: 21,
      valueFontSize: 32,
      labelYOffset: 12,
      valueYOffset: 48,
    );

    final stripY = gridBottomY + 16;
    final stripRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(75, stripY, _width - 150, 50),
      const Radius.circular(18),
    );
    canvas.drawRRect(
      stripRRect,
      Paint()..color = const Color(0xFF04140F).withValues(alpha: 0.72),
    );
    canvas.drawRRect(
      stripRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = _gold.withValues(alpha: 0.36),
    );

    final String summaryLine = profile.unlockedRealmsCount > 1
        ? '🌍 إجمالي البستان:  🌴 ${_ar(profile.palmsCount)} • 🌳 ${_ar(profile.treesCount)} • 🌸 ${_ar(profile.salawatRosesCount)} • 💎 ${_ar(profile.treasuresCount)} • 🏰 ${_ar(profile.palacesCount)} • 💧 ${_ar(profile.athkarRiverCompletions)}'
        : '✨ مجموع النقاط: ${_ar(profile.totalScore)}  •  ${profile.isWateredToday ? "💧 مسقي بالذكر اليوم" : "🌿 بانتظار سُقيا اليوم"}';

    _paintCenteredText(
      canvas,
      text: summaryLine,
      y: stripY + 10,
      maxWidth: _width - 180,
      maxLines: 1,
      style: TextStyle(
        fontFamily: 'Cairo',
        fontSize: profile.unlockedRealmsCount > 1 ? 19 : 21,
        fontWeight: FontWeight.w700,
        color: profile.unlockedRealmsCount > 1
            ? Colors.white.withValues(alpha: 0.92)
            : _goldLight,
      ),
    );
  }

  static void _drawFallbackStatsContent(
    Canvas canvas,
    DhikrGardenProfile profile,
    DhikrGardenProfile realmProfile,
    String realmTitle,
  ) {
    double cursorY = 88;

    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(_width / 2, cursorY + 30), width: 720, height: 60),
      const Radius.circular(30),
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
      text: '🌴 بستان الذكر • $realmTitle',
      y: cursorY + 12,
      maxWidth: 680,
      maxLines: 1,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 24,
        fontWeight: FontWeight.bold,
        color: _goldLight,
      ),
    );
    cursorY += 96;

    final namePainter = _paintCenteredText(
      canvas,
      text: 'بستان ${profile.displayName}',
      y: cursorY,
      maxWidth: _width - 160,
      maxLines: 1,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 44,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    );
    cursorY += namePainter.height + 14;

    if (profile.intentionBanner.trim().isNotEmpty) {
      final intPainter = _paintCenteredText(
        canvas,
        text: '🤍 ${profile.intentionBanner.trim()}',
        y: cursorY,
        maxWidth: _width - 180,
        maxLines: 2,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 26,
          fontWeight: FontWeight.w600,
          color: Colors.white.withValues(alpha: 0.9),
        ),
      );
      cursorY += intPainter.height + 20;
    }

    final tierPainter = _paintCenteredText(
      canvas,
      text: '🏰 ${realmProfile.palaceTierTitle}',
      y: cursorY,
      maxWidth: _width - 180,
      maxLines: 1,
      style: const TextStyle(
        fontFamily: 'Amiri',
        fontSize: 36,
        fontWeight: FontWeight.bold,
        color: _goldLight,
      ),
    );
    cursorY += tierPainter.height + 30;

    _drawStatsGrid(
      canvas,
      stats: _statsForProfile(realmProfile),
      startY: cursorY,
      columns: 2,
      cardWidth: 430,
      cardHeight: 124,
      colGap: 28,
      rowGap: 20,
      labelFontSize: 24,
      valueFontSize: 35,
      labelYOffset: 16,
      valueYOffset: 58,
    );
  }

  static List<(String, int)> _statsForProfile(DhikrGardenProfile target) => [
        ('🌴 النخيل', target.palmsCount),
        ('🌳 الأشجار', target.treesCount),
        ('🌸 الورود', target.salawatRosesCount),
        ('💎 الكنوز', target.treasuresCount),
        ('🏰 القصور', target.palacesCount),
        ('💧 الأنهار', target.morningEveningCompletions),
      ];

  static double _drawStatsGrid(
    Canvas canvas, {
    required List<(String, int)> stats,
    required double startY,
    required int columns,
    required double cardWidth,
    required double cardHeight,
    required double colGap,
    required double rowGap,
    required double labelFontSize,
    required double valueFontSize,
    required double labelYOffset,
    required double valueYOffset,
  }) {
    final totalGridWidth = columns * cardWidth + (columns - 1) * colGap;
    final startX = (_width - totalGridWidth) / 2;
    double maxBottom = startY;

    for (int i = 0; i < stats.length; i++) {
      final logicalCol = i % columns;
      final visualCol = (columns - 1) - logicalCol;
      final row = i ~/ columns;
      final x = startX + visualCol * (cardWidth + colGap);
      final y = startY + row * (cardHeight + rowGap);
      final bottom = y + cardHeight;
      if (bottom > maxBottom) maxBottom = bottom;

      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, cardWidth, cardHeight),
        const Radius.circular(22),
      );
      canvas.drawRRect(
        r,
        Paint()..color = const Color(0xFF04140F).withValues(alpha: 0.78),
      );
      canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = _gold.withValues(alpha: 0.42),
      );

      _paintCenteredText(
        canvas,
        text: stats[i].$1,
        y: y + labelYOffset,
        maxWidth: cardWidth - 20,
        maxLines: 1,
        centerX: x + cardWidth / 2,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: labelFontSize,
          fontWeight: FontWeight.w700,
          color: Colors.white.withValues(alpha: 0.85),
        ),
      );
      _paintCenteredText(
        canvas,
        text: _ar(stats[i].$2),
        y: y + valueYOffset,
        maxWidth: cardWidth - 20,
        maxLines: 1,
        centerX: x + cardWidth / 2,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: valueFontSize,
          fontWeight: FontWeight.bold,
          color: _goldLight,
        ),
      );
    }

    return maxBottom;
  }

  static void _drawFooter(Canvas canvas) {
    final refCode = ReferralVerificationService
        .instance.profileNotifier.value?.referralCode
        .trim();
    if (refCode != null && refCode.isNotEmpty) {
      _paintCenteredText(
        canvas,
        text: '🔑 كود الدعوة: $refCode',
        y: _height - 196,
        maxWidth: _width - 160,
        maxLines: 1,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 26,
          fontWeight: FontWeight.bold,
          color: _goldLight,
        ),
      );
    }

    canvas.drawLine(
      const Offset(150, _height - 138),
      const Offset(_width - 150, _height - 138),
      Paint()
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.18),
    );

    _paintCenteredText(
      canvas,
      text: '🌿 تطبيق رفيق المسلم • اغرس بستانك على Google Play',
      y: _height - 112,
      maxWidth: _width - 160,
      maxLines: 1,
      style: TextStyle(
        fontFamily: 'Cairo',
        fontSize: 24,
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
