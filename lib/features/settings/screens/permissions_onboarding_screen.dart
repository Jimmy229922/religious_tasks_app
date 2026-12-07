import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';
import 'package:religious_tasks_app/shared/services/notifications/notification_preferences_service.dart';
import '../../tasks/screens/tasks_screen.dart';

class PermissionsOnboardingScreen extends StatefulWidget {
  const PermissionsOnboardingScreen({super.key});

  @override
  State<PermissionsOnboardingScreen> createState() =>
      _PermissionsOnboardingScreenState();
}

class _PermissionsOnboardingScreenState
    extends State<PermissionsOnboardingScreen> with WidgetsBindingObserver {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  PermissionStatus _notificationStatus = PermissionStatus.denied;
  PermissionStatus _locationStatus = PermissionStatus.denied;
  PermissionStatus _exactAlarmStatus = PermissionStatus.denied;
  PermissionStatus _ignoreBatteryStatus = PermissionStatus.denied;
  PermissionStatus _overlayStatus = PermissionStatus.denied;
  bool _isRequestingBatch = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      const MethodChannel('religious_tasks_app/native_adhan')
          .invokeMethod<void>('hideNativeSplash')
          .catchError((_) {});
    });
    _checkPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissions();
    }
  }

  Future<void> _checkPermissions() async {
    try {
      final statuses = await Future.wait<PermissionStatus>([
        Permission.notification.status,
        Permission.locationWhenInUse.status,
        Permission.ignoreBatteryOptimizations.status,
        Permission.systemAlertWindow.status,
        if (Platform.isAndroid) Permission.scheduleExactAlarm.status,
      ]);
      final notif = statuses[0];
      final loc = statuses[1];
      final battery = statuses[2];
      final overlay = statuses[3];
      final alarm =
          Platform.isAndroid ? statuses[4] : PermissionStatus.granted;

      if (!mounted) return;
      setState(() {
        _notificationStatus = notif;
        _locationStatus = loc;
        _exactAlarmStatus = alarm;
        _ignoreBatteryStatus = battery;
        _overlayStatus = overlay;
      });
    } catch (_) {}
  }

  Future<void> _requestPermission(Permission permission) async {
    HapticFeedback.selectionClick();
    try {
      if (permission == Permission.ignoreBatteryOptimizations) {
        final status = await permission.request();
        if (!status.isGranted) {
          await openAppSettings();
        }
        await _checkPermissions();
        return;
      }

      if (permission == Permission.systemAlertWindow) {
        await permission.request();
        await _checkPermissions();
        return;
      }

      final status = await permission.request();
      await _checkPermissions();

      if (status.isPermanentlyDenied && mounted) {
        _showOpenSettingsDialog();
      }
    } catch (_) {}
  }

  Future<void> _requestEssentialPermissions() async {
    if (_isRequestingBatch) return;
    HapticFeedback.mediumImpact();
    setState(() => _isRequestingBatch = true);
    try {
      if (!_notificationStatus.isGranted) {
        await _requestPermission(Permission.notification);
      }
      if (!mounted) return;
      if (!_locationStatus.isGranted) {
        await _requestPermission(Permission.locationWhenInUse);
      }
    } finally {
      if (mounted) {
        setState(() => _isRequestingBatch = false);
      }
    }
  }

  void _showOpenSettingsDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: isDark ? const Color(0xFF15202B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'تفعيل الصلاحية من الإعدادات',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          content: Text(
            'تم رفض الصلاحية سابقاً. يمكنك تفعيلها يدوياً من إعدادات التطبيق لضمان عمل الأذان والتنبيهات بدقة.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              height: 1.6,
              color: isDark
                  ? const Color(0xFFCBD5E1)
                  : const Color(0xFF475569),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'إلغاء',
                style: TextStyle(fontFamily: 'Cairo'),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                openAppSettings();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.primaryColor,
                foregroundColor: Colors.white,
              ),
              child: const Text(
                'فتح الإعدادات',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _finishOnboarding() async {
    HapticFeedback.mediumImpact();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_completed', true);

    if (_overlayStatus.isGranted) {
      final prefsService = NotificationPreferencesService();
      await prefsService.setFloatingDhikrEnabled(true);
    }

    AppNotificationService().init().catchError((Object error) {
      debugPrint('Notification init error: $error');
    });

    if (!mounted) return;
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => TasksScreen(themeProvider: themeProvider),
      ),
    );
  }

  void _showLockGuideDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final bodyColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);

    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: isDark ? const Color(0xFF15202B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: _gold.withValues(alpha: 0.45)),
          ),
          title: Row(
            children: [
              const Icon(Icons.lock_outline_rounded, color: _gold, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'قفل التطبيق في الخلفية',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildGuideStep('١', 'افتح قائمة التطبيقات الأخيرة (المهام).', bodyColor),
                const SizedBox(height: 8),
                _buildGuideStep(
                    '٢', 'اضغط مطولاً على بطاقة تطبيق «رفيق المسلم».', bodyColor),
                const SizedBox(height: 8),
                _buildGuideStep('٣', 'اضغط على أيقونة القفل لتثبيته في الذاكرة.', bodyColor),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: isDark ? 0.14 : 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'يساعد قفل التطبيق على تقليل إيقاف الأذان والأذكار عند تنظيف الذاكرة على بعض الهواتف.',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      height: 1.5,
                      color: isDark
                          ? Colors.amber.shade200
                          : const Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'فهمت',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuideStep(String num, String text, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: _gold.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              num,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: _gold,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              height: 1.5,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final accentDark = context.primaryDarkColor;

    final isAndroid = Platform.isAndroid;
    final totalCount = isAndroid ? 5 : 2;
    final grantedCount = (_notificationStatus.isGranted ? 1 : 0) +
        (_locationStatus.isGranted ? 1 : 0) +
        (isAndroid && _exactAlarmStatus.isGranted ? 1 : 0) +
        (isAndroid && _ignoreBatteryStatus.isGranted ? 1 : 0) +
        (isAndroid && _overlayStatus.isGranted ? 1 : 0);
    final essentialGranted =
        _notificationStatus.isGranted && _locationStatus.isGranted;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: context.appScaffoldBg,
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: context.appBgGradient,
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _OnboardingLatticePainter(
                        color: _gold.withValues(alpha: isDark ? 0.06 : 0.11),
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildHeroHeader(isDark, accent, accentDark),
                              const SizedBox(height: 16),
                              _buildReadinessCard(
                                isDark: isDark,
                                accent: accent,
                                grantedCount: grantedCount,
                                totalCount: totalCount,
                                essentialGranted: essentialGranted,
                              ),
                              const SizedBox(height: 12),
                              _buildMoazzenTipCard(
                                isDark: isDark,
                                accent: accent,
                              ),
                              const SizedBox(height: 18),
                              _buildSectionTitle(
                                isDark: isDark,
                                accent: accent,
                                title: 'الصلاحيات الأساسية',
                                subtitle: 'لتشغيل الأذان ومواقيت الصلاة والقبلة',
                              ),
                              const SizedBox(height: 10),
                              _buildPermissionCard(
                                title: 'الإشعارات والتنبيهات',
                                description:
                                    'لتلقي تنبيهات الأذان والأذكار وموعد ورد الختمة في وقتها.',
                                badge: 'أساسي',
                                icon: Icons.notifications_active_rounded,
                                status: _notificationStatus,
                                isDark: isDark,
                                accent: accent,
                                onTap: () =>
                                    _requestPermission(Permission.notification),
                              ),
                              const SizedBox(height: 10),
                              _buildPermissionCard(
                                title: 'الموقع الجغرافي',
                                description:
                                    'لحساب مواقيت الصلاة واتجاه القبلة بدقة حسب موقعك الحالي.',
                                badge: 'أساسي',
                                icon: Icons.location_on_rounded,
                                status: _locationStatus,
                                isDark: isDark,
                                accent: accent,
                                onTap: () => _requestPermission(
                                    Permission.locationWhenInUse),
                              ),
                              if (isAndroid) ...[
                                const SizedBox(height: 20),
                                _buildSectionTitle(
                                  isDark: isDark,
                                  accent: accent,
                                  title: 'تحسين الدقة والاستقرار (اختياري)',
                                  subtitle:
                                      'تضمن عمل الأذان بالثانية واستمرار الأذكار في الخلفية',
                                ),
                                const SizedBox(height: 10),
                                _buildPermissionCard(
                                  title: 'المنبه الدقيق',
                                  description:
                                      'لرفع الأذان في وقته المحدد بدقة تامة دون تأخير من النظام.',
                                  badge: 'اختياري',
                                  icon: Icons.alarm_rounded,
                                  status: _exactAlarmStatus,
                                  isDark: isDark,
                                  accent: accent,
                                  onTap: () => _requestPermission(
                                      Permission.scheduleExactAlarm),
                                ),
                                const SizedBox(height: 10),
                                _buildPermissionCard(
                                  title: 'إلغاء قيود البطارية',
                                  description:
                                      'يحافظ على وصول تنبيهات الصلاة والأذكار في الخلفية.',
                                  badge: 'اختياري',
                                  icon: Icons.battery_charging_full_rounded,
                                  status: _ignoreBatteryStatus,
                                  isDark: isDark,
                                  accent: accent,
                                  onTap: () => _requestPermission(
                                      Permission.ignoreBatteryOptimizations),
                                ),
                                const SizedBox(height: 10),
                                _buildPermissionCard(
                                  title: 'الظهور فوق التطبيقات',
                                  description:
                                      'لعرض الأذكار العائمة اللطيفة أثناء استخدامك للهاتف.',
                                  badge: 'اختياري',
                                  icon: Icons.layers_rounded,
                                  status: _overlayStatus,
                                  isDark: isDark,
                                  accent: accent,
                                  onTap: () => _requestPermission(
                                      Permission.systemAlertWindow),
                                ),
                                const SizedBox(height: 10),
                                _buildGuideCard(isDark),
                              ],
                            ],
                          ),
                        ),
                      ),
                      _buildBottomActionsBar(
                        isDark: isDark,
                        accent: accent,
                        essentialGranted: essentialGranted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(bool isDark, Color accent, Color accentDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0A2820), Color(0xFF0F2230)]
              : [accent, accentDark],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.5 : 0.7),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : accent).withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? const Color(0xFF0A241D) : Colors.white,
              border: Border.all(color: _gold, width: 2.2),
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: 0.3),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                isDark
                    ? 'assets/icon/app_icon_dark.jpg'
                    : 'assets/icon/app_icon_light.jpg',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.mosque_rounded,
                  size: 40,
                  color: isDark ? _goldLight : accent,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'أهلاً بك في رفيق المسلم',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 21,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'خطوة سريعة لتهيئة الأذان ومواقيت الصلاة والقرآن الكريم بدقة عالية',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              height: 1.5,
              color: Colors.white.withValues(alpha: 0.86),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadinessCard({
    required bool isDark,
    required Color accent,
    required int grantedCount,
    required int totalCount,
    required bool essentialGranted,
  }) {
    final ratio = totalCount > 0 ? (grantedCount / totalCount).clamp(0.0, 1.0) : 0.0;
    final grantedAr = QuranTextFormatter.toArabicDigits(grantedCount.toString());
    final totalAr = QuranTextFormatter.toArabicDigits(totalCount.toString());

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D28) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: essentialGranted
              ? const Color(0xFF10B981).withValues(alpha: 0.55)
              : _gold.withValues(alpha: isDark ? 0.35 : 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                essentialGranted
                    ? Icons.verified_rounded
                    : Icons.tune_rounded,
                size: 19,
                color: essentialGranted ? const Color(0xFF10B981) : _gold,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  essentialGranted
                      ? 'الأساسيات مفعّلة وجاهز للبدء'
                      : 'جاهزية الأذونات الأساسية',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: (essentialGranted ? const Color(0xFF10B981) : accent)
                      .withValues(alpha: isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$grantedAr من $totalAr',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: essentialGranted
                        ? const Color(0xFF10B981)
                        : (isDark ? _goldLight : accent),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: isDark
                  ? Colors.white12
                  : accent.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(
                essentialGranted ? const Color(0xFF10B981) : _gold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMoazzenTipCard({
    required bool isDark,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A2228) : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.55 : 0.7),
          width: 1.2,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: isDark ? 0.2 : 0.18),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.record_voice_over_rounded,
              size: 20,
              color: isDark ? _goldLight : const Color(0xFF92400E),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ملاحظة هامة: اختر صوت الشيخ للأذان',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? _goldLight : const Color(0xFF78350F),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'الوضع الافتراضي للأذان الآن هو صوت الجهاز العادي؛ لتفعيل الأذان بصوت الشيخ المفضل لك، افتح «الإعدادات ← صوت الأذان واختيار الشيخ» أول ما تدخل التطبيق.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.8,
                    height: 1.5,
                    color: isDark
                        ? const Color(0xFFE2E8F0)
                        : const Color(0xFF78350F),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle({
    required bool isDark,
    required Color accent,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: _gold,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              subtitle,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                color: isDark ? Colors.white60 : const Color(0xFF475569),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionCard({
    required String title,
    required String description,
    required String badge,
    required IconData icon,
    required PermissionStatus status,
    required bool isDark,
    required Color accent,
    required VoidCallback onTap,
  }) {
    final isGranted = status.isGranted;
    const grantedGreen = Color(0xFF10B981);
    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final descColor = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);

    return InkWell(
      onTap: isGranted ? null : onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isGranted
              ? grantedGreen.withValues(alpha: isDark ? 0.14 : 0.08)
              : (isDark ? const Color(0xFF131D28) : Colors.white),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isGranted
                ? grantedGreen.withValues(alpha: 0.6)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : _gold.withValues(alpha: 0.35)),
            width: isGranted ? 1.4 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: (isGranted ? grantedGreen : accent)
                    .withValues(alpha: isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                size: 22,
                color: isGranted
                    ? grantedGreen
                    : (isDark ? _goldLight : accent),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: titleColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: (badge == 'أساسي' ? _gold : accent)
                              .withValues(alpha: isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: badge == 'أساسي'
                                ? (isDark
                                    ? _goldLight
                                    : const Color(0xFF92400E))
                                : (isDark ? Colors.tealAccent : accent),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    description,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      height: 1.45,
                      color: descColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (isGranted)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: grantedGreen.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_rounded,
                        color: grantedGreen, size: 17),
                    SizedBox(width: 4),
                    Text(
                      'مفعّل',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: grantedGreen,
                      ),
                    ),
                  ],
                ),
              )
            else
              ElevatedButton(
                onPressed: onTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                child: const Text(
                  'تفعيل',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuideCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? _gold.withValues(alpha: 0.12)
            : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.4 : 0.55),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              Icons.lock_outline_rounded,
              color: isDark ? _goldLight : const Color(0xFF92400E),
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'قفل التطبيق في الخلفية',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? _goldLight : const Color(0xFF78350F),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'نصيحة مفيدة لتقليل إيقاف التنبيهات في الخلفية على بعض الأجهزة.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    color: isDark
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: _showLockGuideDialog,
            style: OutlinedButton.styleFrom(
              foregroundColor:
                  isDark ? _goldLight : const Color(0xFF92400E),
              side: BorderSide(color: _gold.withValues(alpha: 0.7)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 34),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'الطريقة',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionsBar({
    required bool isDark,
    required Color accent,
    required bool essentialGranted,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0A141A).withValues(alpha: 0.94)
            : Colors.white.withValues(alpha: 0.95),
        border: Border(
          top: BorderSide(
            color: _gold.withValues(alpha: isDark ? 0.3 : 0.35),
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!essentialGranted) ...[
            ElevatedButton.icon(
              onPressed: _isRequestingBatch ? null : _requestEssentialPermissions,
              icon: _isRequestingBatch
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.verified_user_rounded, size: 20),
              label: const Text(
                'تفعيل الصلاحيات الأساسية الآن',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: _finishOnboarding,
              child: Text(
                'تخطي الآن والدخول للتطبيق',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? const Color(0xFFCBD5E1)
                      : const Color(0xFF475569),
                ),
              ),
            ),
          ] else ...[
            ElevatedButton.icon(
              onPressed: _finishOnboarding,
              icon: const Icon(Icons.arrow_forward_rounded, size: 20),
              label: const Text(
                'ابدأ رحلتك في رفيق المسلم',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OnboardingLatticePainter extends CustomPainter {
  final Color color;
  const _OnboardingLatticePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    const step = 34.0;
    for (double x = 0; x <= size.width + step; x += step) {
      for (double y = 0; y <= size.height + step; y += step) {
        final path = Path()
          ..moveTo(x, y - 9)
          ..lineTo(x + 9, y)
          ..lineTo(x, y + 9)
          ..lineTo(x - 9, y)
          ..close();
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _OnboardingLatticePainter oldDelegate) =>
      oldDelegate.color != color;
}
