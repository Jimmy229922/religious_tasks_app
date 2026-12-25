import 'package:religious_tasks_app/features/garden/models/garden_contest.dart';
import 'verification_badge.dart';

enum CommunityPostStatus { pending, approved, rejected, needsEdit }

enum CommunityPostCategory {
  thought,
  dua,
  ayah;

  String get apiValue => name;

  String get label => switch (this) {
        CommunityPostCategory.thought => 'خاطرة طيبة',
        CommunityPostCategory.dua => 'ادعُ لي',
        CommunityPostCategory.ayah => 'تدبّر آية',
      };

  String get reactionLabel => switch (this) {
        CommunityPostCategory.dua => 'آمين',
        CommunityPostCategory.thought || CommunityPostCategory.ayah => 'إعجاب',
      };

  String get hintText => switch (this) {
        CommunityPostCategory.thought =>
          'اكتب خاطرة طيبة، نصيحة مخلصة، أو تذكير بالله ينفع غيرك...',
        CommunityPostCategory.dua =>
          'اكتب دعاءً صادقاً ليؤمّن إخوانك عليه بظهر الغيب...',
        CommunityPostCategory.ayah =>
          'شارك آية أثّرت في قلبك أو تدبّراً قصيراً مع إخوانك...',
      };

  static CommunityPostCategory fromString(String? raw) {
    return switch (raw) {
      'dua' => CommunityPostCategory.dua,
      'ayah' => CommunityPostCategory.ayah,
      _ => CommunityPostCategory.thought,
    };
  }
}

class CommunityImpact {
  final int approvedPostsCount;
  final int totalReactionsReceived;

  const CommunityImpact({
    required this.approvedPostsCount,
    required this.totalReactionsReceived,
  });

  static const CommunityImpact empty = CommunityImpact(
    approvedPostsCount: 0,
    totalReactionsReceived: 0,
  );

  factory CommunityImpact.fromMap(Map<String, dynamic> map) {
    return CommunityImpact(
      approvedPostsCount:
          (map['approved_posts_count'] as num?)?.toInt() ?? 0,
      totalReactionsReceived:
          (map['total_reactions_received'] as num?)?.toInt() ?? 0,
    );
  }
}

class CommunityPost {
  final String id;
  final String authorId;
  final String authorName;
  final AccountBadgeStatus authorBadge;
  final LegendaryAward? authorAward;
  final String content;
  final CommunityPostCategory category;
  final CommunityPostStatus status;
  final int likesCount;
  final bool isLikedByMe;
  final bool isMine;
  final String? rejectionReason;
  final bool isPinned;
  final DateTime? pinnedAt;
  final DateTime createdAt;
  final DateTime? approvedAt;
  final DateTime? expiresAt;

  const CommunityPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    this.authorBadge = AccountBadgeStatus.none,
    this.authorAward,
    required this.content,
    this.category = CommunityPostCategory.thought,
    required this.status,
    required this.likesCount,
    required this.isLikedByMe,
    required this.isMine,
    this.rejectionReason,
    this.isPinned = false,
    this.pinnedAt,
    required this.createdAt,
    this.approvedAt,
    this.expiresAt,
  });

  int get daysRemaining {
    final expiry = expiresAt;
    if (expiry == null) return 0;
    final diff = expiry.difference(DateTime.now());
    if (diff.isNegative || diff == Duration.zero) return 0;
    final days = diff.inDays;
    if (days == 0) return 1;
    return days.clamp(1, 30);
  }

  bool get isExpired =>
      expiresAt != null && !expiresAt!.isAfter(DateTime.now());

  CommunityPost copyWith({
    String? authorName,
    AccountBadgeStatus? authorBadge,
    LegendaryAward? authorAward,
    String? content,
    CommunityPostCategory? category,
    CommunityPostStatus? status,
    int? likesCount,
    bool? isLikedByMe,
    String? rejectionReason,
    bool? isPinned,
    DateTime? pinnedAt,
    DateTime? approvedAt,
    DateTime? expiresAt,
  }) {
    return CommunityPost(
      id: id,
      authorId: authorId,
      authorName: authorName ?? this.authorName,
      authorBadge: authorBadge ?? this.authorBadge,
      authorAward: authorAward ?? this.authorAward,
      content: content ?? this.content,
      category: category ?? this.category,
      status: status ?? this.status,
      likesCount: likesCount ?? this.likesCount,
      isLikedByMe: isLikedByMe ?? this.isLikedByMe,
      isMine: isMine,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      isPinned: isPinned ?? this.isPinned,
      pinnedAt: pinnedAt ?? this.pinnedAt,
      createdAt: createdAt,
      approvedAt: approvedAt ?? this.approvedAt,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  factory CommunityPost.fromMap(
    Map<String, dynamic> map, {
    String? currentUserId,
    Set<String> likedPostIds = const {},
    Map<String, AccountBadgeStatus> authorBadges = const {},
    Map<String, LegendaryAward> authorAwards = const {},
  }) {
    final id = map['id']?.toString() ?? '';
    final authorId = map['author_id']?.toString() ?? '';
    final rawStatus = map['status']?.toString() ?? 'pending';
    final status = switch (rawStatus) {
      'approved' => CommunityPostStatus.approved,
      'rejected' => CommunityPostStatus.rejected,
      'needs_edit' => CommunityPostStatus.needsEdit,
      _ => CommunityPostStatus.pending,
    };

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      return DateTime.tryParse(val.toString())?.toLocal();
    }

    return CommunityPost(
      id: id,
      authorId: authorId,
      authorName: map['author_name']?.toString() ?? 'مستخدم',
      authorBadge: authorBadges[authorId] ?? AccountBadgeStatus.none,
      authorAward: authorAwards[authorId],
      content: map['content']?.toString() ?? '',
      category: CommunityPostCategory.fromString(
        map['category']?.toString(),
      ),
      status: status,
      likesCount: (map['likes_count'] as num?)?.toInt() ?? 0,
      isLikedByMe: likedPostIds.contains(id),
      isMine: currentUserId != null && currentUserId == authorId,
      rejectionReason: map['rejection_reason']?.toString(),
      isPinned: map['is_pinned'] == true,
      pinnedAt: parseDate(map['pinned_at']),
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
      approvedAt: parseDate(map['approved_at']),
      expiresAt: parseDate(map['expires_at']),
    );
  }
}
