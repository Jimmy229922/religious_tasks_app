import 'package:flutter/material.dart';
import 'package:religious_tasks_app/features/community/models/verification_badge.dart';

class LegendaryAward {
  final String id;
  final String titleAr;
  final int rank;
  final String frameStyle;
  final String contestTitle;
  final int badgeDaysAwarded;
  final bool isFeatured;
  final DateTime? awardedAt;

  const LegendaryAward({
    required this.id,
    required this.titleAr,
    required this.rank,
    required this.frameStyle,
    this.contestTitle = '',
    this.badgeDaysAwarded = 0,
    this.isFeatured = false,
    this.awardedAt,
  });

  Color get primaryColor => switch (frameStyle) {
        'diamond' => const Color(0xFF38BDF8),
        'bronze' => const Color(0xFFCD7F32),
        _ => const Color(0xFFD4AF37),
      };

  Color get secondaryColor => switch (frameStyle) {
        'diamond' => const Color(0xFFE0F2FE),
        'bronze' => const Color(0xFFF5C18A),
        _ => const Color(0xFFFDE68A),
      };

  List<Color> get gradientColors => switch (frameStyle) {
        'diamond' => const [Color(0xFF0C4A6E), Color(0xFF0284C7), Color(0xFF38BDF8)],
        'bronze' => const [Color(0xFF451A03), Color(0xFF92400E), Color(0xFFCD7F32)],
        _ => const [Color(0xFF422006), Color(0xFFB45309), Color(0xFFD4AF37)],
      };

  String get rankMedal => switch (rank) {
        1 => '🥇',
        2 => '🥈',
        _ => '🥉',
      };

  String get rankLabelAr => switch (rank) {
        1 => 'المركز الأول',
        2 => 'المركز الثاني',
        _ => 'المركز الثالث',
      };

  factory LegendaryAward.fromMap(Map<String, dynamic> map) {
    return LegendaryAward(
      id: map['id']?.toString() ?? '',
      titleAr: map['title_ar']?.toString() ?? '',
      rank: (map['rank'] as num?)?.toInt() ?? 1,
      frameStyle: map['frame_style']?.toString() ?? 'gold',
      contestTitle: map['contest_title']?.toString() ?? '',
      badgeDaysAwarded: (map['badge_days_awarded'] as num?)?.toInt() ?? 0,
      isFeatured: map['is_featured'] == true,
      awardedAt: DateTime.tryParse(map['awarded_at']?.toString() ?? ''),
    );
  }
}

class ContestCertificate {
  final String id;
  final String contestId;
  final String contestTitle;
  final int netScore;
  final int rank;
  final String badgeTitleAr;
  final DateTime? awardedAt;

  const ContestCertificate({
    required this.id,
    required this.contestId,
    required this.contestTitle,
    required this.netScore,
    required this.rank,
    required this.badgeTitleAr,
    this.awardedAt,
  });

  factory ContestCertificate.fromMap(Map<String, dynamic> map) {
    return ContestCertificate(
      id: map['id']?.toString() ?? '',
      contestId: map['contest_id']?.toString() ?? '',
      contestTitle: map['contest_title']?.toString() ?? '',
      netScore: (map['net_score'] as num?)?.toInt() ?? 0,
      rank: (map['rank'] as num?)?.toInt() ?? 0,
      badgeTitleAr: map['badge_title_ar']?.toString() ?? 'مشارك متميز',
      awardedAt: DateTime.tryParse(map['awarded_at']?.toString() ?? ''),
    );
  }
}

class GardenContest {
  final String id;
  final String title;
  final String description;
  final String metricType;
  final int minScoreToWin;
  final int registrationHours;
  final int durationHours;
  final String status;
  final DateTime startsAt;
  final DateTime endsAt;
  final String reward1Title;
  final int reward1BadgeDays;
  final String reward2Title;
  final int reward2BadgeDays;
  final String reward3Title;
  final int reward3BadgeDays;
  final int participantsCount;

  const GardenContest({
    required this.id,
    required this.title,
    required this.description,
    required this.metricType,
    required this.minScoreToWin,
    required this.registrationHours,
    required this.durationHours,
    required this.status,
    required this.startsAt,
    required this.endsAt,
    required this.reward1Title,
    required this.reward1BadgeDays,
    required this.reward2Title,
    required this.reward2BadgeDays,
    required this.reward3Title,
    required this.reward3BadgeDays,
    required this.participantsCount,
  });

  bool get isRegistration => status == 'registration';
  bool get isActive => status == 'active';
  bool get isEnded => status == 'ended';
  bool get isRewarded => status == 'rewarded';

  String get metricLabelAr => switch (metricType) {
        'palaces' => 'قصور الإخلاص 🏰',
        'salawat' => 'ورود الصلاة على النبي ﷺ 🌹',
        'palms' => 'النخل 🌴',
        'trees' => 'الشجر 🌳',
        'treasures' => 'الكنوز 💎',
        'rivers' => 'الأنهار (الصباح والمساء) 💧',
        _ => 'إجمالي نقاط الغرس ⭐',
      };

  String get statusLabelAr => switch (status) {
        'registration' => 'باب التسجيل مفتوح',
        'active' => 'جارية الآن',
        'ended' => 'انتهت • قيد المراجعة',
        'rewarded' => 'تم تتويج الفائزين',
        _ => 'مسابقة البستان',
      };

  factory GardenContest.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toUtc();
    return GardenContest(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? 'مسابقة بستان الذكر',
      description: map['description']?.toString() ?? '',
      metricType: map['metric_type']?.toString() ?? 'total_score',
      minScoreToWin: (map['min_score_to_win'] as num?)?.toInt() ?? 20,
      registrationHours: (map['registration_hours'] as num?)?.toInt() ?? 24,
      durationHours: (map['duration_hours'] as num?)?.toInt() ?? 168,
      status: map['status']?.toString() ?? 'registration',
      startsAt: DateTime.tryParse(map['starts_at']?.toString() ?? '') ?? now,
      endsAt: DateTime.tryParse(map['ends_at']?.toString() ?? '') ?? now,
      reward1Title: map['reward_1_title']?.toString() ?? '',
      reward1BadgeDays: (map['reward_1_badge_days'] as num?)?.toInt() ?? 30,
      reward2Title: map['reward_2_title']?.toString() ?? '',
      reward2BadgeDays: (map['reward_2_badge_days'] as num?)?.toInt() ?? 15,
      reward3Title: map['reward_3_title']?.toString() ?? '',
      reward3BadgeDays: (map['reward_3_badge_days'] as num?)?.toInt() ?? 7,
      participantsCount: (map['participants_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class GardenContestEntry {
  final String status;
  final int netScore;
  final int? rank;
  final bool meetsMin;

  const GardenContestEntry({
    required this.status,
    required this.netScore,
    this.rank,
    this.meetsMin = false,
  });

  bool get isDisqualified => status == 'disqualified';

  factory GardenContestEntry.fromMap(Map<String, dynamic> map) {
    return GardenContestEntry(
      status: map['status']?.toString() ?? 'approved',
      netScore: (map['net_score'] as num?)?.toInt() ?? 0,
      rank: (map['rank'] as num?)?.toInt(),
      meetsMin: map['meets_min'] == true,
    );
  }
}

class GardenContestLeaderRow {
  final int rank;
  final String userId;
  final String displayName;
  final int netScore;
  final AccountBadgeStatus badgeStatus;
  final bool isMe;
  final bool meetsMin;
  final LegendaryAward? featuredAward;

  const GardenContestLeaderRow({
    required this.rank,
    required this.userId,
    required this.displayName,
    required this.netScore,
    required this.badgeStatus,
    required this.isMe,
    required this.meetsMin,
    this.featuredAward,
  });

  factory GardenContestLeaderRow.fromMap(Map<String, dynamic> map) {
    final rawAward = map['featured_award'];
    return GardenContestLeaderRow(
      rank: (map['rank'] as num?)?.toInt() ?? 1,
      userId: map['user_id']?.toString() ?? '',
      displayName: map['display_name']?.toString() ?? 'ذاكر لله',
      netScore: (map['net_score'] as num?)?.toInt() ?? 0,
      badgeStatus:
          AccountBadgeStatus.fromString(map['badge_status']?.toString()),
      isMe: map['is_me'] == true,
      meetsMin: map['meets_min'] == true,
      featuredAward: rawAward is Map
          ? LegendaryAward.fromMap(Map<String, dynamic>.from(rawAward))
          : null,
    );
  }
}

class GardenContestWinnerRow {
  final String contestId;
  final String contestTitle;
  final int rank;
  final String userId;
  final String displayName;
  final int netScore;
  final String titleAr;
  final int badgeDays;
  final String frameStyle;

  const GardenContestWinnerRow({
    required this.contestId,
    required this.contestTitle,
    required this.rank,
    required this.userId,
    required this.displayName,
    required this.netScore,
    required this.titleAr,
    required this.badgeDays,
    required this.frameStyle,
  });

  factory GardenContestWinnerRow.fromMap(Map<String, dynamic> map) {
    return GardenContestWinnerRow(
      contestId: map['contest_id']?.toString() ?? '',
      contestTitle: map['contest_title']?.toString() ?? '',
      rank: (map['rank'] as num?)?.toInt() ?? 1,
      userId: map['user_id']?.toString() ?? '',
      displayName: map['display_name']?.toString() ?? 'بطل البستان',
      netScore: (map['net_score'] as num?)?.toInt() ?? 0,
      titleAr: map['title_ar']?.toString() ?? '',
      badgeDays: (map['badge_days'] as num?)?.toInt() ?? 0,
      frameStyle: map['frame_style']?.toString() ?? 'gold',
    );
  }
}

class GardenContestOverview {
  final GardenContest? contest;
  final GardenContestEntry? myEntry;
  final List<GardenContestLeaderRow> leaderboard;
  final List<GardenContestWinnerRow> hallOfFame;

  const GardenContestOverview({
    this.contest,
    this.myEntry,
    this.leaderboard = const [],
    this.hallOfFame = const [],
  });

  factory GardenContestOverview.fromMap(Map<String, dynamic> map) {
    final rawContest = map['contest'];
    final rawMy = map['my_entry'];
    final rawBoard = map['leaderboard'];
    final rawHof = map['hall_of_fame'];
    return GardenContestOverview(
      contest: rawContest is Map
          ? GardenContest.fromMap(Map<String, dynamic>.from(rawContest))
          : null,
      myEntry: rawMy is Map
          ? GardenContestEntry.fromMap(Map<String, dynamic>.from(rawMy))
          : null,
      leaderboard: rawBoard is List
          ? rawBoard
              .whereType<Map>()
              .map((e) =>
                  GardenContestLeaderRow.fromMap(Map<String, dynamic>.from(e)))
              .toList(growable: false)
          : const [],
      hallOfFame: rawHof is List
          ? rawHof
              .whereType<Map>()
              .map((e) =>
                  GardenContestWinnerRow.fromMap(Map<String, dynamic>.from(e)))
              .toList(growable: false)
          : const [],
    );
  }
}
