import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_preferences.dart';

class NotificationPreferencesService {
  static const MethodChannel _nativeAdhanChannel =
      MethodChannel('religious_tasks_app/native_adhan');

  static const List<String> prayerKeys = [
    'fajr',
    'sunrise',
    'dhuhr',
    'asr',
    'maghrib',
    'isha',
  ];
  static const List<int> dhikrIntervalOptions = [5, 10, 15, 30, 60, 90, 120];
  static const List<int> salawatIntervalOptions = [5, 10, 15, 30, 45, 60, 90, 120];
  static const List<int> preAdhanReminderOptions = [5, 10, 15];
  static const List<int> postAdhanReminderOptions = [5, 10, 15];

  static const String adhanSoundTypeKey = 'adhan_sound_type_v1';
  static const String hourlyDhikrEnabledKey = 'hourly_dhikr_enabled_v1';
  static const String hourlyDhikrIntervalKey =
      'hourly_dhikr_interval_minutes_v1';
  static const String morningAthkarReminderEnabledKey =
      'morning_athkar_reminder_enabled_v1';
  static const String eveningAthkarReminderEnabledKey =
      'evening_athkar_reminder_enabled_v1';
  static const String morningAthkarHourKey = 'morning_athkar_hour_v1';
  static const String morningAthkarMinuteKey = 'morning_athkar_minute_v1';
  static const String eveningAthkarHourKey = 'evening_athkar_hour_v1';
  static const String eveningAthkarMinuteKey = 'evening_athkar_minute_v1';
  static const String autoAthkarFullscreenEnabledKey =
      'auto_athkar_fullscreen_enabled_v1';
  static const String surahMulkBubbleEnabledKey =
      'surah_mulk_bubble_enabled_v1';
  static const String surahMulkHourKey = 'surah_mulk_hour_v1';
  static const String surahMulkMinuteKey = 'surah_mulk_minute_v1';
  static const String dhikrDisplayModeKey = 'dhikr_display_mode_v1';
  static const String floatingDhikrEnabledKey = 'floating_dhikr_enabled_v1';
  static const String quietHoursEnabledKey = 'quiet_hours_enabled_v1';
  static const String quietHoursStartHourKey = 'quiet_hours_start_hour_v1';
  static const String quietHoursStartMinuteKey = 'quiet_hours_start_minute_v1';
  static const String quietHoursEndHourKey = 'quiet_hours_end_hour_v1';
  static const String quietHoursEndMinuteKey = 'quiet_hours_end_minute_v1';
  static const String selectedMoazzenIdKey = 'selected_moazzen_id_v1';
  static const String moazzenUserSelectedKey = 'moazzen_user_selected_v1';
  static const String selectedSalawatVoiceIdKey = 'selected_salawat_voice_id_v1';
  static const String salawatReminderEnabledKey = 'salawat_reminder_enabled_v1';
  static const String salawatIntervalKey = 'salawat_interval_minutes_v1';
  static const String stopAdhanOnVolumeButtonKey =
      'stop_adhan_on_volume_btn_v1';
  static const String stopSalawatOnVolumeButtonKey =
      'stop_salawat_on_volume_btn_v1';
  static const String happinessJarEnabledKey = 'happiness_jar_enabled_v1';
  static const String happinessJarHourKey = 'happiness_jar_hour_v1';
  static const String happinessJarMinuteKey = 'happiness_jar_minute_v1';
  static const String preAdhanReminderMinutesKey =
      'pre_adhan_reminder_minutes_v1';
  static const String postAdhanReminderEnabledKey =
      'post_adhan_reminder_enabled_v1';
  static const String postAdhanReminderMinutesKey =
      'post_adhan_reminder_minutes_v1';

  Future<NotificationPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    final defaults = NotificationPreferences.defaults();
    final adhanEnabled = <String, bool>{};
    final prayerOffsets = <String, int>{};
    final storedInterval = prefs.getInt(hourlyDhikrIntervalKey);
    final storedSalawatInterval = prefs.getInt(salawatIntervalKey);
    final soundTypeIndex =
        prefs.getInt(adhanSoundTypeKey) ?? AdhanSoundType.full.index;
    final adhanSoundType = AdhanSoundType
        .values[soundTypeIndex.clamp(0, AdhanSoundType.values.length - 1)];

    for (final prayerKey in prayerKeys) {
      adhanEnabled[prayerKey] = prefs.getBool('adhan_enabled_$prayerKey') ??
          (prayerKey != 'sunrise');
      prayerOffsets[prayerKey] =
          (prefs.getInt('prayer_offset_$prayerKey') ?? 0).clamp(-60, 60);
    }

    final stopAdhanOnVolume =
        prefs.getBool(stopAdhanOnVolumeButtonKey) ??
            defaults.stopAdhanOnVolumeButton;
    final stopSalawatOnVolume =
        prefs.getBool(stopSalawatOnVolumeButtonKey) ??
            defaults.stopSalawatOnVolumeButton;

    _syncVolumeStopSettingsToNative(
      stopAdhan: stopAdhanOnVolume,
      stopSalawat: stopSalawatOnVolume,
    );

    final bool hourlyEnabled =
        prefs.getBool(hourlyDhikrEnabledKey) ?? defaults.hourlyDhikrEnabled;
    const DhikrDisplayMode displayMode = DhikrDisplayMode.floatingOverlay;
    if (prefs.getInt(dhikrDisplayModeKey) != displayMode.index) {
      await prefs.setInt(dhikrDisplayModeKey, displayMode.index);
    }
    if (prefs.getBool(floatingDhikrEnabledKey) != hourlyEnabled) {
      await prefs.setBool(floatingDhikrEnabledKey, hourlyEnabled);
    }

    return defaults.copyWith(
      adhanEnabled: adhanEnabled,
      prayerOffsets: prayerOffsets,
      adhanSoundType: adhanSoundType,
      morningAthkarReminderEnabled:
          prefs.getBool(morningAthkarReminderEnabledKey) ??
              defaults.morningAthkarReminderEnabled,
      eveningAthkarReminderEnabled:
          prefs.getBool(eveningAthkarReminderEnabledKey) ??
              defaults.eveningAthkarReminderEnabled,
      morningAthkarHour: prefs.getInt(morningAthkarHourKey)?.clamp(0, 23),
      morningAthkarMinute: prefs.getInt(morningAthkarMinuteKey)?.clamp(0, 59),
      eveningAthkarHour: prefs.getInt(eveningAthkarHourKey)?.clamp(0, 23),
      eveningAthkarMinute: prefs.getInt(eveningAthkarMinuteKey)?.clamp(0, 59),
      autoAthkarFullscreenEnabled:
          prefs.getBool(autoAthkarFullscreenEnabledKey) ??
              defaults.autoAthkarFullscreenEnabled,
      surahMulkBubbleEnabled:
          prefs.getBool(surahMulkBubbleEnabledKey) ??
              defaults.surahMulkBubbleEnabled,
      surahMulkHour:
          (prefs.getInt(surahMulkHourKey) ?? defaults.surahMulkHour)
              .clamp(0, 23),
      surahMulkMinute:
          (prefs.getInt(surahMulkMinuteKey) ?? defaults.surahMulkMinute)
              .clamp(0, 59),
      hourlyDhikrEnabled: hourlyEnabled,
      hourlyDhikrIntervalMinutes: dhikrIntervalOptions.contains(storedInterval)
          ? storedInterval!
          : defaults.hourlyDhikrIntervalMinutes,
      dhikrDisplayMode: displayMode,
      quietHoursEnabled:
          prefs.getBool(quietHoursEnabledKey) ?? defaults.quietHoursEnabled,
      quietHoursStartHour:
          (prefs.getInt(quietHoursStartHourKey) ?? defaults.quietHoursStartHour)
              .clamp(0, 23),
      quietHoursStartMinute: (prefs.getInt(quietHoursStartMinuteKey) ??
              defaults.quietHoursStartMinute)
          .clamp(0, 59),
      quietHoursEndHour:
          (prefs.getInt(quietHoursEndHourKey) ?? defaults.quietHoursEndHour)
              .clamp(0, 23),
      quietHoursEndMinute: (prefs.getInt(quietHoursEndMinuteKey) ??
              defaults.quietHoursEndMinute)
          .clamp(0, 59),
      selectedMoazzenId:
          prefs.getString(selectedMoazzenIdKey) ?? defaults.selectedMoazzenId,
      selectedSalawatVoiceId: prefs.getString(selectedSalawatVoiceIdKey) ??
          defaults.selectedSalawatVoiceId,
      salawatReminderEnabled:
          prefs.getBool(salawatReminderEnabledKey) ??
              defaults.salawatReminderEnabled,
      salawatIntervalMinutes:
          salawatIntervalOptions.contains(storedSalawatInterval)
              ? storedSalawatInterval!
              : defaults.salawatIntervalMinutes,
      stopAdhanOnVolumeButton: stopAdhanOnVolume,
      stopSalawatOnVolumeButton: stopSalawatOnVolume,
      happinessJarEnabled:
          prefs.getBool(happinessJarEnabledKey) ?? defaults.happinessJarEnabled,
      happinessJarHour:
          (prefs.getInt(happinessJarHourKey) ?? defaults.happinessJarHour)
              .clamp(0, 23),
      happinessJarMinute:
          (prefs.getInt(happinessJarMinuteKey) ?? defaults.happinessJarMinute)
              .clamp(0, 59),
      preAdhanReminderMinutes: preAdhanReminderOptions
              .contains(prefs.getInt(preAdhanReminderMinutesKey))
          ? prefs.getInt(preAdhanReminderMinutesKey)!
          : defaults.preAdhanReminderMinutes,
      postAdhanReminderEnabled:
          prefs.getBool(postAdhanReminderEnabledKey) ??
              defaults.postAdhanReminderEnabled,
      postAdhanReminderMinutes: postAdhanReminderOptions
              .contains(prefs.getInt(postAdhanReminderMinutesKey))
          ? prefs.getInt(postAdhanReminderMinutesKey)!
          : defaults.postAdhanReminderMinutes,
    );
  }

  Future<void> setPreAdhanReminderMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    final safeMinutes =
        preAdhanReminderOptions.contains(minutes) ? minutes : 5;
    await prefs.setInt(preAdhanReminderMinutesKey, safeMinutes);
  }

  Future<void> setPostAdhanReminderEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(postAdhanReminderEnabledKey, value);
  }

  Future<void> setPostAdhanReminderMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    final safeMinutes =
        postAdhanReminderOptions.contains(minutes) ? minutes : 15;
    await prefs.setInt(postAdhanReminderMinutesKey, safeMinutes);
  }

  Future<void> setAdhanEnabled(String prayerKey, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('adhan_enabled_$prayerKey', value);
  }

  Future<void> setPrayerOffset(String prayerKey, int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('prayer_offset_$prayerKey', value.clamp(-60, 60));
  }

  Future<void> setAdhanSoundType(AdhanSoundType type) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(adhanSoundTypeKey, type.index);
  }

  Future<void> setMorningAthkarReminderEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(morningAthkarReminderEnabledKey, value);
  }

  Future<void> setEveningAthkarReminderEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(eveningAthkarReminderEnabledKey, value);
  }

  Future<void> setMorningAthkarTime(int? hour, int? minute) async {
    final prefs = await SharedPreferences.getInstance();
    if (hour == null || minute == null) {
      await prefs.remove(morningAthkarHourKey);
      await prefs.remove(morningAthkarMinuteKey);
    } else {
      await prefs.setInt(morningAthkarHourKey, hour.clamp(0, 23));
      await prefs.setInt(morningAthkarMinuteKey, minute.clamp(0, 59));
    }
  }

  Future<void> setSurahMulkBubbleEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(surahMulkBubbleEnabledKey, value);
  }

  Future<void> setSurahMulkTime(int hour, int minute) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(surahMulkHourKey, hour.clamp(0, 23));
    await prefs.setInt(surahMulkMinuteKey, minute.clamp(0, 59));
  }

  Future<void> setEveningAthkarTime(int? hour, int? minute) async {
    final prefs = await SharedPreferences.getInstance();
    if (hour == null || minute == null) {
      await prefs.remove(eveningAthkarHourKey);
      await prefs.remove(eveningAthkarMinuteKey);
    } else {
      await prefs.setInt(eveningAthkarHourKey, hour.clamp(0, 23));
      await prefs.setInt(eveningAthkarMinuteKey, minute.clamp(0, 59));
    }
  }

  Future<void> setAutoAthkarFullscreenEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(autoAthkarFullscreenEnabledKey, value);
  }

  Future<void> setHourlyDhikrEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(hourlyDhikrEnabledKey, value);
    await prefs.setInt(
      dhikrDisplayModeKey,
      DhikrDisplayMode.floatingOverlay.index,
    );
    await prefs.setBool(floatingDhikrEnabledKey, value);
  }

  Future<void> setHourlyDhikrIntervalMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(hourlyDhikrIntervalKey, minutes);
  }

  Future<void> setDhikrDisplayMode(DhikrDisplayMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      dhikrDisplayModeKey,
      DhikrDisplayMode.floatingOverlay.index,
    );
    final enabled = prefs.getBool(hourlyDhikrEnabledKey) ?? true;
    await prefs.setBool(floatingDhikrEnabledKey, enabled);
  }

  Future<void> setFloatingDhikrEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      dhikrDisplayModeKey,
      DhikrDisplayMode.floatingOverlay.index,
    );
    await prefs.setBool(hourlyDhikrEnabledKey, value);
    await prefs.setBool(floatingDhikrEnabledKey, value);
  }

  Future<void> setQuietHoursEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(quietHoursEnabledKey, value);
  }

  Future<void> setQuietHoursStart(int hour, int minute) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(quietHoursStartHourKey, hour.clamp(0, 23));
    await prefs.setInt(quietHoursStartMinuteKey, minute.clamp(0, 59));
  }

  Future<void> setQuietHoursEnd(int hour, int minute) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(quietHoursEndHourKey, hour.clamp(0, 23));
    await prefs.setInt(quietHoursEndMinuteKey, minute.clamp(0, 59));
  }

  Future<void> setSelectedMoazzenId(String moazzenId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(selectedMoazzenIdKey, moazzenId);
    await prefs.setBool(moazzenUserSelectedKey, true);
  }

  Future<void> setSelectedSalawatVoiceId(
    String voiceId, {
    String? filePath,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(selectedSalawatVoiceIdKey, voiceId);
    try {
      await _nativeAdhanChannel.invokeMethod<void>(
        'setSelectedSalawatVoice',
        <String, dynamic>{
          'voiceId': voiceId,
          'filePath': filePath,
        },
      );
    } catch (_) {}
  }

  Future<void> setSalawatReminderEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(salawatReminderEnabledKey, value);
  }

  Future<void> setSalawatIntervalMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(salawatIntervalKey, minutes);
  }

  Future<void> setStopAdhanOnVolumeButton(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(stopAdhanOnVolumeButtonKey, value);
    await _syncVolumeStopSettingsToNative(stopAdhan: value);
  }

  Future<void> setStopSalawatOnVolumeButton(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(stopSalawatOnVolumeButtonKey, value);
    await _syncVolumeStopSettingsToNative(stopSalawat: value);
  }

  Future<void> setHappinessJarEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(happinessJarEnabledKey, value);
  }

  Future<void> setHappinessJarTime(int hour, int minute) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(happinessJarHourKey, hour.clamp(0, 23));
    await prefs.setInt(happinessJarMinuteKey, minute.clamp(0, 59));
  }

  static bool? _lastSyncedStopAdhan;
  static bool? _lastSyncedStopSalawat;

  Future<void> _syncVolumeStopSettingsToNative({
    bool? stopAdhan,
    bool? stopSalawat,
  }) async {
    final nextAdhan = stopAdhan ?? _lastSyncedStopAdhan;
    final nextSalawat = stopSalawat ?? _lastSyncedStopSalawat;
    if (_lastSyncedStopAdhan != null &&
        _lastSyncedStopSalawat != null &&
        nextAdhan == _lastSyncedStopAdhan &&
        nextSalawat == _lastSyncedStopSalawat) {
      return;
    }
    try {
      await _nativeAdhanChannel.invokeMethod<void>(
        'setVolumeStopSettings',
        {
          if (stopAdhan != null) 'stopAdhanOnVolume': stopAdhan,
          if (stopSalawat != null) 'stopSalawatOnVolume': stopSalawat,
        },
      );
      if (stopAdhan != null) _lastSyncedStopAdhan = stopAdhan;
      if (stopSalawat != null) _lastSyncedStopSalawat = stopSalawat;
    } catch (_) {
      // Safe no-op on non-Android platforms or in unit tests
    }
  }
}
