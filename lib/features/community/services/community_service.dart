import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;

import '../models/community_post.dart';
import '../models/community_quota.dart';
import 'referral_verification_service.dart';

class CommunityException implements Exception {
  final String message;
  const CommunityException(this.message);

  @override
  String toString() => message;
}

class CommunityService {
  static const String watchedPendingIdsKey =
      'community_watched_pending_ids_v1';
  static const String notifiedApprovedIdsKey =
      'community_notified_approved_ids_v1';

  static final CommunityService _instance = CommunityService._internal();
  factory CommunityService() => _instance;
  CommunityService._internal();

  RealtimeChannel? _postsChannel;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get isReady => _client != null;

  bool get hasAuthenticatedSession => _client?.auth.currentSession != null;

  String? get currentUserId => _client?.auth.currentUser?.id;

  String? get currentUserEmail => _client?.auth.currentUser?.email;

  Stream<AuthState> get authStateChanges =>
      _client?.auth.onAuthStateChange ?? const Stream<AuthState>.empty();

  Future<List<CommunityPost>> fetchApprovedFeed() async {
    final client = _client;
    if (client == null) return const [];

    final uid = client.auth.currentUser?.id;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final Future<dynamic> postsFuture = client
        .from('community_posts')
        .select(
          'id, author_id, author_name, content, category, status, likes_count, is_pinned, pinned_at, created_at, approved_at, expires_at',
        )
        .eq('status', 'approved')
        .gt('expires_at', nowIso)
        .order('is_pinned', ascending: false)
        .order('pinned_at', ascending: false)
        .order('approved_at', ascending: false)
        .limit(100)
        .timeout(const Duration(seconds: 12));

    final Future<Set<String>> likesFuture = uid == null
        ? Future<Set<String>>.value(<String>{})
        : _fetchMyLikedPostIds(client, uid);

    final results = await Future.wait<dynamic>([postsFuture, likesFuture]);
    final rows = results[0] as List<dynamic>;
    final likedIds = results[1] as Set<String>;
    final authorIds = rows
        .whereType<Map>()
        .map((row) => row['author_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
    final authorBadges =
        await ReferralVerificationService.instance.fetchAuthorBadges(authorIds);

    final posts = rows
        .whereType<Map>()
        .map(
          (row) => CommunityPost.fromMap(
            Map<String, dynamic>.from(row),
            currentUserId: uid,
            likedPostIds: likedIds,
            authorBadges: authorBadges,
          ),
        )
        .where((post) => !post.isExpired)
        .toList();
    return sortApprovedFeed(posts);
  }

  static List<CommunityPost> sortApprovedFeed(List<CommunityPost> posts) {
    if (posts.length <= 1) return List<CommunityPost>.from(posts);

    final pinned = <CommunityPost>[];
    final regular = <CommunityPost>[];
    for (final post in posts) {
      if (post.isPinned) {
        pinned.add(post);
      } else {
        regular.add(post);
      }
    }

    int compareDatesDesc(DateTime a, DateTime b) => b.compareTo(a);

    pinned.sort((a, b) {
      final pinA = a.pinnedAt ?? a.approvedAt ?? a.createdAt;
      final pinB = b.pinnedAt ?? b.approvedAt ?? b.createdAt;
      final byPinned = compareDatesDesc(pinA, pinB);
      if (byPinned != 0) return byPinned;
      return compareDatesDesc(
        a.approvedAt ?? a.createdAt,
        b.approvedAt ?? b.createdAt,
      );
    });

    regular.sort(
      (a, b) => compareDatesDesc(
        a.approvedAt ?? a.createdAt,
        b.approvedAt ?? b.createdAt,
      ),
    );

    CommunityPost? topLiked;
    for (final post in regular) {
      if (post.likesCount <= 0) continue;
      if (topLiked == null || post.likesCount > topLiked.likesCount) {
        topLiked = post;
      }
    }

    if (topLiked != null) {
      regular.removeWhere((p) => p.id == topLiked!.id);
      return <CommunityPost>[...pinned, topLiked, ...regular];
    }
    return <CommunityPost>[...pinned, ...regular];
  }

  void subscribeToPostsChanges(void Function() onChanged) {
    final client = _client;
    if (client == null) return;
    _postsChannel?.unsubscribe();
    _postsChannel = client
        .channel('public:community_posts')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'community_posts',
          callback: (_) => onChanged(),
        )
        .subscribe();
  }

  Future<void> unsubscribeFromPostsChanges() async {
    final channel = _postsChannel;
    _postsChannel = null;
    if (channel != null) {
      try {
        await channel.unsubscribe();
      } catch (_) {}
    }
  }

  @pragma('vm:entry-point')
  static Future<void> checkPendingApprovalsBackground() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      try {
        await prefs.reload();
      } catch (_) {}

      final watched = prefs.getStringList(watchedPendingIdsKey) ?? const [];
      final safeIds = watched
          .where((id) => RegExp(r'^[0-9a-fA-F-]+$').hasMatch(id))
          .toList(growable: false);
      if (safeIds.isEmpty) {
        await AppNotificationService().cancelCommunityPendingCheckAlarm();
        return;
      }

      final notified =
          (prefs.getStringList(notifiedApprovedIdsKey) ?? const []).toSet();
      final queryIds = safeIds.map(Uri.encodeComponent).join(',');
      final uri = Uri.parse(
        '$kSupabaseUrl/rest/v1/community_posts'
        '?id=in.($queryIds)'
        '&status=eq.approved'
        '&deleted_at=is.null'
        '&select=id,content',
      );
      final response = await http.get(
        uri,
        headers: {
          'apikey': kSupabasePublishableKey,
          'Authorization': 'Bearer $kSupabasePublishableKey',
        },
      ).timeout(const Duration(seconds: 12));

      if (response.statusCode != 200 || response.body.isEmpty) return;
      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty) return;

      tz_data.initializeTimeZones();
      final notifService = AppNotificationService();
      final remainingWatched = safeIds.toSet();
      bool changed = false;

      for (final row in decoded) {
        if (row is! Map) continue;
        final id = row['id']?.toString() ?? '';
        final content = row['content']?.toString() ?? '';
        if (id.isEmpty) continue;

        remainingWatched.remove(id);
        changed = true;

        if (notified.add(id)) {
          await notifService.showCommunityPostApprovedNotification(
            postId: id,
            contentSnippet: content,
          );
        }
      }

      if (changed) {
        await prefs.setStringList(
          watchedPendingIdsKey,
          remainingWatched.toList(growable: false),
        );
        await prefs.setStringList(
          notifiedApprovedIdsKey,
          notified.toList(growable: false),
        );
      }

      if (remainingWatched.isEmpty) {
        await notifService.cancelCommunityPendingCheckAlarm();
      }
    } catch (e) {
      debugPrint('Background pending approvals check error: $e');
    }
  }

  Future<Set<String>> _fetchMyLikedPostIds(
    SupabaseClient client,
    String uid,
  ) async {
    try {
      final rows = await client
          .from('community_post_likes')
          .select('post_id')
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 10));
      return (rows as List<dynamic>)
          .whereType<Map>()
          .map((r) => r['post_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();
    } catch (e) {
      debugPrint('Failed loading user post likes: $e');
      return <String>{};
    }
  }

  Future<List<CommunityPost>> fetchMyPosts() async {
    final client = _client;
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null) return const [];

    final rows = await client
        .from('community_posts')
        .select(
          'id, author_id, author_name, content, category, status, likes_count, rejection_reason, is_pinned, pinned_at, created_at, approved_at, expires_at',
        )
        .eq('author_id', uid)
        .order('created_at', ascending: false)
        .limit(50)
        .timeout(const Duration(seconds: 12));

    final authorBadges =
        await ReferralVerificationService.instance.fetchAuthorBadges([uid]);

    return (rows as List<dynamic>)
        .whereType<Map>()
        .map(
          (row) => CommunityPost.fromMap(
            Map<String, dynamic>.from(row),
            currentUserId: uid,
            authorBadges: authorBadges,
          ),
        )
        .toList();
  }

  Future<CommunityQuota?> fetchMyQuota() async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) return null;

    final res = await client
        .rpc('get_my_community_quota')
        .timeout(const Duration(seconds: 10));
    if (res is Map) {
      return CommunityQuota.fromMap(Map<String, dynamic>.from(res));
    }
    return null;
  }

  Future<String> setDisplayName(String name) async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) {
      throw const CommunityException('يرجى ربط حساب Google أولاً للمتابعة.');
    }
    try {
      final res = await client
          .rpc('upsert_community_display_name', params: {'p_name': name})
          .timeout(const Duration(seconds: 10));
      return res?.toString() ?? name.trim();
    } catch (e) {
      throw CommunityException(_mapError(e));
    }
  }

  Future<CommunityImpact?> fetchMyImpact() async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) return null;
    try {
      final res = await client
          .rpc('get_my_community_impact')
          .timeout(const Duration(seconds: 10));
      if (res is Map) {
        return CommunityImpact.fromMap(Map<String, dynamic>.from(res));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<CommunityPost> createPost(
    String content, {
    CommunityPostCategory category = CommunityPostCategory.thought,
  }) async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) {
      throw const CommunityException('يرجى ربط حساب Google أولاً للنشر.');
    }
    try {
      final res = await client
          .rpc(
            'create_community_post',
            params: {
              'p_content': content,
              'p_category': category.apiValue,
            },
          )
          .timeout(const Duration(seconds: 12));
      if (res is Map) {
        return CommunityPost.fromMap(
          Map<String, dynamic>.from(res),
          currentUserId: currentUserId,
        );
      }
      throw const CommunityException('تعذر إرسال المنشور، حاول مرة أخرى.');
    } catch (e) {
      if (e is CommunityException) rethrow;
      throw CommunityException(_mapError(e));
    }
  }

  Future<
      ({
        bool liked,
        int likesCount,
        int challengeCount,
        int challengeTarget,
        bool challengeClaimed,
        bool challengeJustGranted,
      })> toggleLike(String postId) async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) {
      throw const CommunityException('يرجى ربط حساب Google أولاً للإعجاب.');
    }
    try {
      final res = await client
          .rpc('toggle_community_post_like', params: {'p_post_id': postId})
          .timeout(const Duration(seconds: 10));
      if (res is Map) {
        return (
          liked: res['liked'] == true,
          likesCount: (res['likes_count'] as num?)?.toInt() ?? 0,
          challengeCount: (res['challenge_count'] as num?)?.toInt() ?? 0,
          challengeTarget: (res['challenge_target'] as num?)?.toInt() ?? 10,
          challengeClaimed: res['challenge_claimed'] == true,
          challengeJustGranted: res['challenge_just_granted'] == true,
        );
      }
      throw const CommunityException('تعذر تحديث الإعجاب الآن.');
    } catch (e) {
      if (e is CommunityException) rethrow;
      throw CommunityException(_mapError(e));
    }
  }

  Future<bool> deleteMyPost(String postId) async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) {
      throw const CommunityException('يرجى ربط حساب Google أولاً.');
    }
    try {
      final res = await client
          .rpc('delete_own_community_post', params: {'p_post_id': postId})
          .timeout(const Duration(seconds: 10));
      return res == true;
    } catch (e) {
      throw CommunityException(_mapError(e));
    }
  }

  Future<bool> reportPost(String postId, String reason) async {
    final client = _client;
    if (client == null || !hasAuthenticatedSession) {
      throw const CommunityException('يرجى ربط حساب Google أولاً للإبلاغ.');
    }
    try {
      final res = await client
          .rpc(
            'report_community_post',
            params: {'p_post_id': postId, 'p_reason': reason},
          )
          .timeout(const Duration(seconds: 10));
      return res == true;
    } catch (e) {
      throw CommunityException(_mapError(e));
    }
  }

  String _mapError(Object error) {
    final raw = error.toString();
    if (raw.contains('MONTHLY_LIMIT_REACHED')) {
      return 'وصلت للحد الأقصى المسموح خلال ٣٠ يوماً.';
    }
    if (raw.contains('POST_COOLDOWN')) {
      return 'انتظر ٢٠ ثانية قبل إرسال منشور جديد.';
    }
    if (raw.contains('INVALID_POST_CONTENT')) {
      return 'يجب أن يكون نص المنشور بين ٥ و ٦٠٠ حرف.';
    }
    if (raw.contains('INVALID_POST_CATEGORY')) {
      return 'التصنيف المختار غير صالح.';
    }
    if (raw.contains('INVALID_DISPLAY_NAME')) {
      return 'يجب أن يكون الاسم الظاهر بين حرفين و ٣٥ حرفاً.';
    }
    if (raw.contains('DISPLAY_NAME_REQUIRED')) {
      return 'يرجى اختيار اسم العرض أولاً قبل النشر.';
    }
    if (raw.contains('AUTH_REQUIRED') ||
        raw.contains('GOOGLE_IDENTITY_REQUIRED')) {
      return 'يرجى ربط حساب Google الموثق أولاً من الإعدادات.';
    }
    if (raw.contains('POST_UNAVAILABLE')) {
      return 'هذا المنشور لم يعد متاحاً أو انتهت مدة صلاحيته.';
    }
    return 'تعذر الاتصال بالخادم، تأكد من الإنترنت وحاول مرة أخرى.';
  }
}
