enum AdhanSoundType {
  none,
  short,
  full,
}

enum DhikrDisplayMode {
  systemNotification,
  floatingOverlay,
}

class NotificationPreferences {
  final Map<String, bool> adhanEnabled;
  final Map<String, int> prayerOffsets;
  final AdhanSoundType adhanSoundType;
  final bool morningAthkarReminderEnabled;
  final bool eveningAthkarReminderEnabled;
  final int? morningAthkarHour;
  final int? morningAthkarMinute;
  final int? eveningAthkarHour;
  final int? eveningAthkarMinute;
  final bool autoAthkarFullscreenEnabled;
  final bool surahMulkBubbleEnabled;
  final int surahMulkHour;
  final int surahMulkMinute;
  final bool hourlyDhikrEnabled;
  final int hourlyDhikrIntervalMinutes;
  final DhikrDisplayMode dhikrDisplayMode;
  final bool quietHoursEnabled;
  final int quietHoursStartHour;
  final int quietHoursStartMinute;
  final int quietHoursEndHour;
  final int quietHoursEndMinute;
  final String selectedMoazzenId;
  final String selectedSalawatVoiceId;
  final bool salawatReminderEnabled;
  final int salawatIntervalMinutes;
  final bool stopAdhanOnVolumeButton;
  final bool stopSalawatOnVolumeButton;
  final bool happinessJarEnabled;
  final int happinessJarHour;
  final int happinessJarMinute;
  final int preAdhanReminderMinutes;
  final bool postAdhanReminderEnabled;
  final int postAdhanReminderMinutes;

  bool get floatingDhikrEnabled => hourlyDhikrEnabled;

  const NotificationPreferences({
    required this.adhanEnabled,
    required this.prayerOffsets,
    required this.adhanSoundType,
    required this.morningAthkarReminderEnabled,
    required this.eveningAthkarReminderEnabled,
    this.morningAthkarHour,
    this.morningAthkarMinute,
    this.eveningAthkarHour,
    this.eveningAthkarMinute,
    this.autoAthkarFullscreenEnabled = false,
    this.surahMulkBubbleEnabled = false,
    this.surahMulkHour = 22,
    this.surahMulkMinute = 0,
    required this.hourlyDhikrEnabled,
    required this.hourlyDhikrIntervalMinutes,
    this.dhikrDisplayMode = DhikrDisplayMode.floatingOverlay,
    this.quietHoursEnabled = false,
    this.quietHoursStartHour = 23,
    this.quietHoursStartMinute = 0,
    this.quietHoursEndHour = 5,
    this.quietHoursEndMinute = 0,
    required this.selectedMoazzenId,
    this.selectedSalawatVoiceId = 'default',
    required this.salawatReminderEnabled,
    required this.salawatIntervalMinutes,
    required this.stopAdhanOnVolumeButton,
    required this.stopSalawatOnVolumeButton,
    required this.happinessJarEnabled,
    required this.happinessJarHour,
    required this.happinessJarMinute,
    this.preAdhanReminderMinutes = 5,
    this.postAdhanReminderEnabled = true,
    this.postAdhanReminderMinutes = 15,
  });

  factory NotificationPreferences.defaults() {
    return const NotificationPreferences(
      adhanEnabled: {
        'fajr': true,
        'sunrise': false,
        'dhuhr': true,
        'asr': true,
        'maghrib': true,
        'isha': true,
      },
      prayerOffsets: {
        'fajr': 0,
        'sunrise': 0,
        'dhuhr': 0,
        'asr': 0,
        'maghrib': 0,
        'isha': 0,
      },
      adhanSoundType: AdhanSoundType.full,
      morningAthkarReminderEnabled: true,
      eveningAthkarReminderEnabled: true,
      autoAthkarFullscreenEnabled: false,
      surahMulkBubbleEnabled: true,
      surahMulkHour: 22,
      surahMulkMinute: 0,
      hourlyDhikrEnabled: true,
      hourlyDhikrIntervalMinutes: 10,
      dhikrDisplayMode: DhikrDisplayMode.floatingOverlay,
      quietHoursEnabled: false,
      quietHoursStartHour: 23,
      quietHoursStartMinute: 0,
      quietHoursEndHour: 5,
      quietHoursEndMinute: 0,
      selectedMoazzenId: 'default',
      selectedSalawatVoiceId: 'default',
      salawatReminderEnabled: true,
      salawatIntervalMinutes: 15,
      stopAdhanOnVolumeButton: false,
      stopSalawatOnVolumeButton: false,
      happinessJarEnabled: true,
      happinessJarHour: 17,
      happinessJarMinute: 0,
      preAdhanReminderMinutes: 5,
      postAdhanReminderEnabled: true,
      postAdhanReminderMinutes: 15,
    );
  }

  bool isInQuietHours(DateTime dt) {
    if (!quietHoursEnabled) return false;
    final currentMin = dt.hour * 60 + dt.minute;
    final startMin = quietHoursStartHour * 60 + quietHoursStartMinute;
    final endMin = quietHoursEndHour * 60 + quietHoursEndMinute;
    if (startMin == endMin) return false;
    if (startMin < endMin) {
      return currentMin >= startMin && currentMin < endMin;
    }
    return currentMin >= startMin || currentMin < endMin;
  }

  NotificationPreferences copyWith({
    Map<String, bool>? adhanEnabled,
    Map<String, int>? prayerOffsets,
    AdhanSoundType? adhanSoundType,
    bool? morningAthkarReminderEnabled,
    bool? eveningAthkarReminderEnabled,
    int? morningAthkarHour,
    int? morningAthkarMinute,
    int? eveningAthkarHour,
    int? eveningAthkarMinute,
    bool clearMorningTime = false,
    bool clearEveningTime = false,
    bool? autoAthkarFullscreenEnabled,
    bool? surahMulkBubbleEnabled,
    int? surahMulkHour,
    int? surahMulkMinute,
    bool? hourlyDhikrEnabled,
    int? hourlyDhikrIntervalMinutes,
    DhikrDisplayMode? dhikrDisplayMode,
    bool? quietHoursEnabled,
    int? quietHoursStartHour,
    int? quietHoursStartMinute,
    int? quietHoursEndHour,
    int? quietHoursEndMinute,
    String? selectedMoazzenId,
    String? selectedSalawatVoiceId,
    bool? salawatReminderEnabled,
    int? salawatIntervalMinutes,
    bool? stopAdhanOnVolumeButton,
    bool? stopSalawatOnVolumeButton,
    bool? happinessJarEnabled,
    int? happinessJarHour,
    int? happinessJarMinute,
    int? preAdhanReminderMinutes,
    bool? postAdhanReminderEnabled,
    int? postAdhanReminderMinutes,
  }) {
    return NotificationPreferences(
      adhanEnabled: adhanEnabled ?? this.adhanEnabled,
      prayerOffsets: prayerOffsets ?? this.prayerOffsets,
      adhanSoundType: adhanSoundType ?? this.adhanSoundType,
      morningAthkarReminderEnabled:
          morningAthkarReminderEnabled ?? this.morningAthkarReminderEnabled,
      eveningAthkarReminderEnabled:
          eveningAthkarReminderEnabled ?? this.eveningAthkarReminderEnabled,
      morningAthkarHour:
          clearMorningTime ? null : (morningAthkarHour ?? this.morningAthkarHour),
      morningAthkarMinute: clearMorningTime
          ? null
          : (morningAthkarMinute ?? this.morningAthkarMinute),
      eveningAthkarHour:
          clearEveningTime ? null : (eveningAthkarHour ?? this.eveningAthkarHour),
      eveningAthkarMinute: clearEveningTime
          ? null
          : (eveningAthkarMinute ?? this.eveningAthkarMinute),
      autoAthkarFullscreenEnabled:
          autoAthkarFullscreenEnabled ?? this.autoAthkarFullscreenEnabled,
      surahMulkBubbleEnabled:
          surahMulkBubbleEnabled ?? this.surahMulkBubbleEnabled,
      surahMulkHour: surahMulkHour ?? this.surahMulkHour,
      surahMulkMinute: surahMulkMinute ?? this.surahMulkMinute,
      hourlyDhikrEnabled: hourlyDhikrEnabled ?? this.hourlyDhikrEnabled,
      hourlyDhikrIntervalMinutes:
          hourlyDhikrIntervalMinutes ?? this.hourlyDhikrIntervalMinutes,
      dhikrDisplayMode: dhikrDisplayMode ?? this.dhikrDisplayMode,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStartHour: quietHoursStartHour ?? this.quietHoursStartHour,
      quietHoursStartMinute:
          quietHoursStartMinute ?? this.quietHoursStartMinute,
      quietHoursEndHour: quietHoursEndHour ?? this.quietHoursEndHour,
      quietHoursEndMinute: quietHoursEndMinute ?? this.quietHoursEndMinute,
      selectedMoazzenId: selectedMoazzenId ?? this.selectedMoazzenId,
      selectedSalawatVoiceId:
          selectedSalawatVoiceId ?? this.selectedSalawatVoiceId,
      salawatReminderEnabled:
          salawatReminderEnabled ?? this.salawatReminderEnabled,
      salawatIntervalMinutes:
          salawatIntervalMinutes ?? this.salawatIntervalMinutes,
      stopAdhanOnVolumeButton:
          stopAdhanOnVolumeButton ?? this.stopAdhanOnVolumeButton,
      stopSalawatOnVolumeButton:
          stopSalawatOnVolumeButton ?? this.stopSalawatOnVolumeButton,
      happinessJarEnabled: happinessJarEnabled ?? this.happinessJarEnabled,
      happinessJarHour: happinessJarHour ?? this.happinessJarHour,
      happinessJarMinute: happinessJarMinute ?? this.happinessJarMinute,
      preAdhanReminderMinutes:
          preAdhanReminderMinutes ?? this.preAdhanReminderMinutes,
      postAdhanReminderEnabled:
          postAdhanReminderEnabled ?? this.postAdhanReminderEnabled,
      postAdhanReminderMinutes:
          postAdhanReminderMinutes ?? this.postAdhanReminderMinutes,
    );
  }

  bool isAdhanEnabled(String prayerKey) => adhanEnabled[prayerKey] ?? true;
  int getPrayerOffset(String prayerKey) => prayerOffsets[prayerKey] ?? 0;
}
