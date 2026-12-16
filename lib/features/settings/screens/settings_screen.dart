import 'dart:async';
import 'dart:convert';
import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' as intl;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/core/constants/strings.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/services/backup_service.dart';
import 'package:religious_tasks_app/core/widgets/full_adhan_overlay_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/athkar/providers/athkar_view_model.dart';
import 'package:religious_tasks_app/features/athkar/screens/full_athkar_audio_screen.dart';
import 'package:religious_tasks_app/features/community/screens/community_posts_screen.dart';
import 'package:religious_tasks_app/features/community/services/referral_verification_service.dart';
import 'package:religious_tasks_app/features/community/widgets/verification_referral_card.dart';
import 'package:religious_tasks_app/features/happiness_jar/screens/happiness_jar_screen.dart';
import 'package:religious_tasks_app/features/notifications/presentation/screens/notification_settings_screen.dart';
import 'package:religious_tasks_app/features/notifications_center/providers/notifications_center_view_model.dart';
import 'package:religious_tasks_app/features/tasks/providers/tasks_view_model.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';
import 'package:religious_tasks_app/shared/services/notifications/moazzen_audio_service.dart';
import 'package:religious_tasks_app/shared/services/notifications/notification_preferences.dart';
import 'package:religious_tasks_app/shared/services/notifications/notification_preferences_service.dart';
import 'package:religious_tasks_app/shared/services/updates/app_update_service.dart';
import 'package:religious_tasks_app/shared/services/updates/update_view_model.dart';
import 'package:religious_tasks_app/shared/widgets/app_update_notice_dialog.dart';

class SettingsScreen extends StatefulWidget {
  final bool highlightMoazzen;
  final int initialTabIndex;

  const SettingsScreen({
    super.key,
    this.highlightMoazzen = false,
    this.initialTabIndex = 0,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Color get _emerald => context.primaryColor;
  Color get _emeraldDark => context.primaryDarkColor;
  static const Color _gold = Color(0xFFD4AF37);
  static const String _officialWebsiteUrl =
      'https://sites.google.com/view/rafiq-al-muslim-app';
  static const String _privacyDeletionUrl =
      'https://sites.google.com/view/rafiq-al-muslim-app/account-deletion';

  final NotificationPreferencesService _prefsService =
      NotificationPreferencesService();

  Map<String, bool> adhanSettings = {
    'fajr': true,
    'sunrise': true,
    'dhuhr': true,
    'asr': true,
    'maghrib': true,
    'isha': true,
  };
  Map<String, int> prayerOffsets = {
    'fajr': 0,
    'sunrise': 0,
    'dhuhr': 0,
    'asr': 0,
    'maghrib': 0,
    'isha': 0,
  };
  NotificationPreferences _prefs = NotificationPreferences.defaults();
  AdhanSoundType _soundType = AdhanSoundType.full;
  String _selectedMoazzenId = 'default';
  bool _stopAdhanOnVolumeButton = false;
  bool _stopSalawatOnVolumeButton = false;
  bool _isPreviewPlaying = false;
  int _moazzenPreviewRequestSeq = 0;

  List<String> _customDhikrs = [];
  final TextEditingController _customDhikrController = TextEditingController();
  final ValueNotifier<Duration?> _remainingDhikrNotifier =
      ValueNotifier<Duration?>(null);
  Timer? _dhikrCountdownTimer;
  DateTime? _dhikrStartTime;
  bool _isApplyingAthkar = false;

  bool _isLoading = true;
  bool _isRefreshingLocation = false;
  String _appVersion = "";
  final GlobalKey _moazzenSectionKey = GlobalKey();
  bool _moazzenSpotlightActive = false;
  Timer? _moazzenSpotlightTimer;

  String? _linkedGoogleEmail;
  String? _lastSyncTime;
  bool _autoSyncEnabled = true;
  bool _isCloudBusy = false;
  bool _isCheckingUpdate = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _startDhikrCountdownTimer();
  }

  @override
  void dispose() {
    _moazzenSpotlightTimer?.cancel();
    _dhikrCountdownTimer?.cancel();
    _remainingDhikrNotifier.dispose();
    _customDhikrController.dispose();
    super.dispose();
  }

  void _triggerMoazzenSpotlight() {
    _moazzenSpotlightTimer?.cancel();
    setState(() => _moazzenSpotlightActive = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _moazzenSectionKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          alignment: 0.35,
        );
      }
    });
    _moazzenSpotlightTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() => _moazzenSpotlightActive = false);
      }
    });
  }

  Future<void> _loadSettings() async {
    final prefs = await _prefsService.load();
    final sharedPrefs = await SharedPreferences.getInstance();
    final startTimeMillis =
        sharedPrefs.getInt(AppNotificationService.dhikrCycleStartTimeKey);
    final customDhikrsJson =
        sharedPrefs.getString(AppNotificationService.customDhikrKey);
    final List<String> customDhikrs = customDhikrsJson != null
        ? List<String>.from(jsonDecode(customDhikrsJson))
        : [];
    final packageInfo = await PackageInfo.fromPlatform();
    final email = await BackupService.getSavedGoogleAccount();
    final syncTime = await BackupService.getLastBackupFormattedTime();
    final autoSync = await BackupService.isAutoSyncEnabled();

    if (!mounted) return;

    setState(() {
      _prefs = prefs;
      adhanSettings = Map.from(prefs.adhanEnabled);
      prayerOffsets = Map.from(prefs.prayerOffsets);
      _soundType = prefs.adhanSoundType;
      _selectedMoazzenId =
          MoazzenAudioService.findByIdOrDefault(prefs.selectedMoazzenId).id;
      _stopAdhanOnVolumeButton = prefs.stopAdhanOnVolumeButton;
      _stopSalawatOnVolumeButton = prefs.stopSalawatOnVolumeButton;
      _customDhikrs = customDhikrs;
      _dhikrStartTime = startTimeMillis != null
          ? DateTime.fromMillisecondsSinceEpoch(startTimeMillis)
          : null;
      _appVersion = packageInfo.version;
      _linkedGoogleEmail = email;
      _lastSyncTime = syncTime;
      _autoSyncEnabled = autoSync;
      _isLoading = false;
    });
    if (widget.highlightMoazzen) {
      _triggerMoazzenSpotlight();
    }
    if (email != null && email.isNotEmpty) {
      unawaited(ReferralVerificationService.instance.fetchMyProfile());
    }
    unawaited(MoazzenAudioService.instance.refreshDownloadedIds());
  }

  void _startDhikrCountdownTimer() {
    _dhikrCountdownTimer?.cancel();
    _dhikrCountdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      if (!_prefs.hourlyDhikrEnabled ||
          _dhikrStartTime == null ||
          _prefs.dhikrDisplayMode == DhikrDisplayMode.floatingOverlay ||
          _prefs.isInQuietHours(now)) {
        if (_remainingDhikrNotifier.value != null) {
          _remainingDhikrNotifier.value = null;
        }
        return;
      }
      final diffSeconds = now.difference(_dhikrStartTime!).inSeconds;
      final intervalSeconds = _prefs.hourlyDhikrIntervalMinutes * 60;
      if (intervalSeconds <= 0) return;
      if (diffSeconds < 0) {
        _remainingDhikrNotifier.value =
            Duration(seconds: intervalSeconds + diffSeconds);
        return;
      }
      final elapsed = diffSeconds % intervalSeconds;
      _remainingDhikrNotifier.value =
          Duration(seconds: intervalSeconds - elapsed);
    });
  }

  String _formatCountdown(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final mins = twoDigits(duration.inMinutes.remainder(60));
    final secs = twoDigits(duration.inSeconds.remainder(60));
    if (duration.inHours > 0) {
      return QuranTextFormatter.toArabicDigits(
          "${twoDigits(duration.inHours)}:$mins:$secs");
    }
    return QuranTextFormatter.toArabicDigits("$mins:$secs");
  }

  void _showAthkarSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(message, style: GoogleFonts.cairo()),
      ),
    );
  }

  void _showAthkarSyncResultSnack({
    required String syncedMessage,
    required String localOnlyMessage,
    required bool cloudSynced,
  }) {
    _showAthkarSnack(cloudSynced ? syncedMessage : localOnlyMessage);
  }

  Future<bool> _syncAthkarScheduleWithLoading({
    required PrayerTimes? prayerTimes,
  }) async {
    if (!mounted) return false;
    var dialogOpen = true;
    BuildContext? dialogCtx;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogCtx = ctx;
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return PopScope(
          canPop: false,
          child: AlertDialog(
            backgroundColor: isDark ? const Color(0xFF0A241D) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: _gold.withValues(alpha: isDark ? 0.35 : 0.25),
              ),
            ),
            content: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: _emerald,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'جاري حفظ ومزامنة الموعد مع السحابة...',
                    style: GoogleFonts.cairo(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ).then((_) {
      dialogOpen = false;
    });

    try {
      return await AppNotificationService().rescheduleAthkarAlarmsOnly(
        prayerTimes: prayerTimes,
        awaitCloudSync: true,
      );
    } finally {
      if (dialogOpen && dialogCtx != null && dialogCtx!.mounted) {
        Navigator.of(dialogCtx!).pop();
      }
    }
  }

  Future<void> _pickAthkarTime({required bool isMorning}) async {
    final prayerTimes =
        Provider.of<TasksViewModel>(context, listen: false).prayerTimes;
    final defaultDt = isMorning
        ? (prayerTimes?.fajr ?? DateTime(2026, 1, 1, 5, 0))
        : (prayerTimes?.asr ?? DateTime(2026, 1, 1, 15, 0));
    final initialHour = isMorning
        ? (_prefs.morningAthkarHour ?? defaultDt.hour)
        : (_prefs.eveningAthkarHour ?? defaultDt.hour);
    final initialMinute = isMorning
        ? (_prefs.morningAthkarMinute ?? defaultDt.minute)
        : (_prefs.eveningAthkarMinute ?? defaultDt.minute);

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
      helpText: isMorning
          ? 'تحديد موعد أذكار الصباح'
          : 'تحديد موعد أذكار المساء',
      confirmText: 'حفظ الموعد',
      cancelText: 'إلغاء',
    );
    if (picked == null || !mounted) return;

    await _saveAthkarScheduleTime(
      isMorning: isMorning,
      hour: picked.hour,
      minute: picked.minute,
    );
  }

  Future<void> _saveAthkarScheduleTime({
    required bool isMorning,
    int? hour,
    int? minute,
  }) async {
    setState(() {
      _prefs = isMorning
          ? _prefs.copyWith(
              morningAthkarHour: hour,
              morningAthkarMinute: minute,
              clearMorningTime: hour == null,
            )
          : _prefs.copyWith(
              eveningAthkarHour: hour,
              eveningAthkarMinute: minute,
              clearEveningTime: hour == null,
            );
    });
    if (isMorning) {
      await _prefsService.setMorningAthkarTime(hour, minute);
    } else {
      await _prefsService.setEveningAthkarTime(hour, minute);
    }
    await AppNotificationService().ensureExactAlarmPermission();
    if (!_prefs.autoAthkarFullscreenEnabled) {
      await AppNotificationService().ensureFloatingDhikrPermission();
    }
    if (!mounted) return;
    final prayerTimes =
        Provider.of<TasksViewModel>(context, listen: false).prayerTimes;
    final cloudSynced = await _syncAthkarScheduleWithLoading(
      prayerTimes: prayerTimes,
    );
    if (!mounted) return;
    try {
      Provider.of<NotificationsCenterViewModel>(context, listen: false)
          .syncLocalAthkarScheduleChanges(prayerTimes: prayerTimes);
    } catch (_) {}
    _showAthkarSyncResultSnack(
      syncedMessage: hour == null
          ? (isMorning
              ? 'تمت استعادة الموعد الافتراضي (الفجر) ومزامنته مع السحابة ✅'
              : 'تمت استعادة الموعد الافتراضي (العصر) ومزامنته مع السحابة ✅')
          : (isMorning
              ? 'تم حفظ ومزامنة موعد أذكار الصباح على السحابة بنجاح ✅'
              : 'تم حفظ ومزامنة موعد أذكار المساء على السحابة بنجاح ✅'),
      localOnlyMessage: hour == null
          ? (isMorning
              ? 'تمت استعادة الموعد الافتراضي (الفجر) محلياً، وسيُرفع للسحابة فور توفر الإنترنت'
              : 'تمت استعادة الموعد الافتراضي (العصر) محلياً، وسيُرفع للسحابة فور توفر الإنترنت')
          : (isMorning
              ? 'تم حفظ موعد أذكار الصباح محلياً، وسيُرفع للسحابة فور توفر الإنترنت'
              : 'تم حفظ موعد أذكار المساء محلياً، وسيُرفع للسحابة فور توفر الإنترنت'),
      cloudSynced: cloudSynced,
    );
  }

  Future<void> _pickSurahMulkTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _prefs.surahMulkHour,
        minute: _prefs.surahMulkMinute,
      ),
      helpText: 'تحديد موعد سورة الملك (وقت النوم)',
      confirmText: 'حفظ الموعد',
      cancelText: 'إلغاء',
    );
    if (picked == null || !mounted) return;
    await _saveSurahMulkScheduleTime(
      hour: picked.hour,
      minute: picked.minute,
    );
  }

  Future<void> _saveSurahMulkScheduleTime({
    required int hour,
    required int minute,
    bool showDefaultResetMessage = false,
  }) async {
    setState(() {
      _prefs = _prefs.copyWith(
        surahMulkBubbleEnabled: true,
        surahMulkHour: hour,
        surahMulkMinute: minute,
      );
    });
    await _prefsService.setSurahMulkBubbleEnabled(true);
    await _prefsService.setSurahMulkTime(hour, minute);
    await AppNotificationService().ensureExactAlarmPermission();
    await AppNotificationService().ensureFloatingDhikrPermission();
    if (!mounted) return;
    final prayerTimes =
        Provider.of<TasksViewModel>(context, listen: false).prayerTimes;
    final cloudSynced = await _syncAthkarScheduleWithLoading(
      prayerTimes: prayerTimes,
    );
    if (!mounted) return;
    try {
      Provider.of<NotificationsCenterViewModel>(context, listen: false)
          .syncLocalAthkarScheduleChanges(prayerTimes: prayerTimes);
    } catch (_) {}
    _showAthkarSyncResultSnack(
      syncedMessage: showDefaultResetMessage
          ? 'تمت استعادة موعد سورة الملك الافتراضي (١٠:٠٠ م) ومزامنته مع السحابة ✅'
          : 'تم حفظ ومزامنة موعد سورة الملك على السحابة بنجاح ✅',
      localOnlyMessage: showDefaultResetMessage
          ? 'تمت استعادة موعد سورة الملك الافتراضي (١٠:٠٠ م) محلياً، وسيُرفع للسحابة فور توفر الإنترنت'
          : 'تم حفظ موعد سورة الملك محلياً، وسيُرفع للسحابة فور توفر الإنترنت',
      cloudSynced: cloudSynced,
    );
  }

  Future<void> _updateSurahMulkEnabled(bool value) async {
    setState(() {
      _prefs = _prefs.copyWith(surahMulkBubbleEnabled: value);
    });
    await _prefsService.setSurahMulkBubbleEnabled(value);
    if (value) {
      await AppNotificationService().ensureExactAlarmPermission();
      await AppNotificationService().ensureFloatingDhikrPermission();
    }
    if (!mounted) return;
    final prayerTimes =
        Provider.of<TasksViewModel>(context, listen: false).prayerTimes;
    final cloudSynced = await _syncAthkarScheduleWithLoading(
      prayerTimes: prayerTimes,
    );
    if (!mounted) return;
    try {
      Provider.of<NotificationsCenterViewModel>(context, listen: false)
          .syncLocalAthkarScheduleChanges(prayerTimes: prayerTimes);
    } catch (_) {}
    _showAthkarSyncResultSnack(
      syncedMessage: value
          ? 'تم تفعيل تذكير سورة الملك ومزامنته مع السحابة ✅'
          : 'تم إيقاف تذكير سورة الملك ومزامنة التعديل مع السحابة ✅',
      localOnlyMessage: value
          ? 'تم تفعيل تذكير سورة الملك محلياً، وسيُرفع للسحابة فور توفر الإنترنت'
          : 'تم إيقاف تذكير سورة الملك محلياً، وسيُرفع للسحابة فور توفر الإنترنت',
      cloudSynced: cloudSynced,
    );
  }

  Future<void> _updateAutoAthkarFullscreen(bool value) async {
    setState(() {
      _prefs = _prefs.copyWith(autoAthkarFullscreenEnabled: value);
    });
    await _prefsService.setAutoAthkarFullscreenEnabled(value);
    await AppNotificationService().ensureExactAlarmPermission();
    if (value) {
      await AppNotificationService().ensureFloatingDhikrPermission();
    }
    if (!mounted) return;
    final prayerTimes =
        Provider.of<TasksViewModel>(context, listen: false).prayerTimes;
    final cloudSynced = await _syncAthkarScheduleWithLoading(
      prayerTimes: prayerTimes,
    );
    if (!mounted) return;
    _showAthkarSyncResultSnack(
      syncedMessage: value
          ? 'تم تفعيل الشاشة الصوتية التلقائية ومزامنته مع السحابة ✅'
          : 'تم إيقاف الشاشة التلقائية والعودة للأيقونة العائمة ومزامنته ✅',
      localOnlyMessage: value
          ? 'تم تفعيل الشاشة الصوتية التلقائية محلياً، وسيُرفع للسحابة فور توفر الإنترنت'
          : 'تم إيقاف الشاشة التلقائية والعودة للأيقونة العائمة محلياً، وسيُرفع للسحابة فور توفر الإنترنت',
      cloudSynced: cloudSynced,
    );
  }

  Future<void> _openTestFullAthkarScreen(bool isMorning) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullAthkarAudioScreen(isMorning: isMorning),
      ),
    );
    if (mounted) {
      try {
        await Provider.of<AthkarViewModel>(context, listen: false)
            .loadDailyData();
      } catch (_) {}
    }
  }

  Widget _buildAthkarScheduleSection(bool isDark) {
    final prayerTimes = Provider.of<TasksViewModel>(context).prayerTimes;
    final now = DateTime.now();

    String formatTime(DateTime dt) => QuranTextFormatter.toArabicDigits(
          intl.DateFormat.jm('ar').format(dt),
        );

    final defaultMorning =
        prayerTimes?.fajr ?? DateTime(now.year, now.month, now.day, 5, 0);
    final hasCustomMorning =
        _prefs.morningAthkarHour != null && _prefs.morningAthkarMinute != null;
    final effectiveMorning = hasCustomMorning
        ? DateTime(
            now.year,
            now.month,
            now.day,
            _prefs.morningAthkarHour!,
            _prefs.morningAthkarMinute!,
          )
        : defaultMorning;

    final defaultEvening =
        prayerTimes?.asr ?? DateTime(now.year, now.month, now.day, 15, 0);
    final hasCustomEvening =
        _prefs.eveningAthkarHour != null && _prefs.eveningAthkarMinute != null;
    final effectiveEvening = hasCustomEvening
        ? DateTime(
            now.year,
            now.month,
            now.day,
            _prefs.eveningAthkarHour!,
            _prefs.eveningAthkarMinute!,
          )
        : defaultEvening;

    Widget buildTimeTile({
      required bool isMorning,
      required String title,
      required String defaultSubtitle,
      required DateTime effectiveTime,
      required bool isCustom,
      required IconData icon,
      required Color accent,
    }) {
      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _pickAthkarTime(isMorning: isMorning),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isCustom
                  ? _emerald.withValues(alpha: 0.6)
                  : _gold.withValues(alpha: isDark ? 0.25 : 0.35),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.cairo(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isCustom ? 'موعد مخصص (اضغط للتعديل)' : defaultSubtitle,
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              if (isCustom)
                IconButton(
                  tooltip: 'استعادة الافتراضي',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _saveAthkarScheduleTime(isMorning: isMorning),
                  icon: Icon(
                    Icons.restart_alt_rounded,
                    size: 19,
                    color: isDark ? Colors.white60 : Colors.grey.shade600,
                  ),
                ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: accent.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.access_time_rounded, size: 14, color: accent),
                    const SizedBox(width: 5),
                    Text(
                      formatTime(effectiveTime),
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : accent,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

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
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          buildTimeTile(
            isMorning: true,
            title: 'أذكار الصباح',
            defaultSubtitle: 'الافتراضي: وقت صلاة الفجر',
            effectiveTime: effectiveMorning,
            isCustom: hasCustomMorning,
            icon: Icons.wb_sunny_rounded,
            accent: const Color(0xFFD97706),
          ),
          const SizedBox(height: 10),
          buildTimeTile(
            isMorning: false,
            title: 'أذكار المساء',
            defaultSubtitle: 'الافتراضي: وقت صلاة العصر',
            effectiveTime: effectiveEvening,
            isCustom: hasCustomEvening,
            icon: Icons.nights_stay_rounded,
            accent: isDark ? const Color(0xFFFDE68A) : const Color(0xFF1E3A8A),
          ),
          const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final effectiveMulk = DateTime(
                now.year,
                now.month,
                now.day,
                _prefs.surahMulkHour,
                _prefs.surahMulkMinute,
              );
              final isCustomMulk =
                  _prefs.surahMulkHour != 22 || _prefs.surahMulkMinute != 0;
              final mulkAccent = isDark ? const Color(0xFF6EE7B7) : _emerald;
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _pickSurahMulkTime,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _prefs.surahMulkBubbleEnabled
                          ? _emerald.withValues(alpha: isCustomMulk ? 0.65 : 0.45)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.grey.shade300),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: mulkAccent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.menu_book_rounded,
                              color: mulkAccent,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'سورة الملك (وقت النوم)',
                                  style: GoogleFonts.cairo(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  !_prefs.surahMulkBubbleEnabled
                                      ? 'الأيقونة وإشعار الجرس متوقفان حالياً'
                                      : (isCustomMulk
                                          ? 'موعد مخصص • أيقونة عائمة وإشعار بالجرس'
                                          : 'الافتراضي: ١٠:٠٠ م • أيقونة عائمة وإشعار'),
                                  style: GoogleFonts.cairo(
                                    fontSize: 11,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch.adaptive(
                            value: _prefs.surahMulkBubbleEnabled,
                            activeTrackColor: _emerald,
                            activeThumbColor: Colors.white,
                            onChanged: _updateSurahMulkEnabled,
                          ),
                        ],
                      ),
                      if (_prefs.surahMulkBubbleEnabled) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 11, vertical: 7),
                                decoration: BoxDecoration(
                                  color: mulkAccent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: mulkAccent.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.access_time_rounded,
                                        size: 15, color: mulkAccent),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'موعد الظهور: ${formatTime(effectiveMulk)}',
                                        style: GoogleFonts.cairo(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.white
                                              : mulkAccent,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'تغيير',
                                      style: GoogleFonts.cairo(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: _gold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (isCustomMulk) ...[
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: 'استعادة ١٠:٠٠ م',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _saveSurahMulkScheduleTime(
                                  hour: 22,
                                  minute: 0,
                                  showDefaultResetMessage: true,
                                ),
                                icon: Icon(
                                  Icons.restart_alt_rounded,
                                  size: 19,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFF4F7F6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _prefs.autoAthkarFullscreenEnabled
                    ? _gold.withValues(alpha: 0.65)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.06)),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.record_voice_over_rounded,
                    color: _gold,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الشاشة الصوتية التلقائية للأذكار',
                        style: GoogleFonts.cairo(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _prefs.autoAthkarFullscreenEnabled
                            ? 'تفتح شاشة كاملة بالصوت في مواعيد الأذكار (بدون الأيقونة العائمة)'
                            : 'تظهر الأيقونة العائمة فقط عند حلول موعد الأذكار',
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          color: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.color
                              ?.withValues(alpha: 0.72),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _prefs.autoAthkarFullscreenEnabled,
                  onChanged: _updateAutoAthkarFullscreen,
                  activeThumbColor: _gold,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openTestFullAthkarScreen(true),
                  icon: const Icon(Icons.wb_sunny_rounded, size: 16),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'تجربة شاشة الصباح',
                      maxLines: 1,
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFD97706),
                    side: BorderSide(color: _gold.withValues(alpha: 0.6)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openTestFullAthkarScreen(false),
                  icon: const Icon(Icons.nights_stay_rounded, size: 16),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'تجربة شاشة المساء',
                      maxLines: 1,
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark
                        ? const Color(0xFFFDE68A)
                        : const Color(0xFF1E3A8A),
                    side: BorderSide(
                      color: isDark
                          ? const Color(0xFFFDE68A).withValues(alpha: 0.5)
                          : const Color(0xFF1E3A8A).withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _updateSalawatEnabled(bool value) async {
    if (_isApplyingAthkar) return;
    setState(() {
      _isApplyingAthkar = true;
      _prefs = _prefs.copyWith(salawatReminderEnabled: value);
    });
    try {
      await _prefsService.setSalawatReminderEnabled(value);
      await AppNotificationService().scheduleSalawatNotifications(
        settings: _prefs,
        forceReschedule: true,
      );
      await _loadSettings();
      _showAthkarSnack(value
          ? "تم تفعيل التذكير بالصلاة على النبي ﷺ"
          : "تم إيقاف التذكير بالصلاة على النبي ﷺ");
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  Future<void> _updateSalawatInterval(int minutes) async {
    if (_isApplyingAthkar) return;
    setState(() {
      _isApplyingAthkar = true;
      _prefs = _prefs.copyWith(salawatIntervalMinutes: minutes);
    });
    try {
      await _prefsService.setSalawatIntervalMinutes(minutes);
      await AppNotificationService().scheduleSalawatNotifications(
        settings: _prefs,
        forceReschedule: true,
      );
      await _loadSettings();
      _showAthkarSnack(
          "تم ضبط تكرار الصلاة على النبي كل ${QuranTextFormatter.toArabicDigits(minutes.toString())} دقيقة");
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  Future<void> _updateHourlyDhikrEnabled(bool value) async {
    if (_isApplyingAthkar) return;
    setState(() {
      _isApplyingAthkar = true;
      _prefs = _prefs.copyWith(hourlyDhikrEnabled: value);
    });
    try {
      if (value && _prefs.dhikrDisplayMode == DhikrDisplayMode.floatingOverlay) {
        final granted =
            await AppNotificationService().ensureFloatingDhikrPermission();
        if (!granted) {
          final fallbackPrefs = _prefs.copyWith(
            dhikrDisplayMode: DhikrDisplayMode.systemNotification,
          );
          if (mounted) {
            setState(() => _prefs = fallbackPrefs);
          }
          await _prefsService.setDhikrDisplayMode(
            DhikrDisplayMode.systemNotification,
          );
        }
      }
      await _prefsService.setHourlyDhikrEnabled(value);
      await AppNotificationService().scheduleDhikrNotifications(
        settings: _prefs,
        forceReschedule: true,
      );
      await _loadSettings();
      _showAthkarSnack(
        value ? "تم تفعيل الذكر الدوري العشوائي" : "تم إيقاف الذكر الدوري",
      );
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  Future<void> _updateHourlyDhikrInterval(int minutes) async {
    if (_isApplyingAthkar) return;
    setState(() {
      _isApplyingAthkar = true;
      _prefs = _prefs.copyWith(hourlyDhikrIntervalMinutes: minutes);
    });
    try {
      await _prefsService.setHourlyDhikrIntervalMinutes(minutes);
      await AppNotificationService().scheduleDhikrNotifications(
        settings: _prefs,
        forceReschedule: true,
      );
      await _loadSettings();
      _showAthkarSnack(
        "تم ضبط الذكر الدوري كل ${QuranTextFormatter.toArabicDigits(minutes.toString())} دقيقة",
      );
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  Future<void> _updateDhikrDisplayMode(DhikrDisplayMode mode) async {
    if (_isApplyingAthkar || _prefs.dhikrDisplayMode == mode) return;
    setState(() => _isApplyingAthkar = true);
    try {
      if (mode == DhikrDisplayMode.floatingOverlay) {
        final granted =
            await AppNotificationService().ensureFloatingDhikrPermission();
        if (!granted) {
          _showAthkarSnack("يرجى تفعيل صلاحية الظهور فوق التطبيقات");
          return;
        }
      } else {
        await AppNotificationService().closeDhikrOverlay();
      }
      final updated = _prefs.copyWith(dhikrDisplayMode: mode);
      if (mounted) {
        setState(() => _prefs = updated);
      }
      await _prefsService.setDhikrDisplayMode(mode);
      await AppNotificationService().scheduleDhikrNotifications(
        settings: updated,
        forceReschedule: true,
      );
      await _loadSettings();
      _showAthkarSnack(
        mode == DhikrDisplayMode.floatingOverlay
            ? "تم تحويل الذكر الدوري إلى النافذة العائمة"
            : "تم تحويل الذكر الدوري إلى إشعارات الشريط",
      );
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  Future<void> _updateQuietHoursEnabled(bool value) async {
    if (_isApplyingAthkar) return;
    setState(() {
      _isApplyingAthkar = true;
      _prefs = _prefs.copyWith(quietHoursEnabled: value);
    });
    try {
      await _prefsService.setQuietHoursEnabled(value);
      await AppNotificationService().scheduleSalawatNotifications(
        settings: _prefs,
        forceReschedule: false,
        resyncDhikr: false,
      );
      await AppNotificationService().scheduleDhikrNotifications(
        settings: _prefs,
        forceReschedule: false,
      );
      _showAthkarSnack(
        value
            ? "تم تفعيل ساعات الهدوء للتنبيهات الدورية"
            : "تم إيقاف ساعات الهدوء",
      );
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  Future<void> _pickQuietHoursTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: isStart ? _prefs.quietHoursStartHour : _prefs.quietHoursEndHour,
        minute:
            isStart ? _prefs.quietHoursStartMinute : _prefs.quietHoursEndMinute,
      ),
      helpText: isStart ? 'بداية ساعات الهدوء' : 'نهاية ساعات الهدوء',
      confirmText: 'حفظ',
      cancelText: 'إلغاء',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _isApplyingAthkar = true;
      _prefs = isStart
          ? _prefs.copyWith(
              quietHoursEnabled: true,
              quietHoursStartHour: picked.hour,
              quietHoursStartMinute: picked.minute,
            )
          : _prefs.copyWith(
              quietHoursEnabled: true,
              quietHoursEndHour: picked.hour,
              quietHoursEndMinute: picked.minute,
            );
    });
    try {
      await _prefsService.setQuietHoursEnabled(true);
      if (isStart) {
        await _prefsService.setQuietHoursStart(picked.hour, picked.minute);
      } else {
        await _prefsService.setQuietHoursEnd(picked.hour, picked.minute);
      }
      await AppNotificationService().scheduleSalawatNotifications(
        settings: _prefs,
        forceReschedule: false,
        resyncDhikr: false,
      );
      await AppNotificationService().scheduleDhikrNotifications(
        settings: _prefs,
        forceReschedule: false,
      );
      _showAthkarSnack("تم تحديث مواعيد ساعات الهدوء بنجاح");
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  Future<void> _updateHappinessJarEnabled(bool value) async {
    if (_isApplyingAthkar) return;
    setState(() {
      _isApplyingAthkar = true;
      _prefs = _prefs.copyWith(happinessJarEnabled: value);
    });
    try {
      await _prefsService.setHappinessJarEnabled(value);
      await AppNotificationService().scheduleHappinessJarNotifications(
        settings: _prefs,
      );
      _showAthkarSnack(value
          ? "تم تفعيل إشعار برطمان السعادة اليومي 💛"
          : "تم إيقاف إشعار برطمان السعادة اليومي");
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  Future<void> _pickHappinessJarTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _prefs.happinessJarHour,
        minute: _prefs.happinessJarMinute,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _isApplyingAthkar = true;
      _prefs = _prefs.copyWith(
        happinessJarEnabled: true,
        happinessJarHour: picked.hour,
        happinessJarMinute: picked.minute,
      );
    });
    try {
      await _prefsService.setHappinessJarEnabled(true);
      await _prefsService.setHappinessJarTime(picked.hour, picked.minute);
      await AppNotificationService().scheduleHappinessJarNotifications(
        settings: _prefs,
      );
      _showAthkarSnack("تم ضبط موعد رسالة برطمان السعادة بنجاح");
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  String _formatHappinessTime(int hour, int minute) {
    final isPm = hour >= 12;
    final h = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final m = minute.toString().padLeft(2, '0');
    return QuranTextFormatter.toArabicDigits("$h:$m ${isPm ? 'م' : 'ص'}");
  }

  Future<void> _addCustomDhikr() async {
    final text = _customDhikrController.text.trim();
    if (text.isEmpty) return;
    final sharedPrefs = await SharedPreferences.getInstance();
    final updated = [..._customDhikrs, text];
    await sharedPrefs.setString(
        AppNotificationService.customDhikrKey, jsonEncode(updated));
    _customDhikrController.clear();
    await _loadSettings();
    await AppNotificationService().scheduleDhikrNotifications(
      settings: _prefs,
      forceReschedule: true,
    );
    _showAthkarSnack("تمت إضافة الذكر المخصص بنجاح");
  }

  Future<void> _deleteCustomDhikr(int index) async {
    final sharedPrefs = await SharedPreferences.getInstance();
    final updated = List<String>.from(_customDhikrs)..removeAt(index);
    await sharedPrefs.setString(
        AppNotificationService.customDhikrKey, jsonEncode(updated));
    await _loadSettings();
    await AppNotificationService().scheduleDhikrNotifications(
      settings: _prefs,
      forceReschedule: true,
    );
    _showAthkarSnack("تم حذف الذكر المخصص");
  }

  Future<void> _rescheduleAllAthkarNotifications() async {
    if (_isApplyingAthkar) return;
    setState(() => _isApplyingAthkar = true);
    try {
      await AppNotificationService().syncRecurringSchedules();
      await _loadSettings();
      _showAthkarSnack("تمت إعادة جدولة جميع تنبيهات الأذكار بنجاح");
    } finally {
      if (mounted) setState(() => _isApplyingAthkar = false);
    }
  }

  void _updateSoundType(AdhanSoundType type) async {
    setState(() {
      _soundType = type;
    });
    await _prefsService.setAdhanSoundType(type);
    _reschedulePrayers();
  }

  Future<void> _updatePreAdhanReminderMinutes(int minutes) async {
    setState(() {
      _prefs = _prefs.copyWith(preAdhanReminderMinutes: minutes);
    });
    await _prefsService.setPreAdhanReminderMinutes(minutes);
    _reschedulePrayers();
    if (!mounted) return;
    final unit = minutes >= 11 ? "دقيقة" : "دقائق";
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "تم ضبط التنبيه قبل الأذان بـ ${QuranTextFormatter.toArabicDigits(minutes.toString())} $unit",
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
        ),
        backgroundColor: _emerald,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _togglePostAdhanReminder(bool value) async {
    setState(() {
      _prefs = _prefs.copyWith(postAdhanReminderEnabled: value);
    });
    await _prefsService.setPostAdhanReminderEnabled(value);
    _reschedulePrayers();
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          value
              ? "تم تفعيل تنبيه الإقامة بعد الأذان"
              : "تم إيقاف تنبيه الإقامة بعد الأذان",
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
        ),
        backgroundColor: _emerald,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _updatePostAdhanReminderMinutes(int minutes) async {
    setState(() {
      _prefs = _prefs.copyWith(
        postAdhanReminderEnabled: true,
        postAdhanReminderMinutes: minutes,
      );
    });
    await _prefsService.setPostAdhanReminderEnabled(true);
    await _prefsService.setPostAdhanReminderMinutes(minutes);
    _reschedulePrayers();
    if (!mounted) return;
    final unit = minutes >= 11 ? "دقيقة" : "دقائق";
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "تم ضبط تنبيه الإقامة بعد الأذان بـ ${QuranTextFormatter.toArabicDigits(minutes.toString())} $unit",
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
        ),
        backgroundColor: _emerald,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<bool> _ensureVoiceReadyWithFeedback(String moazzenId) async {
    final ready = await MoazzenAudioService.instance.isVoiceReady(moazzenId);
    if (ready) return true;

    final downloaded =
        await MoazzenAudioService.instance.ensureVoiceDownloaded(moazzenId);
    if (!downloaded && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
          content: Text(
            "تعذر تحميل صوت المؤذن الآن، تأكد من اتصالك بالإنترنت وحاول مرة أخرى.",
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
          ),
        ),
      );
    }
    return downloaded;
  }

  Future<void> _previewMoazzen(String moazzenId) async {
    final requestSeq = ++_moazzenPreviewRequestSeq;
    final voice = MoazzenAudioService.findByIdOrDefault(moazzenId);
    final ready = await _ensureVoiceReadyWithFeedback(voice.id);
    if (!ready || !mounted || requestSeq != _moazzenPreviewRequestSeq) return;

    await _prefsService.setSelectedMoazzenId(voice.id);
    if (!mounted || requestSeq != _moazzenPreviewRequestSeq) return;
    setState(() {
      _selectedMoazzenId = voice.id;
      _isPreviewPlaying = true;
    });
    _reschedulePrayers();
    await AppNotificationService().testAdhanNotification(
      'fajr',
      AppStrings.fajr,
      moazzenId: voice.id,
      forceFullAdhan: true,
    );
  }

  Future<void> _stopPreviewSound() async {
    _moazzenPreviewRequestSeq++;
    await AppNotificationService().stopAdhanAudio();
    if (mounted) {
      setState(() {
        _isPreviewPlaying = false;
      });
    }
  }

  Future<void> _updateStopAdhanOnVolume(bool value) async {
    setState(() {
      _stopAdhanOnVolumeButton = value;
    });
    await _prefsService.setStopAdhanOnVolumeButton(value);
  }

  Future<void> _updateStopSalawatOnVolume(bool value) async {
    setState(() {
      _stopSalawatOnVolumeButton = value;
    });
    await _prefsService.setStopSalawatOnVolumeButton(value);
  }

  void _reschedulePrayers() async {
    final tasksViewModel = Provider.of<TasksViewModel>(context, listen: false);
    if (tasksViewModel.prayerTimes != null &&
        tasksViewModel.tomorrowPrayerTimes != null) {
      await AppNotificationService().schedulePrayerNotifications(
        today: tasksViewModel.prayerTimes!,
        tomorrow: tasksViewModel.tomorrowPrayerTimes!,
      );
    }
  }

  Future<void> _updateSetting(String key, bool value) async {
    final updatedAdhan = Map<String, bool>.from(adhanSettings)..[key] = value;
    setState(() {
      adhanSettings = updatedAdhan;
      _prefs = _prefs.copyWith(adhanEnabled: updatedAdhan);
    });

    await _prefsService.setAdhanEnabled(key, value);
    if (!mounted) return;
    final tasksViewModel = Provider.of<TasksViewModel>(context, listen: false);
    if (tasksViewModel.prayerTimes != null &&
        tasksViewModel.tomorrowPrayerTimes != null) {
      await AppNotificationService().schedulePrayerNotifications(
        today: tasksViewModel.prayerTimes!,
        tomorrow: tasksViewModel.tomorrowPrayerTimes!,
      );
    }
  }

  Future<void> _updateOffset(String key, int value) async {
    final safeValue = value.clamp(-60, 60);
    final updatedOffsets = Map<String, int>.from(prayerOffsets)
      ..[key] = safeValue;
    setState(() {
      prayerOffsets = updatedOffsets;
      _prefs = _prefs.copyWith(prayerOffsets: updatedOffsets);
    });

    await _prefsService.setPrayerOffset(key, safeValue);

    if (mounted) {
      final tasksViewModel =
          Provider.of<TasksViewModel>(context, listen: false);
      await tasksViewModel.applyPrayerOffsetsAndReschedule();
    }
  }

  void _showRestoreDialog() {
    final controller = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("استعادة نسخة احتياطية"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "الصق نص النسخة الاحتياطية لدمج مفاتيحها المعتمدة مع بيانات التطبيق الحالية:",
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 4,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: "الصق البيانات هنا...",
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("إلغاء"),
          ),
          ElevatedButton(
            onPressed: () async {
              final success =
                  await BackupService.restoreBackupData(controller.text.trim());
              if (ctx.mounted && mounted) {
                Navigator.pop(ctx);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(success
                        ? "تم دمج البيانات بنجاح. أعد فتح التطبيق لتحديث جميع الشاشات."
                        : "عذراً، نص النسخة الاحتياطية غير صالح"),
                  ),
                );
              }
            },
            child: const Text("استعادة"),
          ),
        ],
      ),
    );
  }

  Future<void> _reloadAppAfterRestore() async {
    try {
      await Provider.of<ThemeProvider>(context, listen: false)
          .reloadPreferences();
    } catch (_) {}
    if (!mounted) return;
    try {
      await Future.wait([
        Provider.of<TasksViewModel>(context, listen: false).refreshAll(),
        Provider.of<AthkarViewModel>(context, listen: false).loadDailyData(),
      ]);
    } catch (_) {}
    unawaited(AppNotificationService().syncRecurringSchedules());
    if (mounted) {
      await _loadSettings();
    }
  }

  Future<void> _showGoogleCloudBackupDialog() async {
    if (_isCloudBusy) return;
    setState(() => _isCloudBusy = true);
    try {
      final email = await BackupService.selectGoogleAccount();
      if (!mounted) return;

      if (email == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر توثيق حساب Google. تحقق من الاتصال ثم حاول مجدداً.',
            ),
          ),
        );
        return;
      }

      final existingCloud = await BackupService.getCloudBackupMetadata(email);
      if (!mounted) return;

      if (existingCloud != null) {
        final action = await showDialog<String>(
          context: context,
          builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('تم العثور على نسخة احتياطية سابقة'),
              content: Text(
                'تم ربط حسابك ($email) ووجدنا نسخة محفوظة بتاريخ (${existingCloud['formattedDate']}).\n\nهل تريد استعادة جميع بياناتك وإعداداتك السابقة إلى هذا الهاتف؟',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'upload'),
                  child: const Text('الاحتفاظ ببيانات هذا الجهاز'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, 'restore'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                  child: const Text(
                    'استعادة بياناتي الآن',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        );

        if (!mounted) return;
        if (action == 'restore') {
          final restored = await BackupService.restoreFromCloud(email);
          if (restored && mounted) {
            await _reloadAppAfterRestore();
          } else {
            await _loadSettings();
          }
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  restored
                      ? 'تم ربط الحساب واستعادة كل بياناتك بنجاح ☁️🎉'
                      : 'تم ربط الحساب، لكن تعذر استعادة النسخة السحابية.',
                ),
              ),
            );
          }
          if (mounted) {
            await ensureCommunityDisplayNameIfMissing(context, forceRefresh: true);
          }
          return;
        }
      }

      final success = await BackupService.uploadToCloud(email);
      await _loadSettings();
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? 'تم توثيق الحساب ورفع نسختك الاحتياطية بأمان ☁️✓'
                : 'تم توثيق الحساب، لكن تعذر رفع النسخة الاحتياطية.',
          ),
        ),
      );
      await ensureCommunityDisplayNameIfMissing(context, forceRefresh: true);
    } finally {
      if (mounted) {
        setState(() => _isCloudBusy = false);
      }
    }
  }

  Future<void> _deleteAuthenticatedCloudData() async {
    final email = _linkedGoogleEmail;
    if (email == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف الحساب والبيانات السحابية'),
        content: const Text(
          'سيتم حذف حسابك السحابي ونسختك الاحتياطية ومنشوراتك في «خواطر الخير» '
          'المرتبطة بحسابك الحالي نهائيًا، ثم تسجيل الخروج. لن تُحذف بيانات الجهاز المحلية.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('تراجع'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text(
              'حذف نهائي',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final deleted = await BackupService.deleteCloudBackup(email);
    if (deleted) {
      ReferralVerificationService.instance.clearCachedProfile();
    }
    await _loadSettings();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          deleted
              ? 'تم حذف حسابك وبياناتك السحابية وتسجيل الخروج.'
              : 'تعذر حذف البيانات السحابية. لم يتم اعتبار الطلب مكتملًا.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DefaultTabController(
      length: 5,
      initialIndex: widget.initialTabIndex.clamp(0, 4),
      child: Scaffold(
        backgroundColor: context.appScaffoldBg,
        appBar: AppBar(
          title: Text(
            AppStrings.settings,
            style: GoogleFonts.cairo(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: isDark ? const Color(0xFFFDE68A) : Colors.white,
            ),
          ),
          centerTitle: true,
          elevation: 0,
          backgroundColor: isDark ? context.appHeaderBg : _emerald,
          foregroundColor: isDark ? const Color(0xFFFDE68A) : Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: _gold.withValues(alpha: isDark ? 0.25 : 0.35),
                    width: 1,
                  ),
                ),
              ),
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorColor: _gold,
                indicatorWeight: 3,
                labelColor: isDark ? const Color(0xFFFDE68A) : Colors.white,
                unselectedLabelColor: Colors.white70,
                labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                labelStyle: GoogleFonts.cairo(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
                unselectedLabelStyle: GoogleFonts.cairo(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                tabs: const [
                  Tab(
                    icon: Icon(Icons.mosque_rounded, size: 19),
                    text: "الصلاة والأذان",
                  ),
                  Tab(
                    icon: Icon(Icons.notifications_active_rounded, size: 19),
                    text: "الأذكار والتنبيهات",
                  ),
                  Tab(
                    icon: Icon(Icons.palette_rounded, size: 19),
                    text: "المظهر والسمات",
                  ),
                  Tab(
                    icon: Icon(Icons.cloud_sync_rounded, size: 19),
                    text: "الحساب والنسخ",
                  ),
                  Tab(
                    icon: Icon(Icons.auto_awesome_rounded, size: 19),
                    text: "الدعم والتطبيق",
                  ),
                ],
              ),
            ),
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Directionality(
                textDirection: TextDirection.rtl,
                child: TabBarView(
                  children: [
                    _buildPrayerTab(),
                    _buildAthkarTab(),
                    _buildThemeTab(),
                    _buildAccountTab(isDark),
                    _buildAboutSupportTab(isDark),
                  ],
                ),
              ),
      ),
    );
  }

  // TAB 1: Prayer, Sheikh Voice, Volume Stop Controls & Location (Redesigned)
  Widget _buildPrayerTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tasksViewModel = context.watch<TasksViewModel>();
    final currentMoazzen =
        MoazzenAudioService.findByIdOrDefault(_selectedMoazzenId);

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        // 1. Hero Location Card
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? const [Color(0xFF0E2926), Color(0xFF132234)]
                  : [_emerald, _emeraldDark],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _gold.withValues(alpha: isDark ? 0.45 : 0.6),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color:
                    (isDark ? Colors.black : _emerald).withValues(alpha: 0.2),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _gold.withValues(alpha: 0.5)),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  color: Colors.amberAccent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "الموقع الجغرافي للمواقيت",
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tasksViewModel.locationName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _isRefreshingLocation
                    ? null
                    : () async {
                        setState(() => _isRefreshingLocation = true);
                        await tasksViewModel.refreshLocation(userInitiated: true);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                "تم تحديث الموقع ومواقيت الصلاة بنجاح",
                                style: GoogleFonts.cairo(),
                              ),
                            ),
                          );
                          setState(() => _isRefreshingLocation = false);
                        }
                      },
                icon: _isRefreshingLocation
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF0F172A),
                        ),
                      )
                    : const Icon(Icons.my_location_rounded, size: 16),
                label: Text(
                  "تحديث",
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: const Color(0xFF0F172A),
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 2. Adhan Sound Type & Sheikh Voice Picker Card
        _buildSectionHeader(
          Icons.record_voice_over_rounded,
          "صوت الأذان واختيار الشيخ",
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : _emerald.withValues(alpha: 0.14),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "نوع التنبيه عند دخول الوقت",
                style: GoogleFonts.cairo(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _buildSoundTypeOption(
                    isDark: isDark,
                    type: AdhanSoundType.full,
                    label: "أذان كامل",
                    icon: Icons.mosque_rounded,
                  ),
                  const SizedBox(width: 8),
                  _buildSoundTypeOption(
                    isDark: isDark,
                    type: AdhanSoundType.short,
                    label: "تنبيه قصير",
                    icon: Icons.notifications_active_rounded,
                  ),
                  const SizedBox(width: 8),
                  _buildSoundTypeOption(
                    isDark: isDark,
                    type: AdhanSoundType.none,
                    label: "صامت",
                    icon: Icons.notifications_off_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Divider(
                height: 1,
                color: isDark ? Colors.white10 : Colors.grey.shade200,
              ),
              const SizedBox(height: 14),
              Text(
                "التنبيه قبل الأذان",
                style: GoogleFonts.cairo(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: NotificationPreferencesService
                    .preAdhanReminderOptions
                    .map((minutes) {
                  final isSelected =
                      _prefs.preAdhanReminderMinutes == minutes;
                  final unit = minutes >= 11 ? "دقيقة" : "دقائق";
                  final label =
                      "${QuranTextFormatter.toArabicDigits(minutes.toString())} $unit";
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: minutes == 15 ? 0 : 8,
                      ),
                      child: InkWell(
                        onTap: () => _updatePreAdhanReminderMinutes(minutes),
                        borderRadius: BorderRadius.circular(14),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                              vertical: 10, horizontal: 6),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? _emerald
                                : (isDark
                                    ? const Color(0xFF1E2B3C)
                                    : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected ? _gold : Colors.transparent,
                              width: 1.3,
                            ),
                          ),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                style: GoogleFonts.cairo(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected
                                      ? Colors.white
                                      : (isDark
                                          ? Colors.white70
                                          : const Color(0xFF1E293B)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Divider(
                height: 1,
                color: isDark ? Colors.white10 : Colors.grey.shade200,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "التنبيه بعد الأذان (الإقامة)",
                    style: GoogleFonts.cairo(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Switch(
                    value: _prefs.postAdhanReminderEnabled,
                    onChanged: _togglePostAdhanReminder,
                    activeThumbColor: _emerald,
                    activeTrackColor: _emerald.withValues(alpha: 0.4),
                  ),
                ],
              ),
              if (_prefs.postAdhanReminderEnabled) ...[
                const SizedBox(height: 8),
                Row(
                  children: NotificationPreferencesService
                      .postAdhanReminderOptions
                      .map((minutes) {
                    final isSelected =
                        _prefs.postAdhanReminderMinutes == minutes;
                    final unit = minutes >= 11 ? "دقيقة" : "دقائق";
                    final label =
                        "${QuranTextFormatter.toArabicDigits(minutes.toString())} $unit";
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: minutes == 15 ? 0 : 8,
                        ),
                        child: InkWell(
                          onTap: () =>
                              _updatePostAdhanReminderMinutes(minutes),
                          borderRadius: BorderRadius.circular(14),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                vertical: 10, horizontal: 6),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? _emerald
                                  : (isDark
                                      ? const Color(0xFF1E2B3C)
                                      : const Color(0xFFF1F5F9)),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color:
                                    isSelected ? _gold : Colors.transparent,
                                width: 1.3,
                              ),
                            ),
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  label,
                                  style: GoogleFonts.cairo(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected
                                        ? Colors.white
                                        : (isDark
                                            ? Colors.white70
                                            : const Color(0xFF1E293B)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 16),
              Divider(
                height: 1,
                color: isDark ? Colors.white10 : Colors.grey.shade200,
              ),
              const SizedBox(height: 14),
              AnimatedContainer(
                key: _moazzenSectionKey,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                padding: _moazzenSpotlightActive
                    ? const EdgeInsets.all(12)
                    : EdgeInsets.zero,
                decoration: _moazzenSpotlightActive
                    ? BoxDecoration(
                        color: _gold.withValues(alpha: isDark ? 0.14 : 0.12),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _gold, width: 2.0),
                        boxShadow: [
                          BoxShadow(
                            color: _gold.withValues(alpha: 0.28),
                            blurRadius: 16,
                            spreadRadius: 1,
                          ),
                        ],
                      )
                    : const BoxDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            "صوت الشيخ لوقت الأذان",
                            style: GoogleFonts.cairo(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (_moazzenSpotlightActive)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _gold,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              "اختر من هنا ✨",
                              style: GoogleFonts.cairo(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          )
                        else if (_soundType != AdhanSoundType.full)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              "يعمل مع الأذان الكامل",
                              style: GoogleFonts.cairo(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.amberAccent
                                    : Colors.amber.shade900,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () => _showMoazzenPickerSheet(isDark),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E2B3C)
                              : const Color(0xFFF6FAF9),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _gold.withValues(alpha: 0.5),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _emerald.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.mic_rounded,
                                color: _emerald,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currentMoazzen.name,
                                    style: GoogleFonts.cairo(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    currentMoazzen.description,
                                    style: GoogleFonts.cairo(
                                      fontSize: 11,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: _emerald,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _showMoazzenPickerSheet(isDark),
                            icon:
                                const Icon(Icons.swap_horiz_rounded, size: 18),
                            label: Text(
                              "اختيار صوت الشيخ",
                              style: GoogleFonts.cairo(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor:
                                  isDark ? Colors.tealAccent : _emerald,
                              side: BorderSide(
                                color: _emerald.withValues(alpha: 0.4),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ValueListenableBuilder<Map<String, double>>(
                            valueListenable:
                                MoazzenAudioService.instance.progressNotifier,
                            builder: (_, progressMap, __) {
                              final progress = progressMap[_selectedMoazzenId];
                              final isDownloading = progress != null;
                              return ElevatedButton.icon(
                                onPressed: isDownloading
                                    ? null
                                    : (_isPreviewPlaying
                                        ? _stopPreviewSound
                                        : () =>
                                            _previewMoazzen(_selectedMoazzenId)),
                                icon: isDownloading
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(
                                        _isPreviewPlaying
                                            ? Icons.stop_rounded
                                            : Icons.volume_up_rounded,
                                        size: 18,
                                      ),
                                label: Text(
                                  isDownloading
                                      ? "جاري التحميل..."
                                      : (_isPreviewPlaying
                                          ? "إيقاف الصوت"
                                          : "معاينة الصوت"),
                                  style: GoogleFonts.cairo(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _isPreviewPlaying
                                      ? Colors.redAccent
                                      : _emerald,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 3. Volume-Button Quick Stop Card (2 Dedicated Switches)
        _buildSectionHeader(
          Icons.volume_off_rounded,
          "الإيقاف السريع بأزرار الصوت",
          badgeText: "ميزة ذكية",
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _gold.withValues(alpha: isDark ? 0.35 : 0.45),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: _emerald.withValues(alpha: isDark ? 0.16 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.touch_app_rounded,
                      size: 18,
                      color: isDark ? Colors.amberAccent : _emerald,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "عند تفعيل الخيار، الضغط على زر رفع أو خفض الصوت يفصل التنبيه تماماً فوراً.",
                        style: GoogleFonts.cairo(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.85)
                              : _emeraldDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _buildVolumeStopSwitchTile(
                isDark: isDark,
                icon: Icons.mosque_rounded,
                iconColor: _emerald,
                title: "إيقاف الأذان بأزرار الصوت",
                subtitle: _stopAdhanOnVolumeButton
                    ? "مُفعّل • زر رفع أو خفض الصوت يفصل الأذان فوراً"
                    : "معطّل • أزرار الصوت تتحكم في مستوى الصوت فقط",
                value: _stopAdhanOnVolumeButton,
                onChanged: _updateStopAdhanOnVolume,
              ),
              Divider(
                height: 20,
                color: isDark ? Colors.white10 : Colors.grey.shade200,
              ),
              _buildVolumeStopSwitchTile(
                isDark: isDark,
                icon: Icons.favorite_rounded,
                iconColor: _gold,
                title: "إيقاف الصلاة على النبي بأزرار الصوت",
                subtitle: _stopSalawatOnVolumeButton
                    ? "مُفعّل • زر رفع أو خفض الصوت يفصل التذكير فوراً"
                    : "معطّل • أزرار الصوت تتحكم في مستوى الصوت فقط",
                value: _stopSalawatOnVolumeButton,
                onChanged: _updateStopSalawatOnVolume,
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 4. Prayer Alerts & Manual Time Adjustments
        _buildSectionHeader(
          Icons.access_time_filled_rounded,
          "الصلوات الخمس والتعديل اليدوي للمواقيت",
        ),
        _buildPrayerCard(
          keyName: 'fajr',
          title: AppStrings.fajr,
          prayer: Prayer.fajr,
          icon: Icons.wb_twilight_rounded,
          accent: const Color(0xFF3B82F6),
          tasksVm: tasksViewModel,
          isDark: isDark,
        ),
        _buildPrayerCard(
          keyName: 'sunrise',
          title: AppStrings.sunrise,
          prayer: Prayer.sunrise,
          icon: Icons.wb_sunny_outlined,
          accent: const Color(0xFFF59E0B),
          tasksVm: tasksViewModel,
          isDark: isDark,
          isAdhanSupported: false,
        ),
        _buildPrayerCard(
          keyName: 'dhuhr',
          title: AppStrings.dhuhr,
          prayer: Prayer.dhuhr,
          icon: Icons.wb_sunny_rounded,
          accent: const Color(0xFFEAB308),
          tasksVm: tasksViewModel,
          isDark: isDark,
        ),
        _buildPrayerCard(
          keyName: 'asr',
          title: AppStrings.asr,
          prayer: Prayer.asr,
          icon: Icons.light_mode_rounded,
          accent: const Color(0xFFEA580C),
          tasksVm: tasksViewModel,
          isDark: isDark,
        ),
        _buildPrayerCard(
          keyName: 'maghrib',
          title: AppStrings.maghrib,
          prayer: Prayer.maghrib,
          icon: Icons.nights_stay_outlined,
          accent: const Color(0xFFEC4899),
          tasksVm: tasksViewModel,
          isDark: isDark,
        ),
        _buildPrayerCard(
          keyName: 'isha',
          title: AppStrings.isha,
          prayer: Prayer.isha,
          icon: Icons.bedtime_rounded,
          accent: const Color(0xFF6366F1),
          tasksVm: tasksViewModel,
          isDark: isDark,
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildSoundTypeOption({
    required bool isDark,
    required AdhanSoundType type,
    required String label,
    required IconData icon,
  }) {
    final isSelected = _soundType == type;
    return Expanded(
      child: InkWell(
        onTap: () => _updateSoundType(type),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? _emerald
                : (isDark ? const Color(0xFF1E2B3C) : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? _gold : Colors.transparent,
              width: 1.3,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 20,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white70 : _emerald),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white70 : const Color(0xFF0F172A)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVolumeStopSwitchTile({
    required bool isDark,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: isDark ? 0.2 : 0.14),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.cairo(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.cairo(
                  fontSize: 11,
                  color: value
                      ? (isDark ? Colors.tealAccent : _emerald)
                      : (isDark ? Colors.white54 : Colors.grey.shade600),
                  fontWeight: value ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch.adaptive(
          value: value,
          activeTrackColor: _emerald,
          activeThumbColor: Colors.white,
          onChanged: onChanged,
        ),
      ],
    );
  }

  void _showMoazzenPickerSheet(bool isDark) {
    _moazzenSpotlightTimer?.cancel();
    if (_moazzenSpotlightActive) {
      setState(() => _moazzenSpotlightActive = false);
    }
    unawaited(MoazzenAudioService.instance.refreshDownloadedIds());
    String searchQuery = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filteredVoices = searchQuery.trim().isEmpty
                ? MoazzenAudioService.voices
                : MoazzenAudioService.voices.where((v) {
                    final q = searchQuery.trim();
                    return v.name.contains(q) || v.description.contains(q);
                  }).toList();

            return Directionality(
              textDirection: TextDirection.rtl,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.84,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF131D2B) : Colors.white,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(26)),
                  ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _emerald.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.record_voice_over_rounded,
                              color: _emerald,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "اختر صوت الشيخ لوقت الأذان",
                                  style: GoogleFonts.cairo(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  "يُحفَظ الصوت على جهازك بعد أول تحميل ليعمل بدون نت",
                                  style: GoogleFonts.cairo(
                                    fontSize: 10.5,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_isPreviewPlaying)
                            TextButton.icon(
                              onPressed: () async {
                                await _stopPreviewSound();
                                if (ctx.mounted) setSheetState(() {});
                              },
                              icon: const Icon(
                                Icons.stop_circle_rounded,
                                color: Colors.redAccent,
                                size: 18,
                              ),
                              label: Text(
                                "إيقاف",
                                style: GoogleFonts.cairo(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: "إغلاق",
                            icon: Icon(
                              Icons.close_rounded,
                              color: isDark
                                  ? Colors.white60
                                  : Colors.grey.shade600,
                              size: 22,
                            ),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: TextField(
                        onChanged: (val) =>
                            setSheetState(() => searchQuery = val),
                        style: GoogleFonts.cairo(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: "ابحث باسم الشيخ أو المسجد...",
                          hintStyle: GoogleFonts.cairo(fontSize: 12.5),
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          filled: true,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          fillColor: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0xFFF1F5F9),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    Flexible(
                      child: ValueListenableBuilder<Set<String>>(
                        valueListenable:
                            MoazzenAudioService.instance.downloadedIdsNotifier,
                        builder: (_, downloadedIds, __) {
                          return ValueListenableBuilder<Map<String, double>>(
                            valueListenable:
                                MoazzenAudioService.instance.progressNotifier,
                            builder: (_, progressMap, __) {
                              return ListView.separated(
                                shrinkWrap: true,
                                padding:
                                    const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                itemCount: filteredVoices.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (_, index) {
                                  final voice = filteredVoices[index];
                                  final isSelected =
                                      _selectedMoazzenId == voice.id;
                                  final isReady = !voice.isDownloadable ||
                                      downloadedIds.contains(voice.id);
                                  final progress = progressMap[voice.id];
                                  final isDownloading = progress != null;

                                  return _buildMoazzenPickerTile(
                                    ctx: ctx,
                                    isDark: isDark,
                                    voice: voice,
                                    isSelected: isSelected,
                                    isReady: isReady,
                                    isDownloading: isDownloading,
                                    progress: progress,
                                    setSheetState: setSheetState,
                                  );
                                },
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMoazzenPickerTile({
    required BuildContext ctx,
    required bool isDark,
    required MoazzenVoice voice,
    required bool isSelected,
    required bool isReady,
    required bool isDownloading,
    required double? progress,
    required StateSetter setSheetState,
  }) {
    final statusLabel = voice.isBuiltIn
        ? 'مدمج • أوفلاين'
        : voice.isSystem
            ? 'نغمة الجهاز'
            : isDownloading
                ? 'جاري التحميل ${((progress ?? 0) * 100).round()}%'
                : isReady
                    ? 'محمّل • أوفلاين ✓'
                    : '${voice.sizeLabel ?? 'تحميل'} ☁️';
    final statusColor = voice.isBuiltIn || isReady
        ? const Color(0xFF10B981)
        : isDownloading
            ? _gold
            : (isDark ? Colors.white60 : const Color(0xFF64748B));

    final isPlayingThis = isSelected && _isPreviewPlaying;
    Future<void> handlePreviewTap() async {
      if (isPlayingThis) {
        await _stopPreviewSound();
      } else {
        await _previewMoazzen(voice.id);
      }
      if (ctx.mounted) setSheetState(() {});
    }

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: isDownloading ? null : handlePreviewTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: isSelected
              ? _emerald.withValues(alpha: 0.14)
              : (isDark
                  ? const Color(0xFF1B2738)
                  : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? _emerald : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isSelected
                  ? _emerald
                  : (isDark ? Colors.white38 : Colors.grey),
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
                          voice.name,
                          style: GoogleFonts.cairo(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusLabel,
                          style: GoogleFonts.cairo(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    voice.description,
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      color: isDark ? Colors.white54 : Colors.grey.shade600,
                    ),
                  ),
                  if (isDownloading) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress != null && progress > 0.02
                            ? progress
                            : null,
                        minHeight: 4,
                        backgroundColor: isDark
                            ? Colors.white12
                            : Colors.grey.shade200,
                        valueColor: const AlwaysStoppedAnimation<Color>(_gold),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (voice.isDownloadable && isReady && !isSelected && !isDownloading)
              IconButton(
                tooltip: "حذف الصوت المحمّل لتوفير المساحة",
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.red.shade400,
                  size: 20,
                ),
                onPressed: () async {
                  await MoazzenAudioService.instance.deleteVoice(voice.id);
                },
              ),
            IconButton(
              tooltip: isPlayingThis
                  ? "إيقاف المعاينة"
                  : (isReady ? "استماع للمعاينة" : "تحميل وتشغيل"),
              icon: isDownloading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: _gold,
                      ),
                    )
                  : Icon(
                      isPlayingThis
                          ? Icons.stop_circle_rounded
                          : (isReady
                              ? Icons.play_circle_fill_rounded
                              : Icons.cloud_download_rounded),
                      color: isPlayingThis
                          ? Colors.redAccent
                          : (isSelected ? _emerald : _gold),
                      size: 26,
                    ),
              onPressed: isDownloading ? null : handlePreviewTap,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrayerCard({
    required String keyName,
    required String title,
    required Prayer prayer,
    required IconData icon,
    required Color accent,
    required TasksViewModel tasksVm,
    required bool isDark,
    bool isAdhanSupported = true,
  }) {
    final isEnabled = adhanSettings[keyName] ?? false;
    final offset = prayerOffsets[keyName] ?? 0;
    final time = tasksVm.prayerTimes?.timeForPrayer(prayer);
    final formattedTime = time != null
        ? QuranTextFormatter.toArabicDigits(
            intl.DateFormat.jm('ar').format(time),
          )
        : "--:--";

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isEnabled
              ? accent.withValues(alpha: isDark ? 0.4 : 0.25)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.grey.shade200),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            title,
                            style: GoogleFonts.cairo(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              formattedTime,
                              style: GoogleFonts.cairo(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white70 : _emeraldDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        isAdhanSupported
                            ? (isEnabled
                                ? "الأذان والتنبيه مُفعّل"
                                : "التنبيه معطّل")
                            : (isEnabled
                                ? "إشعار الشروق مُفعّل"
                                : "وقت الشروق للعرض فقط"),
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          color: isEnabled
                              ? (isDark ? Colors.tealAccent : _emerald)
                              : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isAdhanSupported)
                  IconButton(
                    tooltip: "تجربة صوت $title",
                    onPressed: () {
                      AppNotificationService().testAdhanNotification(
                        keyName,
                        title,
                      );
                    },
                    icon: Icon(
                      Icons.play_circle_outline_rounded,
                      color: isEnabled ? _emerald : Colors.grey,
                    ),
                  ),
                Switch.adaptive(
                  value: isEnabled,
                  activeTrackColor: _emerald,
                  activeThumbColor: Colors.white,
                  onChanged: (val) => _updateSetting(keyName, val),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E2B3C)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.tune_rounded,
                    size: 15,
                    color: isDark ? Colors.white54 : Colors.grey.shade600,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "تعديل يدوي (بالدقائق)",
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        color: isDark ? Colors.white70 : Colors.grey.shade700,
                      ),
                    ),
                  ),
                  if (offset != 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: InkWell(
                        onTap: () => _updateOffset(keyName, 0),
                        borderRadius: BorderRadius.circular(8),
                        child: Text(
                          "تصفير",
                          style: GoogleFonts.cairo(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: _emerald,
                          ),
                        ),
                      ),
                    ),
                  _buildOffsetButton(keyName, -1),
                  Container(
                    constraints: const BoxConstraints(minWidth: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      offset > 0
                          ? "+${QuranTextFormatter.toArabicDigits(offset.toString())} د"
                          : "${QuranTextFormatter.toArabicDigits(offset.toString())} د",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: offset == 0
                            ? (isDark ? Colors.white60 : Colors.grey.shade700)
                            : _emerald,
                      ),
                    ),
                  ),
                  _buildOffsetButton(keyName, 1),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAthkarTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeCount = [
      _prefs.hourlyDhikrEnabled,
      _prefs.salawatReminderEnabled,
      _prefs.happinessJarEnabled,
    ].where((e) => e).length;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? const [Color(0xFF0E2926), Color(0xFF132234)]
                  : [_emerald, _emeraldDark],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _gold.withValues(alpha: isDark ? 0.45 : 0.6),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color:
                    (isDark ? Colors.black : _emerald).withValues(alpha: 0.2),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _gold.withValues(alpha: 0.5)),
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  color: Colors.amberAccent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "مركز الأذكار والتنبيهات الموحّد",
                      style: GoogleFonts.cairo(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "${QuranTextFormatter.toArabicDigits(activeCount.toString())} من ${QuranTextFormatter.toArabicDigits('3')} أنظمة نشطة"
                      "${_prefs.quietHoursEnabled ? ' • الهدوء مفعّل' : ''}",
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: _isApplyingAthkar
                    ? null
                    : _rescheduleAllAthkarNotifications,
                icon: _isApplyingAthkar
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF0F172A),
                        ),
                      )
                    : const Icon(Icons.sync_rounded, size: 16),
                label: Text(
                  "تحديث",
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: const Color(0xFF0F172A),
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        _buildSectionHeader(
          Icons.schedule_rounded,
          "توقيت الأذكار وسورة الملك",
          badgeText: "الأيقونة والإشعار",
        ),
        _buildAthkarScheduleSection(isDark),

        const SizedBox(height: 20),

        // 2. Salawat Reminder Card
        _buildSectionHeader(
          Icons.favorite_rounded,
          "التذكير الدوري بالصلاة على النبي ﷺ",
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _prefs.salawatReminderEnabled
                  ? _emerald.withValues(alpha: isDark ? 0.45 : 0.28)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.grey.shade200),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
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
                      color: _emerald.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.mosque_rounded,
                      color: isDark ? Colors.tealAccent : _emerald,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "الصلاة على النبي ﷺ",
                          style: GoogleFonts.cairo(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _prefs.salawatReminderEnabled
                              ? "يعمل كل ${QuranTextFormatter.toArabicDigits(_prefs.salawatIntervalMinutes.toString())} دقيقة"
                              : "التنبيه الصوتي متوقف حالياً",
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            color: _prefs.salawatReminderEnabled
                                ? (isDark ? Colors.tealAccent : _emerald)
                                : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: _prefs.salawatReminderEnabled,
                    activeTrackColor: _emerald,
                    activeThumbColor: Colors.white,
                    onChanged:
                        _isApplyingAthkar ? null : _updateSalawatEnabled,
                  ),
                ],
              ),
              if (_prefs.salawatReminderEnabled) ...[
                const SizedBox(height: 12),
                Text(
                  "الفاصل الزمني للتكرار:",
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white70 : Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: NotificationPreferencesService
                      .salawatIntervalOptions
                      .map((mins) {
                    final selected = _prefs.salawatIntervalMinutes == mins;
                    return ChoiceChip(
                      label: Text(
                        "كل ${QuranTextFormatter.toArabicDigits(mins.toString())} د",
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: selected
                              ? Colors.white
                              : (isDark ? Colors.white70 : Colors.black87),
                        ),
                      ),
                      selected: selected,
                      selectedColor: _emerald,
                      backgroundColor: isDark
                          ? const Color(0xFF1F2D3E)
                          : const Color(0xFFF1F5F9),
                      side: BorderSide(
                        color: selected
                            ? _emerald
                            : (isDark
                                ? Colors.white12
                                : Colors.grey.shade300),
                      ),
                      showCheckmark: false,
                      onSelected: _isApplyingAthkar
                          ? null
                          : (_) => _updateSalawatInterval(mins),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isApplyingAthkar
                            ? null
                            : () async {
                                await AppNotificationService().stopAdhanAudio();
                                _showAthkarSnack("تم إيقاف الصوت الجاري");
                              },
                        icon: const Icon(Icons.stop_circle_outlined, size: 18),
                        label: Text(
                          "إيقاف الصوت",
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade600,
                          side: BorderSide(color: Colors.red.shade300),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isApplyingAthkar
                            ? null
                            : () async {
                                await AppNotificationService()
                                    .testSalawatNotification();
                                _showAthkarSnack(
                                    "تم إرسال تجربة الصلاة على النبي ﷺ");
                              },
                        icon: const Icon(Icons.volume_up_rounded, size: 18),
                        label: Text(
                          "تجربة الصوت",
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _emerald,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_stopSalawatOnVolumeButton) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: _emerald.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.volume_off_rounded,
                            size: 16,
                            color: isDark ? Colors.tealAccent : _emerald),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            "الإيقاف السريع بأزرار الصوت مُفعّل (من تبويب الصلاة والمواقيت)",
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              color: isDark ? Colors.tealAccent : _emeraldDark,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),

        const SizedBox(height: 20),

        _buildSectionHeader(
          Icons.auto_awesome_rounded,
          "نظام الذكر الدوري العشوائي",
          badgeText: "موحّد",
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _prefs.hourlyDhikrEnabled
                  ? _gold.withValues(alpha: isDark ? 0.45 : 0.55)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.grey.shade200),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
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
                      color: _emerald.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.shuffle_rounded,
                      color: isDark ? const Color(0xFFFDE68A) : _emerald,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "التذكير الدوري بالأذكار",
                          style: GoogleFonts.cairo(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _prefs.hourlyDhikrEnabled
                              ? "${_prefs.dhikrDisplayMode == DhikrDisplayMode.floatingOverlay ? 'نافذة عائمة' : 'إشعار شريط النظام'} • عشوائي كل ${QuranTextFormatter.toArabicDigits(_prefs.hourlyDhikrIntervalMinutes.toString())} د"
                              : "معطّل حالياً",
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            color: _prefs.hourlyDhikrEnabled
                                ? (isDark ? const Color(0xFF6EE7B7) : _emerald)
                                : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: _prefs.hourlyDhikrEnabled,
                    activeTrackColor: _emerald,
                    activeThumbColor: Colors.white,
                    onChanged: _isApplyingAthkar
                        ? null
                        : _updateHourlyDhikrEnabled,
                  ),
                ],
              ),
              if (_prefs.hourlyDhikrEnabled) ...[
                const SizedBox(height: 14),
                Text(
                  "طريقة عرض الذكر (اختر نوعاً واحداً):",
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white70 : Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildDhikrDisplayModeOption(
                      isDark: isDark,
                      mode: DhikrDisplayMode.systemNotification,
                      title: "إشعار الشريط",
                      subtitle: "تنبيه طبيعي في النظام",
                      icon: Icons.notifications_rounded,
                    ),
                    const SizedBox(width: 10),
                    _buildDhikrDisplayModeOption(
                      isDark: isDark,
                      mode: DhikrDisplayMode.floatingOverlay,
                      title: "نافذة عائمة",
                      subtitle: "تظهر فوق التطبيقات",
                      icon: Icons.layers_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  "الفاصل الزمني للتكرار:",
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white70 : Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: NotificationPreferencesService.dhikrIntervalOptions
                      .map((mins) {
                    final selected = _prefs.hourlyDhikrIntervalMinutes == mins;
                    return ChoiceChip(
                      label: Text(
                        "كل ${QuranTextFormatter.toArabicDigits(mins.toString())} د",
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: selected
                              ? Colors.white
                              : (isDark ? Colors.white70 : Colors.black87),
                        ),
                      ),
                      selected: selected,
                      selectedColor: _emerald,
                      backgroundColor: isDark
                          ? const Color(0xFF1F2D3E)
                          : const Color(0xFFF1F5F9),
                      side: BorderSide(
                        color: selected
                            ? _gold
                            : (isDark
                                ? Colors.white12
                                : Colors.grey.shade300),
                      ),
                      showCheckmark: false,
                      onSelected: _isApplyingAthkar
                          ? null
                          : (_) => _updateHourlyDhikrInterval(mins),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: isDark ? 0.12 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _gold.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 16,
                        color: isDark ? const Color(0xFFFDE68A) : _emeraldDark,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "توزيع عشوائي حقيقي ومختلف لكل مستخدم بدون تكرار، ومتناسق تلقائياً مع باقي الإشعارات.",
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white70 : _emeraldDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_prefs.isInQuietHours(DateTime.now()))
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _gold.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.bedtime_rounded,
                          size: 18,
                          color: isDark ? const Color(0xFFFDE68A) : _gold,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            "في وضع ساعات الهدوء حالياً — متوقف مؤقتاً حتى انتهاء الفترة",
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ValueListenableBuilder<Duration?>(
                    valueListenable: _remainingDhikrNotifier,
                    builder: (context, remaining, _) {
                      if (remaining == null) return const SizedBox.shrink();
                      return Container(
                        margin: const EdgeInsets.only(top: 10),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: _emerald.withValues(
                              alpha: isDark ? 0.16 : 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _emerald.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.hourglass_bottom_rounded,
                                size: 18, color: _emerald),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                "الذكر القادم خلال:",
                                style: GoogleFonts.cairo(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Text(
                              _formatCountdown(remaining),
                              style: GoogleFonts.cairo(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? const Color(0xFFFDE68A)
                                    : _emeraldDark,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isApplyingAthkar
                        ? null
                        : () async {
                            await AppNotificationService()
                                .testDhikrNotification();
                            _showAthkarSnack(
                              _prefs.dhikrDisplayMode ==
                                      DhikrDisplayMode.floatingOverlay
                                  ? "تم إظهار ذكر عشوائي في النافذة العائمة"
                                  : "تم إرسال إشعار ذكر عشوائي",
                            );
                          },
                    icon: Icon(
                      _prefs.dhikrDisplayMode ==
                              DhikrDisplayMode.floatingOverlay
                          ? Icons.layers_rounded
                          : Icons.notifications_none_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _prefs.dhikrDisplayMode ==
                              DhikrDisplayMode.floatingOverlay
                          ? "معاينة النافذة العائمة الآن"
                          : "تجربة إشعار ذكر عشوائي الآن",
                      style: GoogleFonts.cairo(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor:
                          isDark ? const Color(0xFFFDE68A) : _emerald,
                      side: BorderSide(
                        color: _gold.withValues(alpha: 0.55),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        _buildSectionHeader(
          Icons.bedtime_rounded,
          "ساعات الهدوء الليلية",
          badgeText: "اختياري",
        ),
        _buildQuietHoursCard(isDark),

        const SizedBox(height: 18),

        // 4.5 Happiness Jar Daily Notification Card
        _buildSectionHeader(
          Icons.card_giftcard_rounded,
          "برطمان السعادة اليومي 💛",
          badgeText: "جديد",
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _prefs.happinessJarEnabled
                  ? const Color(0xFFD97706)
                      .withValues(alpha: isDark ? 0.45 : 0.3)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.grey.shade200),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD97706).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.mark_email_unread_rounded,
                      color: Color(0xFFD97706),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "رسالة سعادة يومية للجميع",
                          style: GoogleFonts.cairo(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _prefs.happinessJarEnabled
                              ? "تصل يومياً الساعة ${_formatHappinessTime(_prefs.happinessJarHour, _prefs.happinessJarMinute)}"
                              : "معطّل حالياً",
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            color: _prefs.happinessJarEnabled
                                ? const Color(0xFFD97706)
                                : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: _prefs.happinessJarEnabled,
                    activeTrackColor: const Color(0xFFD97706),
                    activeThumbColor: Colors.white,
                    onChanged: _isApplyingAthkar
                        ? null
                        : _updateHappinessJarEnabled,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          _isApplyingAthkar ? null : _pickHappinessJarTime,
                      icon: const Icon(Icons.access_time_rounded, size: 17),
                      label: Text(
                        "الموعد (${_formatHappinessTime(_prefs.happinessJarHour, _prefs.happinessJarMinute)})",
                        style: GoogleFonts.cairo(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFD97706),
                        side: BorderSide(
                          color:
                              const Color(0xFFD97706).withValues(alpha: 0.45),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const HappinessJarScreen()),
                      ).then((_) => _loadSettings()),
                      icon: const Icon(Icons.card_giftcard_rounded, size: 17),
                      label: Text(
                        "فتح البرطمان",
                        style: GoogleFonts.cairo(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD97706),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // 5. Custom Dhikrs
        _buildSectionHeader(
          Icons.bookmark_add_rounded,
          "أذكارك المخصصة (${QuranTextFormatter.toArabicDigits(_customDhikrs.length.toString())})",
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey.shade200,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customDhikrController,
                      style: GoogleFonts.cairo(fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: "أضف ذكراً أو دعاءً مخصصاً ليظهر في الإشعارات...",
                        hintStyle: GoogleFonts.cairo(fontSize: 12),
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF1E2B3C)
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _addCustomDhikr,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _emerald,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.all(14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (_customDhikrs.isNotEmpty) ...[
                const SizedBox(height: 14),
                ...List.generate(_customDhikrs.length, (index) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1D2A3A)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.grey.shade200,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.bookmark_rounded,
                            size: 16,
                            color: isDark ? Colors.amberAccent : _gold),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _customDhikrs[index],
                            style: GoogleFonts.cairo(fontSize: 13),
                          ),
                        ),
                        IconButton(
                          tooltip: "حذف",
                          icon: const Icon(Icons.delete_outline_rounded,
                              color: Colors.redAccent, size: 20),
                          onPressed: () => _deleteCustomDhikr(index),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),

        const SizedBox(height: 18),

        // 6. Advanced Diagnostics & Overlay Preview Shortcut
        _buildSectionHeader(
          Icons.build_circle_rounded,
          "التشخيص المتقدم وتجربة شاشة الأذان",
        ),
        Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : _emerald.withValues(alpha: 0.16),
            ),
          ),
          child: Column(
            children: [
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _emerald.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.mosque_rounded,
                      color: isDark ? Colors.tealAccent : _emerald),
                ),
                title: Text(
                  "تجربة شاشة الأذان الفاخرة الكاملة",
                  style: GoogleFonts.cairo(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  "معاينة شاشة الأذان التي تظهر وقت دخول الصلاة",
                  style: GoogleFonts.cairo(fontSize: 11.5),
                ),
                trailing: const Icon(Icons.play_arrow_rounded),
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (_) => const FullAdhanOverlayDialog(
                      prayerName: "الفَجْر",
                      prayerKey: "fajr",
                    ),
                  );
                },
              ),
              Divider(
                height: 1,
                color: isDark ? Colors.white10 : Colors.grey.shade200,
              ),
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.verified_user_rounded,
                      color: Color(0xFFB45309)),
                ),
                title: Text(
                  "مركز تشخيص الإشعارات والصلاحيات",
                  style: GoogleFonts.cairo(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  "فحص أذونات النظام والبطارية واختبارات الإشعارات المفصلة",
                  style: GoogleFonts.cairo(fontSize: 11.5),
                ),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationSettingsScreen(),
                    ),
                  ).then((_) => _loadSettings());
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDhikrDisplayModeOption({
    required bool isDark,
    required DhikrDisplayMode mode,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final selected = _prefs.dhikrDisplayMode == mode;
    return Expanded(
      child: InkWell(
        onTap: _isApplyingAthkar ? null : () => _updateDhikrDisplayMode(mode),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? _emerald.withValues(alpha: isDark ? 0.25 : 0.12)
                : (isDark
                    ? const Color(0xFF1F2D3E)
                    : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? _gold
                  : (isDark ? Colors.white12 : Colors.grey.shade300),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected
                    ? (isDark ? const Color(0xFFFDE68A) : _emerald)
                    : (isDark ? Colors.white60 : Colors.grey.shade600),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: selected
                            ? (isDark ? const Color(0xFFFDE68A) : _emeraldDark)
                            : (isDark ? Colors.white : const Color(0xFF0F172A)),
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: 10,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuietHoursCard(bool isDark) {
    final startLabel = _formatHappinessTime(
      _prefs.quietHoursStartHour,
      _prefs.quietHoursStartMinute,
    );
    final endLabel = _formatHappinessTime(
      _prefs.quietHoursEndHour,
      _prefs.quietHoursEndMinute,
    );

    Widget buildTimeBox({
      required String label,
      required String value,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          onTap: _isApplyingAthkar ? null : onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1F2D3E)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _gold.withValues(alpha: isDark ? 0.3 : 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.cairo(
                    fontSize: 10.5,
                    color: isDark ? Colors.white60 : Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                      Icons.access_time_rounded,
                      size: 15,
                      color: isDark ? const Color(0xFFFDE68A) : _emerald,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      value,
                      style: GoogleFonts.cairo(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : _emeraldDark,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _prefs.quietHoursEnabled
              ? _gold.withValues(alpha: isDark ? 0.5 : 0.6)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey.shade200),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.bedtime_rounded,
                  color: isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "ساعات الهدوء للتنبيهات الدورية",
                      style: GoogleFonts.cairo(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      "توقف الذكر الدوري والصلاة على النبي وقت النوم مع استمرار الأذان والصلوات دائماً",
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _prefs.quietHoursEnabled,
                activeTrackColor: _emerald,
                activeThumbColor: Colors.white,
                onChanged: _isApplyingAthkar ? null : _updateQuietHoursEnabled,
              ),
            ],
          ),
          if (_prefs.quietHoursEnabled) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                buildTimeBox(
                  label: "من الساعة",
                  value: startLabel,
                  onTap: () => _pickQuietHoursTime(isStart: true),
                ),
                const SizedBox(width: 10),
                buildTimeBox(
                  label: "إلى الساعة",
                  value: endLabel,
                  onTap: () => _pickQuietHoursTime(isStart: false),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // TAB 3: Appearance & Themes (Redesigned Theme Studio)
  Widget _buildThemeTab() {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentHour = DateTime.now().hour;
    final activeSeed =
        themeProvider.getDynamicSeedColor(currentHour, isDark: isDark);
    final isDynamic = themeProvider.appThemeMode == AppThemeMode.dynamic;
    final nextPhase = themeProvider.nextPrayerPhase;
    final nextPhaseAt = themeProvider.nextPhaseAt;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        // 1. Live Appearance Preview Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                activeSeed,
                Color.lerp(activeSeed, Colors.black, 0.35) ?? activeSeed,
              ],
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
                color: activeSeed.withValues(alpha: 0.28),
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.palette_rounded,
                            color: Colors.amberAccent, size: 15),
                        const SizedBox(width: 6),
                        Text(
                          "معاينة حية للمظهر",
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    isDynamic
                        ? themeProvider.getDynamicPhaseLabel(currentHour)
                        : themeProvider.accentColor.label,
                    style: GoogleFonts.cairo(
                      fontSize: 11.5,
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (isDynamic && nextPhase != null && nextPhaseAt != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.schedule_rounded,
                        color: Colors.amberAccent, size: 14),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "يتحول إلى ${nextPhase.label} الساعة ${intl.DateFormat('h:mm a', 'ar').format(nextPhaseAt)}",
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark
                      ? (themeProvider.useOledBlack
                          ? const Color(0xFF0A0A0A)
                          : const Color(0xFF172231))
                      : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.menu_book_rounded,
                            color: activeSeed, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          "نموذج عرض النصوص والبطاقات",
                          style: GoogleFonts.cairo(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      "﴿أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ﴾",
                      style: GoogleFonts.amiri(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        color: activeSeed,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 2. Theme Mode Selector Cards (2x2 Grid)
        _buildSectionHeader(Icons.brightness_6_rounded, "نمط الإضاءة والمظهر"),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.48,
          children: [
            _buildThemeModeTile(
              themeProvider: themeProvider,
              mode: AppThemeMode.light,
              title: "فاتح",
              subtitle: "مريح للقراءة نهاراً",
              icon: Icons.light_mode_rounded,
              iconColor: const Color(0xFFD97706),
              isDark: isDark,
              activeSeed: activeSeed,
            ),
            _buildThemeModeTile(
              themeProvider: themeProvider,
              mode: AppThemeMode.dark,
              title: "داكن",
              subtitle: "مريح للعين ليلاً",
              icon: Icons.dark_mode_rounded,
              iconColor: const Color(0xFF6366F1),
              isDark: isDark,
              activeSeed: activeSeed,
            ),
            _buildThemeModeTile(
              themeProvider: themeProvider,
              mode: AppThemeMode.system,
              title: "حسب النظام",
              subtitle: "يتبع وضع الجهاز تلقائياً",
              icon: Icons.phone_android_rounded,
              iconColor: _emerald,
              isDark: isDark,
              activeSeed: activeSeed,
            ),
            _buildThemeModeTile(
              themeProvider: themeProvider,
              mode: AppThemeMode.dynamic,
              title: "تفاعلي مع الصلاة",
              subtitle: "يتلون تلقائياً مع أوقات الصلاة",
              icon: Icons.schedule_rounded,
              iconColor: const Color(0xFFEA580C),
              isDark: isDark,
              activeSeed: activeSeed,
            ),
          ],
        ),

        const SizedBox(height: 20),

        // 3. Accent Color Palette Picker
        _buildSectionHeader(Icons.color_lens_rounded, "اللون الرئيسي والهوية"),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey.shade200,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isDynamic)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded,
                          size: 16, color: Colors.amber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "الوضع التفاعلي يغيّر الإضاءة واللون تلقائياً مع كل أذان حسب موقعك، واختر أي لون أدناه ليتم تفعيله في باقي الأوضاع.",
                          style: GoogleFonts.cairo(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: AppAccentColor.values.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 1.55,
                ),
                itemBuilder: (context, idx) {
                  final accent = AppAccentColor.values[idx];
                  final chipColor = accent.colorFor(isDark);
                  final selected = themeProvider.accentColor == accent;
                  return InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      themeProvider.setAccentColor(accent);
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 6),
                      decoration: BoxDecoration(
                        color: selected
                            ? chipColor.withValues(alpha: isDark ? 0.24 : 0.14)
                            : (isDark
                                ? context.appCardGradient.first
                                : const Color(0xFFF8FAFC)),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? chipColor
                              : (isDark
                                  ? Colors.white12
                                  : Colors.grey.shade300),
                          width: selected ? 1.8 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: chipColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.45),
                                width: 1.2,
                              ),
                            ),
                            child: selected
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 14,
                                    color: isDark
                                        ? const Color(0xFF041D16)
                                        : Colors.white,
                                  )
                                : null,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            accent.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cairo(
                              fontSize: 10.5,
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 4. Visual Comfort & Text Scaling
        _buildSectionHeader(Icons.text_fields_rounded, "حجم الخط والراحة البصرية"),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey.shade200,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.format_size_rounded, color: activeSeed, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "حجم الخط العام في التطبيق",
                      style: GoogleFonts.cairo(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    "${QuranTextFormatter.toArabicDigits((themeProvider.textScaleFactor * 100).round().toString())}٪",
                    style: GoogleFonts.cairo(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: activeSeed,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  (0.92, "صغير"),
                  (1.0, "قياسي"),
                  (1.08, "كبير"),
                  (1.16, "أكبر"),
                ].map((option) {
                  final scale = option.$1;
                  final label = option.$2;
                  final selected =
                      (themeProvider.textScaleFactor - scale).abs() < 0.02;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: InkWell(
                        onTap: () => themeProvider.setTextScaleFactor(scale),
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: selected
                                ? activeSeed
                                : (isDark
                                    ? const Color(0xFF1F2D3E)
                                    : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Text(
                              label,
                              style: GoogleFonts.cairo(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: selected
                                    ? Colors.white
                                    : (isDark
                                        ? Colors.white70
                                        : Colors.black87),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const Divider(height: 24),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: activeSeed.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.contrast_rounded,
                        color: activeSeed, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "أسود OLED خالص في الوضع الداكن",
                          style: GoogleFonts.cairo(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          themeProvider.useOledBlack
                              ? "خلفية سوداء عميقة موفرة للطاقة"
                              : "خلفية كحلية داكنة ناعمة للعين",
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            color:
                                isDark ? Colors.white60 : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: themeProvider.useOledBlack,
                    activeTrackColor: activeSeed,
                    activeThumbColor: Colors.white,
                    onChanged: (val) => themeProvider.setUseOledBlack(val),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () async {
                    await themeProvider.resetAppearanceDefaults();
                    _showAthkarSnack("تمت استعادة إعدادات المظهر الافتراضية");
                  },
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: Text(
                    "استعادة المظهر الافتراضي",
                    style: GoogleFonts.cairo(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildThemeModeTile({
    required ThemeProvider themeProvider,
    required AppThemeMode mode,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required bool isDark,
    required Color activeSeed,
  }) {
    final selected = themeProvider.appThemeMode == mode;
    return InkWell(
      onTap: () => themeProvider.setThemeMode(mode),
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? activeSeed.withValues(alpha: isDark ? 0.22 : 0.1)
              : (isDark ? const Color(0xFF172231) : Colors.white),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? activeSeed
                : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.grey.shade200),
            width: selected ? 1.8 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: iconColor, size: 20),
                ),
                const Spacer(),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 19,
                  color: selected
                      ? activeSeed
                      : (isDark ? Colors.white30 : Colors.grey.shade400),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.cairo(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
                    fontSize: 10.5,
                    color: isDark ? Colors.white60 : Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountTab(bool isDark) {
    final isLinked =
        _linkedGoogleEmail != null && _linkedGoogleEmail!.isNotEmpty;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _buildSectionHeader(
          Icons.cloud_sync_rounded,
          "النسخ الاحتياطي والمزامنة السحابية ☁️",
          badgeText: isLinked ? "مفعّل ✓" : null,
        ),
        _buildGoogleAccountCard(isDark),
        const SizedBox(height: 18),
        _buildSectionHeader(
          Icons.verified_rounded,
          "التوثيق الرسمي ونظام الدعوات ☑️",
        ),
        VerificationReferralCard(
          isLinked: isLinked,
          isBusy: _isCloudBusy,
          onLinkGoogle: _showGoogleCloudBackupDialog,
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(18),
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
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.security_rounded,
                  color: isDark ? const Color(0xFFFDE68A) : _emerald,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "أمان وخصوصية بياناتك",
                      style: GoogleFonts.cairo(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      "بيانات صلواتك وأذكارك وختمتك محفوظة محلياً ومشفّرة سحابياً عند ربط Google، ويمكنك أيضاً تصدير ملف احتياطي يدوياً في أي وقت.",
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        height: 1.45,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAboutSupportTab(bool isDark) {
    const goldLight = Color(0xFFFDE68A);
    final accentIconColor = isDark ? goldLight : _emerald;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? const [Color(0xFF0E2926), Color(0xFF132234)]
                  : [_emerald, _emeraldDark],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: _gold.withValues(alpha: isDark ? 0.55 : 0.7),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color:
                    (isDark ? Colors.black : _emerald).withValues(alpha: 0.22),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _gold, width: 1.8),
                  boxShadow: [
                    BoxShadow(
                      color: _gold.withValues(alpha: 0.28),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Image.asset(
                    isDark
                        ? 'assets/icon/app_icon_dark.webp'
                        : 'assets/icon/app_icon_light.webp',
                    fit: BoxFit.cover,
                    cacheWidth: 160,
                    cacheHeight: 160,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kAppName,
                      style: GoogleFonts.arefRuqaa(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: goldLight,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "رفيقك اليومي في طاعة الله • بدون إعلانات",
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.88),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_appVersion.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _gold.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _gold.withValues(alpha: 0.65),
                          ),
                        ),
                        child: Text(
                          "الإصدار ${QuranTextFormatter.toArabicDigits(_appVersion)}",
                          style: GoogleFonts.cairo(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: goldLight,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _buildSectionHeader(
          Icons.support_agent_rounded,
          "تواصل معنا والدعم",
          badgeText: "بخدمتك دائماً",
        ),
        _buildLuxuryActionCard(
          isDark: isDark,
          children: [
            _buildLuxuryActionTile(
              isDark: isDark,
              icon: Icons.email_rounded,
              iconColor: accentIconColor,
              title: "أرسل اقتراحاتك",
              subtitle: "ahmed9ahmed779@gmail.com",
              onTap: () async {
                final Uri emailUri = Uri(
                  scheme: 'mailto',
                  path: 'ahmed9ahmed779@gmail.com',
                  query: 'subject=اقتراح لتطبيق رفيق المسلم',
                );
                try {
                  await launchUrl(emailUri);
                } catch (_) {}
              },
            ),
            _buildLuxuryActionTile(
              isDark: isDark,
              icon: Icons.chat_rounded,
              iconColor: _emerald,
              title: "تواصل عبر واتساب",
              subtitle: "+201096304673",
              onTap: () async {
                final Uri whatsappUri =
                    Uri.parse('https://wa.me/201096304673');
                try {
                  await launchUrl(
                    whatsappUri,
                    mode: LaunchMode.externalApplication,
                  );
                } catch (_) {}
              },
            ),
            _buildLuxuryActionTile(
              isDark: isDark,
              icon: Icons.groups_2_rounded,
              iconColor: accentIconColor,
              title: "قناة التطبيق على واتساب",
              subtitle: "تابع أحدث التحديثات والورد اليومي",
              onTap: () async {
                final Uri url = Uri.parse(
                  'https://whatsapp.com/channel/0029VaNwp3YDzgT3fxWoGx2z',
                );
                if (!await launchUrl(
                  url,
                  mode: LaunchMode.externalApplication,
                )) {
                  if (mounted) {
                    _showAthkarSnack("عذراً، لا يمكن فتح الرابط حالياً");
                  }
                }
              },
            ),
            _buildLuxuryActionTile(
              isDark: isDark,
              icon: Icons.share_rounded,
              iconColor: _emerald,
              title: "مشاركة التطبيق",
              subtitle: "شارك رابط المتجر • الدال على الخير كفاعله",
              onTap: _shareApp,
            ),
            _buildLuxuryActionTile(
              isDark: isDark,
              icon: Icons.star_rate_rounded,
              iconColor: _gold,
              title: "قيّم تطبيق رفيق المسلم",
              subtitle: "ادعم التطبيق بتقييمك على متجر Google Play 🌟",
              onTap: _rateAppOnStore,
              isLast: true,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildSectionHeader(
          Icons.verified_rounded,
          "عن التطبيق والخصوصية",
        ),
        _buildLuxuryActionCard(
          isDark: isDark,
          children: [
            _buildLuxuryActionTile(
              isDark: isDark,
              icon: Icons.language_rounded,
              iconColor: accentIconColor,
              title: "الموقع الرسمي للتطبيق",
              subtitle: "صفحة رفيق المسلم على الويب",
              trailing: Icon(
                Icons.open_in_new_rounded,
                size: 17,
                color: _gold.withValues(alpha: 0.85),
              ),
              onTap: () => _openExternalUrl(_officialWebsiteUrl),
            ),
            _buildLuxuryActionTile(
              isDark: isDark,
              icon: Icons.privacy_tip_rounded,
              iconColor: _emerald,
              title: "سياسة الخصوصية وحذف الحساب",
              subtitle: "تفاصيل الأمان وإدارة حذف الحساب والبيانات",
              trailing: Icon(
                Icons.open_in_new_rounded,
                size: 17,
                color: _gold.withValues(alpha: 0.85),
              ),
              onTap: () => _openExternalUrl(_privacyDeletionUrl),
            ),
            _buildLuxuryActionTile(
              isDark: isDark,
              icon: Icons.system_update_rounded,
              iconColor: _gold,
              title: "التحقق من وجود تحديثات",
              subtitle: "فحص آخر إصدار متاح على متجر Google Play",
              trailing: _isCheckingUpdate
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _gold,
                      ),
                    )
                  : null,
              onTap: _isCheckingUpdate ? null : _checkForAppUpdates,
              isLast: true,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLuxuryActionCard({
    required bool isDark,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.38 : 0.5),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : _emerald)
                .withValues(alpha: isDark ? 0.24 : 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(children: children),
      ),
    );
  }

  Widget _buildLuxuryActionTile({
    required bool isDark,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    Widget? trailing,
    bool isLast = false,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: isDark ? 0.16 : 0.11),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: _gold.withValues(alpha: isDark ? 0.25 : 0.35),
                    ),
                  ),
                  child: Icon(icon, color: iconColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.cairo(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        subtitle,
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          color:
                              isDark ? Colors.white60 : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing ??
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 15,
                      color: _gold.withValues(alpha: 0.8),
                    ),
              ],
            ),
          ),
        ),
        if (!isLast)
          Divider(
            height: 1,
            indent: 16,
            endIndent: 16,
            color: _gold.withValues(alpha: isDark ? 0.16 : 0.2),
          ),
      ],
    );
  }

  Future<void> _openExternalUrl(String url) async {
    try {
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('عذراً، تعذر فتح الرابط حالياً')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('عذراً، تعذر فتح الرابط حالياً')),
        );
      }
    }
  }

  Future<void> _rateAppOnStore() async {
    final opened = await UpdateViewModel.openPlayStore();
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('عذراً، تعذر فتح متجر Google Play حالياً')),
      );
    }
  }

  Future<void> _shareApp() async {
    try {
      final box = context.findRenderObject() as RenderBox?;
      final origin = box != null ? box.localToGlobal(Offset.zero) & box.size : null;
      await SharePlus.instance.share(
        ShareParams(
          text:
              'السلام عليكم، أنصحك بتحميل تطبيق «رفيق المسلم» للمواقيت والقرآن والأذكار بدون إعلانات:\n\n'
              '📲 التحميل من Google Play:\n'
              '${UpdateViewModel.playStoreWebUrl}\n\n'
              '📢 قناة التطبيق على واتساب:\n'
              'https://whatsapp.com/channel/0029VaNwp3YDzgT3fxWoGx2z\n\n'
              'نسألكم الدعاء',
          subject: 'تطبيق رفيق المسلم',
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر فتح نافذة المشاركة الآن')),
        );
      }
    }
  }

  Future<void> _checkForAppUpdates() async {
    setState(() => _isCheckingUpdate = true);
    try {
      final updateInfo = await AppUpdateService.checkForUpdate();
      if (!mounted) return;
      if (updateInfo == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('أنت على أحدث إصدار من رفيق المسلم ✓'),
          ),
        );
        return;
      }
      try {
        Provider.of<UpdateViewModel>(context, listen: false)
            .setUpdateInfo(updateInfo);
      } catch (_) {}
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      await showAppUpdateNoticeDialog(
        context,
        updateInfo: updateInfo,
        prefs: prefs,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر التحقق من التحديثات، تأكد من الاتصال بالإنترنت'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCheckingUpdate = false);
      }
    }
  }

  Widget _buildGoogleAccountCard(bool isDark) {
    final bool isLinked =
        _linkedGoogleEmail != null && _linkedGoogleEmail!.isNotEmpty;
    const goldLight = Color(0xFFFDE68A);
    final accentColor = isDark ? goldLight : _emerald;
    final coveredSections = <(IconData, String)>[
      (Icons.task_alt_rounded, 'المهام والصلوات'),
      (Icons.auto_awesome_rounded, 'الأذكار والأوسمة'),
      (Icons.menu_book_rounded, 'المصحف والختمة'),
      (Icons.notifications_active_rounded, 'المؤذن والإعدادات'),
      (Icons.volunteer_activism_rounded, 'خواطر الخير'),
    ];

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F1D19) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.5 : 0.65),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : _emerald)
                .withValues(alpha: isDark ? 0.28 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isLinked
                      ? (isDark
                          ? const [Color(0xFF0B2920), Color(0xFF061712)]
                          : [_emerald, _emeraldDark])
                      : (isDark
                          ? const [Color(0xFF1A2232), Color(0xFF101622)]
                          : const [Color(0xFF1E293B), Color(0xFF0F172A)]),
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: _gold.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _gold.withValues(alpha: 0.75),
                          ),
                        ),
                        child: Icon(
                          isLinked
                              ? Icons.cloud_done_rounded
                              : Icons.cloud_off_rounded,
                          color: goldLight,
                          size: 24,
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
                                    isLinked
                                        ? 'الحفظ السحابي مفعّل'
                                        : 'المزامنة السحابية غير مفعّلة',
                                    style: GoogleFonts.cairo(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isLinked
                                        ? const Color(0xFF10B981)
                                            .withValues(alpha: 0.24)
                                        : Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: isLinked
                                          ? const Color(0xFF6EE7B7)
                                              .withValues(alpha: 0.7)
                                          : Colors.white24,
                                    ),
                                  ),
                                  child: Text(
                                    isLinked ? 'متصل ✓' : 'غير مرتبط',
                                    style: GoogleFonts.cairo(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: isLinked
                                          ? const Color(0xFFA7F3D0)
                                          : Colors.white70,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isLinked
                                  ? _linkedGoogleEmail!
                                  : 'اربط حساب Google لحفظ بياناتك واستعادتها على أي جهاز',
                              style: GoogleFonts.cairo(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (isLinked) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _gold.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 15,
                            color: goldLight,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _lastSyncTime != null
                                  ? 'آخر مزامنة ناجحة: $_lastSyncTime'
                                  : 'جاهز للمزامنة — اضغط حفظ لرفع نسختك الأولى',
                              style: GoogleFonts.cairo(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.92),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'البيانات المشمولة في النسخ الاحتياطي:',
                    style: GoogleFonts.cairo(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isDark ? goldLight : _emeraldDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: coveredSections.map((item) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : _emerald.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _gold.withValues(alpha: isDark ? 0.25 : 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(item.$1, size: 13.5, color: accentColor),
                            const SizedBox(width: 5),
                            Text(
                              item.$2,
                              style: GoogleFonts.cairo(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.88)
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isCloudBusy
                              ? null
                              : () async {
                                  if (!isLinked) {
                                    await _showGoogleCloudBackupDialog();
                                    return;
                                  }
                                  setState(() => _isCloudBusy = true);
                                  try {
                                    final success =
                                        await BackupService.uploadToCloud(
                                            _linkedGoogleEmail!);
                                    await _loadSettings();
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(success
                                              ? "تمت مزامنة ورفع كل بياناتك بنجاح ☁️🎉"
                                              : "حدث خطأ أثناء المزامنة السحابية"),
                                        ),
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _isCloudBusy = false);
                                    }
                                  }
                                },
                          icon: _isCloudBusy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  isLinked
                                      ? Icons.cloud_upload_rounded
                                      : Icons.login_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                          label: Text(
                            _isCloudBusy
                                ? "جاري التنفيذ..."
                                : (isLinked
                                    ? "حفظ ومزامنة الآن"
                                    : "ربط حساب Google"),
                            style: GoogleFonts.cairo(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _emerald,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      if (isLinked) ...[
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: _isCloudBusy
                              ? null
                              : () async {
                                  final metadata = await BackupService
                                      .getCloudBackupMetadata(
                                          _linkedGoogleEmail!);
                                  if (!mounted) return;

                                  if (metadata == null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text(
                                              "لم نجد أي نسخة احتياطية سحابية لهذا الحساب")),
                                    );
                                    return;
                                  }

                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      title: const Text(
                                          "تأكيد استعادة النسخة السحابية"),
                                      content: Text(
                                        "وجدت نسخة احتياطية سحابية بتاريخ (${metadata['formattedDate']}).\nهل تريد استعادة جميع بياناتك وإعداداتك الآن؟",
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(c, false),
                                          child: const Text("إلغاء"),
                                        ),
                                        ElevatedButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          style: ElevatedButton.styleFrom(
                                              backgroundColor: _emerald),
                                          child: const Text("تأكيد الاستعادة",
                                              style: TextStyle(
                                                  color: Colors.white)),
                                        ),
                                      ],
                                    ),
                                  );

                                  if (confirm == true && mounted) {
                                    setState(() => _isCloudBusy = true);
                                    try {
                                      final success = await BackupService
                                          .restoreFromCloud(
                                              _linkedGoogleEmail!);
                                      if (success && mounted) {
                                        await _reloadAppAfterRestore();
                                      } else {
                                        await _loadSettings();
                                      }
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(success
                                                ? "تم استعادة جميع بياناتك وإعداداتك بنجاح ✓"
                                                : "حدث خطأ أثناء استعادة النسخة"),
                                          ),
                                        );
                                      }
                                    } finally {
                                      if (mounted) {
                                        setState(() => _isCloudBusy = false);
                                      }
                                    }
                                  }
                                },
                          icon: Icon(
                            Icons.cloud_download_rounded,
                            size: 18,
                            color: accentColor,
                          ),
                          label: Text(
                            "استعادة",
                            style: GoogleFonts.cairo(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: accentColor,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: _gold.withValues(alpha: 0.65),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 14,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (isLinked) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _gold.withValues(alpha: isDark ? 0.22 : 0.3),
                        ),
                      ),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _autoSyncEnabled,
                        activeTrackColor: _emerald,
                        title: Text(
                          'مزامنة تلقائية لحفظ التقدم',
                          style: GoogleFonts.cairo(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          'يحفظ مهامك وختمتك وأذكارك وإعداداتك سحابياً عند الخروج من التطبيق لتستعيدها على أي هاتف',
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            height: 1.45,
                            color: isDark ? Colors.white60 : Colors.grey[700],
                          ),
                        ),
                        onChanged: (val) async {
                          setState(() => _autoSyncEnabled = val);
                          await BackupService.setAutoSyncEnabled(val);
                          if (val) {
                            unawaited(BackupService.syncIfAutoEnabled(
                                minInterval: Duration.zero));
                          }
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Divider(
                    height: 1,
                    color: _gold.withValues(alpha: isDark ? 0.2 : 0.28),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await BackupService.shareBackupFile();
                          },
                          icon: Icon(
                            Icons.folder_zip_rounded,
                            size: 17,
                            color: isDark
                                ? const Color(0xFF93C5FD)
                                : Colors.blue.shade700,
                          ),
                          label: Text(
                            "تصدير ملف",
                            style: GoogleFonts.cairo(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            side: BorderSide(
                              color: Colors.grey.withValues(alpha: 0.3),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _showRestoreDialog,
                          icon: Icon(
                            Icons.text_snippet_rounded,
                            size: 17,
                            color: isDark ? goldLight : Colors.amber.shade800,
                          ),
                          label: Text(
                            "استعادة بنص",
                            style: GoogleFonts.cairo(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            side: BorderSide(
                              color: Colors.grey.withValues(alpha: 0.3),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isLinked) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text("تأكيد إلغاء ربط الحساب"),
                                content: Text(
                                  "هل أنت متأكد من إلغاء ربط حساب Google ($_linkedGoogleEmail)؟\n\nتنبيه: لن تُحذف بياناتك المحلية، لكن ستتوقف المزامنة السحابية لهذا الحساب.",
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text("تراجع"),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red.shade600,
                                    ),
                                    child: const Text("إلغاء الربط",
                                        style: TextStyle(color: Colors.white)),
                                  ),
                                ],
                              ),
                            );

                            if (confirm == true && mounted) {
                              await BackupService.unlinkGoogleAccount();
                              ReferralVerificationService.instance
                                  .clearCachedProfile();
                              await _loadSettings();
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content:
                                          Text("تم إلغاء ربط الحساب بنجاح")),
                                );
                              }
                            }
                          },
                          icon: Icon(
                            Icons.no_accounts_rounded,
                            size: 17,
                            color: Colors.red.shade400,
                          ),
                          label: Text(
                            'إلغاء ربط الحساب',
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.red.shade400,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _deleteAuthenticatedCloudData,
                          icon: Icon(
                            Icons.delete_forever_rounded,
                            size: 17,
                            color: Colors.red.shade400,
                          ),
                          label: Text(
                            'حذف بياناتي السحابية',
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.red.shade400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(IconData icon, String title, {String? badgeText}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const goldLight = Color(0xFFFDE68A);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, right: 4.0),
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
              color: isDark ? goldLight : _emerald,
              size: 18,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.cairo(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? goldLight : _emeraldDark,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (badgeText != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _gold.withValues(alpha: isDark ? 0.18 : 0.14),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _gold.withValues(alpha: 0.6), width: 1),
              ),
              child: Text(
                badgeText,
                style: GoogleFonts.cairo(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isDark ? goldLight : const Color(0xFF78350F),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOffsetButton(String key, int delta) {
    return InkWell(
      onTap: () {
        final current = prayerOffsets[key] ?? 0;
        _updateOffset(key, current + delta);
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.teal.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          delta > 0 ? Icons.add : Icons.remove,
          size: 16,
          color: Colors.teal,
        ),
      ),
    );
  }
}
