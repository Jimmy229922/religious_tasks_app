import 'package:flutter/material.dart';

enum AccountBadgeStatus {
  none,
  blue,
  gold,
  gray;

  static AccountBadgeStatus fromString(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'gold' => AccountBadgeStatus.gold,
      'blue' => AccountBadgeStatus.blue,
      'gray' => AccountBadgeStatus.gray,
      _ => AccountBadgeStatus.none,
    };
  }
}

class VerificationBadgeIcon extends StatelessWidget {
  final AccountBadgeStatus status;
  final double size;

  const VerificationBadgeIcon({
    super.key,
    required this.status,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    if (status == AccountBadgeStatus.none) {
      return const SizedBox.shrink();
    }

    final (String tooltipMessage, Color badgeColor) = switch (status) {
      AccountBadgeStatus.gold => (
          'حساب موثّق بالشارة الذهبية (صاحب البرنامج)',
          const Color(0xFFF59E0B),
        ),
      AccountBadgeStatus.blue => (
          'حساب موثّق',
          const Color(0xFF1D9BF0),
        ),
      AccountBadgeStatus.gray => (
          'انتهت مدة التوثيق',
          const Color(0xFF94A3B8),
        ),
      AccountBadgeStatus.none => ('', Colors.transparent),
    };

    return Tooltip(
      message: tooltipMessage,
      child: Icon(
        Icons.verified_rounded,
        size: size,
        color: badgeColor,
      ),
    );
  }
}

class ReferralProfileStatus {
  final String userId;
  final String? email;
  final String? displayName;
  final String referralCode;
  final int referralsCount;
  final String? referredByCode;
  final bool hasRedeemedReferral;
  final String badgeOverride;
  final DateTime? badgeExpiresAt;
  final DateTime? goldExpiresAt;
  final AccountBadgeStatus badgeStatus;
  final int daysRemaining;
  final int referralsPerBadge;
  final int badgeDurationDays;
  final int referralsIntoCycle;
  final int referralsNeeded;
  final int likesChallengeCount;
  final int likesChallengeTarget;
  final bool likesChallengeClaimed;
  final String playStoreUrl;

  const ReferralProfileStatus({
    required this.userId,
    required this.email,
    required this.displayName,
    required this.referralCode,
    required this.referralsCount,
    required this.referredByCode,
    required this.hasRedeemedReferral,
    required this.badgeOverride,
    required this.badgeExpiresAt,
    this.goldExpiresAt,
    required this.badgeStatus,
    required this.daysRemaining,
    required this.referralsPerBadge,
    required this.badgeDurationDays,
    required this.referralsIntoCycle,
    required this.referralsNeeded,
    this.likesChallengeCount = 0,
    this.likesChallengeTarget = 10,
    this.likesChallengeClaimed = false,
    required this.playStoreUrl,
  });

  int get likesChallengeRemaining =>
      (likesChallengeTarget - likesChallengeCount).clamp(0, likesChallengeTarget);

  double get likesChallengeRatio {
    if (likesChallengeTarget <= 0) return 0;
    return (likesChallengeCount / likesChallengeTarget).clamp(0.0, 1.0);
  }

  double get progressRatio {
    if (referralsPerBadge <= 0) return 0;
    return (referralsIntoCycle / referralsPerBadge).clamp(0.0, 1.0);
  }

  factory ReferralProfileStatus.fromMap(Map<String, dynamic> map) {
    final perBadge = ((map['referrals_per_badge'] as num?)?.toInt() ?? 5)
        .clamp(1, 100);
    final count = ((map['referrals_count'] as num?)?.toInt() ?? 0).clamp(0, 999999);
    final intoCycle =
        ((map['referrals_into_cycle'] as num?)?.toInt() ?? (count % perBadge))
            .clamp(0, perBadge);
    final needed =
        ((map['referrals_needed'] as num?)?.toInt() ?? (perBadge - intoCycle))
            .clamp(1, perBadge);

    return ReferralProfileStatus(
      userId: map['user_id']?.toString() ?? '',
      email: map['email']?.toString(),
      displayName: map['display_name']?.toString(),
      referralCode: map['referral_code']?.toString() ?? '',
      referralsCount: count,
      referredByCode: map['referred_by_code']?.toString(),
      hasRedeemedReferral: map['has_redeemed_referral'] == true,
      badgeOverride: map['badge_override']?.toString() ?? 'auto',
      badgeExpiresAt: map['badge_expires_at'] != null
          ? DateTime.tryParse(map['badge_expires_at'].toString())?.toLocal()
          : null,
      goldExpiresAt: map['gold_expires_at'] != null
          ? DateTime.tryParse(map['gold_expires_at'].toString())?.toLocal()
          : null,
      badgeStatus: AccountBadgeStatus.fromString(
        map['badge_status']?.toString(),
      ),
      daysRemaining: ((map['days_remaining'] as num?)?.toInt() ?? 0)
          .clamp(0, 3650),
      referralsPerBadge: perBadge,
      badgeDurationDays:
          ((map['badge_duration_days'] as num?)?.toInt() ?? 30).clamp(1, 3650),
      referralsIntoCycle: intoCycle,
      referralsNeeded: needed,
      likesChallengeCount:
          ((map['likes_challenge_count'] as num?)?.toInt() ?? 0).clamp(0, 100000),
      likesChallengeTarget:
          ((map['likes_challenge_target'] as num?)?.toInt() ?? 10).clamp(1, 1000),
      likesChallengeClaimed: map['likes_challenge_claimed'] == true,
      playStoreUrl: map['play_store_url']?.toString() ??
          'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp',
    );
  }
}
