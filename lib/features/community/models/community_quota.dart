class CommunityQuota {
  final String? displayName;
  final int usedPosts;
  final int maxPosts;
  final int remainingPosts;

  const CommunityQuota({
    required this.displayName,
    required this.usedPosts,
    required this.maxPosts,
    required this.remainingPosts,
  });

  bool get hasDisplayName =>
      displayName != null && displayName!.trim().length >= 2;

  bool get canPost => remainingPosts > 0;

  factory CommunityQuota.fromMap(Map<String, dynamic> map) {
    final maxPosts = (map['max_posts'] as num?)?.toInt() ?? 5;
    final usedPosts = (map['used_posts'] as num?)?.toInt() ?? 0;
    final remaining = (map['remaining_posts'] as num?)?.toInt() ??
        (maxPosts - usedPosts).clamp(0, maxPosts);
    return CommunityQuota(
      displayName: map['display_name']?.toString(),
      usedPosts: usedPosts,
      maxPosts: maxPosts,
      remainingPosts: remaining,
    );
  }
}
