import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import 'package:religious_tasks_app/core/constants/strings.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/full_adhan_overlay_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/tasks/providers/tasks_view_model.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';
import 'package:religious_tasks_app/shared/services/notifications/notification_preferences.dart';
import 'package:religious_tasks_app/shared/services/notifications/notification_preferences_service.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  Color get _emerald => context.primaryColor;
  Color get _emeraldDark => context.primaryDarkColor;
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  final NotificationPreferencesService _preferencesService =
      NotificationPreferencesService();
  final AppNotificationService _notificationService = AppNotificationService();

  NotificationPreferences _preferences = NotificationPreferences.defaults();
  bool _isLoading = true;
  bool _isApplying = false;

  bool _permNotification = true;
  bool _permLocation = true;
  bool _permBattery = true;
  bool _permOverlay = true;
  bool _permAlarm = true;

  bool get _isAllPermissionsGranted =>
      _permNotification &&
      _permLocation &&
      _permBattery &&
      _permOverlay &&
      _permAlarm;

  @override
  void initState() {
    super.initState();
    _loadStatus();
    _checkAllPermissions();
  }

  Future<void> _loadStatus() async {
    final preferences = await _preferencesService.load();
    if (!mounted) return;
    setState(() {
      _preferences = preferences;
      _isLoading = false;
    });
  }

  Future<void> _checkAllPermissions() async {
    final statusNotif = await Permission.notification.isGranted;
    final statusLoc = await Permission.locationWhenInUse.isGranted;
    final statusBattery = await Permission.ignoreBatteryOptimizations.isGranted;
    final statusOverlay = await Permission.systemAlertWindow.isGranted;
    final statusAlarm =
        Platform.isAndroid ? await Permission.scheduleExactAlarm.isGranted : true;

    if (!mounted) return;
    setState(() {
      _permNotification = statusNotif;
      _permLocation = statusLoc;
      _permBattery = statusBattery;
      _permOverlay = statusOverlay;
      _permAlarm = statusAlarm;
    });
  }

  Future<void> _runApplyingTask(Future<void> Function() task) async {
    if (_isApplying) return;
    setState(() => _isApplying = true);
    try {
      await task();
    } catch (e, stack) {
      debugPrint('Error running notification diagnostics action: $e\n$stack');
      _showMessage('حدثت مشكلة أثناء تنفيذ الإجراء');
    } finally {
      if (mounted) setState(() => _isApplying = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(message, style: GoogleFonts.cairo()),
      ),
    );
  }

  String _formatHourMinute(int hour, int minute) {
    final isPm = hour >= 12;
    final h12 = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final m = minute.toString().padLeft(2, '0');
    return QuranTextFormatter.toArabicDigits('$h12:$m ${isPm ? "م" : "ص"}');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: context.appScaffoldBg,
      appBar: AppBar(
        title: Text(
          'مركز التشخيص والأذونات',
          style: GoogleFonts.cairo(
            fontWeight: FontWeight.bold,
            fontSize: 17,
            color: isDark ? _goldLight : Colors.white,
          ),
        ),
        centerTitle: true,
        backgroundColor: isDark ? context.appHeaderBg : _emerald,
        foregroundColor: isDark ? _goldLight : Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Directionality(
              textDirection: TextDirection.rtl,
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _buildPermissionsCard(isDark),
                  const SizedBox(height: 18),
                  _buildSectionHeader(
                    Icons.phonelink_setup_rounded,
                    'تأكيد الظهور عند إغلاق التطبيق',
                    isDark: isDark,
                  ),
                  _buildBackgroundReliabilityCard(isDark),
                  const SizedBox(height: 18),
                  _buildSectionHeader(
                    Icons.dashboard_customize_rounded,
                    'حالة المنظومة الحالية',
                    isDark: isDark,
                  ),
                  _buildSystemSummaryCard(isDark),
                  const SizedBox(height: 18),
                  _buildSectionHeader(
                    Icons.build_circle_rounded,
                    'أدوات الصيانة والاختبارات الفورية',
                    isDark: isDark,
                  ),
                  _buildDiagnosticsActionsCard(isDark),
                ],
              ),
            ),
    );
  }

  Widget _buildPermissionsCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _isAllPermissionsGranted
              ? (isDark
                  ? const [Color(0xFF0E2926), Color(0xFF132234)]
                  : [_emerald, _emeraldDark])
              : (isDark
                  ? const [Color(0xFF312214), Color(0xFF1F1812)]
                  : const [Color(0xFFB45309), Color(0xFF92400E)]),
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _gold.withValues(alpha: 0.55),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : _emerald).withValues(alpha: 0.2),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: _gold.withValues(alpha: 0.5)),
                ),
                child: Icon(
                  _isAllPermissionsGranted
                      ? Icons.verified_user_rounded
                      : Icons.warning_amber_rounded,
                  color: _goldLight,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isAllPermissionsGranted
                          ? 'جميع صلاحيات التنبيهات مكتملة ✓'
                          : 'بعض الصلاحيات تحتاج تفعيل لضمان الدقة',
                      style: GoogleFonts.cairo(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'تُحفظ هنا أذونات الأندرويد الأساسية فقط، ويتم التحكم بالتنبيهات من شاشة الإعدادات الرئيسية.',
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildPermChip('الإشعارات', _permNotification),
              _buildPermChip('الموقع', _permLocation),
              _buildPermChip('تجاهل البطارية', _permBattery),
              _buildPermChip('الطفو', _permOverlay),
              _buildPermChip('المنبه الدقيق', _permAlarm),
            ],
          ),
          if (!_isAllPermissionsGranted) ...[
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () async {
                await openAppSettings();
                Future.delayed(
                  const Duration(seconds: 1),
                  _checkAllPermissions,
                );
              },
              icon: const Icon(Icons.settings_applications_rounded, size: 18),
              label: Text(
                'فتح إعدادات الصلاحيات',
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: const Color(0xFF0F172A),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSystemSummaryCard(bool isDark) {
    final dhikrModeLabel = !_preferences.hourlyDhikrEnabled
        ? 'معطّل'
        : (_preferences.dhikrDisplayMode == DhikrDisplayMode.floatingOverlay
            ? 'نافذة عائمة • كل ${QuranTextFormatter.toArabicDigits(_preferences.hourlyDhikrIntervalMinutes.toString())} د'
            : 'شريط الإشعارات • كل ${QuranTextFormatter.toArabicDigits(_preferences.hourlyDhikrIntervalMinutes.toString())} د');

    final salawatLabel = _preferences.salawatReminderEnabled
        ? 'مُفعّل • كل ${QuranTextFormatter.toArabicDigits(_preferences.salawatIntervalMinutes.toString())} د'
        : 'معطّل';

    final quietLabel = _preferences.quietHoursEnabled
        ? 'من ${_formatHourMinute(_preferences.quietHoursStartHour, _preferences.quietHoursStartMinute)} إلى ${_formatHourMinute(_preferences.quietHoursEndHour, _preferences.quietHoursEndMinute)}'
        : 'غير مفعّلة';

    final rows = <(IconData, String, String, bool)>[
      (
        Icons.auto_awesome_rounded,
        'الذكر الدوري العشوائي',
        dhikrModeLabel,
        _preferences.hourlyDhikrEnabled,
      ),
      (
        Icons.favorite_rounded,
        'الصلاة على النبي ﷺ',
        salawatLabel,
        _preferences.salawatReminderEnabled,
      ),
      (
        Icons.bedtime_rounded,
        'ساعات الهدوء',
        quietLabel,
        _preferences.quietHoursEnabled,
      ),
      (
        Icons.card_giftcard_rounded,
        'برطمان السعادة اليومي',
        _preferences.happinessJarEnabled
            ? 'الساعة ${_formatHourMinute(_preferences.happinessJarHour, _preferences.happinessJarMinute)}'
            : 'معطّل',
        _preferences.happinessJarEnabled,
      ),
      (
        Icons.menu_book_rounded,
        'سورة الملك (وقت النوم)',
        _preferences.surahMulkBubbleEnabled
            ? 'الساعة ${_formatHourMinute(_preferences.surahMulkHour, _preferences.surahMulkMinute)}'
            : 'معطّل',
        _preferences.surahMulkBubbleEnabled,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.35 : 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 18,
                color: isDark ? Colors.white10 : Colors.grey.shade200,
              ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: isDark ? 0.16 : 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    rows[i].$1,
                    size: 18,
                    color: isDark ? _goldLight : _emerald,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    rows[i].$2,
                    style: GoogleFonts.cairo(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: rows[i].$4
                        ? _emerald.withValues(alpha: isDark ? 0.22 : 0.12)
                        : (isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.grey.shade100),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    rows[i].$3,
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: rows[i].$4
                          ? (isDark ? const Color(0xFF6EE7B7) : _emeraldDark)
                          : (isDark ? Colors.white54 : Colors.grey.shade600),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDiagnosticsActionsCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : _emerald.withValues(alpha: 0.16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ElevatedButton.icon(
            onPressed: _isApplying
                ? null
                : () => _runApplyingTask(() async {
                      final tasksVm = context.read<TasksViewModel>();
                      await _notificationService.syncRecurringSchedules();
                      final today = tasksVm.prayerTimes;
                      final tomorrow = tasksVm.tomorrowPrayerTimes;
                      if (today != null && tomorrow != null) {
                        await _notificationService.schedulePrayerNotifications(
                          today: today,
                          tomorrow: tomorrow,
                        );
                      }
                      await _loadStatus();
                      _showMessage('تمت إعادة جدولة جميع التنبيهات والمنبهات بنجاح');
                    }),
            icon: const Icon(Icons.schedule_send_rounded),
            label: Text(
              'إعادة جدولة جميع الإشعارات والمنبهات',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _emerald,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _isApplying
                ? null
                : () => _runApplyingTask(() async {
                      await _notificationService.testAdhanNotification(
                        'fajr',
                        AppStrings.fajr,
                      );
                      _showMessage('تم إرسال تجربة أذان الفجر');
                    }),
            icon: Icon(Icons.mosque_rounded, color: isDark ? _goldLight : _emerald),
            label: Text('تجربة إشعار الفجر', style: GoogleFonts.cairo()),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isApplying
                ? null
                : () => _runApplyingTask(() async {
                      await _notificationService.testDhikrNotification();
                      _showMessage('تم إرسال تجربة ذكر عشوائي فوري');
                    }),
            icon: Icon(Icons.notifications_active_rounded,
                color: isDark ? _goldLight : _emerald),
            label: Text('تجربة الذكر العشوائي الفوري', style: GoogleFonts.cairo()),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isApplying
                ? null
                : () => _runApplyingTask(() async {
                      await _notificationService.testSalawatNotification();
                      _showMessage('تم إرسال تجربة الصلاة على النبي ﷺ');
                    }),
            icon: Icon(Icons.favorite_rounded, color: isDark ? _goldLight : _emerald),
            label: Text('تجربة إشعار الصلاة على النبي ﷺ', style: GoogleFonts.cairo()),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isApplying
                ? null
                : () => _runApplyingTask(() async {
                      await _notificationService.testHappinessJarNotification();
                      _showMessage('تم إرسال رسالة برطمان السعادة التجريبية 💛');
                    }),
            icon: Icon(Icons.card_giftcard_rounded,
                color: isDark ? _goldLight : _emerald),
            label: Text('تجربة رسالة برطمان السعادة', style: GoogleFonts.cairo()),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isApplying
                      ? null
                      : () => _runApplyingTask(() async {
                            final ok = await _notificationService
                                .testAthkarBubbleOverlay('ATHKAR_MORNING');
                            _showMessage(
                              ok
                                  ? 'تم إظهار أيقونة أذكار الصباح العائمة'
                                  : 'يرجى تفعيل إذن الظهور فوق التطبيقات أولاً',
                            );
                          }),
                  icon: const Icon(Icons.wb_sunny_rounded,
                      size: 16, color: _gold),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('أيقونة الصباح', style: GoogleFonts.cairo(fontSize: 12)),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isApplying
                      ? null
                      : () => _runApplyingTask(() async {
                            final ok = await _notificationService
                                .testAthkarBubbleOverlay('ATHKAR_EVENING');
                            _showMessage(
                              ok
                                  ? 'تم إظهار أيقونة أذكار المساء العائمة'
                                  : 'يرجى تفعيل إذن الظهور فوق التطبيقات أولاً',
                            );
                          }),
                  icon: Icon(Icons.nights_stay_rounded,
                      size: 16, color: isDark ? _goldLight : _emerald),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('أيقونة المساء', style: GoogleFonts.cairo(fontSize: 12)),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isApplying
                      ? null
                      : () => _runApplyingTask(() async {
                            final ok = await _notificationService
                                .testAthkarBubbleOverlay('SURAH_MULK');
                            _showMessage(
                              ok
                                  ? 'تم إظهار أيقونة سورة الملك العائمة'
                                  : 'يرجى تفعيل إذن الظهور فوق التطبيقات أولاً',
                            );
                          }),
                  icon: Icon(Icons.menu_book_rounded,
                      size: 16, color: isDark ? _goldLight : _emerald),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('سورة الملك', style: GoogleFonts.cairo(fontSize: 12)),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => const FullAdhanOverlayDialog(
                  prayerName: 'الفَجْر',
                  prayerKey: 'fajr',
                ),
              );
            },
            icon: const Icon(Icons.fullscreen_rounded, color: _goldLight),
            label: Text(
              'تجربة شاشة الأذان الفاخرة الكاملة',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _emeraldDark,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          if (_isApplying) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
        ],
      ),
    );
  }

  Widget _buildBackgroundReliabilityCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.35 : 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.battery_saver_rounded,
                  color: isDark ? _goldLight : _emerald,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أجهزة Xiaomi / Redmi / Realme / Oppo / Samsung',
                      style: GoogleFonts.cairo(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'لضمان ظهور الأيقونات العائمة حتى بعد مسح التطبيق من التطبيقات النشطة، يُنصح بتفعيل:\n'
                      '• التشغيل التلقائي (Autostart)\n'
                      '• عرض النوافذ المنبثقة أثناء العمل في الخلفية\n'
                      '• استثناء التطبيق من توفير البطارية (بلا قيود)\n'
                      'وفي حال منع النظام ظهور الأيقونة، سيصلك إشعار احتياطي مباشر يفتح الصفحة فوراً.',
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        height: 1.55,
                        color: isDark ? Colors.white70 : Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              await openAppSettings();
              Future.delayed(
                const Duration(seconds: 1),
                _checkAllPermissions,
              );
            },
            icon: Icon(
              Icons.tune_rounded,
              size: 18,
              color: isDark ? _goldLight : _emerald,
            ),
            label: Text(
              'فتح إعدادات التطبيق في النظام',
              style: GoogleFonts.cairo(
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 10),
              side: BorderSide(color: _gold.withValues(alpha: 0.5)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermChip(String label, bool granted) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: granted ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: granted
              ? Colors.greenAccent.withValues(alpha: 0.6)
              : Colors.amberAccent.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            granted ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 13,
            color: granted ? Colors.greenAccent : Colors.amberAccent,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: GoogleFonts.cairo(
              fontSize: 11,
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    IconData icon,
    String title, {
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4, top: 4),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _gold.withValues(alpha: isDark ? 0.16 : 0.14),
              border: Border.all(color: _gold.withValues(alpha: 0.45)),
            ),
            child: Icon(
              icon,
              color: isDark ? _goldLight : _emerald,
              size: 17,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.cairo(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: isDark ? _goldLight : _emeraldDark,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
