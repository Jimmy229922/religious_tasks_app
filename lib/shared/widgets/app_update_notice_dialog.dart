import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/shared/services/updates/app_update_service.dart';
import 'package:religious_tasks_app/shared/services/updates/update_view_model.dart';

Future<void> showAppUpdateNoticeDialog(
  BuildContext context, {
  required Map<String, dynamic> updateInfo,
  required SharedPreferences prefs,
}) async {
  bool dontShowToday = false;
  String currentVersion = '';
  try {
    final packageInfo = await PackageInfo.fromPlatform();
    currentVersion = packageInfo.version.trim();
  } catch (_) {}
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AppUpdateNoticeDialog(
            updateInfo: updateInfo,
            currentVersion: currentVersion,
            dontShowToday: dontShowToday,
            onToggleDontShowToday: (val) {
              setDialogState(() {
                dontShowToday = val;
              });
            },
            onClose: () => Navigator.of(ctx).pop(),
          );
        },
      );
    },
  );

  if (dontShowToday) {
    await AppUpdateService.snoozeUntilTomorrow(prefs);
  }
}

class AppUpdateNoticeDialog extends StatelessWidget {
  final Map<String, dynamic> updateInfo;
  final String currentVersion;
  final bool dontShowToday;
  final ValueChanged<bool> onToggleDontShowToday;
  final VoidCallback onClose;

  const AppUpdateNoticeDialog({
    super.key,
    required this.updateInfo,
    this.currentVersion = '',
    required this.dontShowToday,
    required this.onToggleDontShowToday,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final accentDark = context.primaryDarkColor;

    final rawVersion = (updateInfo['version'] as String? ?? '').trim();
    final rawCurrentVersion = currentVersion.trim();
    final rawNotes = (updateInfo['releaseNotes'] as String? ?? '').trim();

    final versionBadgeText = rawVersion.isEmpty
        ? null
        : (rawCurrentVersion.isNotEmpty
            ? 'من ${QuranTextFormatter.toArabicDigits(rawCurrentVersion)} إلى الإصدار الجديد ${QuranTextFormatter.toArabicDigits(rawVersion)}'
            : 'الإصدار الجديد ${QuranTextFormatter.toArabicDigits(rawVersion)}');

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
                      Icons.new_releases_rounded,
                      color: goldLight,
                      size: 32,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'يتوفر إصدار جديد من رفيق المسلم',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                if (versionBadgeText != null) ...[
                  const SizedBox(height: 8),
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
                        versionBadgeText,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark ? goldLight : const Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'تم طرح تحديث جديد للتطبيق على متجر Google Play يحمل تحسينات جديدة ومزايا إضافية. يُفضّل تحديث التطبيق من المتجر للحصول على أفضل تجربة.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 13,
                    height: 1.6,
                    color: isDark
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF475569),
                  ),
                ),
                if (rawNotes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1A2636)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? Colors.white10 : Colors.grey.shade200,
                      ),
                    ),
                    child: Text(
                      rawNotes,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: 11.8,
                        height: 1.5,
                        color: isDark ? Colors.white70 : Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF182230)
                        : const Color(0xFFF6FAF8),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark
                          ? Colors.white10
                          : accent.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: CheckboxListTile(
                      value: dontShowToday,
                      onChanged: (val) => onToggleDontShowToday(val ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: accent,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      title: Text(
                        'عدم الإظهار مرة أخرى اليوم',
                        style: GoogleFonts.cairo(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      subtitle: Text(
                        'سيظهر التذكير مجدداً في اليوم التالي حتى تقوم بالتحديث',
                        style: GoogleFonts.cairo(
                          fontSize: 10.8,
                          color: isDark ? Colors.white60 : Colors.grey.shade600,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onClose,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                          side: BorderSide(
                            color: isDark ? Colors.white24 : Colors.grey.shade300,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          'لاحقاً',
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
                        onPressed: () {
                          onClose();
                          UpdateViewModel.openPlayStore();
                        },
                        icon: const Icon(Icons.system_update_rounded, size: 18),
                        label: Text(
                          'تحديث الآن',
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
}
