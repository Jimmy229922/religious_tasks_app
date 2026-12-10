enum AppNotificationKind { announcement, interactive, communityEditRequest }

enum AppNotificationActionType { none, openRoute, communityEdit }

enum CommunityEditResponseStatus { none, pending, accepted, cancelled }

class AppInboxNotification {
  final String id;
  final String title;
  final String body;
  final AppNotificationKind kind;
  final String? targetUserId;
  final AppNotificationActionType actionType;
  final String? actionTarget;
  final String? actionLabel;
  final String? relatedPostId;
  final String? postOriginalContent;
  final String? editNote;
  final CommunityEditResponseStatus responseStatus;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final bool isLocalSmart;

  const AppInboxNotification({
    required this.id,
    required this.title,
    required this.body,
    this.kind = AppNotificationKind.announcement,
    this.targetUserId,
    this.actionType = AppNotificationActionType.none,
    this.actionTarget,
    this.actionLabel,
    this.relatedPostId,
    this.postOriginalContent,
    this.editNote,
    this.responseStatus = CommunityEditResponseStatus.none,
    required this.createdAt,
    this.expiresAt,
    this.isLocalSmart = false,
  });

  bool get isTargeted => targetUserId != null && targetUserId!.isNotEmpty;

  bool get hasPendingEditDecision =>
      kind == AppNotificationKind.communityEditRequest &&
      responseStatus == CommunityEditResponseStatus.pending;

  AppInboxNotification copyWith({
    CommunityEditResponseStatus? responseStatus,
  }) {
    return AppInboxNotification(
      id: id,
      title: title,
      body: body,
      kind: kind,
      targetUserId: targetUserId,
      actionType: actionType,
      actionTarget: actionTarget,
      actionLabel: actionLabel,
      relatedPostId: relatedPostId,
      postOriginalContent: postOriginalContent,
      editNote: editNote,
      responseStatus: responseStatus ?? this.responseStatus,
      createdAt: createdAt,
      expiresAt: expiresAt,
      isLocalSmart: isLocalSmart,
    );
  }

  factory AppInboxNotification.fromMap(Map<String, dynamic> map) {
    final rawKind = map['kind']?.toString() ?? 'announcement';
    final kind = switch (rawKind) {
      'interactive' => AppNotificationKind.interactive,
      'community_edit_request' => AppNotificationKind.communityEditRequest,
      _ => AppNotificationKind.announcement,
    };

    final rawActionType = map['action_type']?.toString() ?? 'none';
    final actionType = switch (rawActionType) {
      'open_route' => AppNotificationActionType.openRoute,
      'community_edit' => AppNotificationActionType.communityEdit,
      _ => AppNotificationActionType.none,
    };

    final rawResp = map['response_status']?.toString() ?? 'none';
    final responseStatus = switch (rawResp) {
      'pending' => CommunityEditResponseStatus.pending,
      'accepted' => CommunityEditResponseStatus.accepted,
      'cancelled' => CommunityEditResponseStatus.cancelled,
      _ => CommunityEditResponseStatus.none,
    };

    return AppInboxNotification(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString().trim() ?? 'تنبيه',
      body: map['body']?.toString().trim() ?? '',
      kind: kind,
      targetUserId: map['target_user_id']?.toString(),
      actionType: actionType,
      actionTarget: map['action_target']?.toString(),
      actionLabel: map['action_label']?.toString(),
      relatedPostId: map['related_post_id']?.toString(),
      postOriginalContent: map['post_original_content']?.toString(),
      editNote: map['edit_note']?.toString(),
      responseStatus: responseStatus,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      expiresAt: DateTime.tryParse(map['expires_at']?.toString() ?? '')?.toLocal(),
    );
  }
}
