import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_inbox_notification.dart';

class NotificationsCenterService {
  static final NotificationsCenterService _instance =
      NotificationsCenterService._internal();
  factory NotificationsCenterService() => _instance;
  NotificationsCenterService._internal();

  RealtimeChannel? _channel;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get isReady => _client != null;

  Stream<AuthState> get authStateChanges =>
      _client?.auth.onAuthStateChange ?? const Stream<AuthState>.empty();

  Future<List<AppInboxNotification>> fetchNotifications() async {
    final client = _client;
    if (client == null) return const [];

    final rows = await client
        .from('app_notifications')
        .select(
          'id, title, body, kind, target_user_id, action_type, action_target, '
          'action_label, related_post_id, post_original_content, edit_note, '
          'response_status, created_at, expires_at',
        )
        .eq('is_active', true)
        .order('created_at', ascending: false)
        .limit(50)
        .timeout(const Duration(seconds: 12));

    final now = DateTime.now();
    return (rows as List<dynamic>)
        .whereType<Map>()
        .map((row) => AppInboxNotification.fromMap(Map<String, dynamic>.from(row)))
        .where((item) =>
            item.id.isNotEmpty &&
            (item.expiresAt == null || item.expiresAt!.isAfter(now)))
        .toList();
  }

  void subscribeToChanges(void Function() onChanged) {
    final client = _client;
    if (client == null) return;
    _channel?.unsubscribe();
    _channel = client
        .channel('public:app_notifications')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'app_notifications',
          callback: (_) => onChanged(),
        )
        .subscribe();
  }

  Future<void> unsubscribe() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      try {
        await channel.unsubscribe();
      } catch (_) {}
    }
  }

  Future<String> respondToEditRequest({
    required String notificationId,
    required bool accept,
    String? editedContent,
  }) async {
    final client = _client;
    if (client == null || client.auth.currentSession == null) {
      throw Exception('AUTH_REQUIRED');
    }

    final res = await client
        .rpc(
          'respond_to_community_post_edit',
          params: {
            'p_notification_id': notificationId,
            'p_accept': accept,
            'p_edited_content': editedContent,
          },
        )
        .timeout(const Duration(seconds: 12));

    if (res is Map && res['status'] != null) {
      return res['status'].toString();
    }
    return accept ? 'accepted' : 'cancelled';
  }

  Future<void> trackEvent({
    required String notificationId,
    required String eventType,
  }) async {
    final client = _client;
    if (client == null ||
        !RegExp(r'^[0-9a-fA-F-]+$').hasMatch(notificationId)) {
      return;
    }
    await client.rpc(
      'track_app_notification_event',
      params: {
        'p_notification_id': notificationId,
        'p_event_type': eventType,
      },
    ).timeout(const Duration(seconds: 10));
  }
}
