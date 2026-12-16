import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:religious_tasks_app/features/tasks/providers/tasks_view_model.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';

class FullAdhanOverlayDialog extends StatefulWidget {
  final String prayerName;
  final String prayerKey;

  const FullAdhanOverlayDialog({
    super.key,
    required this.prayerName,
    required this.prayerKey,
  });

  @override
  State<FullAdhanOverlayDialog> createState() => _FullAdhanOverlayDialogState();
}

class _FullAdhanOverlayDialogState extends State<FullAdhanOverlayDialog>
    with SingleTickerProviderStateMixin {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  static const Color _emerald = Color(0xFF0F766E);
  static const Color _emeraldBright = Color(0xFF10B981);

  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  bool _showDua = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.96, end: 1.04).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  int _getPrayerIndex(String key) {
    switch (key.toLowerCase()) {
      case 'fajr':
        return 0;
      case 'dhuhr':
        return 1;
      case 'asr':
        return 2;
      case 'maghrib':
        return 3;
      case 'isha':
        return 4;
      default:
        return 0;
    }
  }

  Future<void> _dismissOverlay() async {
    await AppNotificationService().stopAdhanAudio();
    if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _onPrayerCompleted() async {
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final vm = Provider.of<TasksViewModel>(context, listen: false);
      vm.toggleTask(_getPrayerIndex(widget.prayerKey), completionValue: true);
    } catch (_) {}

    await AppNotificationService().stopAdhanAudio();
    if (!mounted) return;
    Navigator.pop(context);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          "تقبل الله طاعتك وصالح أعمالك في صلاة ${widget.prayerName}",
          style: GoogleFonts.cairo(fontWeight: FontWeight.w600),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _snoozeTenMinutes() async {
    HapticFeedback.selectionClick();
    final messenger = ScaffoldMessenger.of(context);
    var scheduled = false;
    try {
      await AppNotificationService().stopAdhanAudio();
      await AppNotificationService().snoozePrayerReminder(widget.prayerName);
      scheduled = true;
    } catch (_) {}

    if (!mounted) return;
    Navigator.pop(context);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          scheduled
              ? "سيتم تذكيرك بالصلاة بعد ١٠ دقائق"
              : "تعذر جدولة التذكير. حاول مرة أخرى من إعدادات التنبيهات.",
          style: GoogleFonts.cairo(fontWeight: FontWeight.w600),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFajr = widget.prayerKey.toLowerCase() == 'fajr';
    final callLine = isFajr
        ? "الصَّلَاةُ خَيْرٌ مِنَ النَّوْمِ"
        : "حَيَّ عَلَى الصَّلَاةِ  •  حَيَّ عَلَى الْفَلَاحِ";

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog.fullscreen(
        backgroundColor: const Color(0xFF04130F),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF04130F),
                    Color(0xFF0A261E),
                    Color(0xFF071A15),
                    Color(0xFF030B09),
                  ],
                  stops: [0.0, 0.38, 0.72, 1.0],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            const RepaintBoundary(
              child: CustomPaint(
                painter: _AdhanPatternPainter(
                  goldColor: _gold,
                  emeraldColor: _emerald,
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight:
                            (constraints.maxHeight - 38).clamp(0.0, double.infinity),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildTopBar(),
                          const SizedBox(height: 14),
                          _buildPrayerHeader(callLine),
                          const SizedBox(height: 18),
                          _buildMosqueMedallion(),
                          const SizedBox(height: 18),
                          _buildDuaSection(),
                          const SizedBox(height: 18),
                          _buildActionButtons(),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      children: [
        InkWell(
          onTap: _dismissOverlay,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.06),
              border: Border.all(
                color: _gold.withValues(alpha: 0.35),
              ),
            ),
            child: const Icon(
              Icons.close_rounded,
              size: 19,
              color: Colors.white70,
            ),
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF0A241D).withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: _gold.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                size: 14,
                color: _goldLight,
              ),
              const SizedBox(width: 6),
              Text(
                "رفيق المسلم",
                style: GoogleFonts.cairo(
                  color: _goldLight,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        const SizedBox(width: 38),
      ],
    );
  }

  Widget _buildPrayerHeader(String callLine) {
    return Column(
      children: [
        Text(
          "حَانَ الآنَ وَقْتُ أَذَانِ صَلَاةِ",
          textAlign: TextAlign.center,
          style: GoogleFonts.cairo(
            color: _goldLight,
            fontSize: 15,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          widget.prayerName,
          textAlign: TextAlign.center,
          style: GoogleFonts.arefRuqaa(
            color: Colors.white,
            fontSize: 46,
            fontWeight: FontWeight.bold,
            height: 1.55,
            shadows: [
              Shadow(
                color: _gold.withValues(alpha: 0.4),
                blurRadius: 18,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: _gold.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _gold.withValues(alpha: 0.32),
            ),
          ),
          child: Text(
            callLine,
            textAlign: TextAlign.center,
            style: GoogleFonts.amiri(
              color: Colors.white.withValues(alpha: 0.92),
              fontSize: 16.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMosqueMedallion() {
    return RepaintBoundary(
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          width: 184,
          height: 184,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                _gold.withValues(alpha: 0.18),
                _emerald.withValues(alpha: 0.14),
                Colors.transparent,
              ],
              stops: const [0.45, 0.78, 1.0],
            ),
            border: Border.all(
              color: _gold.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Center(
            child: Container(
              width: 146,
              height: 146,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  colors: [
                    Color(0xFF10392E),
                    Color(0xFF071E17),
                  ],
                ),
                border: Border.all(
                  color: _gold.withValues(alpha: 0.85),
                  width: 2.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _gold.withValues(alpha: 0.25),
                    blurRadius: 26,
                    spreadRadius: 2,
                  ),
                ],
              ),
              padding: const EdgeInsets.all(2.5),
              child: ClipOval(
                child: Image.asset(
                  'assets/icon/app_icon_dark.webp',
                  fit: BoxFit.cover,
                  cacheWidth: 456,
                  cacheHeight: 456,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDuaSection() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      child: _showDua
          ? Container(
              key: const ValueKey<bool>(true),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF0B2720).withValues(alpha: 0.92),
                    const Color(0xFF071A15).withValues(alpha: 0.92),
                  ],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _gold.withValues(alpha: 0.55),
                  width: 1.2,
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.menu_book_rounded,
                            color: _goldLight,
                            size: 18,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            "دعاء ما بعد الأذان",
                            style: GoogleFonts.cairo(
                              color: _goldLight,
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      InkWell(
                        onTap: () => setState(() => _showDua = false),
                        borderRadius: BorderRadius.circular(12),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.keyboard_arrow_up_rounded,
                            color: Colors.white60,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "اللَّهُمَّ رَبَّ هَذِهِ الدَّعْوَةِ التَّامَّةِ، وَالصَّلَاةِ الْقَائِمَةِ، آتِ مُحَمَّدًا الْوَسِيلَةَ وَالْفَضِيلَةَ، وَابْعَثْهُ مَقَامًا مَحْمُودًا الَّذِي وَعَدْتَهُ.",
                    textAlign: TextAlign.center,
                    style: GoogleFonts.amiri(
                      color: Colors.white.withValues(alpha: 0.95),
                      fontSize: 17,
                      height: 1.75,
                    ),
                  ),
                ],
              ),
            )
          : OutlinedButton.icon(
              key: const ValueKey<bool>(false),
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() => _showDua = true);
              },
              icon: const Icon(
                Icons.menu_book_rounded,
                color: _goldLight,
                size: 18,
              ),
              label: Text(
                "عرض دعاء ما بعد الأذان",
                style: GoogleFonts.cairo(
                  color: _goldLight,
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                backgroundColor: _gold.withValues(alpha: 0.08),
                side: BorderSide(color: _gold.withValues(alpha: 0.45)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_emeraldBright, _emerald],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _gold.withValues(alpha: 0.65),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: _emerald.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _onPrayerCompleted,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 15),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      "تمت الصلاة بحمد الله",
                      style: GoogleFonts.cairo(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _snoozeTenMinutes,
          icon: const Icon(
            Icons.snooze_rounded,
            color: _goldLight,
            size: 19,
          ),
          label: Text(
            "تذكير بعد ١٠ دقائق",
            style: GoogleFonts.cairo(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 13),
            backgroundColor: Colors.white.withValues(alpha: 0.04),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            side: BorderSide(color: _gold.withValues(alpha: 0.32)),
          ),
        ),
      ],
    );
  }
}

class _AdhanPatternPainter extends CustomPainter {
  final Color goldColor;
  final Color emeraldColor;

  const _AdhanPatternPainter({
    required this.goldColor,
    required this.emeraldColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final latticePaint = Paint()
      ..color = goldColor.withValues(alpha: 0.055)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;

    final starPaint = Paint()
      ..color = emeraldColor.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    const cell = 66.0;
    final int cols = (size.width / cell).ceil() + 1;
    final int rows = (size.height / cell).ceil() + 1;

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final cx = c * cell;
        final cy = r * cell;
        const rOuter = 17.0;
        const rInner = 7.0;

        final diamondPath = Path()
          ..moveTo(cx, cy - cell / 2)
          ..lineTo(cx + cell / 2, cy)
          ..lineTo(cx, cy + cell / 2)
          ..lineTo(cx - cell / 2, cy)
          ..close();
        canvas.drawPath(diamondPath, latticePaint);

        final starPath = Path();
        for (int i = 0; i < 16; i++) {
          final radius = i.isEven ? rOuter : rInner;
          final angle = (math.pi * i) / 8;
          final x = cx + radius * math.cos(angle);
          final y = cy + radius * math.sin(angle);
          if (i == 0) {
            starPath.moveTo(x, y);
          } else {
            starPath.lineTo(x, y);
          }
        }
        starPath.close();
        canvas.drawPath(starPath, starPaint);
      }
    }

    if (size.width > 40 && size.height > 40) {
      final outerFrame = Paint()
        ..color = goldColor.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;

      final innerFrame = Paint()
        ..color = goldColor.withValues(alpha: 0.13)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(10, 10, size.width - 20, size.height - 20),
          const Radius.circular(22),
        ),
        outerFrame,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(16, 16, size.width - 32, size.height - 32),
          const Radius.circular(18),
        ),
        innerFrame,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AdhanPatternPainter oldDelegate) {
    return oldDelegate.goldColor != goldColor ||
        oldDelegate.emeraldColor != emeraldColor;
  }
}
