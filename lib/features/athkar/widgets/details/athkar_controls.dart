import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';

class AthkarControls extends StatefulWidget {
  final bool isMorning;
  final bool isNightMode;
  final bool showCompleted;
  final bool focusMode;
  final double fontScale;
  final double minFontScale;
  final double maxFontScale;
  final ValueChanged<bool> onToggleShowCompleted;
  final VoidCallback onToggleFocusMode;
  final ValueChanged<double> onFontScaleChanged;
  final ValueChanged<double> onStepFont;

  const AthkarControls({
    super.key,
    required this.isMorning,
    required this.isNightMode,
    required this.showCompleted,
    required this.focusMode,
    required this.fontScale,
    required this.minFontScale,
    required this.maxFontScale,
    required this.onToggleShowCompleted,
    required this.onToggleFocusMode,
    required this.onFontScaleChanged,
    required this.onStepFont,
  });

  @override
  State<AthkarControls> createState() => _AthkarControlsState();
}

class _AthkarControlsState extends State<AthkarControls> {
  bool _showFontControls = false;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    final isDark = widget.isNightMode;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? Colors.white70 : const Color(0xFF475569);
    final accent = isDark ? goldLight : context.primaryColor;
    final trackBg = isDark
        ? const Color(0xFF141B22)
        : Colors.white.withValues(alpha: 0.9);
    final border = gold.withValues(alpha: isDark ? 0.38 : 0.55);
    final percent = (widget.fontScale * 100).round();
    final arabicPercent = QuranTextFormatter.toArabicDigits('$percent');

    Widget buildSegmentTab(String label, bool selected, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              gradient: selected
                  ? LinearGradient(
                      colors: isDark
                          ? const [Color(0xFF92400E), Color(0xFFD4AF37)]
                          : const [Color(0xFFFDE68A), Color(0xFFE5B84B)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    )
                  : null,
              borderRadius: BorderRadius.circular(11),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: gold.withValues(alpha: 0.22),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  label,
                  maxLines: 1,
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: selected
                        ? (isDark ? Colors.white : const Color(0xFF451A03))
                        : textMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget buildCompactAction({
      required IconData icon,
      required String label,
      required bool active,
      required VoidCallback onTap,
    }) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              gradient: active
                  ? LinearGradient(
                      colors: isDark
                          ? const [Color(0xFF92400E), Color(0xFFD4AF37)]
                          : const [Color(0xFFFDE68A), Color(0xFFE5B84B)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    )
                  : null,
              color: active ? null : trackBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? gold : border,
                width: active ? 1.25 : 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: active
                      ? (isDark ? Colors.white : const Color(0xFF451A03))
                      : accent,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: active
                        ? (isDark ? Colors.white : const Color(0xFF451A03))
                        : textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: trackBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: border, width: 1.0),
                  ),
                  child: Row(
                    children: [
                      buildSegmentTab(
                        'غير المكتملة',
                        !widget.showCompleted,
                        () => widget.onToggleShowCompleted(false),
                      ),
                      buildSegmentTab(
                        'الكل',
                        widget.showCompleted,
                        () => widget.onToggleShowCompleted(true),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              buildCompactAction(
                icon: Icons.center_focus_strong_rounded,
                label: 'التركيز',
                active: widget.focusMode,
                onTap: widget.onToggleFocusMode,
              ),
              const SizedBox(width: 6),
              buildCompactAction(
                icon: Icons.text_fields_rounded,
                label: '$arabicPercent٪',
                active: _showFontControls,
                onTap: () => setState(() {
                  _showFontControls = !_showFontControls;
                }),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _showFontControls
                ? Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: context.appCardGradient,
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: border, width: 1.1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.text_fields_rounded,
                              color: accent,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'حجم خط الأذكار',
                              style: GoogleFonts.cairo(
                                color: textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '$arabicPercent٪',
                              style: GoogleFonts.cairo(
                                color: isDark
                                    ? goldLight
                                    : const Color(0xFF78350F),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            _buildFontButton(
                              icon: Icons.remove,
                              onTap: () => widget.onStepFont(-0.05),
                              accent:
                                  isDark ? goldLight : const Color(0xFF78350F),
                              surface: trackBg,
                              border: border,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: gold,
                                  inactiveTrackColor:
                                      gold.withValues(alpha: 0.25),
                                  thumbColor: isDark ? goldLight : gold,
                                  overlayColor: gold.withValues(alpha: 0.14),
                                ),
                                child: Slider(
                                  value: widget.fontScale,
                                  min: widget.minFontScale,
                                  max: widget.maxFontScale,
                                  divisions: 12,
                                  onChanged: widget.onFontScaleChanged,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildFontButton(
                              icon: Icons.add,
                              onTap: () => widget.onStepFont(0.05),
                              accent:
                                  isDark ? goldLight : const Color(0xFF78350F),
                              surface: trackBg,
                              border: border,
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildFontButton({
    required IconData icon,
    required VoidCallback onTap,
    required Color accent,
    required Color surface,
    required Color border,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: surface,
          shape: BoxShape.circle,
          border: Border.all(color: border),
        ),
        child: Icon(icon, color: accent, size: 18),
      ),
    );
  }
}
