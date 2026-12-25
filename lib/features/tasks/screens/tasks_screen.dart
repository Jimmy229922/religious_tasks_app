import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/core/navigation/app_route_tracker.dart';
import 'package:religious_tasks_app/core/services/app_navigation_config_service.dart';
import 'package:religious_tasks_app/core/services/home_announcement_service.dart';
import 'package:religious_tasks_app/core/services/backup_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/athkar/models/athkar_time_helper.dart';
import 'package:religious_tasks_app/features/athkar/providers/athkar_view_model.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';
import 'package:religious_tasks_app/shared/services/notifications/fcm_push_service.dart';
import 'package:religious_tasks_app/shared/services/notifications/notification_preferences_service.dart';
import 'package:religious_tasks_app/shared/services/updates/app_update_service.dart';
import 'package:religious_tasks_app/shared/services/updates/update_view_model.dart';
import 'package:religious_tasks_app/shared/services/seasonal/seasonal_campaign_service.dart';
import 'package:religious_tasks_app/shared/widgets/app_refresh_indicator.dart';
import 'package:religious_tasks_app/shared/widgets/app_update_notice_dialog.dart';
import 'package:religious_tasks_app/shared/widgets/seasonal_campaign_dialog.dart';
import 'package:religious_tasks_app/shared/widgets/support_announcement_dialog.dart';
import '../models/task_item.dart';
import '../providers/tasks_view_model.dart';
import '../widgets/daily_inspiration_card.dart';
import '../widgets/home_announcement_banner.dart';
import '../widgets/islamic_home_dashboard.dart';
import '../widgets/islamic_nav_icon.dart';
import '../widgets/task_item_widget.dart';

import '../../athkar/screens/athkar_details_screen.dart';
import '../../athkar/screens/prophet_prayers_screen.dart';
import '../../athkar/screens/qiyam_layl_screen.dart';
import '../../athkar/screens/shared_dhikr_circles_screen.dart';
import '../../athkar/screens/surah_kahf_screen.dart';
import '../../community/providers/community_view_model.dart';
import '../../community/services/referral_verification_service.dart';
import '../../notifications_center/models/app_inbox_notification.dart';
import '../../notifications_center/providers/notifications_center_view_model.dart';
import '../../notifications_center/widgets/community_edit_request_sheet.dart';
import '../../notifications_center/widgets/notifications_inbox_sheet.dart';
import '../../community/screens/community_posts_screen.dart';
import '../../garden/screens/dhikr_garden_screen.dart';
import '../../garden/services/dhikr_garden_service.dart';
import '../../garden/services/garden_ambient_sound_service.dart';
import '../../happiness_jar/screens/happiness_jar_screen.dart';
import '../../athkar/screens/full_athkar_audio_screen.dart';
import '../../prayers/screens/prayer_details_screen.dart';
import '../../quran/data/quran_data.dart';
import '../../quran/data/quran_page_mapping.dart';
import '../../quran/screens/khatmah_screen.dart';
import '../../quran/screens/quran_surah_reader_screen.dart';
import '../../quran/services/khatmah_planner_service.dart';
import '../../settings/screens/settings_screen.dart';
import '../../tasbeeh/screens/custom_tasbeeh_screen.dart';
import '../../videos/screens/islamic_videos_screen.dart';
import 'all_features_screen.dart';

class TasksScreen extends StatefulWidget {
  final ThemeProvider themeProvider;
  const TasksScreen({super.key, required this.themeProvider});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen>
    with WidgetsBindingObserver {
  static const double _maxContentWidth = 1040.0;

  bool _showRemainingSunnahOnly = false;
  bool _showMoazzenSetupBanner = false;
  bool _showGoogleLinkBanner = false;
  bool _isLinkingGoogleBanner = false;
  static const String _googleLinkSnoozeKey = 'google_link_banner_snoozed_at_ms_v1';
  final ValueNotifier<int> _currentTabIndexNotifier = ValueNotifier<int>(0);
  int? _programmaticTargetTab;
  late final PageController _tabPageController;
  int _lanternReplayTick = 0;
  DateTime? _lastBackPressTime;
  bool _isAutoAthkarOpen = false;
  bool _isUpdateDialogOpen = false;
  DateTime? _lastUpdateCheckAt;

  @override
  void initState() {
    super.initState();
    _tabPageController = PageController(initialPage: 0);
    _currentTabIndexNotifier.addListener(_onTabChanged);
    AppNavigationConfigService.instance.configNotifier
        .addListener(_onNavConfigChanged);
    BackupService.linkedGoogleEmailNotifier.addListener(_onLinkedGoogleChanged);
    BackupService.backupRestoredTickNotifier.addListener(_onBackupRestoredSync);
    ReferralVerificationService.instance.autoRedeemedCodeNotifier
        .addListener(_onReferralAutoRedeemed);
    unawaited(AppNavigationConfigService.instance.refreshFromCloud());
    unawaited(HomeAnnouncementService.instance.refreshFromCloud());
    WidgetsBinding.instance.addObserver(this);
    FcmPushService.instance.pendingTapDataNotifier.addListener(
      _onFcmNotificationTapped,
    );
    FcmPushService.instance.incomingPushDataNotifier.addListener(
      _onIncomingForegroundPush,
    );
    const MethodChannel('religious_tasks_app/native_adhan')
        .setMethodCallHandler((call) async {
      if (call.method == 'openWidgetTarget') {
        final target = call.arguments as String?;
        if (target != null && mounted) {
          _handleWidgetLaunchTarget(target);
        }
      } else if (call.method == 'gardenOverlayStateChanged') {
        DhikrGardenService.instance
            .setOverlayActiveFromNative(call.arguments == true);
      } else if (call.method == 'gardenOverlayTapped') {
        unawaited(
          DhikrGardenService.instance.consumeOverlayDeltas(
            immediateSync: false,
            syncBackToOverlay: false,
          ),
        );
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      const MethodChannel('religious_tasks_app/native_adhan')
          .invokeMethod<void>('hideNativeSplash')
          .catchError((_) {});
      SystemNavigator.setFrameworkHandlesBack(true);
      _syncCommunityBadgeOnStartup();
      _runStartupChecks();
      _onReferralAutoRedeemed();
      if (FcmPushService.instance.pendingTapDataNotifier.value != null) {
        _onFcmNotificationTapped();
      }
    });
  }

  void _onIncomingForegroundPush() {
    final data = FcmPushService.instance.incomingPushDataNotifier.value;
    if (data == null || !mounted) return;
    FcmPushService.instance.consumeIncomingPushData();
    final eventType = data['event_type']?.toString() ?? '';
    final postId = data['related_post_id']?.toString() ?? '';
    final snippet = data['snippet']?.toString() ?? data['body']?.toString() ?? '';
    final title = data['title']?.toString() ?? 'رفيق المسلم';

    Future<void>(() async {
      if (!mounted) return;
      try {
        if (eventType == 'athkar_wake') {
          await AppNotificationService().showInboxNotificationAlert(
            notificationId:
                'athkar_wake_${data['wake_bubble_mode'] ?? 'morning'}',
            title: title,
            body: snippet,
          );
          return;
        }
        final communityVm =
            Provider.of<CommunityViewModel>(context, listen: false);
        if (eventType == 'community_approved') {
          await communityVm.markPostApprovalNotified(postId);
          await AppNotificationService().showCommunityPostApprovedNotification(
            postId: postId,
            contentSnippet: snippet,
          );
        } else if (eventType == 'community_likes_milestone') {
          await AppNotificationService().showInboxNotificationAlert(
            notificationId: 'likes_${postId}_${data['likes_count'] ?? ''}',
            title: title,
            body: snippet,
          );
        }
        await communityVm.refreshAll();
      } catch (_) {}
    });
  }

  void _onFcmNotificationTapped() {
    final data = FcmPushService.instance.pendingTapDataNotifier.value;
    if (data == null || !mounted) return;
    FcmPushService.instance.consumePendingTap();

    final notificationId = data['notification_id']?.toString().trim() ?? '';
    final kind = data['kind']?.toString().trim() ?? '';
    final actionType = data['action_type']?.toString().trim() ?? 'none';
    final actionTarget = data['action_target']?.toString().trim() ?? '';

    Future<void>(() async {
      if (!mounted) return;
      final notifVm =
          Provider.of<NotificationsCenterViewModel>(context, listen: false);
      final prayerTimes =
          Provider.of<TasksViewModel>(context, listen: false).prayerTimes;

      if (notificationId.isNotEmpty) {
        unawaited(notifVm.markAsRead(notificationId));
        unawaited(notifVm.trackRemoteClickById(notificationId));
      }

      if (actionType == 'community_edit' ||
          kind == 'community_edit_request') {
        try {
          await notifVm.refreshNotifications(
            prayerTimes: prayerTimes,
            force: true,
          );
        } catch (_) {}
        if (!mounted) return;
        AppInboxNotification? matched;
        for (final item in notifVm.notifications) {
          if (item.id == notificationId) {
            matched = item;
            break;
          }
        }
        if (matched != null) {
          await showCommunityEditRequestSheet(context, notification: matched);
          return;
        }
      } else if (actionType == 'open_route' &&
          actionTarget.isNotEmpty &&
          actionTarget != 'none') {
        unawaited(
          notifVm.refreshNotifications(prayerTimes: prayerTimes, force: true),
        );
        final opened = await openAppInboxRouteTarget(
          context,
          target: actionTarget,
          onSwitchTab: _switchToTab,
        );
        if (opened) return;
      } else {
        try {
          await notifVm.refreshNotifications(
            prayerTimes: prayerTimes,
            force: true,
          );
        } catch (_) {}
      }

      if (!mounted) return;
      showNotificationsInboxSheet(
        context,
        onSwitchTab: _switchToTab,
      );
    });
  }

  void _onTabChanged() {
    if (!mounted) return;
    AppRouteTracker.instance.setActiveHomeTab(_currentTabIndexNotifier.value);
    AppRouteTracker.instance.isEmbeddedGardenTabActive =
        _currentTabIndexNotifier.value == 4;
    if (_currentTabIndexNotifier.value == 4 &&
        !AppNavigationConfigService.instance.configNotifier.value
            .isLogicalTabVisible(4)) {
      AppRouteTracker.instance.isEmbeddedGardenTabActive = false;
    }
    try {
      final isCommunityTab = _currentTabIndexNotifier.value == 3;
      final communityVm =
          Provider.of<CommunityViewModel>(context, listen: false);
      if (isCommunityTab) {
        Future<void>.delayed(const Duration(milliseconds: 280), () {
          if (!mounted || _currentTabIndexNotifier.value != 3) return;
          communityVm.setTabVisible(true);
        });
      } else {
        Future<void>.delayed(const Duration(milliseconds: 320), () {
          if (!mounted || _currentTabIndexNotifier.value == 3) return;
          communityVm.setTabVisible(false);
        });
      }
    } catch (_) {}
    if (_currentTabIndexNotifier.value != 4 &&
        GardenAmbientSoundService.instance.isPlayingNotifier.value) {
      unawaited(GardenAmbientSoundService.instance.setEnabled(false));
    }
  }

  void _syncCommunityBadgeOnStartup() {
    if (!mounted) return;
    AppRouteTracker.instance.setActiveHomeTab(_currentTabIndexNotifier.value);
    AppRouteTracker.instance.isEmbeddedGardenTabActive =
        _currentTabIndexNotifier.value == 4;
    if (_currentTabIndexNotifier.value == 4 &&
        !AppNavigationConfigService.instance.configNotifier.value
            .isLogicalTabVisible(4)) {
      AppRouteTracker.instance.isEmbeddedGardenTabActive = false;
    }
    try {
      final communityVm =
          Provider.of<CommunityViewModel>(context, listen: false);
      communityVm.setTabVisible(_currentTabIndexNotifier.value == 3);
      unawaited(communityVm.refreshFeedIfStale());
    } catch (_) {}
    try {
      final prayerTimes =
          Provider.of<TasksViewModel>(context, listen: false).prayerTimes;
      unawaited(
        Provider.of<NotificationsCenterViewModel>(context, listen: false)
            .refreshNotifications(prayerTimes: prayerTimes),
      );
    } catch (_) {}
  }

  Future<void> _runStartupChecks() async {
    final openedTarget = await _checkInitialWidgetTarget();
    if (!mounted) return;
    await _checkAndShowEssentialPermissionsSheet();
    if (!mounted) return;
    if (!openedTarget) {
      await _checkFridaySurahKahfReminder();
      if (!mounted) return;
    }
    await _refreshMoazzenSetupBanner();
    if (!mounted) return;
    await _refreshGoogleLinkBanner();
    if (!mounted) return;
    await ensureCommunityDisplayNameIfMissing(context);
    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    await _checkAndShowAppUpdateNotice(force: true);
    if (!mounted) return;
    await _checkAndShowSupportAnnouncement();
    if (!mounted) return;
    await _checkAndShowSeasonalCampaign();
  }

  Future<void> _checkAndShowEssentialPermissionsSheet() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('essential_perms_prompt_shown_v1') ?? false) return;
      final statuses = await Future.wait<PermissionStatus>([
        Permission.notification.status,
        Permission.locationWhenInUse.status,
        if (Platform.isAndroid) Permission.scheduleExactAlarm.status,
        if (Platform.isAndroid) Permission.ignoreBatteryOptimizations.status,
        if (Platform.isAndroid) Permission.systemAlertWindow.status,
      ]);
      final notifGranted = statuses[0].isGranted;
      final locGranted = statuses[1].isGranted;
      final exactAlarmGranted =
          Platform.isAndroid ? statuses[2].isGranted : true;
      final batteryGranted = Platform.isAndroid ? statuses[3].isGranted : true;
      final overlayGranted = Platform.isAndroid ? statuses[4].isGranted : true;
      if (notifGranted &&
          locGranted &&
          exactAlarmGranted &&
          batteryGranted &&
          overlayGranted) {
        await prefs.setBool('essential_perms_prompt_shown_v1', true);
        return;
      }
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetCtx) => _EssentialPermissionsBottomSheet(
          initialNotifGranted: notifGranted,
          initialLocationGranted: locGranted,
          initialExactAlarmGranted: exactAlarmGranted,
          initialBatteryGranted: batteryGranted,
          initialOverlayGranted: overlayGranted,
          onPermissionsUpdated: (locNowGranted, notifNowGranted) async {
            if (!mounted) return;
            final vm = Provider.of<TasksViewModel>(context, listen: false);
            if (locNowGranted) {
              unawaited(vm.refreshLocation(userInitiated: false));
            }
            if (notifNowGranted) {
              unawaited(AppNotificationService().syncRecurringSchedules());
            }
          },
        ),
      );
      await prefs.setBool('essential_perms_prompt_shown_v1', true);
    } catch (_) {}
  }

  Future<void> _checkAndShowAppUpdateNotice({bool force = false}) async {
    if (_isUpdateDialogOpen) return;
    final now = DateTime.now();
    if (!force &&
        _lastUpdateCheckAt != null &&
        now.difference(_lastUpdateCheckAt!) < const Duration(minutes: 15)) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final updateInfo = await AppUpdateService.checkForUpdate();
      _lastUpdateCheckAt = DateTime.now();
      if (!mounted) return;
      if (updateInfo == null) {
        await AppUpdateService.clearSnooze(prefs);
        return;
      }
      try {
        Provider.of<UpdateViewModel>(context, listen: false)
            .setUpdateInfo(updateInfo);
      } catch (_) {}
      if (!AppUpdateService.shouldShowUpdateDialog(
        prefs,
        updateInfo: updateInfo,
      )) {
        return;
      }
      if (!mounted || _isUpdateDialogOpen) return;
      _isUpdateDialogOpen = true;
      try {
        await showAppUpdateNoticeDialog(
          context,
          updateInfo: updateInfo,
          prefs: prefs,
        );
      } finally {
        _isUpdateDialogOpen = false;
      }
    } catch (_) {}
  }

  Future<void> _checkAndShowSupportAnnouncement() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      await showSupportAnnouncementDialog(context, prefs: prefs);
    } catch (_) {}
  }

  Future<void> _checkAndShowSeasonalCampaign() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final campaign = await SeasonalCampaignService.fetchActiveCampaign(prefs);
      if (!mounted || campaign == null) return;
      unawaited(SeasonalCampaignService.recordViewed(prefs, campaign.id));
      await showSeasonalCampaignDialog(
        context,
        campaign: campaign,
        onDismissed: () =>
            SeasonalCampaignService.markDismissed(prefs, campaign.id),
        onShared: () =>
            SeasonalCampaignService.recordShared(prefs, campaign.id),
      );
    } catch (_) {}
  }

  Future<void> _refreshMoazzenSetupBanner() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userSelected =
          prefs.getBool(NotificationPreferencesService.moazzenUserSelectedKey) ??
              false;
      if (userSelected) {
        if (mounted && _showMoazzenSetupBanner) {
          setState(() => _showMoazzenSetupBanner = false);
        }
        return;
      }
      final notifPrefs = await NotificationPreferencesService().load();
      final shouldShow = notifPrefs.selectedMoazzenId == 'default' ||
          notifPrefs.selectedMoazzenId == 'system';
      if (mounted && shouldShow != _showMoazzenSetupBanner) {
        setState(() => _showMoazzenSetupBanner = shouldShow);
      }
    } catch (_) {}
  }

  Future<void> _openSettingsForMoazzen({bool highlightMoazzen = true}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsScreen(highlightMoazzen: highlightMoazzen),
      ),
    );
    if (mounted) {
      await _refreshMoazzenSetupBanner();
      await _refreshGoogleLinkBanner();
    }
  }

  Future<void> _refreshGoogleLinkBanner() async {
    try {
      final email = await BackupService.getSavedGoogleAccount();
      if (email != null && email.isNotEmpty) {
        if (mounted && _showGoogleLinkBanner) {
          setState(() => _showGoogleLinkBanner = false);
        }
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final snoozedAt = prefs.getInt(_googleLinkSnoozeKey) ?? 0;
      const snoozeDurationMs = 2 * 24 * 60 * 60 * 1000;
      final isSnoozed = snoozedAt > 0 &&
          DateTime.now().millisecondsSinceEpoch - snoozedAt < snoozeDurationMs;
      final shouldShow = !isSnoozed;
      if (mounted && shouldShow != _showGoogleLinkBanner) {
        setState(() => _showGoogleLinkBanner = shouldShow);
      }
    } catch (_) {}
  }

  Future<void> _snoozeGoogleLinkBanner() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        _googleLinkSnoozeKey,
        DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {}
    if (mounted) {
      setState(() => _showGoogleLinkBanner = false);
    }
  }

  Future<void> _handleQuickGoogleLink() async {
    if (_isLinkingGoogleBanner) return;
    setState(() => _isLinkingGoogleBanner = true);
    try {
      final tickBefore = BackupService.backupRestoredTickNotifier.value;
      final email = await BackupService.selectGoogleAccount();
      if (!mounted) return;
      if (email == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر ربط حساب Google. تحقق من الاتصال أو افتح الإعدادات.',
            ),
          ),
        );
        return;
      }

      final didRestore =
          BackupService.backupRestoredTickNotifier.value > tickBefore;
      unawaited(ReferralVerificationService.instance.fetchMyProfile());
      if (mounted) {
        setState(() => _showGoogleLinkBanner = false);
        try {
          unawaited(
            Provider.of<NotificationsCenterViewModel>(context, listen: false)
                .refreshNotifications(force: true),
          );
        } catch (_) {}
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              didRestore
                  ? 'تم ربط ($email) واستعادة أحدث نسخة احتياطية تلقائياً ✓☁️'
                  : 'تم ربط حساب Gmail ($email) وتفعيل حسابك عبر التطبيق ✓☁️',
            ),
          ),
        );
        await ensureCommunityDisplayNameIfMissing(context, forceRefresh: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLinkingGoogleBanner = false);
      }
    }
  }

  Future<void> _openSettingsAccountTab() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SettingsScreen(initialTabIndex: 3),
      ),
    );
    if (mounted) {
      await _refreshGoogleLinkBanner();
    }
  }

  Future<bool> _checkInitialWidgetTarget() async {
    try {
      const channel = MethodChannel('religious_tasks_app/native_adhan');
      final target =
          await channel.invokeMethod<String>('getInitialWidgetTarget');
      if (target != null && target.isNotEmpty && mounted) {
        await _handleWidgetLaunchTarget(target);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> _handleWidgetLaunchTarget(String target) async {
    if (!mounted) return;
    final vm = Provider.of<TasksViewModel>(context, listen: false);
    if (target == 'quran_wird') {
      final plan = await KhatmahPlannerService.loadPlan();
      final khatmahPos = await KhatmahPlannerService.loadKhatmahPosition(
        fallbackStartPage: plan?.startPage ?? 1,
      );
      if (!mounted) return;
      final isKhatmah = plan != null;
      final targetPage = isKhatmah
          ? khatmahPos.lastReadPage.clamp(1, 604)
          : vm.lastPage.clamp(1, 604);
      final range = QuranPageMapping.getPageRange(targetPage);
      final surah = QuranData.surahs.firstWhere(
        (s) => s.number == range.startSurah,
        orElse: () => QuranData.surahs.first,
      );
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => QuranSurahReaderScreen(
            surah: surah,
            initialPage: targetPage,
            khatmahMode: isKhatmah,
          ),
        ),
      );
      if (mounted) {
        await vm.syncHomeWidgetsNow();
      }
    } else if (target == 'surah_mulk') {
      final surahMulk = QuranData.surahs.firstWhere(
        (s) => s.number == 67,
        orElse: () => QuranData.surahs.first,
      );
      final startPage = QuranPageMapping.surahStartPage[67] ?? 562;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => QuranSurahReaderScreen(
            surah: surahMulk,
            initialPage: startPage,
            singleSurahOnly: true,
          ),
        ),
      );
    } else if (target == 'athkar_auto_morning' ||
        target == 'athkar_auto_evening') {
      if (_isAutoAthkarOpen) return;
      _isAutoAthkarOpen = true;
      final isMorning = target == 'athkar_auto_morning';
      try {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => FullAthkarAudioScreen(isMorning: isMorning),
          ),
        );
      } finally {
        _isAutoAthkarOpen = false;
      }
      if (mounted) {
        try {
          await Provider.of<AthkarViewModel>(context, listen: false)
              .loadDailyData();
        } catch (_) {}
      }
    } else if (target == 'athkar_morning') {
      _openAthkarDetailsAndSync(context, vm, kAthkarMorning, true, false);
    } else if (target == 'athkar_evening') {
      _openAthkarDetailsAndSync(context, vm, kAthkarEvening, false, false);
    } else if (target == 'athkar') {
      final isMorning = AthkarTimeHelper.isMorningWindow(DateTime.now());
      final title = isMorning ? kAthkarMorning : kAthkarEvening;
      _openAthkarDetailsAndSync(context, vm, title, isMorning, false);
    } else if (target == 'circle' || target.startsWith('circle:')) {
      final code = target.startsWith('circle:')
          ? target.substring('circle:'.length).trim()
          : '';
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SharedDhikrCirclesScreen(
            initialCircleCode: code.isNotEmpty ? code : null,
          ),
        ),
      );
    } else if (target == 'dhikr_garden') {
      _switchToTab(4);
    } else if (target == 'focus_guard_settings') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const SettingsScreen(initialTabIndex: 1),
        ),
      );
    } else if (target == 'prayer' || target == 'verse') {
      if (_currentTabIndexNotifier.value != 0 && _tabPageController.hasClients) {
        _tabPageController.jumpToPage(0);
      }
    }
  }

  void _onNavConfigChanged() {
    if (!mounted) return;
    final visibleTabs = AppNavigationConfigService
        .instance.configNotifier.value.visibleLogicalTabs;
    if (!visibleTabs.contains(_currentTabIndexNotifier.value)) {
      _currentTabIndexNotifier.value = 0;
    }
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_tabPageController.hasClients) return;
      final pageIdx = visibleTabs.indexOf(_currentTabIndexNotifier.value);
      final targetPage = pageIdx >= 0 ? pageIdx : 0;
      if (_tabPageController.page?.round() != targetPage) {
        _tabPageController.jumpToPage(targetPage);
      }
    });
  }

  void _onReferralAutoRedeemed() {
    final notifier = ReferralVerificationService.instance.autoRedeemedCodeNotifier;
    final code = notifier.value;
    if (code == null || !mounted) return;
    notifier.value = null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: context.primaryColor,
        content: Text(
          'تم تسجيل دعوة صديقك تلقائياً من رابط التحميل 🤍✓',
          style: GoogleFonts.cairo(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  void _onLinkedGoogleChanged() {
    if (!mounted) return;
    unawaited(_refreshGoogleLinkBanner());
    try {
      unawaited(
        Provider.of<NotificationsCenterViewModel>(context, listen: false)
            .refreshNotifications(force: true),
      );
    } catch (_) {}
  }

  void _onBackupRestoredSync() {
    if (!mounted) return;
    unawaited(() async {
      try {
        await widget.themeProvider.reloadPreferences();
      } catch (_) {}
      if (!mounted) return;
      try {
        await Future.wait([
          Provider.of<TasksViewModel>(context, listen: false).refreshAll(),
          Provider.of<AthkarViewModel>(context, listen: false).loadDailyData(),
        ]);
      } catch (_) {}
      unawaited(AppNotificationService().syncRecurringSchedules());
      try {
        if (mounted) {
          unawaited(
            Provider.of<NotificationsCenterViewModel>(context, listen: false)
                .refreshNotifications(force: true),
          );
        }
      } catch (_) {}
    }());
  }

  @override
  void dispose() {
    BackupService.linkedGoogleEmailNotifier
        .removeListener(_onLinkedGoogleChanged);
    BackupService.backupRestoredTickNotifier
        .removeListener(_onBackupRestoredSync);
    ReferralVerificationService.instance.autoRedeemedCodeNotifier
        .removeListener(_onReferralAutoRedeemed);
    AppNavigationConfigService.instance.configNotifier
        .removeListener(_onNavConfigChanged);
    FcmPushService.instance.pendingTapDataNotifier.removeListener(
      _onFcmNotificationTapped,
    );
    FcmPushService.instance.incomingPushDataNotifier.removeListener(
      _onIncomingForegroundPush,
    );
    _currentTabIndexNotifier.removeListener(_onTabChanged);
    _currentTabIndexNotifier.dispose();
    _tabPageController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _lastBackPressTime = null;
      SystemNavigator.setFrameworkHandlesBack(true);
      Provider.of<TasksViewModel>(context, listen: false)
          .syncWidgetTasbeehDelta();
      unawaited(DhikrGardenService.instance.consumeOverlayDeltas());
      unawaited(DhikrGardenService.instance.refreshOverlayActiveState());
      unawaited(AppNavigationConfigService.instance.refreshFromCloud());
      unawaited(HomeAnnouncementService.instance.refreshFromCloud());
      unawaited(_checkAndShowAppUpdateNotice());
      try {
        Provider.of<CommunityViewModel>(context, listen: false)
            .refreshFeedIfStale();
      } catch (_) {}
      try {
        final prayerTimes =
            Provider.of<TasksViewModel>(context, listen: false).prayerTimes;
        unawaited(
          Provider.of<NotificationsCenterViewModel>(context, listen: false)
              .refreshNotifications(prayerTimes: prayerTimes),
        );
      } catch (_) {}
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          SystemNavigator.setFrameworkHandlesBack(true);
        }
      });
    } else if (state == AppLifecycleState.paused) {
      _lastBackPressTime = null;
      unawaited(
        BackupService.syncIfAutoEnabled(
          minInterval: const Duration(minutes: 2),
        ),
      );
    } else if (state == AppLifecycleState.inactive) {
      _lastBackPressTime = null;
    }
  }

  Future<void> _checkFridaySurahKahfReminder() async {
    if (!mounted || DateTime.now().weekday != DateTime.friday) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedDate = prefs.getString(SurahKahfScreen.fridayDismissedDateKey);
      if (savedDate == SurahKahfScreen.todayDateKey()) return;
      if (!mounted) return;
      await _showFridaySurahKahfDialog(prefs);
    } catch (_) {}
  }

  Future<void> _showFridaySurahKahfDialog(SharedPreferences prefs) async {
    bool dontShowAgain = false;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    const gold = Color(0xFFD4AF37);

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: Dialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                  side: BorderSide(
                    color: gold.withValues(alpha: isDark ? 0.45 : 0.6),
                    width: 1.2,
                  ),
                ),
                backgroundColor:
                    isDark ? const Color(0xFF131D2B) : Colors.white,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [accent, context.primaryDarkColor],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.28),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.menu_book_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: gold.withValues(alpha: isDark ? 0.18 : 0.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: gold.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          "جمعة مباركة ✨",
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? const Color(0xFFFDE68A)
                                : const Color(0xFF92400E),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "لا تنسَ قراءة سورة الكهف اليوم",
                        textAlign: TextAlign.center,
                        style: GoogleFonts.cairo(
                          fontSize: 17.5,
                          fontWeight: FontWeight.bold,
                          color:
                              isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "«مَنْ قَرَأَ سُورَةَ الْكَهْفِ فِي يَوْمِ الْجُمُعَةِ أَضَاءَ لَهُ مِنَ النُّورِ مَا بَيْنَ الْجُمُعَتَيْنِ»",
                        textAlign: TextAlign.center,
                        style: GoogleFonts.amiri(
                          fontSize: 16,
                          height: 1.65,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 16),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setDialogState(() {
                            dontShowAgain = !dontShowAgain;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 9),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: dontShowAgain
                                  ? accent.withValues(alpha: 0.6)
                                  : (isDark
                                      ? Colors.white.withValues(alpha: 0.1)
                                      : const Color(0xFFE2E8F0)),
                            ),
                          ),
                          child: Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: dontShowAgain
                                      ? accent
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: dontShowAgain
                                        ? accent
                                        : (isDark
                                            ? Colors.white54
                                            : const Color(0xFF94A3B8)),
                                    width: 1.8,
                                  ),
                                ),
                                child: dontShowAgain
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  "عدم إظهار هذا التذكير مجدداً هذه الجمعة",
                                  style: GoogleFonts.cairo(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.9)
                                        : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                if (dontShowAgain) {
                                  await prefs.setString(
                                    SurahKahfScreen.fridayDismissedDateKey,
                                    SurahKahfScreen.todayDateKey(),
                                  );
                                }
                                if (ctx.mounted) {
                                  Navigator.pop(ctx);
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                side: BorderSide(
                                  color: isDark
                                      ? Colors.white24
                                      : const Color(0xFFCBD5E1),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: Text(
                                "إلغاء",
                                style: GoogleFonts.cairo(
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white70
                                      : const Color(0xFF475569),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const SurahKahfScreen(),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.auto_stories_rounded,
                                size: 18,
                              ),
                              label: Text(
                                "اقرأ الآن",
                                style: GoogleFonts.cairo(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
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
            );
          },
        );
      },
    );
  }

  double _horizontalInset(double availableWidth) {
    final basePad = availableWidth < 360 ? 12.0 : 16.0;
    if (availableWidth <= _maxContentWidth + (basePad * 2)) {
      return basePad;
    }
    return (availableWidth - _maxContentWidth) / 2;
  }

  void _syncAthkarTaskCompletion(
    TasksViewModel vm,
    String taskName,
    bool isComplete,
  ) {
    if (!isComplete) return;
    final idx = vm.tasks.indexWhere((t) => t.name == taskName);
    if (idx != -1 && !vm.tasks[idx].isCompleted) {
      vm.toggleTask(idx, completionValue: true);
    }
  }

  Future<void> _handleRefresh(TasksViewModel vm) async {
    HapticFeedback.selectionClick();
    final athkarVm = Provider.of<AthkarViewModel>(context, listen: false);
    await Future.wait([
      vm.refreshAll(),
      athkarVm.loadDailyData(),
      AppNavigationConfigService.instance.refreshFromCloud(force: true),
      HomeAnnouncementService.instance.refreshFromCloud(force: true),
    ]);
    if (!mounted) return;
    setState(() => _lanternReplayTick++);
    _syncAthkarTaskCompletion(
      vm,
      kAthkarMorning,
      athkarVm.data.morning.isComplete,
    );
    _syncAthkarTaskCompletion(
      vm,
      kAthkarEvening,
      athkarVm.data.evening.isComplete,
    );
    _syncAthkarTaskCompletion(
      vm,
      kAthkarSleep,
      athkarVm.data.sleep.isComplete,
    );

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "تم تحديث كافة البيانات والمواقيت ✓",
          style: GoogleFonts.cairo(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: context.primaryColor,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _switchToTab(int targetLogicalTab) {
    final visibleTabs = AppNavigationConfigService
        .instance.configNotifier.value.visibleLogicalTabs;
    final targetPageIdx = visibleTabs.indexOf(targetLogicalTab);
    if (targetPageIdx == -1) {
      if (targetLogicalTab == 3) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CommunityPostsScreen()),
        );
      } else if (targetLogicalTab == 4) {
        AppRouteTracker.instance.openNamedOrPopBack(
          context: context,
          tag: AppRouteTracker.dhikrGardenRoute,
          builder: (_) => const DhikrGardenScreen(),
        );
      } else if (targetLogicalTab == 5) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const IslamicVideosScreen()),
        );
      } else if (_currentTabIndexNotifier.value != 0) {
        _switchToTab(0);
      }
      return;
    }

    final current = _currentTabIndexNotifier.value;
    if (current == targetLogicalTab) return;
    _lastBackPressTime = null;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final currentPageIdx =
        visibleTabs.indexOf(current).clamp(0, visibleTabs.length - 1);
    final distance = (targetPageIdx - currentPageIdx).abs();
    _currentTabIndexNotifier.value = targetLogicalTab;
    if (!_tabPageController.hasClients) return;
    _programmaticTargetTab = targetPageIdx;
    if (distance > 1) {
      final adjacentPageIdx = targetPageIdx > currentPageIdx
          ? targetPageIdx - 1
          : targetPageIdx + 1;
      _tabPageController.jumpToPage(adjacentPageIdx);
    }
    _tabPageController
        .animateToPage(
      targetPageIdx,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    )
        .whenComplete(() {
      if (_programmaticTargetTab == targetPageIdx) {
        _programmaticTargetTab = null;
      }
    });
  }

  void _handleRootBackPress(bool isDark) {
    if (_currentTabIndexNotifier.value != 0) {
      HapticFeedback.selectionClick();
      _switchToTab(0);
      return;
    }

    final now = DateTime.now();
    if (_lastBackPressTime == null ||
        now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
      _lastBackPressTime = now;
      HapticFeedback.lightImpact();
      const gold = Color(0xFFD4AF37);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'انقر رجوع مرة أخرى للخروج من التطبيق',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          backgroundColor: isDark
              ? const Color(0xE6131D2B)
              : const Color(0xE60F3D3E),
          elevation: 0,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(44, 0, 44, 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(
              color: gold.withValues(alpha: 0.45),
              width: 1,
            ),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    _lastBackPressTime = null;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final backgroundColor = theme.scaffoldBackgroundColor;
    final iconColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleRootBackPress(isDark);
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
        backgroundColor: context.appScaffoldBg,
        bottomNavigationBar: _buildBottomNavigationBar(context, isDark),
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: context.appBgGradient,
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: ValueListenableBuilder<AppNavigationConfig>(
              valueListenable:
                  AppNavigationConfigService.instance.configNotifier,
              builder: (context, navConfig, _) {
                final visibleTabs = navConfig.visibleLogicalTabs;
                return PageView.builder(
                  controller: _tabPageController,
                  itemCount: visibleTabs.length,
                  dragStartBehavior: DragStartBehavior.down,
                  physics: const _MainTabScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  onPageChanged: (pageIndex) {
                    if (_programmaticTargetTab != null &&
                        _programmaticTargetTab != pageIndex) {
                      return;
                    }
                    _programmaticTargetTab = null;
                    if (pageIndex < 0 || pageIndex >= visibleTabs.length) {
                      return;
                    }
                    final logicalIndex = visibleTabs[pageIndex];
                    if (_currentTabIndexNotifier.value == logicalIndex) return;
                    HapticFeedback.selectionClick();
                    _lastBackPressTime = null;
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    _currentTabIndexNotifier.value = logicalIndex;
                  },
                  itemBuilder: (context, pageIdx) {
                    final tabIdx = visibleTabs[pageIdx];
                    if (tabIdx == 3) {
                      return _KeepAliveTabPage(
                        key: const ValueKey<int>(3),
                        child: _wrapPageWithDepthTransition(
                          pageIdx,
                          const RepaintBoundary(
                            child: CommunityPostsScreen(embedded: true),
                          ),
                        ),
                      );
                    }
                    if (tabIdx == 4) {
                      return _KeepAliveTabPage(
                        key: const ValueKey<int>(4),
                        child: _wrapPageWithDepthTransition(
                          pageIdx,
                          RepaintBoundary(
                            child: ValueListenableBuilder<int>(
                              valueListenable: _currentTabIndexNotifier,
                              builder: (context, currentTab, child) {
                                return TickerMode(
                                  enabled: currentTab == 4,
                                  child: child!,
                                );
                              },
                              child: const DhikrGardenScreen(embedded: true),
                            ),
                          ),
                        ),
                      );
                    }
                    if (tabIdx == 2) {
                      return _KeepAliveTabPage(
                        key: const ValueKey<int>(2),
                        child: _wrapPageWithDepthTransition(
                          pageIdx,
                          RepaintBoundary(
                            child: AllFeaturesScreen(
                              vm: Provider.of<TasksViewModel>(
                                context,
                                listen: false,
                              ),
                              embedded: true,
                              themeProvider: widget.themeProvider,
                            ),
                          ),
                        ),
                      );
                    }
                    return _KeepAliveTabPage(
                      key: ValueKey<int>(tabIdx),
                      child: _wrapPageWithDepthTransition(
                        pageIdx,
                        RepaintBoundary(
                          child: ValueListenableBuilder<int>(
                            valueListenable: _currentTabIndexNotifier,
                            builder: (context, currentTab, child) {
                              return TickerMode(
                                enabled: currentTab == tabIdx,
                                child: child!,
                              );
                            },
                            child: Consumer<TasksViewModel>(
                              builder: (context, vm, _) {
                                final allSunnah = tabIdx == 1
                                    ? vm.otherTasks
                                    : const <TaskItem>[];
                                final displayedSunnah = tabIdx == 1
                                    ? (_showRemainingSunnahOnly
                                        ? allSunnah
                                            .where((t) => !t.isCompleted)
                                            .toList()
                                        : allSunnah)
                                    : const <TaskItem>[];
                                return _buildTabContent(
                                  tabIndex: tabIdx,
                                  context: context,
                                  vm: vm,
                                  isDark: isDark,
                                  backgroundColor: backgroundColor,
                                  iconColor: iconColor,
                                  textScale: textScale,
                                  allSunnah: allSunnah,
                                  displayedSunnah: displayedSunnah,
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
      ),
    ),
    ),
    );
  }

  Widget _wrapPageWithDepthTransition(int pageIdx, Widget child) {
    return AnimatedBuilder(
      animation: _tabPageController,
      child: child,
      builder: (context, pageChild) {
        double delta = 0.0;
        if (_tabPageController.hasClients &&
            _tabPageController.position.haveDimensions) {
          final currentPage = _tabPageController.page ??
              _tabPageController.initialPage.toDouble();
          delta = (currentPage - pageIdx).abs().clamp(0.0, 1.0);
        }
        final scale = delta < 0.002 ? 1.0 : 1.0 - (delta * 0.035);
        return Transform.scale(
          scale: scale,
          child: pageChild,
        );
      },
    );
  }

  Widget _buildTabContent({
    required int tabIndex,
    required BuildContext context,
    required TasksViewModel vm,
    required bool isDark,
    required Color backgroundColor,
    required Color iconColor,
    required double textScale,
    required List<TaskItem> allSunnah,
    required List<TaskItem> displayedSunnah,
  }) {
    if (tabIndex == 2) {
      return AllFeaturesScreen(
        vm: vm,
        embedded: true,
        themeProvider: widget.themeProvider,
      );
    }
    if (tabIndex == 3) {
      return const CommunityPostsScreen(embedded: true);
    }
    if (tabIndex == 4) {
      return const DhikrGardenScreen(embedded: true);
    }
    if (tabIndex == 5) {
      return const IslamicVideosScreen(embedded: true);
    }

    return AppRefreshIndicator(
      onRefresh: () => _handleRefresh(vm),
      child: LayoutBuilder(
        builder: (context, viewportConstraints) {
          final screenWidth = viewportConstraints.maxWidth;
          final hPad = _horizontalInset(screenWidth);
          final isWide = screenWidth >= 720;

          return CustomScrollView(
            physics: kAppPullToRefreshPhysics,
            slivers: [
              if (tabIndex == 1)
                SliverToBoxAdapter(
                  child: RepaintBoundary(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 0),
                      child: _buildWorshipDomeHeader(
                        context: context,
                        vm: vm,
                        isDark: isDark,
                      ),
                    ),
                  ),
                ),
              if (tabIndex == 0) ...[
                SliverToBoxAdapter(
                  child: ValueListenableBuilder<HomeAnnouncementConfig?>(
                    valueListenable:
                        HomeAnnouncementService.instance.activeAnnouncementNotifier,
                    builder: (context, announcement, _) {
                      return AnimatedSize(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: announcement == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 6),
                                child: HomeAnnouncementBanner(
                                  config: announcement,
                                  isDark: isDark,
                                  onDismiss: () {
                                    unawaited(
                                      HomeAnnouncementService.instance
                                          .dismissCurrent(),
                                    );
                                  },
                                  onTap: () {
                                    final target = announcement.actionTarget;
                                    if (target == 'play_store') {
                                      unawaited(UpdateViewModel.openPlayStore());
                                      return;
                                    }
                                    unawaited(
                                      openAppInboxRouteTarget(
                                        context,
                                        target: target,
                                        onSwitchTab: _switchToTab,
                                      ),
                                    );
                                  },
                                ),
                              ),
                      );
                    },
                  ),
                ),
                if (_showMoazzenSetupBanner)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 6),
                      child: _buildMoazzenSetupBanner(
                        isDark: isDark,
                        accent: context.primaryColor,
                      ),
                    ),
                  )
                else if (_showGoogleLinkBanner)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 6),
                      child: _buildGoogleLinkBanner(
                        isDark: isDark,
                        accent: context.primaryColor,
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: RepaintBoundary(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 2, hPad, 0),
                      child: IslamicHomeDashboard(
                        vm: vm,
                        themeProvider: widget.themeProvider,
                        isDark: isDark,
                        onOpenServicesTab: () => _switchToTab(2),
                        onSwitchTab: _switchToTab,
                        onOpenPrayerDetails: (task) {
                          final idx = vm.tasks.indexOf(task);
                          if (idx != -1) {
                            _handleTaskTap(context, vm, idx, task);
                          }
                        },
                        onTogglePrayerCompletion: (task) {
                          final idx = vm.tasks.indexOf(task);
                          if (idx != -1) {
                            vm.toggleTask(idx);
                          }
                        },
                        bottomWidget: DailyInspirationCard(
                          vm: vm,
                          isDark: isDark,
                        ),
                        lanternReplayTick: _lanternReplayTick,
                      ),
                    ),
                  ),
                ),
              ] else ...[
                SliverToBoxAdapter(
                  child: RepaintBoundary(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
                      child: _buildSuggestionArea(
                        context: context,
                        vm: vm,
                        isDark: isDark,
                        textScale: textScale,
                      ),
                    ),
                  ),
                ),
                if (vm.prayerTasks.isNotEmpty)
                  SliverToBoxAdapter(
                    child: RepaintBoundary(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
                        child: _buildQuickPrayersBar(
                          context: context,
                          vm: vm,
                          isDark: isDark,
                        ),
                      ),
                    ),
                  ),
                if (allSunnah.isNotEmpty)
                  SliverToBoxAdapter(
                    child: RepaintBoundary(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 0),
                        child: _buildFramedSectionContainer(
                          isDark: isDark,
                          isNarrow: screenWidth < 360,
                          header: _buildSunnahHeaderWidget(
                            allTasks: allSunnah,
                            isDark: isDark,
                          ),
                          child: displayedSunnah.isEmpty
                              ? _buildAllSunnahDoneBanner(isDark)
                              : _buildSunnahGridWidget(
                                  context: context,
                                  vm: vm,
                                  tasks: displayedSunnah,
                                  isDark: isDark,
                                  textScale: textScale,
                                ),
                        ),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: RepaintBoundary(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
                      child: _buildBottomInsightsArea(
                        context: context,
                        vm: vm,
                        isDark: isDark,
                        textScale: textScale,
                        isWide: isWide,
                      ),
                    ),
                  ),
                ),
                if (vm.earnedBadges.isNotEmpty)
                  SliverToBoxAdapter(
                    child: RepaintBoundary(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
                        child: _buildFramedSectionContainer(
                          isDark: isDark,
                          isNarrow: screenWidth < 360,
                          header: _buildSectionHeaderRow(
                            title: "أوسمتك المستحقة",
                            icon: Icons.emoji_events_rounded,
                            trailingText: "${vm.earnedBadges.length}",
                            isDark: isDark,
                          ),
                          child: _buildBadgesSection(vm, isDark),
                        ),
                      ),
                    ),
                  ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          );
        },
      ),
    );
  }

  static const List<({int logicalIndex, String label, IconData icon})>
      _allBottomNavItems = [
    (logicalIndex: 0, label: 'الرئيسية', icon: Icons.home_rounded),
    (logicalIndex: 1, label: 'العبادات', icon: Icons.task_alt_rounded),
    (logicalIndex: 2, label: 'الخدمات', icon: Icons.grid_view_rounded),
    (logicalIndex: 3, label: 'خواطر الخير', icon: Icons.volunteer_activism_rounded),
    (logicalIndex: 4, label: 'بستان الذكر', icon: Icons.park_rounded),
    (logicalIndex: 5, label: 'مرئيات دعوية', icon: Icons.ondemand_video_rounded),
  ];

  Widget _buildBottomNavigationBar(BuildContext context, bool isDark) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    final selectedLabelColor = isDark ? goldLight : const Color(0xFF064E3B);
    final inactiveLabelColor =
        isDark ? Colors.white60 : const Color(0xFF475569);
    final selectedLabelStyle = GoogleFonts.cairo(
      fontSize: 9.8,
      height: 1.15,
      fontWeight: FontWeight.w800,
      color: selectedLabelColor,
    );
    final unselectedLabelStyle = GoogleFonts.cairo(
      fontSize: 9.8,
      height: 1.15,
      fontWeight: FontWeight.w600,
      color: inactiveLabelColor,
    );

    return ValueListenableBuilder<AppNavigationConfig>(
      valueListenable: AppNavigationConfigService.instance.configNotifier,
      builder: (context, navConfig, _) {
        final items = _allBottomNavItems
            .where((item) => navConfig.isLogicalTabVisible(item.logicalIndex))
            .toList(growable: false);
        if (items.isEmpty) return const SizedBox.shrink();

        return Container(
          color: context.appScaffoldBg,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: RepaintBoundary(
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? const [Color(0xFF0B221C), Color(0xFF061511)]
                          : const [Color(0xFFFFFDF8), Color(0xFFF6EFE0)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: gold.withValues(alpha: isDark ? 0.50 : 0.65),
                      width: 1.25,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color:
                            Colors.black.withValues(alpha: isDark ? 0.42 : 0.10),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                      BoxShadow(
                        color: gold.withValues(alpha: isDark ? 0.08 : 0.10),
                        blurRadius: 12,
                        offset: const Offset(0, -1),
                      ),
                    ],
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final slotWidth = constraints.maxWidth / items.length;
                      final maxPage = (items.length - 1).toDouble();

                      return SizedBox(
                        height: 56,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            RepaintBoundary(
                              child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: AnimatedBuilder(
                                animation: _tabPageController,
                                child: RepaintBoundary(
                                  child: SizedBox(
                                  width: slotWidth,
                                  height: 56,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: isDark
                                              ? const [
                                                  Color(0xFF144738),
                                                  Color(0xFF0D2F26),
                                                ]
                                              : const [
                                                  Color(0xFFFFF8E1),
                                                  Color(0xFFF7E5B4),
                                                ],
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                        ),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: isDark
                                              ? goldLight.withValues(alpha: 0.72)
                                              : gold.withValues(alpha: 0.85),
                                          width: 1.15,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: gold.withValues(
                                              alpha: isDark ? 0.24 : 0.22,
                                            ),
                                            blurRadius: 10,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        child: Container(
                                          margin: const EdgeInsets.only(top: 3),
                                          width: 24,
                                          height: 2.5,
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? goldLight
                                                : const Color(0xFFB45309),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                ),
                                builder: (context, capsuleChild) {
                                  final currentTab =
                                      _currentTabIndexNotifier.value;
                                  final fallbackIdx = items
                                      .indexWhere(
                                        (e) => e.logicalIndex == currentTab,
                                      )
                                      .clamp(0, items.length - 1);
                                  final pageValue = (_tabPageController
                                              .hasClients &&
                                          _tabPageController
                                              .position.haveDimensions)
                                      ? (_tabPageController.page ??
                                              fallbackIdx.toDouble())
                                          .clamp(0.0, maxPage)
                                      : fallbackIdx.toDouble();
                                  return Transform.translate(
                                    offset: Offset(-pageValue * slotWidth, 0),
                                    child: capsuleChild,
                                  );
                                },
                              ),
                              ),
                            ),
                            RepaintBoundary(
                              child: ValueListenableBuilder<int>(
                              valueListenable: _currentTabIndexNotifier,
                              builder: (context, currentTab, _) {
                                return Row(
                                  children: List.generate(items.length, (idx) {
                                    final item = items[idx];
                                    final selected =
                                        currentTab == item.logicalIndex;
                                    return Expanded(
                                      child: GestureDetector(
                                        onTap: () {
                                          if (selected) return;
                                          HapticFeedback.selectionClick();
                                          _switchToTab(item.logicalIndex);
                                        },
                                        behavior: HitTestBehavior.opaque,
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            AnimatedSlide(
                                              offset: selected
                                                  ? const Offset(0, -0.06)
                                                  : Offset.zero,
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              child: AnimatedScale(
                                                scale: selected ? 1.12 : 0.96,
                                                duration: const Duration(
                                                  milliseconds: 240,
                                                ),
                                                curve: Curves.easeOutBack,
                                                child: item.logicalIndex == 3
                                                    ? _buildCommunityNavIcon(
                                                        context,
                                                        selected: selected,
                                                        isDark: isDark,
                                                      )
                                                    : IslamicNavIcon(
                                                        logicalIndex:
                                                            item.logicalIndex,
                                                        selected: selected,
                                                        isDark: isDark,
                                                        size: 24,
                                                      ),
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: AnimatedDefaultTextStyle(
                                                duration: const Duration(
                                                  milliseconds: 180,
                                                ),
                                                style: selected
                                                    ? selectedLabelStyle
                                                    : unselectedLabelStyle,
                                                child: Text(
                                                  item.label,
                                                  maxLines: 1,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                );
                              },
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCommunityNavIcon(
    BuildContext context, {
    required bool selected,
    required bool isDark,
  }) {
    final baseIcon = IslamicNavIcon(
      logicalIndex: 3,
      selected: selected,
      isDark: isDark,
      size: 24,
    );

    CommunityViewModel? communityVm;
    try {
      communityVm = Provider.of<CommunityViewModel>(context, listen: false);
    } catch (_) {
      return baseIcon;
    }

    return ListenableBuilder(
      listenable: communityVm,
      builder: (context, child) {
        final unread = communityVm!.unreadCount;
        if (unread <= 0) return child!;
        final display = unread > 99
            ? '+${QuranTextFormatter.toArabicDigits('99')}'
            : QuranTextFormatter.toArabicDigits(unread.toString());
        return Stack(
          clipBehavior: Clip.none,
          children: [
            child!,
            PositionedDirectional(
              top: -6,
              end: -10,
              child: Container(
                constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected
                        ? const Color(0xFFFDE68A)
                        : (isDark ? const Color(0xFF0F172A) : Colors.white),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  display,
                  textDirection: TextDirection.ltr,
                  style: GoogleFonts.cairo(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ],
        );
      },
      child: baseIcon,
    );
  }

  Widget _buildGoogleLinkBanner({
    required bool isDark,
    required Color accent,
  }) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    const blueVerified = Color(0xFF1D9BF0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _isLinkingGoogleBanner ? null : _handleQuickGoogleLink,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF13222E) : const Color(0xFFF0F9FF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: blueVerified.withValues(alpha: isDark ? 0.45 : 0.5),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark ? Colors.black : blueVerified)
                    .withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 4),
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
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: blueVerified.withValues(alpha: isDark ? 0.2 : 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.verified_user_rounded,
                      size: 18,
                      color: blueVerified,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'اربط حساب Gmail لتوثيق حسابك وحفظ عباداتك',
                          style: GoogleFonts.cairo(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isDark ? goldLight : const Color(0xFF0C4A6E),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'سجّل بحساب Google لاستخراج رمز الدعوة، الحصول على العلامة الزرقاء، وحفظ بياناتك سحابياً.',
                          style: GoogleFonts.cairo(
                            fontSize: 11.2,
                            height: 1.45,
                            color: isDark
                                ? const Color(0xFFCBD5E1)
                                : const Color(0xFF334155),
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: _snoozeGoogleLinkBanner,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: isDark ? Colors.white54 : Colors.grey.shade600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed:
                          _isLinkingGoogleBanner ? null : _handleQuickGoogleLink,
                      icon: _isLinkingGoogleBanner
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.login_rounded, size: 17),
                      label: Text(
                        _isLinkingGoogleBanner
                            ? 'جاري فتح حسابات Gmail...'
                            : 'اختيار حساب Gmail الآن',
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _openSettingsAccountTab,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      side: BorderSide(
                        color: gold.withValues(alpha: 0.6),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'الإعدادات',
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? goldLight : accent,
                      ),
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

  Widget _buildMoazzenSetupBanner({
    required bool isDark,
    required Color accent,
  }) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _openSettingsForMoazzen,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: gold.withValues(alpha: isDark ? 0.55 : 0.7),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark ? Colors.black : gold).withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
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
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: gold.withValues(alpha: isDark ? 0.2 : 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.record_voice_over_rounded,
                      size: 18,
                      color: isDark ? goldLight : const Color(0xFF92400E),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'اختر صوت الشيخ لوقت الأذان',
                          style: GoogleFonts.cairo(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? goldLight : const Color(0xFF78350F),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'الأذان مضبوط حالياً على الصوت الافتراضي. افتح الإعدادات لاختيار وتحميل صوت الشيخ المفضل لك.',
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            height: 1.45,
                            color: isDark
                                ? const Color(0xFFCBD5E1)
                                : const Color(0xFF78350F),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _openSettingsForMoazzen,
                  icon: const Icon(Icons.settings_rounded, size: 17),
                  label: Text(
                    'الانتقال للإعدادات واختيار الشيخ',
                    style: GoogleFonts.cairo(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorshipDomeHeader({
    required BuildContext context,
    required TasksViewModel vm,
    required bool isDark,
  }) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    final accent = context.primaryColor;
    final totalTasks = vm.tasks.length;
    final completedTasks = vm.tasks.where((t) => t.isCompleted).length;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0A241D), Color(0xFF0F2D24)]
              : const [Color(0xFFFFFDF7), Color(0xFFF6EED9)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(32),
          bottom: Radius.circular(22),
        ),
        border: Border.all(
          color: gold.withValues(alpha: isDark ? 0.5 : 0.7),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : gold).withValues(alpha: 0.14),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _WorshipArchLatticePainter(
                color: gold.withValues(alpha: isDark ? 0.12 : 0.2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildWorshipCircleBtn(
                  icon: Icons.settings_outlined,
                  tooltip: 'الإعدادات',
                  isDark: isDark,
                  accent: accent,
                  onTap: () => _openSettingsForMoazzen(highlightMoazzen: false),
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'العبادات والمهام',
                        style: GoogleFonts.cairo(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: isDark ? goldLight : context.primaryDarkColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: gold.withValues(alpha: isDark ? 0.16 : 0.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: gold.withValues(alpha: isDark ? 0.45 : 0.6),
                          ),
                        ),
                        child: Text(
                          'إنجاز اليوم: $completedTasks / $totalTasks',
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? goldLight : const Color(0xFF78350F),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _buildWorshipCircleBtn(
                  icon: isDark
                      ? Icons.wb_sunny_rounded
                      : Icons.nights_stay_rounded,
                  tooltip: isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
                  isDark: isDark,
                  accent: accent,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.themeProvider.toggleTheme(!isDark);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorshipCircleBtn({
    required IconData icon,
    required String tooltip,
    required bool isDark,
    required Color accent,
    required VoidCallback onTap,
  }) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.white.withValues(alpha: 0.9),
            border: Border.all(
              color: gold.withValues(alpha: isDark ? 0.45 : 0.6),
            ),
          ),
          child: Icon(
            icon,
            size: 20,
            color: isDark ? goldLight : accent,
          ),
        ),
      ),
    );
  }

  String _formatPrayerTime12h(DateTime? dt) {
    if (dt == null) return '--:--';
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    return '${h12.toString().padLeft(2, '0')}:$m';
  }

  ({IconData icon, DateTime? time}) _prayerMetaForTask(
    TaskItem task,
    TasksViewModel vm,
  ) {
    final times = vm.prayerTimes;
    if (task.name.contains(kPrayerFajr)) {
      return (icon: Icons.wb_twilight_rounded, time: times?.fajr);
    }
    if (task.name.contains(kPrayerDhuhr)) {
      return (icon: Icons.wb_sunny_rounded, time: times?.dhuhr);
    }
    if (task.name.contains(kPrayerAsr)) {
      return (icon: Icons.light_mode_rounded, time: times?.asr);
    }
    if (task.name.contains(kPrayerMaghrib)) {
      return (icon: Icons.nights_stay_outlined, time: times?.maghrib);
    }
    if (task.name.contains(kPrayerIsha)) {
      return (icon: Icons.bedtime_rounded, time: times?.isha);
    }
    return (icon: Icons.mosque_rounded, time: null);
  }

  Widget _buildQuickPrayersBar({
    required BuildContext context,
    required TasksViewModel vm,
    required bool isDark,
  }) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    const emeraldDone = Color(0xFF10B981);
    final totalCount = vm.prayerTasks.length;
    final completedCount = vm.prayerTasks.where((t) => t.isCompleted).length;
    final allDone = totalCount > 0 && completedCount == totalCount;
    final progress =
        totalCount == 0 ? 0.0 : (completedCount / totalCount).clamp(0.0, 1.0);
    final subtitleText = allDone
        ? 'أتممت الفروض الخمسة اليوم بحمد الله'
        : (vm.nextPrayerName.isNotEmpty
            ? 'الصلاة القادمة: ${vm.nextPrayerName}'
            : 'اضغط لتسجيل الصلاة • مطولاً للتفاصيل');

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: context.appCardGradient,
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: (allDone ? emeraldDone : gold)
              .withValues(alpha: isDark ? 0.5 : 0.7),
          width: 1.25,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : gold).withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: allDone
                        ? const [Color(0xFF10B981), Color(0xFF059669)]
                        : [
                            gold.withValues(alpha: isDark ? 0.28 : 0.22),
                            gold.withValues(alpha: isDark ? 0.10 : 0.08),
                          ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(
                    color: (allDone ? emeraldDone : gold)
                        .withValues(alpha: 0.65),
                    width: 1.1,
                  ),
                ),
                child: Icon(
                  allDone ? Icons.verified_rounded : Icons.mosque_rounded,
                  size: 18,
                  color: allDone
                      ? Colors.white
                      : (isDark ? goldLight : const Color(0xFF78350F)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الصلوات الخمس',
                      style: GoogleFonts.cairo(
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                        height: 1.15,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: allDone
                            ? emeraldDone
                            : (isDark
                                ? goldLight.withValues(alpha: 0.85)
                                : const Color(0xFF78350F)),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                decoration: BoxDecoration(
                  color: (allDone ? emeraldDone : gold)
                      .withValues(alpha: isDark ? 0.18 : 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (allDone ? emeraldDone : gold)
                        .withValues(alpha: 0.55),
                  ),
                ),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    '$completedCount / $totalCount',
                    style: GoogleFonts.ibmPlexMono(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: allDone
                          ? emeraldDone
                          : (isDark ? goldLight : const Color(0xFF78350F)),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 5.5,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : gold.withValues(alpha: 0.16),
              child: LayoutBuilder(
                builder: (context, barConstraints) {
                  return Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      width: barConstraints.maxWidth * progress,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          colors: allDone
                              ? const [Color(0xFF34D399), Color(0xFF059669)]
                              : const [goldLight, gold],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(totalCount, (i) {
              final task = vm.prayerTasks[i];
              final done = task.isCompleted;
              final shortName = task.name.replaceFirst('صلاة ', '').trim();
              final globalIndex = vm.tasks.indexOf(task);
              final isNext = !done &&
                  vm.nextPrayerName.isNotEmpty &&
                  task.name.contains(vm.nextPrayerName);
              final meta = _prayerMetaForTask(task, vm);
              final timeLabel = _formatPrayerTime12h(meta.time);

              const cardRadius = BorderRadius.vertical(
                top: Radius.circular(26),
                bottom: Radius.circular(15),
              );

              final List<Color> bgColors;
              if (done) {
                bgColors = isDark
                    ? const [Color(0xFF065F46), Color(0xFF047857)]
                    : const [Color(0xFFD1FAE5), Color(0xFFA7F3D0)];
              } else if (isNext) {
                bgColors = isDark
                    ? const [Color(0xFF78350F), Color(0xFFB45309)]
                    : const [Color(0xFFFEF3C7), Color(0xFFFDE68A)];
              } else {
                bgColors = isDark
                    ? const [Color(0xFF102421), Color(0xFF0B171D)]
                    : const [Color(0xFFFFFFFF), Color(0xFFFDF8EC)];
              }

              final borderColor = done
                  ? emeraldDone
                  : (isNext
                      ? gold
                      : gold.withValues(alpha: isDark ? 0.35 : 0.55));

              final iconColor = done
                  ? (isDark ? Colors.white : const Color(0xFF065F46))
                  : (isNext
                      ? (isDark ? goldLight : const Color(0xFF78350F))
                      : (isDark ? goldLight : const Color(0xFF92400E)));

              final nameColor = done
                  ? (isDark ? Colors.white : const Color(0xFF064E3B))
                  : (isNext
                      ? (isDark ? Colors.white : const Color(0xFF451A03))
                      : (isDark ? Colors.white : const Color(0xFF1E293B)));

              final timeColor = done
                  ? (isDark
                      ? Colors.white.withValues(alpha: 0.88)
                      : const Color(0xFF047857))
                  : (isNext
                      ? (isDark ? goldLight : const Color(0xFF78350F))
                      : (isDark ? Colors.white60 : const Color(0xFF64748B)));

              return Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: i == totalCount - 1 ? 0 : 6,
                  ),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      if (globalIndex != -1) {
                        vm.toggleTask(globalIndex);
                      }
                    },
                    onLongPress: () {
                      if (globalIndex != -1) {
                        _handleTaskTap(context, vm, globalIndex, task);
                      }
                    },
                    borderRadius: cardRadius,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.fromLTRB(4, 9, 4, 8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: bgColors,
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        borderRadius: cardRadius,
                        border: Border.all(
                          color: borderColor,
                          width: (done || isNext) ? 1.45 : 1.0,
                        ),
                        boxShadow: (done || isNext)
                            ? [
                                BoxShadow(
                                  color: (done ? emeraldDone : gold)
                                      .withValues(alpha: isDark ? 0.22 : 0.18),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : null,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: done
                                  ? (isDark
                                      ? Colors.white.withValues(alpha: 0.16)
                                      : Colors.white.withValues(alpha: 0.65))
                                  : (isNext
                                      ? (isDark
                                          ? Colors.black.withValues(alpha: 0.22)
                                          : Colors.white.withValues(alpha: 0.65))
                                      : gold.withValues(
                                          alpha: isDark ? 0.12 : 0.10)),
                            ),
                            child: Icon(
                              done ? Icons.check_circle_rounded : meta.icon,
                              size: 15.5,
                              color: iconColor,
                            ),
                          ),
                          const SizedBox(height: 5),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              shortName,
                              maxLines: 1,
                              style: GoogleFonts.cairo(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                height: 1.15,
                                color: nameColor,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                timeLabel,
                                maxLines: 1,
                                style: GoogleFonts.ibmPlexMono(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: timeColor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildFramedSectionContainer({
    required bool isDark,
    required bool isNarrow,
    required Widget header,
    required Widget child,
  }) {
    const gold = Color(0xFFD4AF37);
    return Container(
      padding: EdgeInsets.all(isNarrow ? 12 : 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: context.appCardGradient,
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: gold.withValues(alpha: isDark ? 0.45 : 0.65),
          width: 1.25,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : gold).withValues(alpha: 0.1),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildSunnahHeaderWidget({
    required List<TaskItem> allTasks,
    required bool isDark,
  }) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    final accent = isDark ? goldLight : context.primaryColor;
    final completed = allTasks.where((t) => t.isCompleted).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final stackFilter = constraints.maxWidth < 310 || textScale >= 1.2;

        final titleRow = Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: gold.withValues(alpha: isDark ? 0.16 : 0.14),
                border: Border.all(
                  color: gold.withValues(alpha: 0.45),
                ),
              ),
              child: Icon(Icons.spa_rounded, size: 17, color: accent),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                "السنن والأذكار",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.cairo(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: gold.withValues(alpha: isDark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: gold.withValues(alpha: isDark ? 0.45 : 0.55),
                ),
              ),
              child: Text(
                "$completed/${allTasks.length}",
                style: GoogleFonts.ibmPlexMono(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? goldLight : const Color(0xFF78350F),
                ),
              ),
            ),
          ],
        );

        final filterPill = Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0A171C) : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: gold.withValues(alpha: isDark ? 0.4 : 0.55),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildFilterPill(
                label: "الكل",
                selected: !_showRemainingSunnahOnly,
                isDark: isDark,
                accent: accent,
                onTap: () => setState(() => _showRemainingSunnahOnly = false),
              ),
              _buildFilterPill(
                label: "المتبقي",
                selected: _showRemainingSunnahOnly,
                isDark: isDark,
                accent: accent,
                onTap: () => setState(() => _showRemainingSunnahOnly = true),
              ),
            ],
          ),
        );

        if (stackFilter) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleRow,
              const SizedBox(height: 8),
              filterPill,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: titleRow),
            const SizedBox(width: 8),
            filterPill,
          ],
        );
      },
    );
  }

  Widget _buildFilterPill({
    required String label,
    required bool selected,
    required bool isDark,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? context.primaryColor : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: GoogleFonts.cairo(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: selected
                ? Colors.white
                : (isDark ? Colors.white70 : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }

  Widget _buildAllSunnahDoneBanner(bool isDark) {
    final accent = isDark ? const Color(0xFF2DD4BF) : context.primaryColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.45 : 0.38),
          width: 1.35,
        ),
      ),
      child: Column(
        children: [
          Icon(Icons.verified_rounded, color: accent, size: 32),
          const SizedBox(height: 8),
          Text(
            "ما شاء الله! أتممت جميع السنن والأذكار اليوم 🎉",
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => _showRemainingSunnahOnly = false),
            child: Text(
              "عرض جميع المهام",
              style: GoogleFonts.cairo(
                fontWeight: FontWeight.bold,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomInsightsArea({
    required BuildContext context,
    required TasksViewModel vm,
    required bool isDark,
    required double textScale,
    required bool isWide,
  }) {
    return _buildGratitudeSection(context, vm, isDark, textScale);
  }

  Widget _buildSuggestionArea({
    required BuildContext context,
    required TasksViewModel vm,
    required bool isDark,
    required double textScale,
  }) {
    final activeEvent = vm.activeEvent;
    if (activeEvent == null) {
      return _buildContextAwareSuggestion(context, vm, isDark);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520 || textScale >= 1.2) {
          return Column(
            children: [
              _buildSmartEventBanner(activeEvent, isDark),
              const SizedBox(height: 10),
              _buildContextAwareSuggestion(context, vm, isDark),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 4,
              child: _buildSmartEventBanner(activeEvent, isDark),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 6,
              child: _buildContextAwareSuggestion(context, vm, isDark),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSunnahGridWidget({
    required BuildContext context,
    required TasksViewModel vm,
    required List<TaskItem> tasks,
    required bool isDark,
    required double textScale,
  }) {
    Widget buildCard(TaskItem task, int localIndex) {
      return TaskItemWidget(
        task: task,
        index: localIndex,
        isDark: isDark,
        now: vm.now,
        prayerTimes: vm.prayerTimes,
        prayerTimesTomorrow: vm.tomorrowPrayerTimes,
        compactGridCard: true,
        onTap: () {
          final globalIndex = vm.tasks.indexOf(task);
          if (globalIndex != -1) {
            _handleTaskTap(context, vm, globalIndex, task);
          }
        },
        onToggle: () {
          final globalIndex = vm.tasks.indexOf(task);
          if (globalIndex != -1) {
            vm.toggleTask(globalIndex);
          }
        },
        onIncrement: () {
          final globalIndex = vm.tasks.indexOf(task);
          if (globalIndex != -1) {
            vm.incrementCounter(globalIndex);
          }
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final int columns;
        if (constraints.maxWidth < 305 || textScale >= 1.25) {
          columns = 1;
        } else if (constraints.maxWidth >= 660) {
          columns = 3;
        } else {
          columns = 2;
        }

        if (columns == 1) {
          return Column(
            children: [
              for (int idx = 0; idx < tasks.length; idx++) ...[
                TaskItemWidget(
                  task: tasks[idx],
                  index: idx,
                  isDark: isDark,
                  now: vm.now,
                  prayerTimes: vm.prayerTimes,
                  prayerTimesTomorrow: vm.tomorrowPrayerTimes,
                  compactGridCard: false,
                  onTap: () {
                    final globalIndex = vm.tasks.indexOf(tasks[idx]);
                    if (globalIndex != -1) {
                      _handleTaskTap(context, vm, globalIndex, tasks[idx]);
                    }
                  },
                  onToggle: () {
                    final globalIndex = vm.tasks.indexOf(tasks[idx]);
                    if (globalIndex != -1) {
                      vm.toggleTask(globalIndex);
                    }
                  },
                  onIncrement: () {
                    final globalIndex = vm.tasks.indexOf(tasks[idx]);
                    if (globalIndex != -1) {
                      vm.incrementCounter(globalIndex);
                    }
                  },
                ),
                if (idx < tasks.length - 1) const SizedBox(height: 10),
              ],
            ],
          );
        }

        final rowCount = (tasks.length / columns).ceil();
        return Column(
          children: [
            for (int rowIndex = 0; rowIndex < rowCount; rowIndex++) ...[
              Builder(
                builder: (context) {
                  final start = rowIndex * columns;
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int col = 0; col < columns; col++) ...[
                          Expanded(
                            child: (start + col) < tasks.length
                                ? buildCard(tasks[start + col], start + col)
                                : const SizedBox.shrink(),
                          ),
                          if (col < columns - 1) const SizedBox(width: 10),
                        ],
                      ],
                    ),
                  );
                },
              ),
              if (rowIndex < rowCount - 1) const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }

  Widget _buildBadgesSection(TasksViewModel vm, bool isDark) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: vm.earnedBadges.map((badgeId) {
        String title = "";
        IconData icon = Icons.star_rounded;
        Color color = Colors.amber;

        if (badgeId == 'dhikr_1000') {
          title = "الذاكر الـ 1000";
          icon = Icons.emoji_events_rounded;
        } else if (badgeId == 'streak_morning_7') {
          title = "سبعيني الصباح";
          icon = Icons.wb_sunny_rounded;
          color = Colors.orange;
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF172231) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: color.withValues(alpha: isDark ? 0.50 : 0.45),
              width: 1.3,
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(width: 8),
              Text(
                title,
                style: GoogleFonts.cairo(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildGratitudeSection(
    BuildContext context,
    TasksViewModel vm,
    bool isDark,
    double textScale,
  ) {
    final blessingOfDay =
        vm.currentBlessing.isEmpty ? "نعمة الإسلام والهداية" : vm.currentBlessing;
    final accent = isDark ? const Color(0xFF2DD4BF) : context.primaryColor;
    const gold = Color(0xFFD97706);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0F292E), Color(0xFF162231)]
              : const [Color(0xFFECFDF5), Color(0xFFF0FDFA)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.50 : 0.36),
          width: 1.45,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrowHeader =
              constraints.maxWidth < 330 || textScale >= 1.25;
          final sideBySideButtons =
              constraints.maxWidth >= 460 && textScale < 1.2;

          final countChip = Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              color: gold.withValues(alpha: isDark ? 0.22 : 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: gold.withValues(alpha: 0.58),
                width: 1.15,
              ),
            ),
            child: Text(
              "${vm.gratitudeCount} حمداً",
              style: GoogleFonts.cairo(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.amberAccent : const Color(0xFFB45309),
              ),
            ),
          );

          final praiseBtn = ElevatedButton.icon(
            onPressed: () {
              HapticFeedback.lightImpact();
              vm.incrementGratitude();
            },
            icon: const Icon(Icons.favorite_rounded, size: 18),
            label: Text(
              "قل: الحمد لله 🤲",
              style: GoogleFonts.cairo(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.primaryColor,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          );

          final jarBtn = OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const HappinessJarScreen(),
              ),
            ),
            icon: const Icon(Icons.card_giftcard_rounded, size: 18, color: gold),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                "افتح برطمان السعادة 💛",
                style: GoogleFonts.cairo(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.amberAccent : const Color(0xFFB45309),
                ),
              ),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              side: BorderSide(
                color: gold.withValues(alpha: 0.72),
                width: 1.35,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          );

          return Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: isDark ? 0.2 : 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.volunteer_activism_rounded,
                      size: 22,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "واحة الشكر والامتنان",
                          style: GoogleFonts.cairo(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          "لَئِن شَكَرْتُمْ لَأَزِيدَنَّكُمْ",
                          style: GoogleFonts.amiri(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isNarrowHeader) ...[
                    const SizedBox(width: 8),
                    countChip,
                  ],
                ],
              ),
              if (isNarrowHeader) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: countChip,
                ),
              ],
              const SizedBox(height: 12),
              Text(
                "يا رب لك الحمد كما ينبغي لجلال وجهك وعظيم سلطانك",
                textAlign: TextAlign.center,
                style: GoogleFonts.amiri(
                  fontSize: 17.5,
                  fontWeight: FontWeight.bold,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.92)
                      : const Color(0xFF134E4A),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.26)
                      : Colors.white.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.34 : 0.28),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "نعمة نتذكرها الآن:",
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white60
                                  : Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "أشكرك يا ربي على $blessingOfDay",
                            style: GoogleFonts.cairo(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: "تغيير النعمة",
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        vm.cycleBlessing();
                      },
                      icon: Icon(Icons.refresh_rounded, color: accent),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (sideBySideButtons)
                Row(
                  children: [
                    Expanded(child: praiseBtn),
                    const SizedBox(width: 10),
                    Expanded(child: jarBtn),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    praiseBtn,
                    const SizedBox(height: 8),
                    jarBtn,
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSmartEventBanner(String event, bool isDark) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0E211E), Color(0xFF0A171C)]
              : const [Color(0xFFFFFDF8), Color(0xFFF8F0DB)],
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: gold.withValues(alpha: isDark ? 0.5 : 0.7),
          width: 1.3,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.stars_rounded,
            color: isDark ? goldLight : const Color(0xFFD97706),
            size: 19,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              event,
              textAlign: TextAlign.center,
              style: GoogleFonts.cairo(
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContextAwareSuggestion(
      BuildContext context, TasksViewModel vm, bool isDark) {
    final suggestion = vm.activeContextSuggestion;
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    final accent = isDark ? goldLight : context.primaryColor;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: gold.withValues(alpha: isDark ? 0.7 : 0.85),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: gold.withValues(alpha: isDark ? 0.16 : 0.24),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
        image: DecorationImage(
          image: ResizeImage(
            AssetImage(
              isDark
                  ? 'assets/images/worship_hero_dark.webp'
                  : 'assets/images/worship_hero_light.webp',
            ),
            width: 900,
          ),
          fit: BoxFit.cover,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => _handleSuggestionTap(context, vm, suggestion),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22.5),
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        const Color(0xFF041D16).withValues(alpha: 0.78),
                        const Color(0xFF041D16).withValues(alpha: 0.35),
                        Colors.transparent,
                      ]
                    : [
                        const Color(0xFFFFFDF7).withValues(alpha: 0.82),
                        const Color(0xFFFFFDF7).withValues(alpha: 0.42),
                        Colors.transparent,
                      ],
                stops: const [0.0, 0.55, 1.0],
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                final compact = constraints.maxWidth < 310 || textScale >= 1.25;

                final openBadge = Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(
                    color: isDark ? gold : context.primaryColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "افتح",
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color:
                              isDark ? const Color(0xFF041D16) : Colors.white,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 10,
                        color: isDark ? const Color(0xFF041D16) : Colors.white,
                      ),
                    ],
                  ),
                );

                final cycleButton = IconButton(
                  tooltip: "عرض اقتراح آخر",
                  visualDensity: VisualDensity.compact,
                  onPressed: vm.cycleContextSuggestion,
                  icon: Icon(
                    Icons.autorenew_rounded,
                    size: 19,
                    color: isDark ? goldLight : accent,
                  ),
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: gold.withValues(
                                      alpha: isDark ? 0.2 : 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: gold.withValues(
                                        alpha: isDark ? 0.5 : 0.65),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      suggestion.icon,
                                      size: 12,
                                      color: isDark
                                          ? goldLight
                                          : const Color(0xFF78350F),
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        "مقترح لك الآن • ${suggestion.categoryLabel}",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.cairo(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? goldLight
                                              : const Color(0xFF78350F),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  suggestion.title,
                                  maxLines: 1,
                                  style: GoogleFonts.cairo(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                suggestion.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.cairo(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.88)
                                      : const Color(0xFF334155),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!compact) ...[
                          const SizedBox(width: 8),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              cycleButton,
                              openBadge,
                            ],
                          ),
                        ],
                      ],
                    ),
                    if (compact) ...[
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          cycleButton,
                          const SizedBox(width: 6),
                          openBadge,
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _handleSuggestionTap(
    BuildContext context,
    TasksViewModel vm,
    ContextSuggestion suggestion,
  ) {
    switch (suggestion.action) {
      case ContextSuggestionAction.prayer:
        final prayerName = suggestion.prayerName ?? suggestion.title;
        final taskIndex = vm.tasks.indexWhere((t) =>
            t.name == prayerName ||
            t.name.contains(prayerName.replaceFirst('صلاة ', '')));
        final isCompleted =
            taskIndex != -1 ? vm.tasks[taskIndex].isCompleted : false;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PrayerDetailsScreen(
              prayerName: prayerName,
              prayerTime: suggestion.prayerTime,
              isCompleted: isCompleted,
              onToggleCompletion: () {
                if (taskIndex != -1) {
                  vm.toggleTask(taskIndex);
                }
              },
            ),
          ),
        );
      case ContextSuggestionAction.morningAthkar:
        _navigateToAthkar(context, vm, true);
      case ContextSuggestionAction.eveningAthkar:
        _navigateToAthkar(context, vm, false);
      case ContextSuggestionAction.sleepAthkar:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const AthkarDetailsScreen(
              title: kAthkarSleep,
              isMorning: false,
            ),
          ),
        ).then((_) async {
          if (!context.mounted) return;
          final athkarVM =
              Provider.of<AthkarViewModel>(context, listen: false);
          await athkarVM.loadDailyData();
          final idx = vm.tasks.indexWhere((t) => t.name == kAthkarSleep);
          if (idx != -1 && athkarVM.data.sleep.isComplete) {
            vm.toggleTask(idx, completionValue: true);
          }
        });
      case ContextSuggestionAction.qiyam:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const QiyamLaylScreen()),
        );
      case ContextSuggestionAction.surahKahf:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SurahKahfScreen()),
        );
      case ContextSuggestionAction.khatmah:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const KhatmahScreen()),
        );
      case ContextSuggestionAction.tasbeeh:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CustomTasbeehScreen()),
        );
      case ContextSuggestionAction.prophetPrayer:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ProphetPrayersScreen()),
        ).then((_) async {
          if (!context.mounted) return;
          final prefs = await SharedPreferences.getInstance();
          final count = prefs.getInt('prophet_prayer_counter') ?? 0;
          final idx = vm.tasks.indexWhere((t) => t.name == kProphetPrayer);
          if (idx != -1) {
            vm.toggleTask(idx, completionValue: count >= 100);
          }
        });
      case ContextSuggestionAction.happinessJar:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const HappinessJarScreen()),
        );
    }
  }

  void _navigateToAthkar(
      BuildContext context, TasksViewModel vm, bool isMorning) {
    final now = DateTime.now();
    final isActive = isMorning
        ? AthkarTimeHelper.isMorningWindow(now)
        : AthkarTimeHelper.isEveningWindow(now);

    if (isActive) {
      _openAthkarScreen(context, vm, isMorning);
    } else {
      AthkarTimeHelper.showInactiveTimeDialog(
        context: context,
        isMorning: isMorning,
        onProceedAnyway: () => _openAthkarScreen(context, vm, isMorning),
        onSwitchToActive: () => _openAthkarScreen(context, vm, !isMorning),
      );
    }
  }

  void _openAthkarScreen(
      BuildContext context, TasksViewModel vm, bool isMorning) {
    final title = isMorning ? kAthkarMorning : kAthkarEvening;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AthkarDetailsScreen(
          title: title,
          isMorning: isMorning,
        ),
      ),
    ).then((_) async {
      if (!context.mounted) return;
      final athkarVM = Provider.of<AthkarViewModel>(context, listen: false);
      await athkarVM.loadDailyData();
      final isComplete = isMorning
          ? athkarVM.data.morning.isComplete
          : athkarVM.data.evening.isComplete;
      final index = vm.tasks.indexWhere((t) => t.name == title);
      if (index != -1) {
        vm.toggleTask(index, completionValue: isComplete);
      }
    });
  }

  Widget _buildSectionHeaderRow({
    required String title,
    required IconData icon,
    required bool isDark,
    String? trailingText,
  }) {
    const gold = Color(0xFFD4AF37);
    const goldLight = Color(0xFFFDE68A);
    final accent = isDark ? goldLight : context.primaryColor;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: gold.withValues(alpha: isDark ? 0.16 : 0.14),
            border: Border.all(
              color: gold.withValues(alpha: 0.45),
            ),
          ),
          child: Icon(icon, size: 17, color: accent),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.cairo(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
        ),
        if (trailingText != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: gold.withValues(alpha: isDark ? 0.18 : 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: gold.withValues(alpha: isDark ? 0.45 : 0.55),
              ),
            ),
            child: Text(
              trailingText,
              style: GoogleFonts.ibmPlexMono(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? goldLight : const Color(0xFF78350F),
              ),
            ),
          ),
      ],
    );
  }

  void _handleTaskTap(
      BuildContext context, TasksViewModel vm, int index, dynamic task) {
    if (task.name == kPrayerFajr ||
        task.name == kPrayerDhuhr ||
        task.name == kPrayerAsr ||
        task.name == kPrayerMaghrib ||
        task.name == kPrayerIsha ||
        task.name.contains('الفجر') ||
        task.name.contains('الظهر') ||
        task.name.contains('العصر') ||
        task.name.contains('المغرب') ||
        task.name.contains('العشاء')) {
      DateTime? pTime;
      if (vm.prayerTimes != null) {
        if (task.name.contains(kPrayerFajr)) {
          pTime = vm.prayerTimes!.fajr;
        } else if (task.name.contains(kPrayerDhuhr)) {
          pTime = vm.prayerTimes!.dhuhr;
        } else if (task.name.contains(kPrayerAsr)) {
          pTime = vm.prayerTimes!.asr;
        } else if (task.name.contains(kPrayerMaghrib)) {
          pTime = vm.prayerTimes!.maghrib;
        } else if (task.name.contains(kPrayerIsha)) {
          pTime = vm.prayerTimes!.isha;
        }
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PrayerDetailsScreen(
            prayerName: task.name,
            prayerTime: pTime,
            isCompleted: task.isCompleted,
            onToggleCompletion: () => vm.toggleTask(index),
          ),
        ),
      );
    } else if (task.name == kQuranWird) {
      vm.toggleTask(index);
    } else if (task.name.contains(kAthkarLabel)) {
      final isMorning = task.name.contains(kAthkarMorning);
      final isSleep = task.name.contains(kAthkarSleep);
      final title = isSleep
          ? kAthkarSleep
          : (isMorning ? kAthkarMorning : kAthkarEvening);

      final now = DateTime.now();
      final isActive = isSleep ||
          (isMorning
              ? AthkarTimeHelper.isMorningWindow(now)
              : AthkarTimeHelper.isEveningWindow(now));

      if (isActive) {
        _openAthkarDetailsAndSync(context, vm, title, isMorning, isSleep);
      } else {
        AthkarTimeHelper.showInactiveTimeDialog(
          context: context,
          isMorning: isMorning,
          onProceedAnyway: () => _openAthkarDetailsAndSync(
              context, vm, title, isMorning, isSleep),
          onSwitchToActive: () => _openAthkarDetailsAndSync(context, vm,
              isMorning ? kAthkarEvening : kAthkarMorning, !isMorning, false),
        );
      }
    } else if (task.name.contains(kProphetPrayer)) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ProphetPrayersScreen()),
      ).then((_) async {
        final prefs = await SharedPreferences.getInstance();
        final count = prefs.getInt('prophet_prayer_counter') ?? 0;
        vm.updateProphetPrayerCount(count);
      });
    } else if (task.name == kCustomWird) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CustomTasbeehScreen()),
      );
    } else if (task.name.contains(kPrayerQiyam) || task.name.contains('قيام')) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const QiyamLaylScreen()),
      );
    } else {
      vm.toggleTask(index);
    }
  }

  void _openAthkarDetailsAndSync(BuildContext context, TasksViewModel vm,
      String title, bool isMorning, bool isSleep) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AthkarDetailsScreen(title: title, isMorning: isMorning),
      ),
    ).then((_) async {
      if (!context.mounted) return;
      final athkarVM = Provider.of<AthkarViewModel>(context, listen: false);
      await athkarVM.loadDailyData();

      bool isComplete = false;
      if (isSleep) {
        isComplete = athkarVM.data.sleep.isComplete;
      } else if (isMorning) {
        isComplete = athkarVM.data.morning.isComplete;
      } else {
        isComplete = athkarVM.data.evening.isComplete;
      }

      final taskIndex = vm.tasks.indexWhere((t) => t.name == title);
      if (taskIndex != -1) {
        vm.toggleTask(taskIndex, completionValue: isComplete);
      }
    });
  }
}

class _KeepAliveTabPage extends StatefulWidget {
  final Widget child;
  const _KeepAliveTabPage({super.key, required this.child});

  @override
  State<_KeepAliveTabPage> createState() => _KeepAliveTabPageState();
}

class _KeepAliveTabPageState extends State<_KeepAliveTabPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _MainTabScrollPhysics extends PageScrollPhysics {
  const _MainTabScrollPhysics({super.parent});

  @override
  _MainTabScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _MainTabScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  SpringDescription get spring => SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 380.0,
        ratio: 1.0,
      );

  @override
  double get minFlingVelocity => 95.0;
}

class _WorshipArchLatticePainter extends CustomPainter {
  final Color color;
  static Size? _cachedSize;
  static Path? _cachedPath;

  const _WorshipArchLatticePainter({required this.color});

  static Path _getLatticePath(Size size) {
    if (_cachedSize == size && _cachedPath != null) {
      return _cachedPath!;
    }
    final path = Path();
    const step = 28.0;
    for (double x = 0; x <= size.width + step; x += step) {
      for (double y = 0; y <= size.height + step; y += step) {
        path
          ..moveTo(x, y - 9)
          ..lineTo(x + 9, y)
          ..lineTo(x, y + 9)
          ..lineTo(x - 9, y)
          ..close();
      }
    }
    _cachedSize = size;
    _cachedPath = path;
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(_getLatticePath(size), paint);
  }

  @override
  bool shouldRepaint(covariant _WorshipArchLatticePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _EssentialPermissionsBottomSheet extends StatefulWidget {
  final bool initialNotifGranted;
  final bool initialLocationGranted;
  final bool initialExactAlarmGranted;
  final bool initialBatteryGranted;
  final bool initialOverlayGranted;
  final Future<void> Function(bool locGranted, bool notifGranted)
      onPermissionsUpdated;

  const _EssentialPermissionsBottomSheet({
    required this.initialNotifGranted,
    required this.initialLocationGranted,
    required this.initialExactAlarmGranted,
    required this.initialBatteryGranted,
    required this.initialOverlayGranted,
    required this.onPermissionsUpdated,
  });

  @override
  State<_EssentialPermissionsBottomSheet> createState() =>
      _EssentialPermissionsBottomSheetState();
}

class _EssentialPermissionsBottomSheetState
    extends State<_EssentialPermissionsBottomSheet>
    with WidgetsBindingObserver {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  late bool _notifGranted = widget.initialNotifGranted;
  late bool _locGranted = widget.initialLocationGranted;
  late bool _exactAlarmGranted = widget.initialExactAlarmGranted;
  late bool _batteryGranted = widget.initialBatteryGranted;
  late bool _overlayGranted = widget.initialOverlayGranted;
  bool _isBusy = false;

  bool get _allGranted =>
      _notifGranted &&
      _locGranted &&
      _exactAlarmGranted &&
      _batteryGranted &&
      _overlayGranted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_refreshStatuses());
    }
  }

  Future<void> _refreshStatuses() async {
    try {
      final statuses = await Future.wait<PermissionStatus>([
        Permission.notification.status,
        Permission.locationWhenInUse.status,
        if (Platform.isAndroid) Permission.scheduleExactAlarm.status,
        if (Platform.isAndroid) Permission.ignoreBatteryOptimizations.status,
        if (Platform.isAndroid) Permission.systemAlertWindow.status,
      ]);
      if (!mounted) return;
      setState(() {
        _notifGranted = statuses[0].isGranted;
        _locGranted = statuses[1].isGranted;
        if (Platform.isAndroid) {
          _exactAlarmGranted = statuses[2].isGranted;
          _batteryGranted = statuses[3].isGranted;
          _overlayGranted = statuses[4].isGranted;
        }
      });
      await widget.onPermissionsUpdated(_locGranted, _notifGranted);
      if (mounted && _allGranted) {
        Navigator.of(context).pop();
      }
    } catch (_) {}
  }

  Future<void> _requestSingle(Permission permission) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      if (permission == Permission.ignoreBatteryOptimizations) {
        final st = await permission.request();
        if (!st.isGranted) {
          await openAppSettings();
        }
      } else {
        await permission.request();
      }
      await _refreshStatuses();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _requestAllMissing() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      if (!_notifGranted) {
        _notifGranted = (await Permission.notification.request()).isGranted;
      }
      if (!_locGranted) {
        _locGranted =
            (await Permission.locationWhenInUse.request()).isGranted;
      }
      if (Platform.isAndroid) {
        if (!_exactAlarmGranted) {
          _exactAlarmGranted =
              (await Permission.scheduleExactAlarm.request()).isGranted;
        }
        if (!_batteryGranted) {
          _batteryGranted =
              (await Permission.ignoreBatteryOptimizations.request()).isGranted;
        }
        if (!_overlayGranted) {
          _overlayGranted =
              (await Permission.systemAlertWindow.request()).isGranted;
        }
      }
      await widget.onPermissionsUpdated(_locGranted, _notifGranted);
      if (mounted) {
        setState(() {});
        if (_allGranted) {
          Navigator.of(context).pop();
        }
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0A241D) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? Colors.white70 : const Color(0xFF475569);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: _gold.withValues(alpha: isDark ? 0.5 : 0.65),
              width: 1.3,
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _gold.withValues(alpha: 0.16),
                            border:
                                Border.all(color: _gold.withValues(alpha: 0.7)),
                          ),
                          child: Icon(
                            Icons.verified_user_rounded,
                            size: 28,
                            color: isDark
                                ? _goldLight
                                : const Color(0xFFB45309),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'تفعيل صلاحيات التطبيق',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.cairo(
                          fontSize: 17.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? _goldLight : const Color(0xFF0F3D3E),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'فعّل الصلاحيات التالية ليعمل الأذان والمواقيت والأيقونة العائمة بأفضل دقة',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          color: textMuted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildSectionLabel(
                        'الصلاحيات الأساسية',
                        isDark ? _goldLight : const Color(0xFF0F3D3E),
                      ),
                      const SizedBox(height: 7),
                      _buildPermRow(
                        icon: Icons.notifications_active_rounded,
                        title: 'الإشعارات والتنبيهات',
                        subtitle: 'لتنبيهات الأذان والأذكار والختمة',
                        badgeText: 'أساسي',
                        granted: _notifGranted,
                        isDark: isDark,
                        textPrimary: textPrimary,
                        textMuted: textMuted,
                        onTap: () => _requestSingle(Permission.notification),
                      ),
                      const SizedBox(height: 8),
                      _buildPermRow(
                        icon: Icons.location_on_rounded,
                        title: 'الموقع الجغرافي',
                        subtitle: 'لحساب مواقيت الصلاة واتجاه القبلة',
                        badgeText: 'أساسي',
                        granted: _locGranted,
                        isDark: isDark,
                        textPrimary: textPrimary,
                        textMuted: textMuted,
                        onTap: () =>
                            _requestSingle(Permission.locationWhenInUse),
                      ),
                      if (Platform.isAndroid) ...[
                        const SizedBox(height: 14),
                        _buildSectionLabel(
                          'صلاحيات الدقة والاستقرار',
                          isDark ? _goldLight : const Color(0xFF0F3D3E),
                        ),
                        const SizedBox(height: 7),
                        _buildPermRow(
                          icon: Icons.alarm_on_rounded,
                          title: 'المنبه الدقيق',
                          subtitle: 'لانطلاق الأذان في الثانية المحددة',
                          badgeText: 'مطلوب',
                          granted: _exactAlarmGranted,
                          isDark: isDark,
                          textPrimary: textPrimary,
                          textMuted: textMuted,
                          onTap: () =>
                              _requestSingle(Permission.scheduleExactAlarm),
                        ),
                        const SizedBox(height: 8),
                        _buildPermRow(
                          icon: Icons.battery_saver_rounded,
                          title: 'إلغاء قيود البطارية',
                          subtitle: 'لمنع النظام من إيقاف الأذان بالخلفية',
                          badgeText: 'مطلوب',
                          granted: _batteryGranted,
                          isDark: isDark,
                          textPrimary: textPrimary,
                          textMuted: textMuted,
                          onTap: () => _requestSingle(
                            Permission.ignoreBatteryOptimizations,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildPermRow(
                          icon: Icons.layers_rounded,
                          title: 'الظهور فوق التطبيقات',
                          subtitle: 'لإظهار الأيقونة العائمة وشاشة الأذان',
                          badgeText: 'مطلوب',
                          granted: _overlayGranted,
                          isDark: isDark,
                          textPrimary: textPrimary,
                          textMuted: textMuted,
                          onTap: () =>
                              _requestSingle(Permission.systemAlertWindow),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_goldLight, _gold],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: const Color(0xFF041D16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _isBusy ? null : _requestAllMissing,
                    icon: _isBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Color(0xFF041D16),
                            ),
                          )
                        : const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 20,
                          ),
                    label: Text(
                      'تفعيل الصلاحيات الآن',
                      style: GoogleFonts.cairo(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
                child: Text(
                  'لاحقاً',
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    color: textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        text,
        style: GoogleFonts.cairo(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildPermRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required String badgeText,
    required bool granted,
    required bool isDark,
    required Color textPrimary,
    required Color textMuted,
    required VoidCallback onTap,
  }) {
    final badgeColor =
        granted ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: granted || _isBusy ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9.5),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: granted
                ? const Color(0xFF10B981).withValues(alpha: 0.5)
                : _gold.withValues(alpha: 0.42),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 19, color: badgeColor),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.cairo(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.cairo(fontSize: 10.5, color: textMuted),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 3),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: badgeColor.withValues(alpha: 0.55)),
              ),
              child: Text(
                granted ? 'مفعّل ✓' : badgeText,
                style: GoogleFonts.cairo(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: badgeColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
