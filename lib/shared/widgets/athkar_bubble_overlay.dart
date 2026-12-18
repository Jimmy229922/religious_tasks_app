import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AthkarBubbleOverlay extends StatefulWidget {
  final String initialMode;

  const AthkarBubbleOverlay({
    super.key,
    required this.initialMode,
  });

  @override
  State<AthkarBubbleOverlay> createState() => _AthkarBubbleOverlayState();
}

class _AthkarBubbleOverlayState extends State<AthkarBubbleOverlay> {
  static const String activeOverlayModeKey = 'active_overlay_mode_v1';

  late String _mode;

  bool get _isMorning => _mode == 'ATHKAR_MORNING';
  bool get _isSurahMulk => _mode == 'SURAH_MULK';

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _loadPersistedMode();
  }

  @override
  void didUpdateWidget(covariant AthkarBubbleOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMode != widget.initialMode) {
      setState(() => _mode = widget.initialMode);
    }
  }

  Future<void> _loadPersistedMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final saved = prefs.getString(activeOverlayModeKey);
      if (mounted &&
          (saved == 'ATHKAR_MORNING' ||
              saved == 'ATHKAR_EVENING' ||
              saved == 'SURAH_MULK') &&
          saved != _mode) {
        setState(() => _mode = saved!);
      }
    } catch (_) {}
  }

  Future<void> _openAthkarScreen() async {
    try {
      await HomeWidget.saveWidgetData<String>(
        'athkar_overlay_launch_mode',
        _mode,
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName:
            'com.jimmy.religiousapp.AthkarOverlayLaunchReceiver',
      );
    } catch (_) {
      try {
        await FlutterOverlayWindow.closeOverlay();
      } catch (_) {}
    }
  }

  Future<void> _closeBubble() async {
    try {
      await FlutterOverlayWindow.closeOverlay();
    } catch (_) {}
    try {
      await HomeWidget.updateWidget(
        qualifiedAndroidName:
            'com.jimmy.religiousapp.FloatingDhikrDismissReceiver',
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isMorning = _isMorning;
    final isSurahMulk = _isSurahMulk;
    final gradientColors = isSurahMulk
        ? const [
            Color(0xFF10B981),
            Color(0xFF065F46),
            Color(0xFF022C22),
          ]
        : (isMorning
            ? const [
                Color(0xFFFEF08A),
                Color(0xFFD4AF37),
                Color(0xFF926912),
              ]
            : const [
                Color(0xFF1D4ED8),
                Color(0xFF0F2C59),
                Color(0xFF061630),
              ]);
    final labelText = isSurahMulk
        ? 'سورة\nالملك'
        : (isMorning ? 'أذكار\nالصباح' : 'أذكار\nالمساء');
    final textColor =
        isMorning ? const Color(0xFF2B1B04) : const Color(0xFFFDE68A);

    return Material(
      color: Colors.transparent,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: _openAthkarScreen,
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(-0.25, -0.3),
                      radius: 0.95,
                      colors: gradientColors,
                    ),
                    border: Border.all(
                      color: isMorning
                          ? const Color(0xFFFFFBEB).withValues(alpha: 0.75)
                          : const Color(0xFFFDE68A).withValues(alpha: 0.8),
                      width: 1.3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.32),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labelText,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: GoogleFonts.arefRuqaa(
                      fontSize: 12.5,
                      height: 1.1,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                      shadows: isMorning
                          ? [
                              Shadow(
                                color: Colors.white.withValues(alpha: 0.45),
                                blurRadius: 2,
                              ),
                            ]
                          : [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.6),
                                blurRadius: 3,
                              ),
                            ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              GestureDetector(
                onTap: _closeBubble,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xB8991B1B),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                      width: 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
    );
  }
}
