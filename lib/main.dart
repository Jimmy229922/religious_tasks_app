import 'dart:async';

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
import 'shared/services/updates/update_view_model.dart';
import 'shared/services/seasonal/seasonal_campaign_service.dart';
import 'package:religious_tasks_app/features/quran/data/qcf_mushaf_repository.dart';
import 'package:religious_tasks_app/features/quran/services/khatmah_planner_service.dart';

Future<void> _triggerBubbleAndAck(String mode) async {
  WidgetsFlutterBinding.ensureInitialized();
  final shown = await AppNotificationService.showAthkarBubbleOverlay(mode);
  if (shown) {
    try {
      await const MethodChannel('religious_tasks_app/athkar_bubble_trigger')
          .invokeMethod<void>('notifyBubbleShown');
    } catch (_) {}
  }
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
  StreamSubscription<dynamic>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadInitialMode();
    try {
      _sub = FlutterOverlayWindow.overlayListener.listen((data) {
        if (mounted && data is String) {
          setState(() {
            if (data == 'RADIO_MODE' ||
                data == 'ATHKAR_MORNING' ||
                data == 'ATHKAR_EVENING' ||
                data == 'SURAH_MULK') {
              _mode = data;
            } else {
              _mode = 'DHIKR';
              _dhikrText = data;
            }
          });
        }
      });
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadInitialMode(overrideExisting: true);
    }
  }

  Future<void> _loadInitialMode({bool overrideExisting = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final saved = prefs.getString('active_overlay_mode_v1');
      if (mounted && saved != null && (overrideExisting || _mode == null)) {
        if (_mode != saved) {
          setState(() => _mode = saved);
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    if (mode == 'RADIO_MODE') {
      return const RadioOverlay();
    }
    if (mode == 'ATHKAR_MORNING' ||
        mode == 'ATHKAR_EVENING' ||
        mode == 'SURAH_MULK') {
      return AthkarBubbleOverlay(initialMode: mode!);
    }
    return DhikrOverlay(initialText: _dhikrText);
  }
}

void main() async {
  debugPrint("🟢 Application Main Function Started");
  WidgetsFlutterBinding.ensureInitialized();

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

  final onboardingCompleted = StorageService.isInitialized &&
      (StorageService.instance.prefs.getBool('onboarding_completed') ?? false);

  WidgetsBinding.instance.addPostFrameCallback((_) {
    SeasonalCampaignService.beginSupabaseInit();
    GlobalChallengeService.beginSupabaseInit();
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
        DhikrGardenService.instance.initLocal();
        DhikrGardenService.instance.bindAuthListener();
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
