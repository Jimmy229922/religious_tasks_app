import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/features/support/screens/support_screen.dart';

Future<void> showSupportAnnouncementDialog(
  BuildContext context, {
  required SharedPreferences prefs,
}) async {
  if (prefs.getBool(SupportAnnouncementDialog.shownPrefKey) ?? false) return;
  if (!context.mounted) return;

  var openSupport = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => SupportAnnouncementDialog(
      onClose: () => Navigator.of(ctx).pop(),
      onOpenSupport: () {
        openSupport = true;
        Navigator.of(ctx).pop();
      },
    ),
  ).whenComplete(() async {
    await prefs.setBool(SupportAnnouncementDialog.shownPrefKey, true);
  });

  if (openSupport && context.mounted) {
    HapticFeedback.selectionClick();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/support'),
        builder: (_) => const SupportScreen(),
      ),
    );
  }
}

class SupportAnnouncementDialog extends StatelessWidget {
  static const String shownPrefKey = 'support_feature_announcement_shown_v1';

  final VoidCallback onClose;
  final VoidCallback onOpenSupport;

  const SupportAnnouncementDialog({
    super.key,
    required this.onClose,
    required this.onOpenSupport,
  });

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final accentDark = context.primaryDarkColor;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        backgroundColor: isDark ? const Color(0xFF131D2B) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(
            color: gold.withValues(alpha: isDark ? 0.55 : 0.65),
            width: 1.4,
          ),
        ),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: isDark
                            ? const [Color(0xFF0E2926), Color(0xFF132234)]
                            : [accent, accentDark],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      border: Border.all(color: gold, width: 1.8),
                      boxShadow: [
                        BoxShadow(
                          color: gold.withValues(alpha: 0.25),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.support_agent_rounded,
                      color: goldLight,
                      size: 32,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: gold.withValues(alpha: isDark ? 0.16 : 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: gold.withValues(alpha: 0.55),
                      ),
                    ),
                    child: Text(
                      'إضافة جديدة في رفيق المسلم',
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? goldLight : const Color(0xFF92400E),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'مركز الدعم والاقتراحات',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'تم إضافة نظام دعم واقتراحات متكامل داخل التطبيق. لو عندك أي اقتراح، تعديل، مشكلة تقنية، أو استفسار — تقدر تبعتهولنا مباشرةً من استمارة الدعم.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 13,
                    height: 1.6,
                    color: isDark
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF182230)
                        : const Color(0xFFF6FAF8),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: gold.withValues(alpha: isDark ? 0.28 : 0.35),
                    ),
                  ),
                  child: Column(
                    children: [
                      _infoRow(
                        icon: Icons.lock_outline_rounded,
                        text:
                            'رسائلك خاصة بك وحدك ولا يراها أي مستخدم آخر (رسالة مفتوحة واحدة حتى نرد عليك).',
                        isDark: isDark,
                        accent: accent,
                        goldLight: goldLight,
                      ),
                      const SizedBox(height: 10),
                      _infoRow(
                        icon: Icons.smartphone_rounded,
                        text:
                            'يُرفق نوع الجهاز وإصدار التطبيق تلقائياً لمساعدتك بشكل أسرع.',
                        isDark: isDark,
                        accent: accent,
                        goldLight: goldLight,
                      ),
                      const SizedBox(height: 10),
                      _infoRow(
                        icon: Icons.notifications_active_rounded,
                        text:
                            'يوصلك الرد داخل التطبيق مع إشعار فوري، وتقدر تلاقيه دائماً في: الإعدادات ← الدعم والتطبيق ← مركز الدعم والاقتراحات.',
                        isDark: isDark,
                        accent: accent,
                        goldLight: goldLight,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onClose,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark
                              ? Colors.white70
                              : const Color(0xFF475569),
                          side: BorderSide(
                            color: isDark
                                ? Colors.white24
                                : Colors.grey.shade300,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          'حسناً',
                          style: GoogleFonts.cairo(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: onOpenSupport,
                        icon: const Icon(Icons.support_agent_rounded, size: 18),
                        label: Text(
                          'افتح الدعم الآن',
                          style: GoogleFonts.cairo(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow({
    required IconData icon,
    required String text,
    required bool isDark,
    required Color accent,
    required Color goldLight,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 18,
          color: isDark ? goldLight : accent,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.cairo(
              fontSize: 11.8,
              height: 1.5,
              color: isDark ? Colors.white.withValues(alpha: 0.9) : const Color(0xFF1E293B),
            ),
          ),
        ),
      ],
    );
  }
}
