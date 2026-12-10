enum AdhanSoundType {
  none,
  short,
  full,
}

class NotificationPreferences {
  final Map<String, bool> adhanEnabled;
  final Map<String, int> prayerOffsets; // Minutes offset for each prayer
  final AdhanSoundType adhanSoundType;
  final bool morningAthkarReminderEnabled;
  final bool eveningAthkarReminderEnabled;
  final int? morningAthkarHour;
  final int? morningAthkarMinute;
  final int? eveningAthkarHour;
  final int? eveningAthkarMinute;
  final bool hourlyDhikrEnabled;
  final int hourlyDhikrIntervalMinutes;
  final bool floatingDhikrEnabled;
  final String selectedMoazzenId;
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
    required this.hourlyDhikrEnabled,
    required this.hourlyDhikrIntervalMinutes,
    required this.floatingDhikrEnabled,
    required this.selectedMoazzenId,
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
      hourlyDhikrEnabled: true,
      hourlyDhikrIntervalMinutes: 10,
      floatingDhikrEnabled: false,
      selectedMoazzenId: 'default',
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
    bool? hourlyDhikrEnabled,
    int? hourlyDhikrIntervalMinutes,
    bool? floatingDhikrEnabled,
    String? selectedMoazzenId,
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
      hourlyDhikrEnabled: hourlyDhikrEnabled ?? this.hourlyDhikrEnabled,
      hourlyDhikrIntervalMinutes:
          hourlyDhikrIntervalMinutes ?? this.hourlyDhikrIntervalMinutes,
      floatingDhikrEnabled: floatingDhikrEnabled ?? this.floatingDhikrEnabled,
      selectedMoazzenId: selectedMoazzenId ?? this.selectedMoazzenId,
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
