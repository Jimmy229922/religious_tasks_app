enum CommunityPostStatus { pending, approved, rejected }

class CommunityPost {
  final String id;
  final String authorId;
  final String authorName;
  final String content;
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
    required this.content,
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
    int? likesCount,
    bool? isLikedByMe,
  }) {
    return CommunityPost(
      id: id,
      authorId: authorId,
      authorName: authorName ?? this.authorName,
      content: content,
      status: status,
      likesCount: likesCount ?? this.likesCount,
      isLikedByMe: isLikedByMe ?? this.isLikedByMe,
      isMine: isMine,
      rejectionReason: rejectionReason,
      isPinned: isPinned,
      pinnedAt: pinnedAt,
      createdAt: createdAt,
      approvedAt: approvedAt,
      expiresAt: expiresAt,
    );
  }

  factory CommunityPost.fromMap(
    Map<String, dynamic> map, {
    String? currentUserId,
    Set<String> likedPostIds = const {},
  }) {
    final id = map['id']?.toString() ?? '';
    final authorId = map['author_id']?.toString() ?? '';
    final rawStatus = map['status']?.toString() ?? 'pending';
    final status = switch (rawStatus) {
      'approved' => CommunityPostStatus.approved,
      'rejected' => CommunityPostStatus.rejected,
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
      content: map['content']?.toString() ?? '',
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
