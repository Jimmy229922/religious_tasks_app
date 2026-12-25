import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import 'app/religious_app.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';
import 'package:religious_tasks_app/shared/services/notifications/fcm_push_service.dart';
import 'core/services/app_navigation_config_service.dart';
import 'core/services/home_announcement_service.dart';
import 'core/services/backup_service.dart';
import 'core/services/global_challenge_service.dart';
import 'core/services/storage_service.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/theme_provider.dart';
import 'features/athkar/providers/athkar_view_model.dart';
import 'features/garden/providers/dhikr_garden_view_model.dart';
import 'features/garden/services/dhikr_garden_service.dart';
import 'features/tasbeeh/providers/tasbeeh_view_model.dart';
import 'features/tasks/providers/tasks_view_model.dart';
import 'features/radio/providers/radio_view_model.dart';
import 'features/community/providers/community_view_model.dart';
import 'features/notifications_center/providers/notifications_center_view_model.dart';
import 'shared/widgets/athkar_bubble_overlay.dart';
import 'shared/widgets/dhikr_overlay.dart';
import 'shared/widgets/radio_overlay.dart';
import 'shared/services/audio/radio_service.dart';
import 'shared/services/telemetry/app_error_reporter.dart';
import 'shared/services/updates/app_update_service.dart';
import 'shared/services/notifications/salawat_audio_service.dart';
import 'shared/services/updates/update_view_model.dart';
import 'shared/services/seasonal/seasonal_campaign_service.dart';
import 'features/community/services/referral_verification_service.dart';
import 'package:religious_tasks_app/features/quran/data/qcf_mushaf_repository.dart';
import 'package:religious_tasks_app/features/quran/services/khatmah_planner_service.dart';

Future<void> _triggerBubbleAndAck(String mode) async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppNotificationService.showAthkarBubbleFromBackground(mode);
  try {
    await const MethodChannel('religious_tasks_app/athkar_bubble_trigger')
        .invokeMethod<void>('notifyBubbleShown');
  } catch (_) {}
}

@pragma("vm:entry-point")
Future<void> triggerAthkarBubbleMorning() =>
    _triggerBubbleAndAck('ATHKAR_MORNING');

@pragma("vm:entry-point")
Future<void> triggerAthkarBubbleEvening() =>
    _triggerBubbleAndAck('ATHKAR_EVENING');

@pragma("vm:entry-point")
Future<void> triggerSurahMulkBubble() => _triggerBubbleAndAck('SURAH_MULK');

@pragma("vm:entry-point")
Future<void> triggerFloatingDhikrOverlay() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppNotificationService.showFloatingDhikrFromBackground(
    fromScheduledTrigger: true,
  );
  try {
    await const MethodChannel('religious_tasks_app/athkar_bubble_trigger')
        .invokeMethod<void>('notifyBubbleShown');
  } catch (_) {}
}

@pragma("vm:entry-point")
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: _OverlayRoot(),
    ),
  );
}

class _OverlayRoot extends StatefulWidget {
  const _OverlayRoot();

  @override
  State<_OverlayRoot> createState() => _OverlayRootState();
}

class _OverlayRootState extends State<_OverlayRoot>
    with WidgetsBindingObserver {
  String? _mode;
  String? _dhikrText;
  int _activeSeq = 0;
  bool _isLoaded = false;
  bool _isDismissed = false;
  StreamSubscription<dynamic>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadInitialMode();
    try {
      _sub = FlutterOverlayWindow.overlayListener.listen(_handleOverlayData);
    } catch (_) {}
  }

  void _handleOverlayData(dynamic data) {
    if (!mounted || data is! String) return;
    final raw = data.trim();
    if (raw.isEmpty) return;

    if (raw == 'RADIO_MODE') {
      setState(() {
        _mode = 'RADIO_MODE';
        _dhikrText = null;
        _isDismissed = false;
        _isLoaded = true;
      });
      return;
    }

    if (raw.startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final mode = decoded['mode']?.toString().trim() ?? 'DHIKR';
          final text = decoded['text']?.toString().trim() ?? '';
          final seqRaw = decoded['seq'];
          final seq = seqRaw is num ? seqRaw.toInt() : _activeSeq + 1;
          if (mode == 'ATHKAR_MORNING' ||
              mode == 'ATHKAR_EVENING' ||
              mode == 'SURAH_MULK') {
            setState(() {
              _mode = mode;
              _dhikrText = null;
              _activeSeq = seq;
              _isDismissed = false;
              _isLoaded = true;
            });
            return;
          }
          if (mode == 'DHIKR' && text.isNotEmpty) {
            if (_isDismissed || seq >= _activeSeq || text != _dhikrText) {
              setState(() {
                _mode = 'DHIKR';
                _dhikrText = text;
                _activeSeq = seq;
                _isDismissed = false;
                _isLoaded = true;
              });
            }
            return;
          }
        }
      } catch (_) {}
    }

    if (raw == 'ATHKAR_MORNING' ||
        raw == 'ATHKAR_EVENING' ||
        raw == 'SURAH_MULK') {
      setState(() {
        _mode = raw;
        _dhikrText = null;
        _activeSeq++;
        _isDismissed = false;
        _isLoaded = true;
      });
      return;
    }

    setState(() {
      _mode = 'DHIKR';
      _dhikrText = raw;
      _activeSeq++;
      _isDismissed = false;
      _isLoaded = true;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadInitialMode(fromResume: true));
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_mode == 'DHIKR' && mounted) {
        setState(() {
          _isDismissed = true;
          _dhikrText = null;
        });
      }
    }
  }

  Future<void> _loadInitialMode({bool fromResume = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final savedMode = prefs.getString('active_overlay_mode_v1');
      final savedDhikr = prefs.getString('active_overlay_dhikr_text_v1')?.trim();
      final savedSeq = prefs.getInt('active_overlay_seq_v1') ?? 0;
      if (!mounted) return;

      if (savedMode == 'RADIO_MODE') {
        setState(() {
          _mode = 'RADIO_MODE';
          _dhikrText = null;
          _isDismissed = false;
          _isLoaded = true;
        });
        return;
      }

      if (savedMode == 'ATHKAR_MORNING' ||
          savedMode == 'ATHKAR_EVENING' ||
          savedMode == 'SURAH_MULK') {
        final shouldShow = !fromResume ||
            _isDismissed ||
            savedSeq != _activeSeq ||
            savedMode != _mode;
        if (shouldShow) {
          setState(() {
            _mode = savedMode;
            _dhikrText = null;
            _activeSeq = savedSeq > 0 ? savedSeq : (_activeSeq + 1);
            _isDismissed = false;
            _isLoaded = true;
          });
          return;
        }
      }

      if (savedMode == 'DHIKR' &&
          savedDhikr != null &&
          savedDhikr.isNotEmpty) {
        final shouldShow = !fromResume ||
            _isDismissed ||
            savedSeq != _activeSeq ||
            savedDhikr != _dhikrText;
        if (shouldShow) {
          setState(() {
            _mode = 'DHIKR';
            _dhikrText = savedDhikr;
            _activeSeq = savedSeq > 0 ? savedSeq : (_activeSeq + 1);
            _isDismissed = false;
            _isLoaded = true;
          });
          return;
        }
      }

      if (!_isLoaded) {
        setState(() {
          _isLoaded = true;
        });
      }
    } catch (_) {
      if (mounted && !_isLoaded) {
        setState(() => _isLoaded = true);
      }
    }
  }

  void _handleOverlayDismissed() {
    if (!mounted) return;
    setState(() {
      _isDismissed = true;
      _dhikrText = null;
      _mode = null;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isLoaded || _isDismissed) {
      return const SizedBox.shrink();
    }
    if (_mode == 'RADIO_MODE') {
      return const RadioOverlay();
    }
    if (_mode == 'ATHKAR_MORNING' ||
        _mode == 'ATHKAR_EVENING' ||
        _mode == 'SURAH_MULK') {
      return AthkarBubbleOverlay(
        key: ValueKey('bubble_${_activeSeq}_$_mode'),
        initialMode: _mode!,
      );
    }
    final text = _dhikrText?.trim() ?? '';
    if (text.isEmpty) {
      return const SizedBox.shrink();
    }
    return DhikrOverlay(
      key: ValueKey('dhikr_${_activeSeq}_$text'),
      initialText: text,
      onDismissRequested: _handleOverlayDismissed,
    );
  }
}

void main() async {
  debugPrint("🟢 Application Main Function Started");
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    AppErrorReporter.instance.recordFlutterError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    AppErrorReporter.instance.recordAsyncError(
      error,
      stack,
      source: 'PlatformDispatcher',
    );
    return true;
  };

  await Future.wait<void>([
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
    initializeDateFormatting('ar', null),
    () async {
      try {
        await StorageService.init();
      } catch (e) {
        debugPrint("StorageService init failed: $e");
      }
    }(),
  ]);

  HijriCalendar.setLocal('ar');
  AppNavigationConfigService.instance.initLocal();
  HomeAnnouncementService.instance.initLocal();
  SalawatAudioService.instance.initLocal();

  final onboardingCompleted = StorageService.isInitialized &&
      (StorageService.instance.prefs.getBool('onboarding_completed') ?? false);

  WidgetsBinding.instance.addPostFrameCallback((_) {
    SeasonalCampaignService.beginSupabaseInit();
    GlobalChallengeService.beginSupabaseInit();
    AppUpdateService.beginSupabaseInit();
    unawaited(_initDeferredServices(onboardingCompleted: onboardingCompleted));
  });

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AthkarViewModel()),
        ChangeNotifierProvider(create: (_) => TasksViewModel()),
        ChangeNotifierProvider(create: (_) => TasbeehViewModel()),
        ChangeNotifierProvider(create: (_) => RadioViewModel()),
        ChangeNotifierProvider(create: (_) => CommunityViewModel()),
        ChangeNotifierProvider(create: (_) => DhikrGardenViewModel()),
        ChangeNotifierProvider(create: (_) => NotificationsCenterViewModel()),
        ChangeNotifierProvider(create: (_) => UpdateViewModel()),
      ],
      child: ReligiousApp(
        initialOnboardingCompleted: onboardingCompleted,
      ),
    ),
  );
}

Future<void> _initDeferredServices({required bool onboardingCompleted}) async {
  await Future.wait<void>([
    () async {
      try {
        await Supabase.initialize(
          url: kSupabaseUrl,
          publishableKey: kSupabasePublishableKey,
          realtimeClientOptions: const RealtimeClientOptions(
            eventsPerSecond: 2,
          ),
        );
      } catch (e) {
        debugPrint("Supabase init failed: $e");
      } finally {
        SeasonalCampaignService.completeSupabaseInit();
        GlobalChallengeService.completeSupabaseInit();
        AppUpdateService.completeSupabaseInit();
        AppNavigationConfigService.instance.subscribeRealtime();
        unawaited(AppNavigationConfigService.instance.refreshFromCloud(force: true));
        HomeAnnouncementService.instance.subscribeRealtime();
        unawaited(HomeAnnouncementService.instance.refreshFromCloud(force: true));
        SalawatAudioService.instance.subscribeRealtime();
        unawaited(SalawatAudioService.instance.refreshCatalog());
        DhikrGardenService.instance.initLocal();
        DhikrGardenService.instance.bindAuthListener();
        GlobalChallengeService().initLocal();
        BackupService.bindAuthListener();
        unawaited(ReferralVerificationService.instance.captureInstallReferrer());
      }
    }(),
    () async {
      try {
        await AndroidAlarmManager.initialize();
      } catch (e) {
        debugPrint("AlarmManager init failed: $e");
      }
    }(),
    () async {
      try {
        await RadioService.ensureBackgroundConfigured();
      } catch (e) {
        debugPrint("Radio background config failed: $e");
      }
    }(),
  ]);

  Future<void>.delayed(const Duration(seconds: 2), () {
    unawaited(FcmPushService.instance.initialize());
  });
  Future<void>.delayed(const Duration(seconds: 5), () {
    unawaited(AppErrorReporter.instance.initializeAndFlush());
  });

  if (onboardingCompleted) {
    Future<void>.delayed(const Duration(seconds: 3), () {
      _prefetchInitialMushafPages().catchError((_) {});
    });
    Future<void>.delayed(const Duration(seconds: 4), () {
      AppNotificationService().init().catchError((e) {
        debugPrint("Notification init failed: $e");
      });
    });
  }
}

Future<void> _prefetchInitialMushafPages() async {
  if (!StorageService.isInitialized) return;
  final prefs = StorageService.instance.prefs;
  final pages = <int>{};

  void addValidPage(int? page) {
    if (page != null && page >= 1 && page <= 604) {
      pages.add(page);
    }
  }

  final lastReadPage = prefs.getInt('last_read_page_number');
  if (lastReadPage != null && lastReadPage >= 1 && lastReadPage <= 604) {
    addValidPage(lastReadPage);
    addValidPage(lastReadPage + 1);
    addValidPage(lastReadPage + 2);
  }

  addValidPage(prefs.getInt('quran_page_bookmark_number'));
  addValidPage(prefs.getInt('quran_global_bookmark_page'));

  try {
    final khatmahPos = await KhatmahPlannerService.loadKhatmahPosition();
    addValidPage(khatmahPos.lastReadPage);
    addValidPage(khatmahPos.savedPage);
  } catch (_) {}

  if (DateTime.now().weekday == DateTime.friday) {
    addValidPage(293);
    addValidPage(294);
  }

  addValidPage(1);
  addValidPage(2);

  final targetPages = pages.take(6).toList(growable: false);
  if (targetPages.isNotEmpty) {
    QcfMushafRepository.prefetchPages(targetPages);
  }
}
