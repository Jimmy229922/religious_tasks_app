import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:adhan/adhan.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart' as overlay;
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
      'notification_channels_v19';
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
  static const int _dhikrScheduleWindowMinutes = 48 * 60;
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

  static const List<String> _dhikrTitles = [
    'رِسَالَةٌ لَكَ ✨',
    'طَهِّرْ لِسَانَكَ 🤍',
    'دَقَائِقُ مِنْ وَقْتِكَ 🌿',
    'زَادُكَ لِلْآخِرَةِ 🕌',
    'هَمْسَةٌ إِيمَانِيَّةٌ 🌙',
    'ذِكْرٌ وَأَجْرٌ 📿',
    'نَفَحَاتُ الذِّكْرِ 🕊️',
    'تَذْكِرَةٌ لِلْقَلْبِ 💛',
    'بَرَكَةُ يَوْمِكَ 🌸',
    'غِرَاسُ الْجَنَّةِ 🌴',
  ];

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
    final sharedPrefs = await SharedPreferences.getInstance();
    if (!forceReschedule) {
      final lastSyncMs = sharedPrefs.getInt(_lastRecurringSyncMsKey) ?? 0;
      final elapsedMs = DateTime.now().millisecondsSinceEpoch - lastSyncMs;
      if (elapsedMs >= 0 && elapsedMs < _recurringSyncCooldown.inMilliseconds) {
        return;
      }
    }
    final preferences = await _preferencesService.load();
    await scheduleMorningEveningAthkar(settings: preferences);
    await scheduleSalawatNotifications(
        settings: preferences,
        forceReschedule: forceReschedule,
        resyncDhikr: false);
    await scheduleDhikrNotifications(
        settings: preferences, forceReschedule: forceReschedule);
    await scheduleHappinessJarNotifications(settings: preferences);
    await scheduleKhatmahDailyReminder();
    await sharedPrefs.setInt(
      _lastRecurringSyncMsKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> scheduleMorningEveningAthkar({
    NotificationPreferences? settings,
  }) async {
    await _ensureInitialized();
    await _plugin.cancel(_morningAthkarNotificationId);
    await _plugin.cancel(_eveningAthkarNotificationId);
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
    } catch (e) {
      debugPrint("Failed to reschedule prayers in background: $e");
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
    final now = tz.TZDateTime.now(tz.local);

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

        final tzPrayerTime = tz.TZDateTime.from(prayerTime, tz.local);
        final isPrayerInFuture = !tzPrayerTime.isBefore(now);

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
        if (reminderTime.isAfter(now)) {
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
          if (postTime.isAfter(now)) {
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

    await _scheduleAthkarBubbleAlarms(
      today: today,
      tomorrow: tomorrow,
      preferences: preferences,
    );
  }

  Future<bool> rescheduleAthkarAlarmsOnly({
    PrayerTimes? prayerTimes,
    bool awaitCloudSync = false,
  }) async {
    try {
      await _ensureInitialized();
      final preferences = await _preferencesService.load();
      final hasCustomMorning = preferences.morningAthkarHour != null &&
          preferences.morningAthkarMinute != null;
      final hasCustomEvening = preferences.eveningAthkarHour != null &&
          preferences.eveningAthkarMinute != null;

      PrayerTimes? today = prayerTimes;
      PrayerTimes? tomorrow;

      if (hasCustomMorning && hasCustomEvening) {
        return await _scheduleAthkarBubbleAlarms(
          today: today,
          tomorrow: tomorrow,
          preferences: preferences,
          awaitCloudSync: awaitCloudSync,
        );
      }

      if (today != null) {
        final nextDay = DateTime.now().add(const Duration(days: 1));
        tomorrow = PrayerTimes(
          today.coordinates,
          DateComponents(nextDay.year, nextDay.month, nextDay.day),
          today.calculationParameters,
        );
      } else {
        final prefs = await SharedPreferences.getInstance();
        final lat = double.tryParse(prefs.getString('last_latitude') ?? '');
        final lng = double.tryParse(prefs.getString('last_longitude') ?? '');
        if (lat != null && lng != null) {
          final coordinates = Coordinates(lat, lng);
          final savedMethod = prefs.getString('calculation_method');
          CalculationMethod method = CalculationMethod.egyptian;
          if (savedMethod != null) {
            try {
              method = CalculationMethod.values
                  .firstWhere((e) => e.name == savedMethod);
            } catch (_) {}
          }
          final params = method.getParameters();
          params.madhab = Madhab.shafi;
          params.adjustments.fajr = preferences.getPrayerOffset('fajr');
          params.adjustments.asr = preferences.getPrayerOffset('asr');
          today = PrayerTimes.today(coordinates, params);
          final nextDay = DateTime.now().add(const Duration(days: 1));
          tomorrow = PrayerTimes(
            coordinates,
            DateComponents(nextDay.year, nextDay.month, nextDay.day),
            params,
          );
        }
      }

      return await _scheduleAthkarBubbleAlarms(
        today: today,
        tomorrow: tomorrow,
        preferences: preferences,
        awaitCloudSync: awaitCloudSync,
      );
    } catch (e) {
      debugPrint('Error rescheduling Athkar alarms only: $e');
      return false;
    }
  }

  Future<bool> _scheduleAthkarBubbleAlarms({
    required PrayerTimes? today,
    required PrayerTimes? tomorrow,
    required NotificationPreferences preferences,
    bool awaitCloudSync = false,
  }) async {
    try {
      final now = DateTime.now();
      await AndroidAlarmManager.cancel(_morningBubbleAlarmId);
      await AndroidAlarmManager.cancel(_eveningBubbleAlarmId);

      DateTime morningAt;
      if (preferences.morningAthkarHour != null &&
          preferences.morningAthkarMinute != null) {
        morningAt = DateTime(
          now.year,
          now.month,
          now.day,
          preferences.morningAthkarHour!,
          preferences.morningAthkarMinute!,
        );
        if (!morningAt.isAfter(now)) {
          morningAt = morningAt.add(const Duration(days: 1));
        }
      } else if (today != null) {
        morningAt = today.fajr.isAfter(now)
            ? today.fajr
            : (tomorrow?.fajr ?? today.fajr.add(const Duration(days: 1)));
      } else {
        morningAt = DateTime(now.year, now.month, now.day, 5, 0);
        if (!morningAt.isAfter(now)) {
          morningAt = morningAt.add(const Duration(days: 1));
        }
      }
      DateTime eveningAt;
      if (preferences.eveningAthkarHour != null &&
          preferences.eveningAthkarMinute != null) {
        eveningAt = DateTime(
          now.year,
          now.month,
          now.day,
          preferences.eveningAthkarHour!,
          preferences.eveningAthkarMinute!,
        );
        if (!eveningAt.isAfter(now)) {
          eveningAt = eveningAt.add(const Duration(days: 1));
        }
      } else if (today != null) {
        eveningAt = today.asr.isAfter(now)
            ? today.asr
            : (tomorrow?.asr ?? today.asr.add(const Duration(days: 1)));
      } else {
        eveningAt = DateTime(now.year, now.month, now.day, 15, 0);
        if (!eveningAt.isAfter(now)) {
          eveningAt = eveningAt.add(const Duration(days: 1));
        }
      }

      DateTime? surahMulkAt;
      int surahMulkAtMillis = 0;
      if (preferences.surahMulkBubbleEnabled) {
        var mulkCandidate = DateTime(
          now.year,
          now.month,
          now.day,
          preferences.surahMulkHour,
          preferences.surahMulkMinute,
        );
        if (!mulkCandidate.isAfter(now)) {
          mulkCandidate = mulkCandidate.add(const Duration(days: 1));
        }
        surahMulkAt = mulkCandidate;
        surahMulkAtMillis = mulkCandidate
            .add(const Duration(seconds: 12))
            .millisecondsSinceEpoch;
      }

      String toUtcHhmm(DateTime dt) {
        final utc = dt.toUtc();
        return '${utc.hour.toString().padLeft(2, '0')}:${utc.minute.toString().padLeft(2, '0')}';
      }

      await _nativeAdhanChannel.invokeMethod<void>(
        'scheduleAthkarAutoAlarms',
        {
          'morningAtMillis': morningAt
              .add(const Duration(seconds: 12))
              .millisecondsSinceEpoch,
          'eveningAtMillis': eveningAt
              .add(const Duration(seconds: 12))
              .millisecondsSinceEpoch,
          'surahMulkAtMillis': surahMulkAtMillis,
        },
      );

      if (awaitCloudSync) {
        return await FcmPushService.instance.syncAthkarSchedule(
          morningEnabled: true,
          morningUtcHhmm: toUtcHhmm(morningAt),
          eveningEnabled: true,
          eveningUtcHhmm: toUtcHhmm(eveningAt),
          surahMulkEnabled: preferences.surahMulkBubbleEnabled,
          surahMulkUtcHhmm: surahMulkAt != null ? toUtcHhmm(surahMulkAt) : null,
          autoFullscreen: preferences.autoAthkarFullscreenEnabled,
          force: true,
        );
      }

      unawaited(
        FcmPushService.instance.syncAthkarSchedule(
          morningEnabled: true,
          morningUtcHhmm: toUtcHhmm(morningAt),
          eveningEnabled: true,
          eveningUtcHhmm: toUtcHhmm(eveningAt),
          surahMulkEnabled: preferences.surahMulkBubbleEnabled,
          surahMulkUtcHhmm: surahMulkAt != null ? toUtcHhmm(surahMulkAt) : null,
          autoFullscreen: preferences.autoAthkarFullscreenEnabled,
        ),
      );
      return false;
    } catch (e) {
      debugPrint('Error scheduling Athkar alarms: $e');
      return false;
    }
  }

  Future<void> scheduleDhikrNotifications({
    NotificationPreferences? settings,
    bool forceReschedule = false,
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
    if (!preferences.hourlyDhikrEnabled) {
      await closeDhikrOverlay();
      final wasActive = sharedPrefs.getBool('dhikr_alarms_active_v1') ?? true;
      if (wasActive) {
        await _cancelAllDhikrNotifications();
        await sharedPrefs.setBool('dhikr_alarms_active_v1', false);
      }
      return;
    }

    if (preferences.dhikrDisplayMode == DhikrDisplayMode.floatingOverlay) {
      final wasActive = sharedPrefs.getBool('dhikr_alarms_active_v1') ?? true;
      if (wasActive) {
        await _cancelAllDhikrNotifications();
        await sharedPrefs.setBool('dhikr_alarms_active_v1', false);
      }
      final floatingInterval = preferences.hourlyDhikrIntervalMinutes < 5
          ? 5
          : preferences.hourlyDhikrIntervalMinutes;
      await AndroidAlarmManager.periodic(
        Duration(minutes: floatingInterval),
        _dhikrAlarmId,
        dhikrAlarmCallback,
        exact: false,
        wakeup: false,
        rescheduleOnReboot: true,
      );
      return;
    }

    await closeDhikrOverlay();
    await sharedPrefs.setBool('dhikr_alarms_active_v1', true);

    if (shouldInitCycle) {
      final now = tz.TZDateTime.now(tz.local);
      await sharedPrefs.setInt(
          dhikrCycleStartTimeKey, now.millisecondsSinceEpoch);
      await sharedPrefs.setInt(
          'saved_dhikr_interval', preferences.hourlyDhikrIntervalMinutes);

      await _cancelAllDhikrNotifications();
    }

    final now = tz.TZDateTime.now(tz.local);
    final intervalMinutes = preferences.hourlyDhikrIntervalMinutes;

    final cycleStartMillis = sharedPrefs.getInt(dhikrCycleStartTimeKey) ??
        now.millisecondsSinceEpoch;
    final cycleStart =
        tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, cycleStartMillis);
    final intervalSeconds = intervalMinutes * 60;
    final secondsSinceStart = now.difference(cycleStart).inSeconds;
    final elapsedCycles =
        secondsSinceStart < 0 ? 0 : (secondsSinceStart ~/ intervalSeconds);
    final lastGridPoint =
        cycleStart.add(Duration(seconds: elapsedCycles * intervalSeconds));

    int reqCount = (_dhikrScheduleWindowMinutes / intervalMinutes).ceil();
    final scheduleCount = reqCount > 64 ? 64 : reqCount;

    final pendingSlots = <({int id, tz.TZDateTime time})>[];
    for (var i = 1; i <= scheduleCount; i++) {
      final scheduledTime =
          lastGridPoint.add(Duration(minutes: intervalMinutes * i));
      if (scheduledTime.isBefore(now.add(const Duration(seconds: 5)))) continue;

      if (preferences.isInQuietHours(scheduledTime) ||
          _collidesWithSalawat(scheduledTime, preferences, sharedPrefs) ||
          _collidesWithDailyWindows(scheduledTime, preferences)) {
        await _plugin.cancel(_dhikrNotificationStartId + i - 1);
        continue;
      }

      pendingSlots.add((id: _dhikrNotificationStartId + i - 1, time: scheduledTime));
    }

    if (pendingSlots.isEmpty) return;

    final randomPhrases = await _drawRandomDhikrs(sharedPrefs, pendingSlots.length);
    final rng = _createSecureRandom();
    int? lastTitleIdx;

    for (var idx = 0; idx < pendingSlots.length; idx++) {
      final slot = pendingSlots[idx];
      final phrase = randomPhrases[idx];
      int titleIdx = rng.nextInt(_dhikrTitles.length);
      if (_dhikrTitles.length > 1 && titleIdx == lastTitleIdx) {
        titleIdx = (titleIdx + 1 + rng.nextInt(_dhikrTitles.length - 1)) %
            _dhikrTitles.length;
      }
      lastTitleIdx = titleIdx;

      await _safeZonedSchedule(
        slot.id,
        _dhikrTitles[titleIdx],
        phrase,
        slot.time,
        _buildDhikrNotificationDetails(phrase: phrase),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    }
  }

  bool _collidesWithDailyWindows(
    tz.TZDateTime candidate,
    NotificationPreferences preferences,
  ) {
    bool isCloseToTime(int hour, int minute) {
      final target = DateTime(
        candidate.year,
        candidate.month,
        candidate.day,
        hour,
        minute,
      );
      return candidate.difference(target).inSeconds.abs() <= 120;
    }

    if (preferences.happinessJarEnabled &&
        isCloseToTime(
            preferences.happinessJarHour, preferences.happinessJarMinute)) {
      return true;
    }
    if (preferences.morningAthkarHour != null &&
        preferences.morningAthkarMinute != null &&
        isCloseToTime(
            preferences.morningAthkarHour!, preferences.morningAthkarMinute!)) {
      return true;
    }
    if (preferences.eveningAthkarHour != null &&
        preferences.eveningAthkarMinute != null &&
        isCloseToTime(
            preferences.eveningAthkarHour!, preferences.eveningAthkarMinute!)) {
      return true;
    }
    if (preferences.surahMulkBubbleEnabled &&
        isCloseToTime(preferences.surahMulkHour, preferences.surahMulkMinute)) {
      return true;
    }
    return false;
  }

  bool _collidesWithSalawat(
    tz.TZDateTime candidate,
    NotificationPreferences preferences,
    SharedPreferences sharedPrefs,
  ) {
    if (!preferences.salawatReminderEnabled) return false;
    final salawatIntervalMin = preferences.salawatIntervalMinutes;
    if (salawatIntervalMin <= 0) return false;
    final salawatStartMillis = sharedPrefs.getInt(salawatCycleStartTimeKey);
    if (salawatStartMillis == null) return false;

    final intervalSec = salawatIntervalMin * 60;
    final diffSec =
        ((candidate.millisecondsSinceEpoch - salawatStartMillis) / 1000)
            .round();
    final mod = ((diffSec % intervalSec) + intervalSec) % intervalSec;
    final nearestDistSec = mod < (intervalSec - mod) ? mod : (intervalSec - mod);
    return nearestDistSec <= 90;
  }

  Future<void> _cancelAllDhikrNotifications() async {
    try {
      for (int i = 0; i < 64; i++) {
        await _plugin.cancel(_dhikrNotificationStartId + i);
      }
    } catch (e) {
      debugPrint('Error canceling dhikr notifications: $e');
    }
  }

  @pragma('vm:entry-point')
  static Future<void> dhikrAlarmCallback() async {
    try {
      final sharedPrefs = await SharedPreferences.getInstance();
      try {
        await sharedPrefs.reload();
      } catch (_) {}
      final prefs = await NotificationPreferencesService().load();
      if (!prefs.hourlyDhikrEnabled ||
          prefs.dhikrDisplayMode != DhikrDisplayMode.floatingOverlay) {
        return;
      }
      if (prefs.isInQuietHours(DateTime.now())) {
        return;
      }
      final drawn = await _drawRandomDhikrs(sharedPrefs, 1);
      final phrase = drawn.isNotEmpty ? drawn.first : 'سُبْحَانَ اللَّهِ';
      await _showFloatingDhikrText(phrase);
    } catch (e) {
      debugPrint("Dhikr alarm callback failed: $e");
    }
  }

  Future<bool> ensureFloatingDhikrPermission() async {
    try {
      if (await overlay.FlutterOverlayWindow.isPermissionGranted()) return true;
      await overlay.FlutterOverlayWindow.requestPermission();
      return await overlay.FlutterOverlayWindow.isPermissionGranted();
    } catch (e) {
      return false;
    }
  }

  Future<void> closeDhikrOverlay() async {
    if (await overlay.FlutterOverlayWindow.isActive()) {
      await overlay.FlutterOverlayWindow.closeOverlay();
    }
  }

  static Future<void> _showFloatingDhikrText(String text) async {
    if (!(await overlay.FlutterOverlayWindow.isPermissionGranted())) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('active_overlay_mode_v1', 'DHIKR');

    if (await overlay.FlutterOverlayWindow.isActive()) {
      await overlay.FlutterOverlayWindow.shareData(text);
      return;
    }

    await overlay.FlutterOverlayWindow.showOverlay(
      enableDrag: true,
      overlayTitle: "الذكر اليومي",
      overlayContent: text,
      flag: overlay.OverlayFlag.defaultFlag,
      alignment: overlay.OverlayAlignment.topRight,
      visibility: overlay.NotificationVisibility.visibilityPublic,
      positionGravity: overlay.PositionGravity.right,
      height: 200,
      width: 800,
    );

    // Give some time for overlay to initialize before sharing data
    await Future.delayed(const Duration(milliseconds: 600));
    await overlay.FlutterOverlayWindow.shareData(text);
  }

  static Future<bool> showAthkarBubbleOverlay(String mode) async {
    try {
      if (!(await overlay.FlutterOverlayWindow.isPermissionGranted())) {
        return false;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('active_overlay_mode_v1', mode);

      if (await overlay.FlutterOverlayWindow.isActive()) {
        await overlay.FlutterOverlayWindow.closeOverlay();
        await Future.delayed(const Duration(milliseconds: 250));
      }

      await overlay.FlutterOverlayWindow.showOverlay(
        enableDrag: true,
        overlayTitle: switch (mode) {
          'ATHKAR_MORNING' => 'أذكار الصباح',
          'SURAH_MULK' => 'سورة الملك',
          _ => 'أذكار المساء',
        },
        overlayContent: mode,
        flag: overlay.OverlayFlag.defaultFlag,
        alignment: overlay.OverlayAlignment.topRight,
        visibility: overlay.NotificationVisibility.visibilityPublic,
        positionGravity: overlay.PositionGravity.none,
        startPosition: const overlay.OverlayPosition(2, 90),
        height: 320,
        width: 220,
      );

      await Future.delayed(const Duration(milliseconds: 400));
      await overlay.FlutterOverlayWindow.shareData(mode);
      return true;
    } catch (e) {
      debugPrint('Error showing Athkar bubble overlay: $e');
      return false;
    }
  }

  Future<bool> testAthkarBubbleOverlay(String mode) async {
    await _ensureInitialized();
    final granted = await ensureFloatingDhikrPermission();
    if (!granted) return false;
    return showAthkarBubbleOverlay(mode);
  }

  Future<bool> ensureExactAlarmPermission() async {
    try {
      final allowed = await _nativeAdhanChannel
              .invokeMethod<bool>('canScheduleExactAlarms') ??
          true;
      if (allowed) return true;
      await _nativeAdhanChannel.invokeMethod<void>('requestExactAlarmPermission');
      return false;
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

  Future<void> testDhikrNotification({
    bool respectSelectedMode = true,
  }) async {
    try {
      await _ensureInitialized();
      final sharedPrefs = await SharedPreferences.getInstance();
      final preferences = await _preferencesService.load();
      final drawn = await _drawRandomDhikrs(sharedPrefs, 1);
      final phrase = drawn.isNotEmpty ? drawn.first : _dhikrPhrases.first;
      final title =
          _dhikrTitles[_createSecureRandom().nextInt(_dhikrTitles.length)];

      if (respectSelectedMode &&
          preferences.dhikrDisplayMode == DhikrDisplayMode.floatingOverlay) {
        await _showFloatingDhikrText(phrase);
        return;
      }

      try {
        await _plugin.show(
          889,
          title,
          phrase,
          _buildDhikrNotificationDetails(
            phrase: phrase,
            fullScreenIntent: false,
          ),
        );
      } catch (e) {
        if (!_isInvalidSoundError(e)) rethrow;
        await _plugin.show(
          889,
          title,
          phrase,
          _buildDhikrNotificationDetails(
            phrase: phrase,
            useCustomSound: false,
            fullScreenIntent: false,
          ),
        );
      }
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

    bool intervalChanged = savedInterval != preferences.salawatIntervalMinutes;
    bool shouldInitCycle =
        savedStartTime == null || intervalChanged || forceReschedule;

    if (!preferences.salawatReminderEnabled) {
      final wasActive = sharedPrefs.getBool('salawat_alarms_active_v1') ?? true;
      if (wasActive) {
        await _cancelAllSalawatNotifications();
        await sharedPrefs.setBool('salawat_alarms_active_v1', false);
      }
      if (resyncDhikr && preferences.hourlyDhikrEnabled) {
        await scheduleDhikrNotifications(
            settings: preferences, forceReschedule: false);
      }
      return;
    }
    await sharedPrefs.setBool('salawat_alarms_active_v1', true);

    final dhikrStartMillis = sharedPrefs.getInt(dhikrCycleStartTimeKey);
    final halfOffsetMs =
        ((preferences.salawatIntervalMinutes * 60 * 1000) ~/ 2)
            .clamp(120000, 900000);
    final syncedWithDhikrOrigin = savedStartTime != null &&
        dhikrStartMillis != null &&
        (savedStartTime - dhikrStartMillis).abs() < 60000;

    if (shouldInitCycle || syncedWithDhikrOrigin) {
      final now = tz.TZDateTime.now(tz.local);
      final baseMillis = dhikrStartMillis != null &&
              (now.millisecondsSinceEpoch - dhikrStartMillis).abs() < 60000
          ? dhikrStartMillis + halfOffsetMs
          : (syncedWithDhikrOrigin
              ? savedStartTime + halfOffsetMs
              : now.millisecondsSinceEpoch + halfOffsetMs);
      await sharedPrefs.setInt(salawatCycleStartTimeKey, baseMillis);
      await sharedPrefs.setInt(
          'saved_salawat_interval', preferences.salawatIntervalMinutes);
      await _cancelAllSalawatNotifications();
    }

    final now = tz.TZDateTime.now(tz.local);
    final intervalMinutes = preferences.salawatIntervalMinutes;

    final cycleStartMillis = sharedPrefs.getInt(salawatCycleStartTimeKey) ??
        now.millisecondsSinceEpoch;
    final cycleStart =
        tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, cycleStartMillis);
    final intervalSeconds = intervalMinutes * 60;
    final secondsSinceStart = now.difference(cycleStart).inSeconds;
    final elapsedCycles =
        secondsSinceStart < 0 ? 0 : (secondsSinceStart ~/ intervalSeconds);
    final lastGridPoint =
        cycleStart.add(Duration(seconds: elapsedCycles * intervalSeconds));

    int reqCount = (_dhikrScheduleWindowMinutes / intervalMinutes).ceil();
    final scheduleCount = reqCount > 64 ? 64 : reqCount;

    for (var i = 1; i <= scheduleCount; i++) {
      final scheduledTime =
          lastGridPoint.add(Duration(minutes: intervalMinutes * i));
      if (scheduledTime.isBefore(now.add(const Duration(seconds: 5)))) continue;

      if (preferences.isInQuietHours(scheduledTime)) {
        await _plugin.cancel(_salawatNotificationStartId + i - 1);
        await _cancelNativeAdhan(_salawatNotificationStartId + i - 1);
        continue;
      }

      await _scheduleNativeAdhan(
        _salawatNotificationStartId + i - 1,
        'salawat',
        'الصلاة على النبي',
        scheduledTime.millisecondsSinceEpoch,
        99,
        'default',
      );
    }

    if (resyncDhikr && preferences.hourlyDhikrEnabled) {
      await scheduleDhikrNotifications(
          settings: preferences, forceReschedule: false);
    }
  }

  Future<void> _cancelAllSalawatNotifications() async {
    try {
      for (int i = 0; i < 64; i++) {
        await _plugin.cancel(_salawatNotificationStartId + i);
        await _cancelNativeAdhan(_salawatNotificationStartId + i);
      }
    } catch (e) {
      debugPrint('Error canceling salawat notifications: $e');
    }
  }

  Future<void> testSalawatNotification() async {
    try {
      await _ensureInitialized();
      await _nativeAdhanChannel.invokeMethod<void>('playSalawatNow');
    } catch (e, stack) {
      debugPrint('Error in testSalawatNotification: $e\n$stack');
      rethrow;
    }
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
    await AndroidAlarmManager.periodic(
      const Duration(hours: 4),
      DhikrBackgroundRefresher.refreshAlarmId,
      DhikrBackgroundRefresher.refreshCallback,
      exact: false,
      wakeup: false,
      rescheduleOnReboot: true,
    );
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
          dhikrChannelId,
          AppStrings.notificationDhikrChannelName,
          importance: Importance.max,
          sound: RawResourceAndroidNotificationSound(dhikrSound),
          playSound: true,
        ),
      );
    } catch (e) {
      if (!_isInvalidSoundError(e)) rethrow;
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          dhikrChannelId,
          AppStrings.notificationDhikrChannelName,
          importance: Importance.max,
          playSound: true,
        ),
      );
    }

    try {
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          salawatChannelId,
          'تنبيهات الصلاة على النبي',
          description: 'تنبيهات وصوت الصلاة على النبي ﷺ',
          importance: Importance.max,
          sound: RawResourceAndroidNotificationSound(salawatSound),
          playSound: true,
        ),
      );
    } catch (e) {
      if (!_isInvalidSoundError(e)) rethrow;
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          salawatChannelId,
          'تنبيهات الصلاة على النبي',
          description: 'تنبيهات وصوت الصلاة على النبي ﷺ',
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
          athkarWakeChannelId,
          'تذكير الأذكار وسورة الملك',
          description: 'إشعارات مواعيد أذكار الصباح والمساء وسورة الملك',
          importance: Importance.max,
          playSound: true,
        ),
      );
    } catch (_) {}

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
      final dynamic res = await FlutterTimezone.getLocalTimezone();
      final String timeZoneName =
          (res is String ? res : res.name.toString()).trim();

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
    try {
      await _plugin.zonedSchedule(id, title, body, scheduledDate, details,
          androidScheduleMode: androidScheduleMode,
          matchDateTimeComponents: matchDateTimeComponents);
    } catch (e) {
      if (_isInvalidSoundError(e)) {
        final fallbackDetails = invalidSoundFallback ??
            (body == null
                ? _buildDhikrNotificationDetails(useCustomSound: false)
                : _buildDhikrNotificationDetails(
                    phrase: body,
                    useCustomSound: false,
                  ));
        await _plugin.zonedSchedule(
            id, title, body, scheduledDate, fallbackDetails,
            androidScheduleMode: androidScheduleMode,
            matchDateTimeComponents: matchDateTimeComponents);
        return;
      }
      if (androidScheduleMode == AndroidScheduleMode.exactAllowWhileIdle) {
        await _plugin.zonedSchedule(id, title, body, scheduledDate, details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: matchDateTimeComponents);
        return;
      }
      rethrow;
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

  Future<void> _scheduleNativeAdhan(
      int requestCode,
      String prayerKey,
      String prayerName,
      int timeMillis,
      int soundType,
      String moazzenId) async {
    await _nativeAdhanChannel.invokeMethod<void>('schedule', {
      'requestCode': requestCode,
      'prayerKey': prayerKey,
      'prayerName': prayerName,
      'timeMillis': timeMillis,
      'soundType': soundType,
      'moazzenId': moazzenId,
    });
  }

  Future<void> _cancelNativeAdhan(int requestCode) async {
    await _nativeAdhanChannel
        .invokeMethod<void>('cancel', {'requestCode': requestCode});
  }

  Future<void> scheduleHappinessJarNotifications({
    NotificationPreferences? settings,
  }) async {
    await _ensureInitialized();
    final preferences = settings ?? await _preferencesService.load();

    for (int i = 0; i <= 20; i++) {
      await _plugin.cancel(_happinessJarNotificationStartId + i);
    }

    if (!preferences.happinessJarEnabled) return;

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
