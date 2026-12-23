import 'dart:math' as math;

import 'package:religious_tasks_app/features/community/models/verification_badge.dart';
import '../services/garden_theme_pack_service.dart';

enum GardenDhikrType {
  palm,
  tree,
  salawat,
  treasure,
  ikhlas;

  String get titleAr => switch (this) {
        GardenDhikrType.palm => 'نخلة في البستان 🌴',
        GardenDhikrType.tree => 'غراس الجنة 🌳',
        GardenDhikrType.salawat => 'ورود الصلاة على النبي ﷺ 🌸',
        GardenDhikrType.treasure => 'كنز الحوقلة 💎',
        GardenDhikrType.ikhlas => 'قصر سورة الإخلاص 🏰',
      };

  String get shortLabel => switch (this) {
        GardenDhikrType.palm => 'نخلة 🌴',
        GardenDhikrType.tree => 'شجرة 🌳',
        GardenDhikrType.salawat => 'ورود ﷺ 🌸',
        GardenDhikrType.treasure => 'كنز 💎',
        GardenDhikrType.ikhlas => 'قصر 🏰',
      };

  String get dhikrPhrase => switch (this) {
        GardenDhikrType.palm => 'سُبْحَانَ اللَّهِ الْعَظِيمِ وَبِحَمْدِهِ',
        GardenDhikrType.tree =>
          'سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ',
        GardenDhikrType.salawat =>
          'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ ﷺ',
        GardenDhikrType.treasure => 'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ',
        GardenDhikrType.ikhlas =>
          'قُلْ هُوَ اللَّهُ أَحَدٌ ﴿١﴾ اللَّهُ الصَّمَدُ ﴿٢﴾ لَمْ يَلِدْ وَلَمْ يُولَدْ ﴿٣﴾ وَلَمْ يَكُن لَّهُ كُفُوًا أَحَدٌ ﴿٤﴾',
      };

  String get hadithReference => switch (this) {
        GardenDhikrType.palm =>
          '«مَنْ قَالَ: سُبْحَانَ اللَّهِ الْعَظِيمِ وَبِحَمْدِهِ، غُرِسَتْ لَهُ نَخْلَةٌ فِي الْجَنَّةِ»',
        GardenDhikrType.tree =>
          '«إِنَّ الْجَنَّةَ طَيِّبَةُ التُّرْبَةِ، عَذْبَةُ الْمَاءِ، وَأَنَّهَا قِيعَانٌ، وَأَنَّ غِرَاسَهَا: سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ»',
        GardenDhikrType.salawat =>
          '«مَنْ صَلَّى عَلَيَّ وَاحِدَةً صَلَّى اللَّهُ عَلَيْهِ عَشْرًا» — ورودٌ مسكية وطيور نور في بستانك',
        GardenDhikrType.treasure =>
          '«لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ كَنْزٌ مِنْ كُنُوزِ الْجَنَّةِ»',
        GardenDhikrType.ikhlas =>
          '«مَنْ قَرَأَ قُلْ هُوَ اللَّهُ أَحَدٌ عَشْرَ مَرَّاتٍ بَنَى اللَّهُ لَهُ بَيْتًا فِي الْجَنَّةِ»',
      };

  int get defaultCooldownMs => switch (this) {
        GardenDhikrType.palm => 1200,
        GardenDhikrType.tree => 2000,
        GardenDhikrType.salawat => 2000,
        GardenDhikrType.treasure => 1300,
        GardenDhikrType.ikhlas => 4500,
      };

  String get iconEmoji => switch (this) {
        GardenDhikrType.palm => '🌴',
        GardenDhikrType.tree => '🌳',
        GardenDhikrType.salawat => '🌸',
        GardenDhikrType.treasure => '💎',
        GardenDhikrType.ikhlas => '🏰',
      };

  int get realmTarget => switch (this) {
        GardenDhikrType.palm => DhikrGardenProfile.realmPalmSpan,
        GardenDhikrType.tree => DhikrGardenProfile.realmTreeSpan,
        GardenDhikrType.salawat => DhikrGardenProfile.realmRoseSpan,
        GardenDhikrType.treasure => DhikrGardenProfile.realmTreasureSpan,
        GardenDhikrType.ikhlas => DhikrGardenProfile.realmPalaceSpan,
      };

  String get unitLabelAr => switch (this) {
        GardenDhikrType.palm => 'نخلة',
        GardenDhikrType.tree => 'شجرة',
        GardenDhikrType.salawat => 'صلاة',
        GardenDhikrType.treasure => 'كنز',
        GardenDhikrType.ikhlas => 'قصر',
      };

  String get clearRemainingLabelAr => switch (this) {
        GardenDhikrType.palm => 'نخلة (سبحان الله وبحمده)',
        GardenDhikrType.tree => 'شجرة (الباقيات الصالحات)',
        GardenDhikrType.salawat => 'صلاة على النبي ﷺ',
        GardenDhikrType.treasure => 'كنز الحوقلة',
        GardenDhikrType.ikhlas => 'قصر الإخلاص',
      };
}

enum GardenElementZone {
  palace,
  palm,
  tree,
  rose,
  treasure,
  river,
  bridge,
  fountain,
  lantern,
  waterfall,
  floralArch,
  light,
}

class GardenMilestoneHint {
  final String title;
  final int current;
  final int target;

  const GardenMilestoneHint({
    required this.title,
    required this.current,
    required this.target,
  });

  double get progress => target <= 0 ? 1.0 : (current / target).clamp(0.0, 1.0);
  int get remaining => (target - current).clamp(0, 1 << 30);
}

class GardenRealmDhikrProgress {
  final GardenDhikrType type;
  final int current;
  final int target;

  const GardenRealmDhikrProgress({
    required this.type,
    required this.current,
    required this.target,
  });

  int get cappedCurrent => current.clamp(0, target);
  int get extraCount => current > target ? current - target : 0;
  int get remaining => (target - current).clamp(0, 1 << 30);
  bool get isCompleted => current >= target;
  double get progress =>
      target <= 0 ? 1.0 : (current / target).clamp(0.0, 1.0);
}

class GardenDuaPreset {
  final String key;
  final String title;
  final String text;

  const GardenDuaPreset({
    required this.key,
    required this.title,
    required this.text,
  });

  static const List<GardenDuaPreset> presets = [
    GardenDuaPreset(
      key: 'baraka',
      title: '🤍 ما شاء الله، بارك الله لك',
      text: 'ما شاء الله لا قوة إلا بالله، بارك الله لك في ذكرك وغرسك وزادك من فضله.',
    ),
    GardenDuaPreset(
      key: 'mizan',
      title: '⚖️ أثقل الله به ميزانك',
      text: 'تقبل الله منك وجعله في ميزان حسناتك ورفع به درجاتك في عليين.',
    ),
    GardenDuaPreset(
      key: 'nur',
      title: '✨ أنار الله قلبك ودرْبك',
      text: 'أنار الله قلبك بالإيمان وبارك لك في بستانك وأسعدك في الدارين.',
    ),
    GardenDuaPreset(
      key: 'firdaws',
      title: '🌴 جمعنا الله في الفردوس',
      text: 'اللهم اجعله غرساً مباركاً واجمعنا وإياك في الفردوس الأعلى من غير حساب.',
    ),
  ];

  static GardenDuaPreset byKey(String key) {
    return presets.firstWhere(
      (p) => p.key == key,
      orElse: () => presets.first,
    );
  }
}

class GardenBlessingEntry {
  final String senderName;
  final String duaKey;
  final DateTime? createdAt;

  const GardenBlessingEntry({
    required this.senderName,
    required this.duaKey,
    this.createdAt,
  });

  factory GardenBlessingEntry.fromMap(Map<String, dynamic> map) {
    return GardenBlessingEntry(
      senderName: map['sender_name']?.toString() ?? 'أخ في الله',
      duaKey: map['dua_key']?.toString() ?? 'baraka',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'sender_name': senderName,
        'dua_key': duaKey,
        if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
      };
}

class GardenBadgeInfo {
  final String title;
  final String iconEmoji;
  final String description;
  final String unlockRequirement;
  final int currentProgress;
  final int targetProgress;
  final bool unlocked;

  const GardenBadgeInfo({
    required this.title,
    required this.iconEmoji,
    required this.description,
    required this.unlockRequirement,
    required this.currentProgress,
    required this.targetProgress,
    required this.unlocked,
  });

  double get progressRatio {
    if (targetProgress <= 0) return unlocked ? 1.0 : 0.0;
    return (currentProgress / targetProgress).clamp(0.0, 1.0);
  }
}

class DhikrGardenProfile {
  final String userId;
  final String displayName;
  final String intentionBanner;
  final bool isPublic;
  final AccountBadgeStatus badgeStatus;
  final int palmsCount;
  final int treesCount;
  final int salawatRosesCount;
  final int treasuresCount;
  final int palacesCount;
  final int ikhlasRemainder;
  final int rawatibPalacesCount;
  final int morningEveningCompletions;
  final int challengeTasbeehProgress;
  final int challengeRiversCount;
  final DateTime? kahfLightExpiresAt;
  final int nightLanternsCount;
  final int kahfCompletionsCount;
  final int totalScore;
  final int weeklyPoints;
  final int blessingsCount;
  final DateTime? lastWateredDate;
  final String seasonalTheme;
  final int shortCooldownMs;
  final int longCooldownMs;
  final List<GardenBlessingEntry> recentBlessings;
  final bool alreadyBlessedToday;
  final Map<int, Map<String, int>> realmBaselines;
  final int spamMaxRapidTaps;
  final int spamBanMinutes;
  final DateTime? spamBanUntil;
  final int spamBanCount;
  final int spamBanStage;
  final bool isPermanentlyBanned;
  final int lastBanDurationMinutes;
  final String lastBanReason;
  final DateTime? unbannedAt;
  final DateTime? serverNow;
  final String? serverToday;
  final String? lastRawatibDate;
  final String? lastMorningDate;
  final String? lastEveningDate;
  final String? lastNightDate;
  final String? lastKahfDate;

  const DhikrGardenProfile({
    this.userId = '',
    this.displayName = 'ذاكر لله',
    this.intentionBanner = '',
    this.isPublic = true,
    this.badgeStatus = AccountBadgeStatus.none,
    this.palmsCount = 0,
    this.treesCount = 0,
    this.salawatRosesCount = 0,
    this.treasuresCount = 0,
    this.palacesCount = 0,
    this.ikhlasRemainder = 0,
    this.rawatibPalacesCount = 0,
    this.morningEveningCompletions = 0,
    this.challengeTasbeehProgress = 0,
    this.challengeRiversCount = 0,
    this.kahfLightExpiresAt,
    this.nightLanternsCount = 0,
    this.kahfCompletionsCount = 0,
    this.totalScore = 0,
    this.weeklyPoints = 0,
    this.blessingsCount = 0,
    this.lastWateredDate,
    this.seasonalTheme = 'auto',
    this.shortCooldownMs = 1200,
    this.longCooldownMs = 2000,
    this.recentBlessings = const [],
    this.alreadyBlessedToday = false,
    this.realmBaselines = const {},
    this.spamMaxRapidTaps = 6,
    this.spamBanMinutes = 5,
    this.spamBanUntil,
    this.spamBanCount = 0,
    this.spamBanStage = 0,
    this.isPermanentlyBanned = false,
    this.lastBanDurationMinutes = 0,
    this.lastBanReason = '',
    this.unbannedAt,
    this.serverNow,
    this.serverToday,
    this.lastRawatibDate,
    this.lastMorningDate,
    this.lastEveningDate,
    this.lastNightDate,
    this.lastKahfDate,
  });

  int get totalPlantings =>
      palmsCount + treesCount + salawatRosesCount + treasuresCount + palacesCount;

  bool get hasBaseRiver => morningEveningCompletions >= 1;

  int get challengeTasbeehRemaining => 100 - challengeTasbeehProgress.clamp(0, 99);

  int get athkarRiverCompletions =>
      (morningEveningCompletions - challengeRiversCount).clamp(0, 1 << 30);

  static String formatYmd(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  static String? _parseDateKey(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.length >= 10) {
      return s.substring(0, 10);
    }
    return null;
  }

  String effectiveTodayKey([Duration clockOffset = Duration.zero]) {
    final effectiveNow = DateTime.now().add(clockOffset);
    final srvToday = serverToday;
    final srvNow = serverNow;
    if (srvToday != null && srvToday.isNotEmpty) {
      if (srvNow == null) return srvToday;
      final sameLocalDay = effectiveNow.year == srvNow.year &&
          effectiveNow.month == srvNow.month &&
          effectiveNow.day == srvNow.day;
      if (sameLocalDay) return srvToday;
    }
    return formatYmd(effectiveNow);
  }

  bool isRawatibDoneToday([Duration clockOffset = Duration.zero]) =>
      lastRawatibDate == effectiveTodayKey(clockOffset);

  bool isMorningDoneToday([Duration clockOffset = Duration.zero]) =>
      lastMorningDate == effectiveTodayKey(clockOffset);

  bool isEveningDoneToday([Duration clockOffset = Duration.zero]) =>
      lastEveningDate == effectiveTodayKey(clockOffset);

  bool isNightDoneToday([Duration clockOffset = Duration.zero]) =>
      lastNightDate == effectiveTodayKey(clockOffset);

  bool isKahfDoneToday([Duration clockOffset = Duration.zero]) =>
      lastKahfDate == effectiveTodayKey(clockOffset);

  bool get isWateredToday {
    if (lastWateredDate == null) return false;
    return formatYmd(lastWateredDate!) == effectiveTodayKey();
  }

  static (DateTime, DateTime) Function(DateTime now)? fridayWindowResolver;

  static (DateTime, DateTime)? currentFridayKahfWindow([DateTime? reference]) {
    final now = reference ?? DateTime.now();
    if (now.weekday != DateTime.thursday && now.weekday != DateTime.friday) {
      return null;
    }
    final (DateTime start, DateTime end) pair;
    final resolver = fridayWindowResolver;
    if (resolver != null) {
      pair = resolver(now);
    } else {
      final thursday = now.weekday == DateTime.thursday
          ? DateTime(now.year, now.month, now.day)
          : DateTime(now.year, now.month, now.day)
              .subtract(const Duration(days: 1));
      final friday = thursday.add(const Duration(days: 1));
      pair = (
        DateTime(thursday.year, thursday.month, thursday.day, 18),
        DateTime(friday.year, friday.month, friday.day, 18),
      );
    }
    if (!now.isBefore(pair.$1) && now.isBefore(pair.$2)) {
      return pair;
    }
    return null;
  }

  bool get hasActiveKahfLight {
    final expires = kahfLightExpiresAt;
    if (expires == null) return false;
    final now = DateTime.now();
    if (!expires.isAfter(now)) return false;
    if (currentFridayKahfWindow(now) == null) return false;
    return expires.difference(now) <= const Duration(hours: 26);
  }

  Duration remainingSpamBan([Duration clockOffset = Duration.zero]) {
    if (spamBanUntil == null) return Duration.zero;
    final effectiveNow = DateTime.now().add(clockOffset);
    final diff = spamBanUntil!.difference(effectiveNow);
    return diff.isNegative ? Duration.zero : diff;
  }

  bool hasActiveSpamBan([Duration clockOffset = Duration.zero]) =>
      isPermanentlyBanned || remainingSpamBan(clockOffset) > Duration.zero;

  int get effectiveBanDurationMinutes {
    if (isPermanentlyBanned) return 0;
    if (lastBanDurationMinutes > 0) return lastBanDurationMinutes;
    if (spamBanStage == 3) return 1440;
    if (spamBanStage == 2) return 60;
    return spamBanMinutes;
  }

  int get palaceTier {
    if (palacesCount >= 250) return 7;
    if (palacesCount >= 100) return 6;
    if (palacesCount >= 50) return 5;
    if (palacesCount >= 25) return 4;
    if (palacesCount >= 10) return 3;
    if (palacesCount >= 3) return 2;
    if (palacesCount >= 1) return 1;
    return 0;
  }

  String get palaceTierTitle => switch (palaceTier) {
        7 => 'مدينة النور والفردوس الأعلى',
        6 => 'قصر الدرّ والياقوت السماوي',
        5 => 'صرح الفردوس التخيلي',
        4 => 'قصر الذهب المنيف',
        3 => 'قصر الزمرد والياقوت',
        2 => 'قصر اللؤلؤ',
        1 => 'بيت النور',
        _ => 'ساحة البناء المضيئة',
      };

  int get nextPalaceTierTarget => switch (palaceTier) {
        0 => 1,
        1 => 3,
        2 => 10,
        3 => 25,
        4 => 50,
        5 => 100,
        6 => 250,
        _ => ((palacesCount ~/ 250) + 1) * 250,
      };

  int get palmTier {
    if (palmsCount >= 200) return 4;
    if (palmsCount >= 50) return 3;
    if (palmsCount >= 10) return 2;
    if (palmsCount >= 1) return 1;
    return 0;
  }

  String get palmTierTitle => switch (palmTier) {
        4 => 'واحة النخيل الذهبي المتوهج',
        3 => 'نخلة مثمرة بعذوق ذهبية',
        2 => 'نخلة باسقة مورقة',
        1 => 'فسيلة نضرة',
        _ => 'بانتظار أول نخلة',
      };

  int get treeTier {
    if (treesCount >= 200) return 4;
    if (treesCount >= 50) return 3;
    if (treesCount >= 10) return 2;
    if (treesCount >= 1) return 1;
    return 0;
  }

  String get treeTierTitle => switch (treeTier) {
        4 => 'أشجار الريحان والسدر المضيئة',
        3 => 'دوحة وارفة الظلال مثمرة',
        2 => 'شجرة مزهرة بالورد',
        1 => 'شجيرة خضراء',
        _ => 'بانتظار غراس الجنة',
      };

  int get treasureTier {
    if (treasuresCount >= 200) return 4;
    if (treasuresCount >= 50) return 3;
    if (treasuresCount >= 10) return 2;
    if (treasuresCount >= 1) return 1;
    return 0;
  }

  String get treasureTierTitle => switch (treasureTier) {
        4 => 'خزائن الجواهر النورانية',
        3 => 'صندوق كنوز مذهّب',
        2 => 'عقد ياقوت ومرجان',
        1 => 'درّة مضيئة',
        _ => 'بانتظار أول كنز',
      };

  int get riverTier {
    if (morningEveningCompletions >= 14) return 3;
    if (morningEveningCompletions >= 3) return 2;
    if (morningEveningCompletions >= 1) return 1;
    return 0;
  }

  String get riverTierTitle => switch (riverTier) {
        3 => 'نهر الكوثر التخيلي بضفاف اللؤلؤ',
        2 => 'نهر متدفق صافٍ',
        1 => 'جدول رقراق',
        _ =>
          'أتمم أذكار الصباح أو المساء (ثم كل ١٠٠ تسبيحة في تحدي المليون لنهر جديد)',
      };

  int get realmRank {
    if (totalScore >= 25000 || palacesCount >= 25) return 7;
    if (totalScore >= 10000 || palacesCount >= 10) return 6;
    if (totalScore >= 5000) return 5;
    if (totalScore >= 2000) return 4;
    if (totalScore >= 500) return 3;
    if (totalScore >= 100) return 2;
    return 1;
  }

  int get masterLevel => totalScore >= 25000
      ? 7 + ((totalScore - 25000) ~/ 2500)
      : realmRank;

  String get realmRankTitle {
    if (totalScore >= 25000) {
      final extra = (totalScore - 25000) ~/ 2500;
      if (extra > 0) {
        return 'درجة الذاكرين العلا ★${extra + 1}';
      }
      return 'درجة الذاكرين العلا';
    }
    return switch (realmRank) {
      7 => 'درجة الذاكرين العلا',
      6 => 'ربى القصور المنيفة',
      5 => 'مدائن النور',
      4 => 'واحة الأنهار والكنوز',
      3 => 'الروضة الغنّاء',
      2 => 'بستان النخيل',
      _ => 'روضة البداية',
    };
  }

  bool get hasGoldenBridge =>
      morningEveningCompletions >= 10 || palacesCount >= 20;

  int get fountainsCount {
    if (treasuresCount >= 28 || treesCount >= 35 || palacesCount >= 18) {
      return 2;
    }
    if (treasuresCount >= 12 || treesCount >= 18 || palacesCount >= 6) {
      return 1;
    }
    return 0;
  }

  static const int maxRealms = 1000;
  static const int realmPalmSpan = 60;
  static const int realmTreeSpan = 50;
  static const int realmRoseSpan = 80;
  static const int realmTreasureSpan = 40;
  static const int realmPalaceSpan = 25;
  static const int realmRiverSpan = 6;
  static const int realmNightSpan = 4;

  bool hasRealmRiver(int realmNumber) =>
      forRealm(realmNumber).morningEveningCompletions >= 1;

  bool isRealmComplete(int realmNumber) {
    final slice = forRealm(realmNumber);
    return slice.palmsCount >= realmPalmSpan &&
        slice.treesCount >= realmTreeSpan &&
        slice.salawatRosesCount >= realmRoseSpan &&
        slice.treasuresCount >= realmTreasureSpan &&
        slice.palacesCount >= realmPalaceSpan &&
        slice.morningEveningCompletions >= 1;
  }

  double realmCompletionProgress(int realmNumber) {
    final slice = forRealm(realmNumber);
    final p = (slice.palmsCount / realmPalmSpan).clamp(0.0, 1.0);
    final t = (slice.treesCount / realmTreeSpan).clamp(0.0, 1.0);
    final r = (slice.salawatRosesCount / realmRoseSpan).clamp(0.0, 1.0);
    final tr = (slice.treasuresCount / realmTreasureSpan).clamp(0.0, 1.0);
    final pl = (slice.palacesCount / realmPalaceSpan).clamp(0.0, 1.0);
    final rv = slice.morningEveningCompletions >= 1 ? 1.0 : 0.0;
    return (p + t + r + tr + pl + rv) / 6.0;
  }

  int get unlockedRealmsCount {
    int count = 1;
    while (count < maxRealms && isRealmComplete(count)) {
      count++;
    }
    return count;
  }

  int realmCompletionPercent(int realmNumber) {
    if (isRealmComplete(realmNumber)) return 100;
    return (realmCompletionProgress(realmNumber) * 100).floor().clamp(0, 99);
  }

  GardenRealmDhikrProgress realmDhikrProgress(
    int realmNumber,
    GardenDhikrType type,
  ) {
    final slice = forRealm(realmNumber);
    final current = switch (type) {
      GardenDhikrType.palm => slice.palmsCount,
      GardenDhikrType.tree => slice.treesCount,
      GardenDhikrType.salawat => slice.salawatRosesCount,
      GardenDhikrType.treasure => slice.treasuresCount,
      GardenDhikrType.ikhlas => slice.palacesCount,
    };
    return GardenRealmDhikrProgress(
      type: type,
      current: current,
      target: type.realmTarget,
    );
  }

  List<GardenRealmDhikrProgress> realmDhikrProgressList(int realmNumber) {
    return GardenDhikrType.values
        .map((type) => realmDhikrProgress(realmNumber, type))
        .toList();
  }

  String nextRealmRequirementText(int activeRealm) {
    final missing = realmDhikrProgressList(activeRealm)
        .where((item) => !item.isCompleted)
        .map((item) => '${item.remaining} ${item.type.clearRemainingLabelAr}')
        .toList();
    if (!hasRealmRiver(activeRealm)) {
      missing.add(
        '١ نهر (من أذكار الصباح والمساء أو الصلاة على النبي ﷺ في تحدي المليون)',
      );
    }
    if (missing.isEmpty) {
      return 'تم فتح ${realmTitleFor(activeRealm + 1)} بنجاح ✨';
    }
    return 'لفتح ${realmTitleFor(activeRealm + 1)}: متبقي ${missing.join(' • ')}';
  }

  static String realmTitleFor(int realmNumber) {
    final packTitle = GardenThemePackService.instance.titleForRealm(realmNumber);
    if (packTitle != null) return packTitle;
    if (realmNumber >= 20) {
      return switch ((realmNumber - 20) % 3) {
        0 => 'الروضة $realmNumber • جنة الياقوت واللازورد',
        1 => 'الروضة $realmNumber • روضة الدرّ والمرجان',
        _ => 'الروضة $realmNumber • حديقة الزمرد القمرية',
      };
    }
    return switch (realmNumber) {
      1 => 'الروضة ١ • المرج الأخضر الأم',
      2 => 'الروضة ٢ • واحة الصفاء الذهبية',
      3 => 'الروضة ٣ • ربوة الندى والضباب',
      4 => 'الروضة ٤ • مدرجات النور الملكية',
      _ => 'الروضة $realmNumber • جنان الخلد',
    };
  }

  Map<String, int> snapshotAsRealmBaseline() => <String, int>{
        'palms': palmsCount,
        'trees': treesCount,
        'roses': salawatRosesCount,
        'treasures': treasuresCount,
        'palaces': palacesCount,
        'rawatib': rawatibPalacesCount,
        'morning_evening': athkarRiverCompletions,
        'night': nightLanternsCount,
        'score': totalScore,
      };

  int _effectiveRiversForRealm(int realmNumber) {
    if (realmNumber <= 1) return morningEveningCompletions;
    return (morningEveningCompletions - (realmNumber - 1)).clamp(0, 1 << 30);
  }

  int _effectiveNightLanternsForRealm(int realmNumber) {
    if (realmNumber <= 1) return nightLanternsCount;
    return (nightLanternsCount - (realmNumber - 1)).clamp(0, 1 << 30);
  }

  int _effectiveBaselineValue(int realmNumber, String key, int span) {
    int r = realmNumber;
    int missingSteps = 0;
    while (r > 1) {
      final b = realmBaselines[r];
      if (b != null && b.containsKey(key)) {
        return (b[key] ?? 0) + (missingSteps * span);
      }
      missingSteps++;
      r--;
    }
    return missingSteps * span;
  }

  DhikrGardenProfile forRealm(int realmNumber) {
    final int bPalms = _effectiveBaselineValue(realmNumber, 'palms', realmPalmSpan);
    final int bTrees = _effectiveBaselineValue(realmNumber, 'trees', realmTreeSpan);
    final int bRoses = _effectiveBaselineValue(realmNumber, 'roses', realmRoseSpan);
    final int bTreasures =
        _effectiveBaselineValue(realmNumber, 'treasures', realmTreasureSpan);
    final int bPalaces =
        _effectiveBaselineValue(realmNumber, 'palaces', realmPalaceSpan);
    final int bRawatib =
        _effectiveBaselineValue(realmNumber, 'rawatib', realmPalaceSpan);
    final int bScore = _effectiveBaselineValue(realmNumber, 'score', 1000);

    final nextBaseline = realmBaselines[realmNumber + 1];
    int sliceCount(int total, int low, String key) {
      final cappedTotal = (nextBaseline != null && nextBaseline.containsKey(key))
          ? math.min(total, nextBaseline[key]!)
          : total;
      return (cappedTotal - low).clamp(0, 1 << 30);
    }

    return copyWith(
      palmsCount: sliceCount(palmsCount, bPalms, 'palms'),
      treesCount: sliceCount(treesCount, bTrees, 'trees'),
      salawatRosesCount: sliceCount(salawatRosesCount, bRoses, 'roses'),
      treasuresCount: sliceCount(treasuresCount, bTreasures, 'treasures'),
      palacesCount: sliceCount(palacesCount, bPalaces, 'palaces'),
      rawatibPalacesCount:
          sliceCount(rawatibPalacesCount, bRawatib, 'rawatib'),
      morningEveningCompletions: _effectiveRiversForRealm(realmNumber),
      nightLanternsCount: _effectiveNightLanternsForRealm(realmNumber),
      totalScore: sliceCount(totalScore, bScore, 'score'),
    );
  }

  GardenMilestoneHint get nextVisualMilestone {
    final candidates = <GardenMilestoneHint>[];
    if (palmsCount < 10) {
      candidates.add(GardenMilestoneHint(
        title: 'نخلة جديدة في الواحة 🌴',
        current: palmsCount,
        target: palmsCount + 1,
      ));
    } else if (palmsCount < 50) {
      candidates.add(GardenMilestoneHint(
        title: 'نخيل الجنة الذهبي 🌴✨',
        current: palmsCount,
        target: 50,
      ));
    }
    if (treesCount < 30) {
      candidates.add(GardenMilestoneHint(
        title: 'نافورة الكوثر الرخامية ⛲',
        current: treesCount,
        target: 30,
      ));
    }
    if (treasuresCount < 75 && totalScore < 12000) {
      candidates.add(GardenMilestoneHint(
        title: 'النافورة التوأم الرخامية ⛲',
        current: treasuresCount,
        target: 75,
      ));
    }
    if (!hasGoldenBridge) {
      candidates.add(GardenMilestoneHint(
        title: 'جسر النور المذهّب فوق النهر 🌉',
        current: palacesCount,
        target: 20,
      ));
    }
    if (palacesCount < 250) {
      candidates.add(GardenMilestoneHint(
        title: 'ترقية القصور: ${switch (palaceTier) {
          0 => 'بيت النور',
          1 => 'قصر اللؤلؤ',
          2 => 'قصر الزمرد',
          3 => 'قصر الذهب المنيف',
          4 => 'صرح الفردوس',
          5 => 'قصر الدرّ والياقوت السماوي',
          _ => 'مدينة النور والفردوس',
        }} 🏰',
        current: palacesCount,
        target: nextPalaceTierTarget,
      ));
    }
    candidates.add(GardenMilestoneHint(
      title: 'فتح ${realmTitleFor(unlockedRealmsCount + 1)} 🌿',
      current: realmCompletionPercent(unlockedRealmsCount),
      target: 100,
    ));

    candidates.sort((a, b) => b.progress.compareTo(a.progress));
    return candidates.first;
  }

  List<GardenBadgeInfo> get badges => [
        GardenBadgeInfo(
          title: 'غارس المائة نخلة',
          iconEmoji: '🌴',
          description: 'غرس ١٠٠ نخلة بـ «سبحان الله العظيم وبحمده»',
          unlockRequirement:
              'سبّح بـ «سبحان الله العظيم وبحمده» في بستان الذكر حتى تصل إلى ١٠٠ نخلة.',
          currentProgress: palmsCount.clamp(0, 100),
          targetProgress: 100,
          unlocked: palmsCount >= 100,
        ),
        GardenBadgeInfo(
          title: 'عمير القصور',
          iconEmoji: '🏰',
          description: 'بناء ١٠ قصور بسورة الإخلاص والسنن الرواتب',
          unlockRequirement:
              'اقرأ سورة الإخلاص ١٠ مرات لكل قصر أو أتمم ١٢ ركعة سنن رواتب يومياً حتى تبني ١٠ قصور.',
          currentProgress: palacesCount.clamp(0, 10),
          targetProgress: 10,
          unlocked: palacesCount >= 10,
        ),
        GardenBadgeInfo(
          title: 'ناشر العطر المحمدي',
          iconEmoji: '🌸',
          description: '١٠٠ صلاة على النبي ﷺ تملأ الروض وروداً',
          unlockRequirement:
              'صلِّ على النبي ﷺ ١٠٠ مرة بالضغط على زر «اغرس» في بستان الذكر.',
          currentProgress: salawatRosesCount.clamp(0, 100),
          targetProgress: 100,
          unlocked: salawatRosesCount >= 100,
        ),
        GardenBadgeInfo(
          title: 'حافظ الحصن اليومي',
          iconEmoji: '💧',
          description: 'إتمام أذكار الصباح والمساء ٧ مرات',
          unlockRequirement:
              'أتمم أذكار الصباح والمساء أو افتح أنهار الروضات من تحدي المليون بإجمالي ٧ مرات.',
          currentProgress: morningEveningCompletions.clamp(0, 7),
          targetProgress: 7,
          unlocked: morningEveningCompletions >= 7,
        ),
        GardenBadgeInfo(
          title: 'معمّر الجسر والنوافير',
          iconEmoji: '⛲',
          description: 'فتح الجسر المذهّب ونوافير الكوثر في البستان',
          unlockRequirement:
              'يتطلب فتح الجسر (١٠ أنهار أذكار أو ٢٠ قصراً) مع فتح النافورة الأولى (١٢ كنزاً أو ١٨ شجرة أو ٦ قصور).',
          currentProgress: (hasGoldenBridge ? 1 : 0) + (fountainsCount >= 1 ? 1 : 0),
          targetProgress: 2,
          unlocked: hasGoldenBridge && fountainsCount >= 1,
        ),
        GardenBadgeInfo(
          title: 'صاحب النورين',
          iconEmoji: '✨',
          description: 'إحياء الجمعة بنور سورة الكهف',
          unlockRequirement:
              'اقرأ سورة الكهف كاملة ما بين مغرب الخميس ومغرب الجمعة لتُضيء بستانك بنور الجمعة حتى الغروب.',
          currentProgress: hasActiveKahfLight ? 1 : 0,
          targetProgress: 1,
          unlocked: hasActiveKahfLight,
        ),
        GardenBadgeInfo(
          title: 'ذاكر السَّحَر',
          iconEmoji: '🌌',
          description: 'إحياء قيام الليل أو ورد النوم ٣ ليالٍ',
          unlockRequirement:
              'أتمم أذكار النوم أو وِرد قيام الليل ٣ مرات ليتلألأ قنديل السَّحَر في بستانك.',
          currentProgress: nightLanternsCount.clamp(0, 3),
          targetProgress: 3,
          unlocked: nightLanternsCount >= 3,
        ),
        GardenBadgeInfo(
          title: 'فاتح الروضات',
          iconEmoji: '🏞️',
          description: 'فتح أكثر من روضة في بستان الذكر',
          unlockRequirement:
              'أكمل متطلبات الروضة الأولى كاملة (٦٠ نخلة، ٥٠ شجرة، ٨٠ وردة، ٤٠ كنزاً، ٢٥ قصراً، ونهر واحد من أذكار الصباح والمساء أو الصلاة على النبي ﷺ في تحدي المليون) لفتح الروضة ٢.',
          currentProgress:
              unlockedRealmsCount >= 2 ? 100 : realmCompletionPercent(1),
          targetProgress: 100,
          unlocked: unlockedRealmsCount >= 2,
        ),
      ];

  int cooldownMsFor(GardenDhikrType type) {
    return switch (type) {
      GardenDhikrType.palm => shortCooldownMs,
      GardenDhikrType.treasure => (shortCooldownMs + 100).clamp(600, 5000),
      GardenDhikrType.salawat =>
        (((shortCooldownMs + longCooldownMs) ~/ 2) + 400).clamp(600, 8000),
      GardenDhikrType.tree => longCooldownMs,
      GardenDhikrType.ikhlas => (longCooldownMs + 2500).clamp(800, 10000),
    };
  }

  DhikrGardenProfile copyWith({
    String? userId,
    String? displayName,
    String? intentionBanner,
    bool? isPublic,
    AccountBadgeStatus? badgeStatus,
    int? palmsCount,
    int? treesCount,
    int? salawatRosesCount,
    int? treasuresCount,
    int? palacesCount,
    int? ikhlasRemainder,
    int? rawatibPalacesCount,
    int? morningEveningCompletions,
    int? challengeTasbeehProgress,
    int? challengeRiversCount,
    DateTime? kahfLightExpiresAt,
    int? nightLanternsCount,
    int? kahfCompletionsCount,
    int? totalScore,
    int? weeklyPoints,
    int? blessingsCount,
    DateTime? lastWateredDate,
    String? seasonalTheme,
    int? shortCooldownMs,
    int? longCooldownMs,
    List<GardenBlessingEntry>? recentBlessings,
    bool? alreadyBlessedToday,
    Map<int, Map<String, int>>? realmBaselines,
    int? spamMaxRapidTaps,
    int? spamBanMinutes,
    DateTime? spamBanUntil,
    bool clearSpamBanUntil = false,
    int? spamBanCount,
    int? spamBanStage,
    bool? isPermanentlyBanned,
    int? lastBanDurationMinutes,
    String? lastBanReason,
    DateTime? unbannedAt,
    DateTime? serverNow,
    String? serverToday,
    String? lastRawatibDate,
    String? lastMorningDate,
    String? lastEveningDate,
    String? lastNightDate,
    String? lastKahfDate,
  }) {
    return DhikrGardenProfile(
      userId: userId ?? this.userId,
      displayName: displayName ?? this.displayName,
      intentionBanner: intentionBanner ?? this.intentionBanner,
      isPublic: isPublic ?? this.isPublic,
      badgeStatus: badgeStatus ?? this.badgeStatus,
      palmsCount: palmsCount ?? this.palmsCount,
      treesCount: treesCount ?? this.treesCount,
      salawatRosesCount: salawatRosesCount ?? this.salawatRosesCount,
      treasuresCount: treasuresCount ?? this.treasuresCount,
      palacesCount: palacesCount ?? this.palacesCount,
      ikhlasRemainder: ikhlasRemainder ?? this.ikhlasRemainder,
      rawatibPalacesCount: rawatibPalacesCount ?? this.rawatibPalacesCount,
      morningEveningCompletions:
          morningEveningCompletions ?? this.morningEveningCompletions,
      challengeTasbeehProgress:
          challengeTasbeehProgress ?? this.challengeTasbeehProgress,
      challengeRiversCount: challengeRiversCount ?? this.challengeRiversCount,
      kahfLightExpiresAt: kahfLightExpiresAt ?? this.kahfLightExpiresAt,
      nightLanternsCount: nightLanternsCount ?? this.nightLanternsCount,
      kahfCompletionsCount: kahfCompletionsCount ?? this.kahfCompletionsCount,
      totalScore: totalScore ?? this.totalScore,
      weeklyPoints: weeklyPoints ?? this.weeklyPoints,
      blessingsCount: blessingsCount ?? this.blessingsCount,
      lastWateredDate: lastWateredDate ?? this.lastWateredDate,
      seasonalTheme: seasonalTheme ?? this.seasonalTheme,
      shortCooldownMs: shortCooldownMs ?? this.shortCooldownMs,
      longCooldownMs: longCooldownMs ?? this.longCooldownMs,
      recentBlessings: recentBlessings ?? this.recentBlessings,
      alreadyBlessedToday: alreadyBlessedToday ?? this.alreadyBlessedToday,
      realmBaselines: realmBaselines ?? this.realmBaselines,
      spamMaxRapidTaps: spamMaxRapidTaps ?? this.spamMaxRapidTaps,
      spamBanMinutes: spamBanMinutes ?? this.spamBanMinutes,
      spamBanUntil:
          clearSpamBanUntil ? null : (spamBanUntil ?? this.spamBanUntil),
      spamBanCount: spamBanCount ?? this.spamBanCount,
      spamBanStage: spamBanStage ?? this.spamBanStage,
      isPermanentlyBanned: isPermanentlyBanned ?? this.isPermanentlyBanned,
      lastBanDurationMinutes:
          lastBanDurationMinutes ?? this.lastBanDurationMinutes,
      lastBanReason: lastBanReason ?? this.lastBanReason,
      unbannedAt: unbannedAt ?? this.unbannedAt,
      serverNow: serverNow ?? this.serverNow,
      serverToday: serverToday ?? this.serverToday,
      lastRawatibDate: lastRawatibDate ?? this.lastRawatibDate,
      lastMorningDate: lastMorningDate ?? this.lastMorningDate,
      lastEveningDate: lastEveningDate ?? this.lastEveningDate,
      lastNightDate: lastNightDate ?? this.lastNightDate,
      lastKahfDate: lastKahfDate ?? this.lastKahfDate,
    );
  }

  static Map<int, Map<String, int>> parseRealmBaselines(dynamic raw) {
    final result = <int, Map<String, int>>{};
    if (raw is! Map) return result;
    for (final entry in raw.entries) {
      final realmNum = int.tryParse(entry.key.toString());
      if (realmNum == null || realmNum < 2 || entry.value is! Map) continue;
      final innerRaw = entry.value as Map;
      final inner = <String, int>{};
      for (final item in innerRaw.entries) {
        final v = (item.value as num?)?.toInt();
        if (v != null) {
          inner[item.key.toString()] = v.clamp(0, 1 << 30);
        }
      }
      if (inner.isNotEmpty) {
        result[realmNum] = inner;
      }
    }
    return result;
  }

  factory DhikrGardenProfile.fromMap(Map<String, dynamic> map) {
    final rawBlessings = map['recent_blessings'];
    final blessings = <GardenBlessingEntry>[];
    if (rawBlessings is List) {
      for (final item in rawBlessings) {
        if (item is Map) {
          blessings.add(
            GardenBlessingEntry.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    return DhikrGardenProfile(
      userId: map['user_id']?.toString() ?? '',
      displayName: (map['display_name']?.toString().trim().isNotEmpty ?? false)
          ? map['display_name'].toString().trim()
          : 'ذاكر لله',
      intentionBanner: map['intention_banner']?.toString() ?? '',
      isPublic: map['is_public'] != false,
      badgeStatus: AccountBadgeStatus.fromString(map['badge_status']?.toString()),
      palmsCount: ((map['palms_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      treesCount: ((map['trees_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      salawatRosesCount:
          ((map['salawat_roses_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      treasuresCount:
          ((map['treasures_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      palacesCount:
          ((map['palaces_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      ikhlasRemainder:
          ((map['ikhlas_remainder'] as num?)?.toInt() ?? 0).clamp(0, 9),
      rawatibPalacesCount:
          ((map['rawatib_palaces_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      morningEveningCompletions:
          ((map['morning_evening_completions'] as num?)?.toInt() ?? 0)
              .clamp(0, 1 << 30),
      challengeTasbeehProgress:
          ((map['challenge_tasbeeh_progress'] as num?)?.toInt() ?? 0)
              .clamp(0, 99),
      challengeRiversCount:
          ((map['challenge_rivers_count'] as num?)?.toInt() ?? 0)
              .clamp(0, 1 << 30),
      kahfLightExpiresAt: map['kahf_light_expires_at'] != null
          ? DateTime.tryParse(map['kahf_light_expires_at'].toString())?.toLocal()
          : null,
      nightLanternsCount:
          ((map['night_lanterns_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      kahfCompletionsCount:
          ((map['kahf_completions_count'] as num?)?.toInt() ?? 0)
              .clamp(0, 1 << 30),
      totalScore: ((map['total_score'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      weeklyPoints:
          ((map['weekly_points'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      blessingsCount:
          ((map['blessings_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      lastWateredDate: map['last_watered_date'] != null
          ? DateTime.tryParse(map['last_watered_date'].toString())
          : null,
      seasonalTheme: map['seasonal_theme']?.toString() ?? 'auto',
      shortCooldownMs:
          ((map['short_cooldown_ms'] as num?)?.toInt() ?? 1200).clamp(600, 5000),
      longCooldownMs:
          ((map['long_cooldown_ms'] as num?)?.toInt() ?? 2000).clamp(800, 8000),
      recentBlessings: blessings,
      alreadyBlessedToday: map['already_blessed_today'] == true,
      realmBaselines: parseRealmBaselines(map['realm_baselines']),
      spamMaxRapidTaps:
          ((map['spam_max_rapid_taps'] as num?)?.toInt() ?? 6).clamp(3, 25),
      spamBanMinutes:
          ((map['spam_ban_minutes'] as num?)?.toInt() ?? 5).clamp(1, 1440),
      spamBanUntil: map['spam_ban_until'] != null
          ? DateTime.tryParse(map['spam_ban_until'].toString())?.toLocal()
          : null,
      spamBanCount:
          ((map['spam_ban_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      spamBanStage:
          ((map['spam_ban_stage'] as num?)?.toInt() ?? 0).clamp(0, 4),
      isPermanentlyBanned: map['is_permanently_banned'] == true,
      lastBanDurationMinutes:
          ((map['last_ban_duration_minutes'] as num?)?.toInt() ?? 0)
              .clamp(0, 100000),
      lastBanReason: map['last_ban_reason']?.toString() ?? '',
      unbannedAt: map['unbanned_at'] != null
          ? DateTime.tryParse(map['unbanned_at'].toString())?.toLocal()
          : null,
      serverNow: map['server_now'] != null
          ? DateTime.tryParse(map['server_now'].toString())?.toLocal()
          : null,
      serverToday: _parseDateKey(map['server_today']),
      lastRawatibDate: _parseDateKey(map['last_rawatib_date']),
      lastMorningDate: _parseDateKey(map['last_morning_date']),
      lastEveningDate: _parseDateKey(map['last_evening_date']),
      lastNightDate: _parseDateKey(map['last_night_date']),
      lastKahfDate: _parseDateKey(map['last_kahf_date']),
    );
  }

  Map<String, dynamic> toMap() => {
        'user_id': userId,
        'display_name': displayName,
        'intention_banner': intentionBanner,
        'is_public': isPublic,
        'badge_status': badgeStatus.name,
        'palms_count': palmsCount,
        'trees_count': treesCount,
        'salawat_roses_count': salawatRosesCount,
        'treasures_count': treasuresCount,
        'palaces_count': palacesCount,
        'ikhlas_remainder': ikhlasRemainder,
        'rawatib_palaces_count': rawatibPalacesCount,
        'morning_evening_completions': morningEveningCompletions,
        'challenge_tasbeeh_progress': challengeTasbeehProgress,
        'challenge_rivers_count': challengeRiversCount,
        if (kahfLightExpiresAt != null)
          'kahf_light_expires_at': kahfLightExpiresAt!.toIso8601String(),
        'night_lanterns_count': nightLanternsCount,
        'kahf_completions_count': kahfCompletionsCount,
        'total_score': totalScore,
        'weekly_points': weeklyPoints,
        'blessings_count': blessingsCount,
        if (lastWateredDate != null)
          'last_watered_date': lastWateredDate!.toIso8601String(),
        'seasonal_theme': seasonalTheme,
        'short_cooldown_ms': shortCooldownMs,
        'long_cooldown_ms': longCooldownMs,
        'recent_blessings': recentBlessings.map((e) => e.toMap()).toList(),
        'already_blessed_today': alreadyBlessedToday,
        if (realmBaselines.isNotEmpty)
          'realm_baselines': realmBaselines.map(
            (k, v) => MapEntry(k.toString(), v),
          ),
        'spam_max_rapid_taps': spamMaxRapidTaps,
        'spam_ban_minutes': spamBanMinutes,
        if (spamBanUntil != null)
          'spam_ban_until': spamBanUntil!.toIso8601String(),
        'spam_ban_count': spamBanCount,
        'spam_ban_stage': spamBanStage,
        'is_permanently_banned': isPermanentlyBanned,
        'last_ban_duration_minutes': lastBanDurationMinutes,
        if (lastBanReason.isNotEmpty) 'last_ban_reason': lastBanReason,
        if (unbannedAt != null) 'unbanned_at': unbannedAt!.toIso8601String(),
        if (serverToday != null) 'server_today': serverToday,
        if (lastRawatibDate != null) 'last_rawatib_date': lastRawatibDate,
        if (lastMorningDate != null) 'last_morning_date': lastMorningDate,
        if (lastEveningDate != null) 'last_evening_date': lastEveningDate,
        if (lastNightDate != null) 'last_night_date': lastNightDate,
        if (lastKahfDate != null) 'last_kahf_date': lastKahfDate,
      };
}
