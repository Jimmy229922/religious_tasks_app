import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:adhan/adhan.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/constants/strings.dart';
import '../../../features/community/services/community_service.dart';
import '../../../features/happiness_jar/data/happiness_jar_data.dart';
import '../../../features/quran/services/khatmah_planner_service.dart';
import '../audio/radio_service.dart';
import 'notification_preferences.dart';
import 'notification_preferences_service.dart';
import 'dhikr_background_refresher.dart';
import 'fcm_push_service.dart';
import '../telemetry/app_error_reporter.dart';

class AppNotificationService {
  static final AppNotificationService _instance =
      AppNotificationService._internal();

  factory AppNotificationService() => _instance;

  AppNotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final NotificationPreferencesService _preferencesService =
      NotificationPreferencesService();
  static const MethodChannel _nativeAdhanChannel =
      MethodChannel('religious_tasks_app/native_adhan');

  bool _isInitialized = false;
  Future<void>? _initFuture;
  DateTime? _lastPrayerScheduleAt;

  Future<void> stopAdhanAudio() async {
    try {
      await _nativeAdhanChannel.invokeMethod<void>('stopPlayback');
    } catch (e) {
      debugPrint("Error stopping adhan audio: $e");
    }
  }

  Future<void> snoozePrayerReminder(String prayerName) async {
    await _ensureInitialized();
    final scheduledTime = tz.TZDateTime.now(tz.local).add(
      const Duration(minutes: 10),
    );
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        prayerChannelId,
        AppStrings.notificationPrayerChannelName,
        channelDescription: AppStrings.notificationPrayerChannelDesc,
        importance: Importance.max,
        priority: Priority.max,
        playSound: false,
      ),
    );
    await _safeZonedSchedule(
      9999,
      'تذكير بالصلاة',
      'حان وقت صلاة $prayerName',
      scheduledTime,
      details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  static const String prayerChannelId = 'prayer_reminders';
  static const String prayerReminderSound = 'prayer_reminder';
  static const String adhanChannelId = 'adhan_notifications';
  static const String dhikrChannelId = 'athkar_reminders_v3';
  static const String dhikrSound = 'dhikr_chime';
  static const String salawatChannelId = 'salawat_notifications_v2';
  static const String salawatSound = 'salawat_sound';
  static const String happinessJarChannelId = 'happiness_jar_daily_v1';
  static const String khatmahChannelId = 'khatmah_daily_v1';
  static const String communityChannelId = 'community_approved_v2';
  static const String communityBannerChannelId = 'community_approved_banner_v1';
  static const String athkarWakeChannelId = 'athkar_wake_v1';
  static const String communitySound = 'community_approved';
  static const String notificationChannelVersionKey =
      'notification_channels_v21';
  static const String _legacyAthkarCleanupKey =
      'athkar_floating_system_bar_cleanup_v2';
  static const String _lastRecurringSyncMsKey =
      'last_recurring_schedule_sync_ms_v1';
  static const Duration _recurringSyncCooldown = Duration(hours: 6);
  static const int communityApprovalAlarmId = 5002;
  static const int _morningBubbleAlarmId = 7101;
  static const int _eveningBubbleAlarmId = 7102;

  static const int _dhikrNotificationStartId = 4000;
  static const int _salawatNotificationStartId = 6000;
  static const int _happinessJarNotificationStartId = 7000;
  static const int _happinessJarDaysAhead = 14;
  static const int _khatmahReminderStartId = 8000;
  static const int _khatmahDaysAhead = 14;
  static const int _morningAthkarNotificationId = 3001;
  static const int _eveningAthkarNotificationId = 3002;
  static const int _dhikrAlarmId = 5000;
  static const String dhikrCycleStartTimeKey = 'dhikr_cycle_start_time';
  static const String salawatCycleStartTimeKey = 'salawat_cycle_start_time';
  static const String customDhikrKey = 'user_custom_dhikrs_v1';
  static const String _dhikrShuffleQueueKey = 'dhikr_shuffle_queue_v1';
  static const String _dhikrLastPickedKey = 'dhikr_last_picked_v1';

  static const List<String> _dhikrPhrases = [
    'سُبْحَانَ اللَّهِ',
    'الْحَمْدُ لِلَّهِ',
    'اللَّهُ أَكْبَرُ',
    'لَا إِلَٰهَ إِلَّا اللَّهُ',
    'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
    'سُبْحَانَ اللَّهِ الْعَظِيمِ',
    'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ',
    'أَسْتَغْفِرُ اللَّهَ',
    'أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ',
    'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ',
    'لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ',
    'سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَٰهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ',
    'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ',
    'لَا إِلَٰهَ إِلَّا أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ',
    'حَسْبِيَ اللَّهُ لَا إِلَهَ إِلَّا هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ',
    'اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي',
    'رَضِيتُ بِاللَّهِ رَبًّا وَبِالْإِسْلَامِ دِينًا وَبِمُحَمَّدٍ نَبِيًّا',
    'يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ أَصْلِحْ لِي شَأْنِي كُلَّهُ',
    'اللَّهُمَّ بَارِكْ لِي فِي وَقْتِي وَعَمَلِي وَرِزْقِي',
    'رَبِّ اغْفِرْ لِي وَلِوَالِدَيَّ وَلِلْمُؤْمِنِينَ وَالْمُؤْمِنَاتِ',
    'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْهُدَى وَالتُّقَى وَالْعَفَافَ وَالْغِنَى',
    'الْحَمْدُ لِلَّهِ عَلَى كُلِّ حَالٍ وَنَعُوذُ بِاللَّهِ مِنْ حَالِ أَهْلِ النَّارِ',
    'اللَّهُمَّ ارْزُقْنِي حُبَّكَ وَحُبَّ مَنْ يَنْفَعُنِي حُبُّهُ عِنْدَكَ',
    'اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ وَشُكْرِكَ وَحُسْنِ عِبَادَتِكَ',
    'سُبْحَانَ اللَّهِ عَدَدَ مَا خَلَقَ، سُبْحَانَ اللَّهِ مِلْءَ مَا خَلَقَ',
    'اللَّهُمَّ اجْعَلْنَا مِنَ الذَّاكِرِينَ اللَّهَ كَثِيرًا وَالذَّاكِرَاتِ',
    'اللَّهُمَّ آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ',
    'رَبَّنَا لَا تُزِغْ قُلُوبَنَا بَعْدَ إِذْ هَدَيْتَنَا وَهَبْ لَنَا مِنْ لَدُنْكَ رَحْمَةً',
    'رَبِّ اشْرَحْ لِي صَدْرِي وَيَسِّرْ لِي أَمْرِي',
    'اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْهَمِّ وَالْحَزَنِ وَالْعَجْزِ وَالْكَسَلِ',
    'اللَّهُمَّ اغْفِرْ لِي ذَنْبِي كُلَّهُ، دِقَّهُ وَجِلَّهُ، أَوَّلَهُ وَآخِرَهُ',
    'اللَّهُمَّ اهْدِنِي وَسَدِّدْنِي وَثَبِّتْ قَلْبِي عَلَى دِينِكَ',
    'أَسْتَغْفِرُ اللَّهَ الَّذِي لَا إِلَهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ وَأَتُوبُ إِلَيْهِ',
    'سُبْحَانَ اللَّهِ وبِحَمْدِهِ عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ',
    'اللَّهُمَّ اجْعَلِ الْقُرْآنَ رَبِيعَ قُلُوبِنَا وَنُورَ صُدُورِنَا',
    'رَبِّ أَوْزِعْنِي أَنْ أَشْكُرَ نِعْمَتَكَ الَّتِي أَنْعَمْتَ عَلَيَّ وَعَلَى وَالِدَيَّ',
    'اللَّهُمَّ اكْفِنِي بِحَلَالِكَ عَنْ حَرَامِكَ، وَأَغْنِنِي بِفَضْلِكَ عَمَّنْ سِوَاكَ',
    'اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا، وَرِزْقًا طَيِّبًا، وَعَمَلًا مُتَقَبَّلًا',
    'يَا مُقَلِّبَ الْقُلُوبِ ثَبِّتْ قَلْبِي عَلَى دِينِكَ',
    'رَبَّنَا تَقَبَّلْ مِنَّا إِنَّكَ أَنْتَ السَّمِيعُ الْعَلِيمُ',
    'سُبْحَانَ رَبِّكَ رَبِّ الْعِزَّةِ عَمَّا يَصِفُونَ، وَسَلَامٌ عَلَى الْمُرْسَلِينَ',
    'اللَّهُمَّ أَلْهِمْنِي رُشْدِي وَأَعِذْنِي مِنْ شَرِّ نَفْسِي',
    'اللَّهُمَّ اجْعَلْ خَيْرَ أَيَّامِي يَوْمَ أَلْقَاكَ',
    'اللَّهُمَّ ارزُقْنَا حُسْنَ الْخَاتِمَةِ وَطِيبَ الْأَثَرِ',
    'الْحَمْدُ لِلَّهِ حَمْدًا كَثِيرًا طَيِّبًا مُبَارَكًا فِيهِ',
  ];

  static List<String> _decodeCustomDhikrs(String? encoded) {
    if (encoded == null || encoded.isEmpty) return const [];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return const [];
      return decoded
          .whereType<String>()
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .take(100)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Random _createSecureRandom() {
    try {
      return Random.secure();
    } catch (_) {
      return Random();
    }
  }

  static Future<List<String>> _drawRandomDhikrs(
    SharedPreferences prefs,
    int count,
  ) async {
    if (count <= 0) return const [];
    final customDhikrs = _decodeCustomDhikrs(prefs.getString(customDhikrKey));
    final poolSet = <String>{
      ..._dhikrPhrases,
      ...customDhikrs,
    };
    final pool = poolSet.toList(growable: false);
    if (pool.isEmpty) return const ['سُبْحَانَ اللَّهِ'];
    final storedQueue =
        (prefs.getStringList(_dhikrShuffleQueueKey) ?? const <String>[])
            .where(poolSet.contains)
            .toList();
    String? lastPicked = prefs.getString(_dhikrLastPickedKey);
    final rng = _createSecureRandom();

    void refillBag() {
      final bag = List<String>.from(pool)..shuffle(rng);
      if (bag.length > 1 && lastPicked != null && bag.first == lastPicked) {
        final swapIdx = 1 + rng.nextInt(bag.length - 1);
        final tmp = bag[0];
        bag[0] = bag[swapIdx];
        bag[swapIdx] = tmp;
      }
      storedQueue.addAll(bag);
    }

    final result = <String>[];
    for (int i = 0; i < count; i++) {
      if (storedQueue.isEmpty) {
        refillBag();
      }
      final next = storedQueue.removeAt(0);
      lastPicked = next;
      result.add(next);
    }

    await prefs.setStringList(_dhikrShuffleQueueKey, storedQueue);
    if (lastPicked != null) {
      await prefs.setString(_dhikrLastPickedKey, lastPicked);
    }
    return result;
  }

  Future<void> init() async {
    await _ensureInitialized();
    await syncRecurringSchedules(forceReschedule: false);
    await reschedulePrayerNotificationsFromSavedLocation();
  }

  Future<void> syncRecurringSchedules({bool forceReschedule = true}) async {
    await _ensureInitialized();
    await _ensureBackgroundRefreshScheduled();
    final sharedPrefs = await SharedPreferences.getInstance();
    final preferences = await _preferencesService.load();

    await scheduleSalawatNotifications(
      settings: preferences,
      forceReschedule: forceReschedule,
      resyncDhikr: false,
    );

    if (!forceReschedule) {
      final lastSyncMs = sharedPrefs.getInt(_lastRecurringSyncMsKey) ?? 0;
      final elapsedMs = DateTime.now().millisecondsSinceEpoch - lastSyncMs;
      if (elapsedMs >= 0 && elapsedMs < _recurringSyncCooldown.inMilliseconds) {
        return;
      }
    }
    await scheduleMorningEveningAthkar(
      settings: preferences,
      syncToCloud: false,
    );
    await scheduleDhikrNotifications(
      settings: preferences,
      forceReschedule: forceReschedule,
      syncToCloud: false,
    );
    await scheduleHappinessJarNotifications(
      settings: preferences,
      syncToCloud: false,
    );
    await scheduleKhatmahDailyReminder();
    await _syncAllCloudPushSchedules(
      preferences: preferences,
      awaitCloudSync: false,
    );
    await sharedPrefs.setInt(
      _lastRecurringSyncMsKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<(PrayerTimes? today, PrayerTimes? tomorrow)>
      _resolvePrayerTimesForAthkar(PrayerTimes? givenToday) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final latStr = prefs.getString('last_latitude');
      final lngStr = prefs.getString('last_longitude');
      if (latStr == null || lngStr == null) return (givenToday, null);
      final lat = double.tryParse(latStr);
      final lng = double.tryParse(lngStr);
      if (lat == null || lng == null) return (givenToday, null);

      final coordinates = Coordinates(lat, lng);
      final savedMethod = prefs.getString('calculation_method');
      CalculationMethod method = CalculationMethod.egyptian;
      if (savedMethod != null) {
        try {
          method =
              CalculationMethod.values.firstWhere((e) => e.name == savedMethod);
        } catch (_) {}
      }
      final params = method.getParameters();
      params.madhab = Madhab.shafi;

      final notificationPrefs = await _preferencesService.load();
      params.adjustments.fajr = notificationPrefs.getPrayerOffset('fajr');
      params.adjustments.sunrise = notificationPrefs.getPrayerOffset('sunrise');
      params.adjustments.dhuhr = notificationPrefs.getPrayerOffset('dhuhr');
      params.adjustments.asr = notificationPrefs.getPrayerOffset('asr');
      params.adjustments.maghrib = notificationPrefs.getPrayerOffset('maghrib');
      params.adjustments.isha = notificationPrefs.getPrayerOffset('isha');

      final today = givenToday ?? PrayerTimes.today(coordinates, params);
      final tomorrowDate = DateTime.now().add(const Duration(days: 1));
      final tomorrow = PrayerTimes(
        coordinates,
        DateComponents(tomorrowDate.year, tomorrowDate.month, tomorrowDate.day),
        params,
      );
      return (today, tomorrow);
    } catch (_) {
      return (givenToday, null);
    }
  }

  DateTime _nextDailyLocalTime(int hour, int minute) {
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, hour, minute);
    if (!target.isAfter(now.add(const Duration(seconds: 10)))) {
      target = target.add(const Duration(days: 1));
    }
    return target;
  }

  ({
    DateTime? morningLocal,
    DateTime? eveningLocal,
    DateTime? surahMulkLocal,
    DateTime? happinessJarLocal,
  }) _computeDailyScheduleTargets({
    required NotificationPreferences preferences,
    PrayerTimes? todayTimes,
    PrayerTimes? tomorrowTimes,
  }) {
    final now = DateTime.now();

    DateTime? morningLocal;
    if (preferences.morningAthkarReminderEnabled) {
      if (preferences.morningAthkarHour != null &&
          preferences.morningAthkarMinute != null) {
        morningLocal = _nextDailyLocalTime(
          preferences.morningAthkarHour!,
          preferences.morningAthkarMinute!,
        );
      } else if (todayTimes?.fajr != null) {
        final todayFajr = todayTimes!.fajr.toLocal();
        morningLocal = todayFajr.isAfter(now.add(const Duration(seconds: 10)))
            ? todayFajr
            : (tomorrowTimes?.fajr.toLocal() ??
                todayFajr.add(const Duration(days: 1)));
      } else {
        morningLocal = _nextDailyLocalTime(5, 30);
      }
    }

    DateTime? eveningLocal;
    if (preferences.eveningAthkarReminderEnabled) {
      if (preferences.eveningAthkarHour != null &&
          preferences.eveningAthkarMinute != null) {
        eveningLocal = _nextDailyLocalTime(
          preferences.eveningAthkarHour!,
          preferences.eveningAthkarMinute!,
        );
      } else if (todayTimes?.asr != null) {
        final todayAsr = todayTimes!.asr.toLocal();
        eveningLocal = todayAsr.isAfter(now.add(const Duration(seconds: 10)))
            ? todayAsr
            : (tomorrowTimes?.asr.toLocal() ??
                todayAsr.add(const Duration(days: 1)));
      } else {
        eveningLocal = _nextDailyLocalTime(16, 0);
      }
    }

    final surahMulkLocal = preferences.surahMulkBubbleEnabled
        ? _nextDailyLocalTime(
            preferences.surahMulkHour,
            preferences.surahMulkMinute,
          )
        : null;

    final happinessJarLocal = preferences.happinessJarEnabled
        ? _nextDailyLocalTime(
            preferences.happinessJarHour,
            preferences.happinessJarMinute,
          )
        : null;

    return (
      morningLocal: morningLocal,
      eveningLocal: eveningLocal,
      surahMulkLocal: surahMulkLocal,
      happinessJarLocal: happinessJarLocal,
    );
  }

  String _formatUtcHhmm(DateTime localTime) {
    final utc = localTime.toUtc();
    return '${utc.hour.toString().padLeft(2, '0')}:'
        '${utc.minute.toString().padLeft(2, '0')}';
  }

  Future<bool> _syncAllCloudPushSchedules({
    required NotificationPreferences preferences,
    PrayerTimes? prayerTimes,
    bool awaitCloudSync = false,
    bool force = false,
  }) async {
    final sharedPrefs = await SharedPreferences.getInstance();
    final savedAnchor = sharedPrefs.getInt(dhikrCycleStartTimeKey) ??
        DateTime.now().millisecondsSinceEpoch;
    final nextFloatingDueUtc = preferences.hourlyDhikrEnabled
        ? _computeNextFloatingDhikrDue(preferences, savedAnchor)
        : null;
    final (todayTimes, tomorrowTimes) =
        await _resolvePrayerTimesForAthkar(prayerTimes);
    final targets = _computeDailyScheduleTargets(
      preferences: preferences,
      todayTimes: todayTimes,
      tomorrowTimes: tomorrowTimes,
    );

    final quietStartMin =
        preferences.quietHoursStartHour * 60 + preferences.quietHoursStartMinute;
    final quietEndMin =
        preferences.quietHoursEndHour * 60 + preferences.quietHoursEndMinute;
    final tzOffsetMin = DateTime.now().timeZoneOffset.inMinutes;

    final future = FcmPushService.instance.syncAllPushSchedules(
      morningEnabled: preferences.morningAthkarReminderEnabled,
      morningUtcHhmm: targets.morningLocal != null
          ? _formatUtcHhmm(targets.morningLocal!)
          : null,
      eveningEnabled: preferences.eveningAthkarReminderEnabled,
      eveningUtcHhmm: targets.eveningLocal != null
          ? _formatUtcHhmm(targets.eveningLocal!)
          : null,
      surahMulkEnabled: preferences.surahMulkBubbleEnabled,
      surahMulkUtcHhmm: targets.surahMulkLocal != null
          ? _formatUtcHhmm(targets.surahMulkLocal!)
          : null,
      autoFullscreen: preferences.autoAthkarFullscreenEnabled,
      floatingDhikrEnabled: preferences.hourlyDhikrEnabled,
      floatingDhikrIntervalMinutes: preferences.hourlyDhikrIntervalMinutes,
      floatingDhikrNextDueAtUtc: nextFloatingDueUtc,
      quietEnabled: preferences.quietHoursEnabled,
      quietStartMinutes: quietStartMin,
      quietEndMinutes: quietEndMin,
      happinessJarEnabled: preferences.happinessJarEnabled,
      happinessJarUtcHhmm: targets.happinessJarLocal != null
          ? _formatUtcHhmm(targets.happinessJarLocal!)
          : null,
      tzOffsetMinutes: tzOffsetMin,
      force: force,
    );

    if (awaitCloudSync) {
      return await future;
    }
    unawaited(future);
    return false;
  }

  Future<void> scheduleMorningEveningAthkar({
    PrayerTimes? prayerTimes,
    NotificationPreferences? settings,
    bool syncToCloud = true,
  }) async {
    await _ensureInitialized();
    final preferences = settings ?? await _preferencesService.load();
    await _plugin.cancel(_morningAthkarNotificationId);
    await _plugin.cancel(_eveningAthkarNotificationId);
    await AndroidAlarmManager.cancel(_morningBubbleAlarmId);
    await AndroidAlarmManager.cancel(_eveningBubbleAlarmId);

    final (todayTimes, tomorrowTimes) =
        await _resolvePrayerTimesForAthkar(prayerTimes);
    final targets = _computeDailyScheduleTargets(
      preferences: preferences,
      todayTimes: todayTimes,
      tomorrowTimes: tomorrowTimes,
    );

    try {
      await _nativeAdhanChannel.invokeMethod<void>('scheduleAthkarAutoAlarms', {
        'morningAtMillis': targets.morningLocal?.millisecondsSinceEpoch ?? 0,
        'eveningAtMillis': targets.eveningLocal?.millisecondsSinceEpoch ?? 0,
        'surahMulkAtMillis':
            targets.surahMulkLocal?.millisecondsSinceEpoch ?? 0,
      });
    } on MissingPluginException {
      // Safe no-op in non-Android tests
    } catch (e) {
      debugPrint('Error scheduling athkar bubble alarms: $e');
    }

    if (syncToCloud) {
      await _syncAllCloudPushSchedules(
        preferences: preferences,
        prayerTimes: todayTimes,
        awaitCloudSync: false,
      );
    }
  }

  Future<void> reschedulePrayerNotificationsFromSavedLocation({
    bool force = false,
  }) async {
    if (!force &&
        _lastPrayerScheduleAt != null &&
        DateTime.now().difference(_lastPrayerScheduleAt!) <
            const Duration(seconds: 60)) {
      return;
    }
    try {
      await _ensureInitialized();
      final prefs = await SharedPreferences.getInstance();
      final latStr = prefs.getString('last_latitude');
      final lngStr = prefs.getString('last_longitude');

      if (latStr == null || lngStr == null) {
        debugPrint("Skipping prayer reschedule: No saved location");
        await rescheduleAthkarAlarmsOnly();
        return;
      }

      final lat = double.tryParse(latStr);
      final lng = double.tryParse(lngStr);

      if (lat == null || lng == null) {
        await rescheduleAthkarAlarmsOnly();
        return;
      }

      final coordinates = Coordinates(lat, lng);

      // Use saved calculation method or default to Egyptian
      final savedMethod = prefs.getString('calculation_method');
      CalculationMethod method = CalculationMethod.egyptian;
      if (savedMethod != null) {
        try {
          method =
              CalculationMethod.values.firstWhere((e) => e.name == savedMethod);
        } catch (_) {}
      }

      final params = method.getParameters();
      params.madhab = Madhab.shafi;

      // Load offsets
      final notificationPrefs = await _preferencesService.load();
      params.adjustments.fajr = notificationPrefs.getPrayerOffset('fajr');
      params.adjustments.sunrise = notificationPrefs.getPrayerOffset('sunrise');
      params.adjustments.dhuhr = notificationPrefs.getPrayerOffset('dhuhr');
      params.adjustments.asr = notificationPrefs.getPrayerOffset('asr');
      params.adjustments.maghrib = notificationPrefs.getPrayerOffset('maghrib');
      params.adjustments.isha = notificationPrefs.getPrayerOffset('isha');

      final todayTimes = PrayerTimes.today(coordinates, params);
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final tomorrowTimes = PrayerTimes(
        coordinates,
        DateComponents(tomorrow.year, tomorrow.month, tomorrow.day),
        params,
      );
      final afterTomorrow = DateTime.now().add(const Duration(days: 2));
      final afterTomorrowTimes = PrayerTimes(
        coordinates,
        DateComponents(
            afterTomorrow.year, afterTomorrow.month, afterTomorrow.day),
        params,
      );

      await schedulePrayerNotifications(
        today: todayTimes,
        tomorrow: tomorrowTimes,
        afterTomorrow: afterTomorrowTimes,
      );
      debugPrint("✅ Background prayer reschedule completed");
    } catch (e, stack) {
      debugPrint("Failed to reschedule prayers in background: $e");
      AppErrorReporter.instance.reportSilent(
        e,
        stack,
        source: 'AppNotificationService.reschedulePrayers',
      );
    }
  }

  Future<void> schedulePrayerNotifications({
    required PrayerTimes today,
    required PrayerTimes tomorrow,
    PrayerTimes? afterTomorrow,
  }) async {
    _lastPrayerScheduleAt = DateTime.now();
    await _ensureInitialized();
    await _ensureBackgroundRefreshScheduled();

    final preferences = await _preferencesService.load();

    // We will schedule for today, tomorrow, and optionally afterTomorrow
    final days = [
      {'times': today, 'suffix': 0},
      {'times': tomorrow, 'suffix': 1000},
    ];
    if (afterTomorrow != null) {
      days.add({'times': afterTomorrow, 'suffix': 2000});
    }

    final prayerKeys = ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha'];
    final prayerNames = [
      AppStrings.fajr,
      AppStrings.sunrise,
      AppStrings.dhuhr,
      AppStrings.asr,
      AppStrings.maghrib,
      AppStrings.isha
    ];
    final baseIds = [101, 106, 102, 103, 104, 105];

    // Clear old notifications for the range we are about to set
    for (var day in days) {
      final suffix = day['suffix'] as int;
      for (var id in baseIds) {
        await _plugin.cancel(id + suffix); // Reminder ID
        await _plugin.cancel(id + 100 + suffix); // Adhan ID
        await _plugin.cancel(id + 200 + suffix); // Post-adhan (Iqama) ID
        await _cancelNativeAdhan(id + 100 + suffix);
      }
    }

    const reminderDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        prayerChannelId,
        AppStrings.notificationPrayerChannelName,
        channelDescription: AppStrings.notificationPrayerChannelDesc,
        importance: Importance.max,
        priority: Priority.max,
        sound: RawResourceAndroidNotificationSound(prayerReminderSound),
        playSound: true,
      ),
    );
    const reminderFallbackDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        prayerChannelId,
        AppStrings.notificationPrayerChannelName,
        channelDescription: AppStrings.notificationPrayerChannelDesc,
        importance: Importance.max,
        priority: Priority.max,
        playSound: false,
      ),
    );

    for (var day in days) {
      final times = day['times'] as PrayerTimes;
      final suffix = day['suffix'] as int;

      for (int i = 0; i < prayerKeys.length; i++) {
        final key = prayerKeys[i];
        final name = prayerNames[i];
        final baseId = baseIds[i];
        final prayerTime = times.timeForPrayer(Prayer.values
            .firstWhere((e) => e.name == key, orElse: () => Prayer.none));

        if (prayerTime == null) continue;

        final currentNow = tz.TZDateTime.now(tz.local);
        final tzPrayerTime = tz.TZDateTime.from(prayerTime, tz.local);
        final isPrayerInFuture = tzPrayerTime.isAfter(currentNow);

        if (key == 'sunrise') {
          if (preferences.isAdhanEnabled('sunrise') && isPrayerInFuture) {
            await _safeZonedSchedule(
              baseId + suffix,
              'حَانَ الآنَ وَقْتُ الشُّرُوقِ 🌅',
              'أَشْرَقَتِ الشَّمْسُ — يَبْدَأُ بَعْدَ قَلِيلٍ وَقْتُ صَلَاةِ الضُّحَى',
              tzPrayerTime,
              reminderDetails,
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
              invalidSoundFallback: reminderFallbackDetails,
            );
          }
          continue;
        }

        if (!preferences.isAdhanEnabled(key)) {
          continue;
        }

        final reminderMinutes = preferences.preAdhanReminderMinutes;
        final reminderTime =
            tzPrayerTime.subtract(Duration(minutes: reminderMinutes));
        if (reminderTime.isAfter(currentNow)) {
          final unit = reminderMinutes >= 11 ? 'دَقِيقَةً' : 'دَقَائِقَ';
          await _safeZonedSchedule(
            baseId + suffix,
            'تَبَقَّى $reminderMinutes $unit عَلَى صَلَاةِ $name',
            AppStrings.prepareForPrayer,
            reminderTime,
            reminderDetails,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            invalidSoundFallback: reminderFallbackDetails,
          );
        }

        if (preferences.postAdhanReminderEnabled) {
          final postMinutes = preferences.postAdhanReminderMinutes;
          final postTime = tzPrayerTime.add(Duration(minutes: postMinutes));
          if (postTime.isAfter(currentNow)) {
            final postUnit = postMinutes >= 11 ? 'دَقِيقَةً' : 'دَقَائِقَ';
            await _safeZonedSchedule(
              baseId + 200 + suffix,
              'مَضَى $postMinutes $postUnit عَلَى أَذَانِ $name',
              'حَانَ وَقْتُ الْإِقَامَةِ — هَلْ صَلَّيْتَ أَمْ لَمْ تُصَلِّ بَعْدُ؟',
              postTime,
              reminderDetails,
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
              invalidSoundFallback: reminderFallbackDetails,
            );
          }
        }

        if (!isPrayerInFuture) {
          continue;
        }

        await _scheduleNativeAdhan(
          baseId + 100 + suffix,
          key,
          name,
          tzPrayerTime.millisecondsSinceEpoch,
          preferences.adhanSoundType.index,
          preferences.selectedMoazzenId,
        );
      }
    }

    await _cancelAllLegacyAthkarBubbles();
  }

  Future<bool> rescheduleAthkarAlarmsOnly({
    PrayerTimes? prayerTimes,
    bool awaitCloudSync = false,
  }) async {
    try {
      await _ensureInitialized();
      final preferences = await _preferencesService.load();
      await scheduleMorningEveningAthkar(
        prayerTimes: prayerTimes,
        settings: preferences,
        syncToCloud: false,
      );
      await scheduleDhikrNotifications(
        settings: preferences,
        forceReschedule: false,
        syncToCloud: false,
      );
      return await _syncAllCloudPushSchedules(
        preferences: preferences,
        prayerTimes: prayerTimes,
        awaitCloudSync: awaitCloudSync,
        force: awaitCloudSync,
      );
    } catch (e) {
      debugPrint('Error rescheduling Athkar alarms only: $e');
      return false;
    }
  }

  Future<void> _cancelAllLegacyAthkarBubbles() async {
    try {
      await AndroidAlarmManager.cancel(_morningBubbleAlarmId);
      await AndroidAlarmManager.cancel(_eveningBubbleAlarmId);
      for (final id in const [7110, 7111, 7112, 7113, 7114, 7115, 7120]) {
        await _plugin.cancel(id);
      }
      await _nativeAdhanChannel.invokeMethod<void>('cancelAllAthkarAutoAlarms');
    } catch (_) {}
  }

  DateTime _computeNextFloatingDhikrDue(
    NotificationPreferences preferences,
    int anchorMillis,
  ) {
    final now = DateTime.now();
    final safeInterval = preferences.hourlyDhikrIntervalMinutes.clamp(1, 240);
    final intervalMs = safeInterval * 60 * 1000;
    final anchor = anchorMillis > 0 ? anchorMillis : now.millisecondsSinceEpoch;
    final elapsedSteps = ((now.millisecondsSinceEpoch - anchor) / intervalMs)
        .floor()
        .clamp(0, 1000000);
    var candidateMs = anchor + ((elapsedSteps + 1) * intervalMs);
    if (candidateMs <= now.millisecondsSinceEpoch) {
      candidateMs = now.millisecondsSinceEpoch + intervalMs;
    }
    var candidate = DateTime.fromMillisecondsSinceEpoch(candidateMs);
    if (preferences.quietHoursEnabled) {
      final maxSkips = ((48 * 60) ~/ safeInterval) + 5;
      var skips = 0;
      while (preferences.isInQuietHours(candidate) && skips < maxSkips) {
        candidate = candidate.add(Duration(minutes: safeInterval));
        skips++;
      }
    }
    return candidate.toUtc();
  }

  Future<bool> scheduleDhikrNotifications({
    NotificationPreferences? settings,
    bool forceReschedule = false,
    bool awaitCloudSync = false,
    bool syncToCloud = true,
  }) async {
    await _ensureInitialized();
    final preferences = settings ?? await _preferencesService.load();
    final sharedPrefs = await SharedPreferences.getInstance();

    final savedInterval = sharedPrefs.getInt('saved_dhikr_interval');
    final savedStartTime = sharedPrefs.getInt(dhikrCycleStartTimeKey);

    bool intervalChanged =
        savedInterval != preferences.hourlyDhikrIntervalMinutes;
    bool shouldInitCycle =
        savedStartTime == null || intervalChanged || forceReschedule;

    await AndroidAlarmManager.cancel(_dhikrAlarmId);
    await _cancelAllDhikrNotifications();
    await sharedPrefs.setBool('dhikr_alarms_active_v1', false);

    if (!preferences.hourlyDhikrEnabled) {
      await _cancelFloatingDhikrNativeChain();
      await closeDhikrOverlay();
      if (!syncToCloud) return false;
      return await _syncAllCloudPushSchedules(
        preferences: preferences,
        awaitCloudSync: awaitCloudSync,
        force: awaitCloudSync,
      );
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final int anchorMillis;
    if (shouldInitCycle) {
      anchorMillis = nowMs;
      await sharedPrefs.setInt(dhikrCycleStartTimeKey, anchorMillis);
      await sharedPrefs.setInt(
          'saved_dhikr_interval', preferences.hourlyDhikrIntervalMinutes);
    } else {
      anchorMillis = savedStartTime;
    }

    await _scheduleFloatingDhikrNativeChain(
      preferences: preferences,
      anchorMillis: anchorMillis,
      forceResetCycle: shouldInitCycle,
    );

    if (!syncToCloud) return false;
    return await _syncAllCloudPushSchedules(
      preferences: preferences,
      awaitCloudSync: awaitCloudSync,
      force: awaitCloudSync,
    );
  }

  Future<void> _cancelAllDhikrNotifications() async {
    try {
      for (int i = 0; i < 64; i++) {
        await _plugin.cancel(_dhikrNotificationStartId + i);
      }
      await _plugin.cancel(889);
    } catch (e) {
      debugPrint('Error canceling dhikr notifications: $e');
    }
  }

  static const String activeOverlayModeKey = 'active_overlay_mode_v1';
  static const String activeOverlayDhikrTextKey = 'active_overlay_dhikr_text_v1';
  static const String activeOverlaySeqKey = 'active_overlay_seq_v1';
  static const String _lastFloatingDhikrShownMsKey =
      'last_floating_dhikr_shown_ms_v1';

  @pragma('vm:entry-point')
  static Future<void> dhikrAlarmCallback() async {
    await showFloatingDhikrFromBackground(fromScheduledTrigger: true);
  }

  static Future<bool> showFloatingDhikrFromFcm() async {
    return showFloatingDhikrFromBackground(
      fromFcm: true,
      fromScheduledTrigger: true,
    );
  }

  static Future<bool> showFloatingDhikrFromBackground({
    bool fromFcm = false,
    bool fromScheduledTrigger = false,
  }) async {
    try {
      final sharedPrefs = await SharedPreferences.getInstance();
      try {
        await sharedPrefs.reload();
      } catch (_) {}
      final prefs = await NotificationPreferencesService().load();
      if (!prefs.hourlyDhikrEnabled) {
        return false;
      }
      if (prefs.isInQuietHours(DateTime.now())) {
        return false;
      }
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (fromScheduledTrigger) {
        final activeMode = sharedPrefs.getString(activeOverlayModeKey) ?? '';
        final isAthkarBubbleMode = activeMode == 'ATHKAR_MORNING' ||
            activeMode == 'ATHKAR_EVENING' ||
            activeMode == 'SURAH_MULK';
        final isAthkarBubbleActive = isAthkarBubbleMode &&
            (await _nativeAdhanChannel.invokeMethod<bool>(
                  'isNativeOverlayActive',
                  {'mode': activeMode},
                ) ??
                false);
        if (isAthkarBubbleActive) {
          return false;
        }
        final lastShownMs =
            sharedPrefs.getInt(_lastFloatingDhikrShownMsKey) ?? 0;
        final minGapMs = (prefs.hourlyDhikrIntervalMinutes * 60000 * 0.55)
            .round()
            .clamp(45000, 1800000);
        if (lastShownMs > 0 && nowMs - lastShownMs < minGapMs) {
          return false;
        }
      }
      final drawn = await _drawRandomDhikrs(sharedPrefs, 1);
      final phrase = drawn.isNotEmpty ? drawn.first : _dhikrPhrases.first;
      final shown = await _showFloatingDhikrText(phrase);
      if (shown) {
        await sharedPrefs.setInt(_lastFloatingDhikrShownMsKey, nowMs);
        await sharedPrefs.setInt(dhikrCycleStartTimeKey, nowMs);
        if (fromFcm) {
          unawaited(
            AppNotificationService().scheduleDhikrNotifications(
              settings: prefs,
              forceReschedule: false,
            ),
          );
        }
      }
      return shown;
    } catch (e) {
      debugPrint('Dhikr background trigger failed: $e');
      return false;
    }
  }

  Future<bool> ensureFloatingDhikrPermission() async {
    try {
      final granted = await _nativeAdhanChannel
              .invokeMethod<bool>('hasOverlayPermission') ??
          false;
      if (granted) return true;
      await _nativeAdhanChannel.invokeMethod<void>('requestOverlayPermission');
      return await _nativeAdhanChannel
              .invokeMethod<bool>('hasOverlayPermission') ??
          false;
    } catch (e) {
      return false;
    }
  }

  Future<void> closeDhikrOverlay() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(activeOverlayDhikrTextKey);
      if (prefs.getString(activeOverlayModeKey) == 'DHIKR') {
        await prefs.remove(activeOverlayModeKey);
      }
    } catch (_) {}
    try {
      await _nativeAdhanChannel.invokeMethod<void>('closeNativeOverlay', {
        'mode': 'DHIKR',
      });
    } catch (_) {}
  }

  static Future<bool> _showFloatingDhikrText(String text) async {
    try {
      final granted = await _nativeAdhanChannel
              .invokeMethod<bool>('hasOverlayPermission') ??
          false;
      if (!granted) {
        return false;
      }

      final seq = DateTime.now().microsecondsSinceEpoch;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(activeOverlayModeKey, 'DHIKR');
      await prefs.setString(activeOverlayDhikrTextKey, text);
      await prefs.setInt(activeOverlaySeqKey, seq);

      return await _nativeAdhanChannel.invokeMethod<bool>('showNativeOverlay', {
            'mode': 'DHIKR',
            'text': text,
          }) ??
          false;
    } catch (e, stack) {
      debugPrint('Error showing floating dhikr text: $e');
      AppErrorReporter.instance.reportSilent(
        e,
        stack,
        source: 'AppNotificationService.showFloatingDhikr',
      );
      return false;
    }
  }

  static Future<bool> showAthkarBubbleFromBackground(String mode) async {
    try {
      final sharedPrefs = await SharedPreferences.getInstance();
      try {
        await sharedPrefs.reload();
      } catch (_) {}
      final prefs = await NotificationPreferencesService().load();
      final enabled = switch (mode) {
        'ATHKAR_MORNING' => prefs.morningAthkarReminderEnabled,
        'ATHKAR_EVENING' => prefs.eveningAthkarReminderEnabled,
        'SURAH_MULK' => prefs.surahMulkBubbleEnabled,
        _ => false,
      };
      if (!enabled) return false;
      final shown = await _showAthkarBubbleOverlay(mode);
      if (shown) {
        await sharedPrefs.setInt(
          'last_bubble_trigger_${mode}_ms',
          DateTime.now().millisecondsSinceEpoch,
        );
      }
      return shown;
    } catch (e) {
      debugPrint('Athkar bubble trigger failed: $e');
      return false;
    }
  }

  static Future<bool> _showAthkarBubbleOverlay(String mode) async {
    try {
      final granted = await _nativeAdhanChannel
              .invokeMethod<bool>('hasOverlayPermission') ??
          false;
      if (!granted) {
        return false;
      }

      final seq = DateTime.now().microsecondsSinceEpoch;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(activeOverlayModeKey, mode);
      await prefs.setInt(activeOverlaySeqKey, seq);

      return await _nativeAdhanChannel.invokeMethod<bool>('showNativeOverlay', {
            'mode': mode,
          }) ??
          false;
    } catch (e, stack) {
      debugPrint('Error showing athkar bubble overlay: $e');
      AppErrorReporter.instance.reportSilent(
        e,
        stack,
        source: 'AppNotificationService.showAthkarBubble',
      );
      return false;
    }
  }

  Future<bool> testAthkarBubbleOverlay(String mode) async {
    await _ensureInitialized();
    final granted = await ensureFloatingDhikrPermission();
    if (!granted) return false;
    return _showAthkarBubbleOverlay(mode);
  }

  Future<bool> canScheduleExactAlarms() async {
    try {
      return await _nativeAdhanChannel
              .invokeMethod<bool>('canScheduleExactAlarms') ??
          true;
    } catch (_) {
      return true;
    }
  }

  Future<bool> ensureExactAlarmPermission() async {
    try {
      final allowed = await canScheduleExactAlarms();
      if (allowed) return true;
      await _nativeAdhanChannel.invokeMethod<void>('requestExactAlarmPermission');
      return await canScheduleExactAlarms();
    } catch (_) {
      return true;
    }
  }

  Future<void> testAdhanNotification(
    String prayerKey,
    String prayerName, {
    String? moazzenId,
    bool forceFullAdhan = false,
  }) async {
    await _ensureInitialized();
    final preferences = await _preferencesService.load();
    final effectiveSoundType =
        forceFullAdhan ? 2 : preferences.adhanSoundType.index;
    final effectiveMoazzenId = moazzenId ?? preferences.selectedMoazzenId;
    await _playNativeAdhanNow(
      prayerKey,
      prayerName,
      effectiveSoundType,
      effectiveMoazzenId,
    );
  }

  Future<bool> testDhikrNotification({
    bool respectSelectedMode = true,
  }) async {
    try {
      await _ensureInitialized();
      final sharedPrefs = await SharedPreferences.getInstance();
      final drawn = await _drawRandomDhikrs(sharedPrefs, 1);
      final phrase = drawn.isNotEmpty ? drawn.first : _dhikrPhrases.first;
      final granted = await ensureFloatingDhikrPermission();
      if (!granted) return false;
      return _showFloatingDhikrText(phrase);
    } catch (e, stack) {
      debugPrint('Error in testDhikrNotification: $e\n$stack');
      rethrow;
    }
  }

  Future<void> scheduleSalawatNotifications({
    NotificationPreferences? settings,
    bool forceReschedule = false,
    bool resyncDhikr = true,
  }) async {
    await _ensureInitialized();
    final preferences = settings ?? await _preferencesService.load();
    final sharedPrefs = await SharedPreferences.getInstance();

    final savedInterval = sharedPrefs.getInt('saved_salawat_interval');
    final savedStartTime = sharedPrefs.getInt(salawatCycleStartTimeKey);
    final intervalChanged =
        savedInterval != preferences.salawatIntervalMinutes;
    final shouldInitCycle =
        savedStartTime == null || intervalChanged || forceReschedule;

    for (int i = 0; i < 64; i++) {
      await _plugin.cancel(_salawatNotificationStartId + i);
    }

    if (!preferences.salawatReminderEnabled) {
      await _cancelAllSalawatNotifications();
      await sharedPrefs.setBool('salawat_alarms_active_v1', false);
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final int anchorMillis;
    if (shouldInitCycle) {
      anchorMillis = nowMs;
      await sharedPrefs.setInt(salawatCycleStartTimeKey, anchorMillis);
      await sharedPrefs.setInt(
          'saved_salawat_interval', preferences.salawatIntervalMinutes);
    } else {
      anchorMillis = savedStartTime;
    }

    await _scheduleRepeatingNativeChain(
      methodName: 'scheduleSalawatChain',
      enabled: true,
      intervalMinutes: preferences.salawatIntervalMinutes,
      anchorMillis: anchorMillis,
      preferences: preferences,
      forceResetCycle: shouldInitCycle,
    );
    await sharedPrefs.setBool('salawat_alarms_active_v1', true);

    if (resyncDhikr) {
      await scheduleDhikrNotifications(
        settings: preferences,
        forceReschedule: false,
      );
    }
  }

  Future<void> _cancelAllSalawatNotifications() async {
    try {
      for (int i = 0; i < 64; i++) {
        await _plugin.cancel(_salawatNotificationStartId + i);
      }
      final sharedPrefs = await SharedPreferences.getInstance();
      await sharedPrefs.setBool('salawat_legacy_flutter_cleaned_v2', true);
      await _cancelSalawatNativeChain();
    } catch (e) {
      debugPrint('Error canceling salawat notifications: $e');
    }
  }

  Future<void> testSalawatNotification() async {
    await _ensureInitialized();
    await _playNativeAdhanNow(
      'salawat',
      'الصلاة على النبي',
      99,
      'default',
    );
  }

  Future<void> _ensureInitialized() async {
    if (_isInitialized) return;
    if (_initFuture != null) return _initFuture;
    final initialization = _doInitialize();
    _initFuture = initialization;
    try {
      await initialization;
      _isInitialized = true;
    } finally {
      _initFuture = null;
    }
  }

  Future<void> _ensureBackgroundRefreshScheduled() async {
    try {
      await AndroidAlarmManager.periodic(
        const Duration(hours: 4),
        DhikrBackgroundRefresher.refreshAlarmId,
        DhikrBackgroundRefresher.refreshCallback,
        exact: false,
        wakeup: false,
        rescheduleOnReboot: true,
      );
    } catch (_) {}
  }

  Future<void> _doInitialize() async {
    await _configureLocalTimeZone();
    const initializationSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'));
    await _plugin.initialize(initializationSettings);

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await _resetChannelsIfNeeded(androidPlugin);
    await _createChannels(androidPlugin);
  }

  Future<void> _resetChannelsIfNeeded(
      AndroidFlutterLocalNotificationsPlugin? androidPlugin) async {
    final sharedPrefs = await SharedPreferences.getInstance();
    if (!(sharedPrefs.getBool(_legacyAthkarCleanupKey) ?? false)) {
      await androidPlugin?.deleteNotificationChannel(dhikrChannelId);
      await androidPlugin?.deleteNotificationChannel('dhikr_reminders_v4');
      await _cancelAllDhikrNotifications();
      await _plugin.cancel(_morningAthkarNotificationId);
      await _plugin.cancel(_eveningAthkarNotificationId);
      await sharedPrefs.setBool(_legacyAthkarCleanupKey, true);
    }
    if (sharedPrefs.getBool(notificationChannelVersionKey) ?? false) return;

    await androidPlugin?.deleteNotificationChannel(prayerChannelId);
    await androidPlugin?.deleteNotificationChannel(adhanChannelId);
    await androidPlugin?.deleteNotificationChannel(dhikrChannelId);
    await androidPlugin?.deleteNotificationChannel(salawatChannelId);
    await _plugin.cancelAll();
    await sharedPrefs.setBool(notificationChannelVersionKey, true);
  }

  Future<void> _createChannels(
      AndroidFlutterLocalNotificationsPlugin? androidPlugin) async {
    try {
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          athkarWakeChannelId,
          'أيقونات الأذكار وسورة الملك العائمة',
          description: 'تنبيهات تشغيل أيقونات أذكار الصباح والمساء وسورة الملك',
          importance: Importance.high,
          playSound: false,
        ),
      );
    } catch (_) {}
    try {
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          prayerChannelId,
          AppStrings.notificationPrayerChannelName,
          importance: Importance.max,
          sound: RawResourceAndroidNotificationSound(prayerReminderSound),
          playSound: true,
        ),
      );
    } catch (e) {
      if (!_isInvalidSoundError(e)) rethrow;
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          prayerChannelId,
          AppStrings.notificationPrayerChannelName,
          importance: Importance.max,
          playSound: true,
        ),
      );
    }

    try {
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          happinessJarChannelId,
          'برطمان السعادة اليومي',
          description: 'رسالة يومية مبهجة تسعد قلبك من برطمان السعادة',
          importance: Importance.max,
          sound: RawResourceAndroidNotificationSound(dhikrSound),
          playSound: true,
        ),
      );
    } catch (e) {
      if (!_isInvalidSoundError(e)) rethrow;
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          happinessJarChannelId,
          'برطمان السعادة اليومي',
          description: 'رسالة يومية مبهجة تسعد قلبك من برطمان السعادة',
          importance: Importance.max,
          playSound: true,
        ),
      );
    }

    try {
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          khatmahChannelId,
          'تذكير ورد الختمة اليومي',
          description: 'تذكير يومي بمتابعة ورد القرآن الكريم وخطة الختمة',
          importance: Importance.max,
          sound: RawResourceAndroidNotificationSound(dhikrSound),
          playSound: true,
        ),
      );
    } catch (e) {
      if (!_isInvalidSoundError(e)) rethrow;
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          khatmahChannelId,
          'تذكير ورد الختمة اليومي',
          description: 'تذكير يومي بمتابعة ورد القرآن الكريم وخطة الختمة',
          importance: Importance.max,
          playSound: true,
        ),
      );
    }

    try {
      await androidPlugin?.deleteNotificationChannel('community_approved_v1');
    } catch (_) {}

    try {
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          communityChannelId,
          'خواطر الخير',
          description: 'إشعارات قبول ونشر الخواطر في خواطر الخير',
          importance: Importance.max,
          sound: RawResourceAndroidNotificationSound(communitySound),
          playSound: true,
        ),
      );
    } catch (e) {
      if (!_isInvalidSoundError(e)) rethrow;
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          communityChannelId,
          'خواطر الخير',
          description: 'إشعارات قبول ونشر الخواطر في خواطر الخير',
          importance: Importance.max,
          playSound: true,
        ),
      );
    }

    try {
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          communityBannerChannelId,
          'تنبيهات خواطر الخير',
          description: 'تنبيهات قبول ونشر الخواطر في خواطر الخير',
          importance: Importance.max,
          playSound: false,
        ),
      );
    } catch (_) {}
  }

  Future<void> _configureLocalTimeZone() async {
    tz_data.initializeTimeZones();
    try {
      final TimezoneInfo tzInfo = await FlutterTimezone.getLocalTimezone();
      final String timeZoneName = tzInfo.identifier.trim();

      try {
        tz.setLocalLocation(tz.getLocation(timeZoneName));
        return;
      } catch (_) {}

      final lowerName = timeZoneName.toLowerCase();
      if (lowerName.contains('cairo') || lowerName.contains('egypt')) {
        tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
        return;
      } else if (lowerName.contains('riyadh') || lowerName.contains('saudi')) {
        tz.setLocalLocation(tz.getLocation('Asia/Riyadh'));
        return;
      } else if (lowerName.contains('dubai') || lowerName.contains('uae')) {
        tz.setLocalLocation(tz.getLocation('Asia/Dubai'));
        return;
      }
    } catch (e) {
      debugPrint('Unable to determine device timezone from plugin: $e');
    }

    try {
      tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
    } catch (_) {
      try {
        tz.setLocalLocation(tz.getLocation('UTC'));
      } catch (_) {}
    }
  }

  Future<void> _safeZonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails details, {
    required AndroidScheduleMode androidScheduleMode,
    DateTimeComponents? matchDateTimeComponents,
    NotificationDetails? invalidSoundFallback,
  }) async {
    var activeDetails = details;
    var activeMode = androidScheduleMode;
    var appliedSoundFallback = false;
    var appliedModeFallback = false;

    while (true) {
      if (matchDateTimeComponents == null &&
          !scheduledDate.isAfter(DateTime.now())) {
        return;
      }
      try {
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          scheduledDate,
          activeDetails,
          androidScheduleMode: activeMode,
          matchDateTimeComponents: matchDateTimeComponents,
        );
        return;
      } catch (e) {
        if (e is ArgumentError &&
            matchDateTimeComponents == null &&
            !scheduledDate.isAfter(
              DateTime.now().add(const Duration(seconds: 1)),
            )) {
          return;
        }
        if (_isInvalidSoundError(e) && !appliedSoundFallback) {
          appliedSoundFallback = true;
          activeDetails = invalidSoundFallback ??
              (body == null
                  ? _buildDhikrNotificationDetails(useCustomSound: false)
                  : _buildDhikrNotificationDetails(
                      phrase: body,
                      useCustomSound: false,
                    ));
          continue;
        }
        if (activeMode == AndroidScheduleMode.exactAllowWhileIdle &&
            !appliedModeFallback) {
          appliedModeFallback = true;
          activeMode = AndroidScheduleMode.inexactAllowWhileIdle;
          continue;
        }
        rethrow;
      }
    }
  }

  NotificationDetails _buildDhikrNotificationDetails({
    String? phrase,
    bool useCustomSound = true,
    bool? fullScreenIntent,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        dhikrChannelId,
        AppStrings.notificationDhikrChannelName,
        channelDescription: AppStrings.notificationDhikrChannelDesc,
        importance: Importance.max,
        priority: Priority.max,
        sound: useCustomSound
            ? const RawResourceAndroidNotificationSound(dhikrSound)
            : null,
        playSound: true,
        styleInformation:
            phrase != null ? BigTextStyleInformation(phrase) : null,
        visibility: NotificationVisibility.public,
        fullScreenIntent: fullScreenIntent ?? false,
      ),
    );
  }

  bool _isInvalidSoundError(Object error) {
    return error is PlatformException && error.code == 'invalid_sound';
  }

  Future<void> _scheduleRepeatingNativeChain({
    required String methodName,
    required bool enabled,
    required int intervalMinutes,
    required int anchorMillis,
    required NotificationPreferences preferences,
    required bool forceResetCycle,
  }) async {
    try {
      await _nativeAdhanChannel.invokeMethod<void>(methodName, {
        'enabled': enabled,
        'intervalMinutes': intervalMinutes,
        'anchorMillis': anchorMillis,
        'quietEnabled': preferences.quietHoursEnabled,
        'quietStartHour': preferences.quietHoursStartHour,
        'quietStartMinute': preferences.quietHoursStartMinute,
        'quietEndHour': preferences.quietHoursEndHour,
        'quietEndMinute': preferences.quietHoursEndMinute,
        'forceResetCycle': forceResetCycle,
      });
    } on MissingPluginException {
      return;
    } catch (e, stack) {
      debugPrint('Error invoking $methodName: $e');
      AppErrorReporter.instance.reportSilent(
        e,
        stack,
        source: 'AppNotificationService.$methodName',
      );
    }
  }

  Future<void> _scheduleFloatingDhikrNativeChain({
    required NotificationPreferences preferences,
    required int anchorMillis,
    required bool forceResetCycle,
  }) =>
      _scheduleRepeatingNativeChain(
        methodName: 'scheduleFloatingDhikrChain',
        enabled: preferences.hourlyDhikrEnabled,
        intervalMinutes: preferences.hourlyDhikrIntervalMinutes,
        anchorMillis: anchorMillis,
        preferences: preferences,
        forceResetCycle: forceResetCycle,
      );

  Future<void> _cancelSalawatNativeChain() async {
    try {
      await _nativeAdhanChannel.invokeMethod<void>('cancelSalawatChain');
    } on MissingPluginException {
      return;
    } catch (e) {
      debugPrint('Error invoking cancelSalawatChain: $e');
    }
  }

  Future<void> _cancelFloatingDhikrNativeChain() async {
    try {
      await _nativeAdhanChannel.invokeMethod<void>('cancelFloatingDhikrChain');
    } on MissingPluginException {
      return;
    } catch (e) {
      debugPrint('Error invoking cancelFloatingDhikrChain: $e');
    }
  }

  Future<void> _scheduleNativeAdhan(
      int requestCode,
      String prayerKey,
      String prayerName,
      int timeMillis,
      int soundType,
      String moazzenId) async {
    try {
      await _nativeAdhanChannel.invokeMethod<void>('schedule', {
        'requestCode': requestCode,
        'prayerKey': prayerKey,
        'prayerName': prayerName,
        'timeMillis': timeMillis,
        'soundType': soundType,
        'moazzenId': moazzenId,
      });
    } on MissingPluginException {
      return;
    }
  }

  Future<void> _cancelNativeAdhan(int requestCode) async {
    try {
      await _nativeAdhanChannel
          .invokeMethod<void>('cancel', {'requestCode': requestCode});
    } on MissingPluginException {
      return;
    }
  }

  Future<void> scheduleHappinessJarNotifications({
    NotificationPreferences? settings,
    bool syncToCloud = true,
  }) async {
    await _ensureInitialized();
    final preferences = settings ?? await _preferencesService.load();

    for (int i = 0; i <= 20; i++) {
      await _plugin.cancel(_happinessJarNotificationStartId + i);
    }

    if (!preferences.happinessJarEnabled) {
      if (syncToCloud) {
        await _syncAllCloudPushSchedules(
          preferences: preferences,
          awaitCloudSync: false,
        );
      }
      return;
    }

    bool cloudSynced = false;
    if (syncToCloud) {
      cloudSynced = await _syncAllCloudPushSchedules(
        preferences: preferences,
        awaitCloudSync: true,
        force: true,
      );
    } else {
      final prefs = await SharedPreferences.getInstance();
      final lastToken = prefs.getString('fcm_last_synced_token_v1') ?? '';
      final lastSched = prefs.getString('fcm_last_synced_schedule_json_v1') ?? '';
      cloudSynced = lastToken.isNotEmpty &&
          lastSched.contains('"p_happiness_jar_enabled":true');
    }

    if (cloudSynced) {
      return;
    }

    final now = tz.TZDateTime.now(tz.local);
    int scheduledCount = 0;

    for (int dayOffset = 0;
        dayOffset <= _happinessJarDaysAhead &&
            scheduledCount < _happinessJarDaysAhead;
        dayOffset++) {
      final candidate = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + dayOffset,
        preferences.happinessJarHour,
        preferences.happinessJarMinute,
      );

      if (candidate.isBefore(now.add(const Duration(seconds: 5)))) {
        continue;
      }

      final msg = HappinessJarData.getMessageForDate(
        DateTime(candidate.year, candidate.month, candidate.day),
      );
      final title = '💛 برطمان السعادة • ${msg.title}';
      final fullBody = msg.body;
      final expandedBody = msg.reflection != null
          ? '${msg.body}\n\n✨ ${msg.reflection}'
          : msg.body;

      await _safeZonedSchedule(
        _happinessJarNotificationStartId + scheduledCount,
        title,
        fullBody,
        candidate,
        _buildHappinessJarNotificationDetails(
          title: title,
          expandedBody: expandedBody,
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        invalidSoundFallback: _buildHappinessJarNotificationDetails(
          title: title,
          expandedBody: expandedBody,
          useCustomSound: false,
        ),
      );
      scheduledCount++;
    }
  }

  Future<void> showHappinessJarFromFcm({
    required String title,
    required String body,
  }) async {
    await _ensureInitialized();
    final msg = HappinessJarData.getMessageForDate(DateTime.now());
    final resolvedTitle =
        title.trim().isNotEmpty ? title.trim() : '💛 برطمان السعادة • ${msg.title}';
    final resolvedBody = body.trim().isNotEmpty ? body.trim() : msg.body;
    final expandedBody = msg.reflection != null && body.trim().isEmpty
        ? '${msg.body}\n\n✨ ${msg.reflection}'
        : resolvedBody;

    try {
      await _plugin.show(
        891,
        resolvedTitle,
        resolvedBody,
        _buildHappinessJarNotificationDetails(
          title: resolvedTitle,
          expandedBody: expandedBody,
        ),
      );
    } catch (e) {
      if (!_isInvalidSoundError(e)) return;
      await _plugin.show(
        891,
        resolvedTitle,
        resolvedBody,
        _buildHappinessJarNotificationDetails(
          title: resolvedTitle,
          expandedBody: expandedBody,
          useCustomSound: false,
        ),
      );
    }
  }

  Future<void> testHappinessJarNotification() async {
    await _ensureInitialized();
    final msg = HappinessJarData.getRandomMessage();
    final title = '💛 برطمان السعادة • ${msg.title}';
    final fullBody = msg.body;
    final expandedBody = msg.reflection != null
        ? '${msg.body}\n\n✨ ${msg.reflection}'
        : msg.body;

    try {
      await _plugin.show(
        891,
        title,
        fullBody,
        _buildHappinessJarNotificationDetails(
          title: title,
          expandedBody: expandedBody,
        ),
      );
    } catch (e) {
      if (!_isInvalidSoundError(e)) rethrow;
      await _plugin.show(
        891,
        title,
        fullBody,
        _buildHappinessJarNotificationDetails(
          title: title,
          expandedBody: expandedBody,
          useCustomSound: false,
        ),
      );
    }
  }

  Future<void> scheduleKhatmahDailyReminder({
    KhatmahReminderSettings? settings,
  }) async {
    await _ensureInitialized();
    final reminder =
        settings ?? await KhatmahPlannerService.loadReminderSettings();

    for (int i = 0; i <= 20; i++) {
      await _plugin.cancel(_khatmahReminderStartId + i);
    }

    if (!reminder.enabled) return;

    final plan = await KhatmahPlannerService.loadPlan();
    final now = tz.TZDateTime.now(tz.local);
    int scheduledCount = 0;

    for (int dayOffset = 0;
        dayOffset <= _khatmahDaysAhead &&
            scheduledCount < _khatmahDaysAhead;
        dayOffset++) {
      final candidate = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + dayOffset,
        reminder.hour,
        reminder.minute,
      );

      if (candidate.isBefore(now.add(const Duration(seconds: 5)))) {
        continue;
      }

      final dayDate = DateTime(candidate.year, candidate.month, candidate.day);
      final body = plan != null
          ? plan.getTodayRequirement(now: dayDate)
          : 'لا تنسَ وردك اليومي من القرآن الكريم، ولو صفحات يسيرة تداوم عليها.';
      const title = '📖 موعد وردك القرآني اليومي';

      await _safeZonedSchedule(
        _khatmahReminderStartId + scheduledCount,
        title,
        body,
        candidate,
        _buildKhatmahNotificationDetails(title: title, expandedBody: body),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        invalidSoundFallback: _buildKhatmahNotificationDetails(
          title: title,
          expandedBody: body,
          useCustomSound: false,
        ),
      );
      scheduledCount++;
    }
  }

  NotificationDetails _buildKhatmahNotificationDetails({
    required String title,
    required String expandedBody,
    bool useCustomSound = true,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        khatmahChannelId,
        'تذكير ورد الختمة اليومي',
        channelDescription: 'تذكير يومي بمتابعة ورد القرآن الكريم وخطة الختمة',
        importance: Importance.max,
        priority: Priority.max,
        sound: useCustomSound
            ? const RawResourceAndroidNotificationSound(dhikrSound)
            : null,
        playSound: true,
        styleInformation: BigTextStyleInformation(
          expandedBody,
          contentTitle: title,
          summaryText: 'متابع الختمة 📖',
        ),
        visibility: NotificationVisibility.public,
      ),
    );
  }

  NotificationDetails _buildHappinessJarNotificationDetails({
    required String title,
    required String expandedBody,
    bool useCustomSound = true,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        happinessJarChannelId,
        'برطمان السعادة اليومي',
        channelDescription: 'رسالة يومية مبهجة تسعد قلبك من برطمان السعادة',
        importance: Importance.max,
        priority: Priority.max,
        sound: useCustomSound
            ? const RawResourceAndroidNotificationSound(dhikrSound)
            : null,
        playSound: true,
        styleInformation: BigTextStyleInformation(
          expandedBody,
          contentTitle: title,
          summaryText: 'برطمان السعادة 💛',
        ),
        visibility: NotificationVisibility.public,
      ),
    );
  }

  Future<void> showCommunityPostApprovedNotification({
    required String postId,
    required String contentSnippet,
  }) async {
    const title = 'بُشرى خير ✨ تمت الموافقة على خاطرتك';
    final clean = contentSnippet.replaceAll(RegExp(r'\s+'), ' ').trim();
    final preview =
        clean.length > 90 ? '${clean.substring(0, 90)}...' : clean;
    final body = preview.isEmpty
        ? 'تم نشر خاطرتك بنجاح في صفحة خواطر الخير.'
        : 'تم نشر خاطرتك في خواطر الخير: «$preview»';
    final notifId = 9000 + (postId.hashCode.abs() % 900);

    await _showChimeNotification(
      notifId: notifId,
      title: title,
      body: body,
      channelName: 'خواطر الخير',
      bannerChannelName: 'تنبيهات خواطر الخير',
    );
  }

  Future<void> showInboxNotificationAlert({
    required String notificationId,
    required String title,
    required String body,
  }) async {
    final cleanBody = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    final notifId = 10000 + (notificationId.hashCode.abs() % 900);
    await _showChimeNotification(
      notifId: notifId,
      title: title,
      body: cleanBody,
      channelName: 'إشعارات رفيق المسلم',
      bannerChannelName: 'تنبيهات رفيق المسلم',
    );
  }

  Future<void> _showChimeNotification({
    required int notifId,
    required String title,
    required String body,
    required String channelName,
    required String bannerChannelName,
  }) async {
    await _ensureInitialized();
    bool nativeChimePlayed = false;
    try {
      nativeChimePlayed = await _nativeAdhanChannel
              .invokeMethod<bool>('playCommunityChime')
              .timeout(const Duration(seconds: 2)) ??
          false;
    } catch (_) {}

    if (nativeChimePlayed) {
      await _plugin.show(
        notifId,
        title,
        body,
        _buildCommunityNotificationDetails(
          channelId: communityBannerChannelId,
          channelName: bannerChannelName,
          title: title,
          expandedBody: body,
          useCustomSound: false,
          playSound: false,
        ),
      );
      return;
    }

    try {
      await _plugin.show(
        notifId,
        title,
        body,
        _buildCommunityNotificationDetails(
          channelId: communityChannelId,
          channelName: channelName,
          title: title,
          expandedBody: body,
        ),
      );
    } catch (e) {
      if (!_isInvalidSoundError(e)) rethrow;
      await _plugin.show(
        notifId,
        title,
        body,
        _buildCommunityNotificationDetails(
          channelId: communityChannelId,
          channelName: channelName,
          title: title,
          expandedBody: body,
          useCustomSound: false,
        ),
      );
    }
  }

  NotificationDetails _buildCommunityNotificationDetails({
    required String channelId,
    required String channelName,
    required String title,
    required String expandedBody,
    bool useCustomSound = true,
    bool playSound = true,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: 'إشعارات قبول ونشر الخواطر في خواطر الخير',
        importance: Importance.max,
        priority: Priority.max,
        sound: (playSound && useCustomSound)
            ? const RawResourceAndroidNotificationSound(communitySound)
            : null,
        playSound: playSound,
        styleInformation: BigTextStyleInformation(
          expandedBody,
          contentTitle: title,
          summaryText: 'خواطر الخير 🤍',
        ),
        visibility: NotificationVisibility.public,
      ),
    );
  }

  Future<void> scheduleCommunityPendingCheckAlarm() async {
    try {
      await AndroidAlarmManager.periodic(
        const Duration(minutes: 15),
        communityApprovalAlarmId,
        CommunityService.checkPendingApprovalsBackground,
        exact: false,
        wakeup: false,
        rescheduleOnReboot: true,
      );
    } catch (e) {
      debugPrint('Error scheduling community approval alarm: $e');
    }
  }

  Future<void> cancelCommunityPendingCheckAlarm() async {
    try {
      await AndroidAlarmManager.cancel(communityApprovalAlarmId);
    } catch (e) {
      debugPrint('Error canceling community approval alarm: $e');
    }
  }

  Future<void> _playNativeAdhanNow(String prayerKey, String prayerName,
      int soundType, String moazzenId) async {
    if (RadioService().isPlaying) {
      await RadioService().pause();
    }
    await _nativeAdhanChannel.invokeMethod<void>('playNow', {
      'prayerKey': prayerKey,
      'prayerName': prayerName,
      'soundType': soundType,
      'moazzenId': moazzenId,
    });
  }
}
