import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;

import 'package:religious_tasks_app/features/garden/services/garden_contest_service.dart';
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
  final ValueNotifier<bool> liveConnectedNotifier = ValueNotifier<bool>(false);
  String? _likedStateUid;
  final Set<String> _verifiedLikedPostIds = <String>{};
  final Set<String> _unverifiedLikedPostIds = <String>{};

  void _syncLikedUserScope(String? uid) {
    if (_likedStateUid == uid) return;
    _likedStateUid = uid;
    _verifiedLikedPostIds.clear();
    _unverifiedLikedPostIds.clear();
  }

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

  Future<
      ({
        List<CommunityPost> initialPosts,
        List<String> orderedRegularIds,
        int loadedRegularCount,
      })> fetchShuffledFeedInitial({
    int pageSize = 12,
    List<String>? preserveOrder,
    int minLoadCount = 0,
  }) async {
    final client = _client;
    if (client == null) {
      return (
        initialPosts: const <CommunityPost>[],
        orderedRegularIds: const <String>[],
        loadedRegularCount: 0,
      );
    }

    final uid = client.auth.currentUser?.id;
    _syncLikedUserScope(uid);
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final safePageSize = pageSize.clamp(1, 50);
    const selectCols =
        'id, author_id, author_name, content, category, status, likes_count, is_pinned, pinned_at, created_at, approved_at, expires_at';

    final results = await Future.wait<dynamic>([
      client
          .from('community_posts')
          .select(selectCols)
          .eq('status', 'approved')
          .eq('is_pinned', true)
          .gt('expires_at', nowIso)
          .order('pinned_at', ascending: false)
          .order('approved_at', ascending: false)
          .timeout(const Duration(seconds: 12)),
      client
          .from('community_posts')
          .select(selectCols)
          .eq('status', 'approved')
          .eq('is_pinned', false)
          .gt('likes_count', 0)
          .gt('expires_at', nowIso)
          .order('likes_count', ascending: false)
          .order('approved_at', ascending: false)
          .limit(1)
          .timeout(const Duration(seconds: 12)),
      client
          .from('community_posts')
          .select('id')
          .eq('status', 'approved')
          .eq('is_pinned', false)
          .gt('expires_at', nowIso)
          .timeout(const Duration(seconds: 12)),
    ]);

    final pinnedRows = results[0] as List<dynamic>;
    final topLikedRows = results[1] as List<dynamic>;
    final allRegularIdRows = results[2] as List<dynamic>;

    final excludedIds = <String>{
      for (final row in pinnedRows)
        if (row is Map && row['id'] != null) row['id'].toString(),
      for (final row in topLikedRows)
        if (row is Map && row['id'] != null) row['id'].toString(),
    };

    final fetchedRegularIds = <String>[
      for (final row in allRegularIdRows)
        if (row is Map &&
            row['id'] != null &&
            !excludedIds.contains(row['id'].toString()))
          row['id'].toString(),
    ];

    List<String> regularIds;
    if (preserveOrder != null && preserveOrder.isNotEmpty) {
      final orderIdx = <String, int>{
        for (var i = 0; i < preserveOrder.length; i++) preserveOrder[i]: i,
      };
      final kept = fetchedRegularIds.where(orderIdx.containsKey).toList()
        ..sort((a, b) => orderIdx[a]!.compareTo(orderIdx[b]!));
      final fresh = fetchedRegularIds
          .where((id) => !orderIdx.containsKey(id))
          .toList()
        ..shuffle(Random());
      regularIds = <String>[...kept, ...fresh];
    } else {
      regularIds = fetchedRegularIds..shuffle(Random());
    }

    final desiredCount =
        minLoadCount > safePageSize ? minLoadCount.clamp(0, 240) : safePageSize;
    final loadCount =
        desiredCount > regularIds.length ? regularIds.length : desiredCount;
    final firstChunkIds = regularIds.take(loadCount).toList(growable: false);

    final firstChunkRows = <dynamic>[];
    if (firstChunkIds.isNotEmpty) {
      const batchSize = 40;
      final batches = <Future<dynamic>>[];
      for (var i = 0; i < firstChunkIds.length; i += batchSize) {
        final end = i + batchSize > firstChunkIds.length
            ? firstChunkIds.length
            : i + batchSize;
        batches.add(
          client
              .from('community_posts')
              .select(selectCols)
              .eq('status', 'approved')
              .inFilter('id', firstChunkIds.sublist(i, end))
              .gt('expires_at', nowIso)
              .timeout(const Duration(seconds: 12)),
        );
      }
      final batchResults = await Future.wait<dynamic>(batches);
      for (final rows in batchResults) {
        firstChunkRows.addAll(rows as List<dynamic>);
      }
    }

    final chunkOrder = <String, int>{
      for (var i = 0; i < firstChunkIds.length; i++) firstChunkIds[i]: i,
    };

    final combinedRows = <dynamic>[
      ...pinnedRows,
      ...topLikedRows,
      ...firstChunkRows,
    ];
    final hydrated = await _buildHydratedPosts(client, uid, combinedRows);
    final activeById = <String, CommunityPost>{
      for (final post in hydrated)
        if (!post.isExpired) post.id: post,
    };

    final orderedPinned = <CommunityPost>[
      for (final row in pinnedRows)
        if (row is Map && activeById.containsKey(row['id']?.toString()))
          activeById[row['id'].toString()]!,
    ];
    final orderedTop = <CommunityPost>[
      for (final row in topLikedRows)
        if (row is Map && activeById.containsKey(row['id']?.toString()))
          activeById[row['id'].toString()]!,
    ];
    final orderedRegular = <CommunityPost>[
      for (final post in hydrated)
        if (!post.isExpired && chunkOrder.containsKey(post.id)) post,
    ]..sort((a, b) => (chunkOrder[a.id] ?? 0).compareTo(chunkOrder[b.id] ?? 0));

    return (
      initialPosts: <CommunityPost>[
        ...orderedPinned,
        ...orderedTop,
        ...orderedRegular,
      ],
      orderedRegularIds: regularIds,
      loadedRegularCount: firstChunkIds.length,
    );
  }

  Future<List<CommunityPost>> fetchApprovedPostsByIds(List<String> ids) async {
    final client = _client;
    if (client == null || ids.isEmpty) return const [];

    final uid = client.auth.currentUser?.id;
    _syncLikedUserScope(uid);
    final nowIso = DateTime.now().toUtc().toIso8601String();
    const selectCols =
        'id, author_id, author_name, content, category, status, likes_count, is_pinned, pinned_at, created_at, approved_at, expires_at';

    final rows = (await client
        .from('community_posts')
        .select(selectCols)
        .eq('status', 'approved')
        .inFilter('id', ids)
        .gt('expires_at', nowIso)
        .timeout(const Duration(seconds: 12))) as List<dynamic>;

    final hydrated = await _buildHydratedPosts(client, uid, rows);
    final orderIndex = <String, int>{
      for (var i = 0; i < ids.length; i++) ids[i]: i,
    };
    return hydrated
        .where((post) => !post.isExpired && orderIndex.containsKey(post.id))
        .toList()
      ..sort(
        (a, b) => (orderIndex[a.id] ?? 0).compareTo(orderIndex[b.id] ?? 0),
      );
  }

  Future<List<CommunityPost>> fetchApprovedFeed({
    int limit = 12,
    int offset = 0,
  }) async {
    final client = _client;
    if (client == null) return const [];

    final uid = client.auth.currentUser?.id;
    _syncLikedUserScope(uid);
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final safeLimit = limit.clamp(1, 50);
    final safeOffset = offset < 0 ? 0 : offset;

    final rows = await client
        .from('community_posts')
        .select(
          'id, author_id, author_name, content, category, status, likes_count, is_pinned, pinned_at, created_at, approved_at, expires_at',
        )
        .eq('status', 'approved')
        .gt('expires_at', nowIso)
        .order('is_pinned', ascending: false)
        .order('pinned_at', ascending: false)
        .order('approved_at', ascending: false)
        .range(safeOffset, safeOffset + safeLimit - 1)
        .timeout(const Duration(seconds: 12));

    final posts = await _buildHydratedPosts(
      client,
      uid,
      rows as List<dynamic>,
    );
    return sortApprovedFeed(
      posts.where((post) => !post.isExpired).toList(),
    );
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

  void subscribeToPostsChanges(
    void Function(PostgresChangePayload payload) onPayload,
  ) {
    final client = _client;
    if (client == null) return;
    _postsChannel?.unsubscribe();
    _postsChannel = client
        .channel('public:community_posts')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'community_posts',
          callback: onPayload,
        )
        .subscribe((status, _) {
      liveConnectedNotifier.value =
          status == RealtimeSubscribeStatus.subscribed;
    });
  }

  Future<void> unsubscribeFromPostsChanges() async {
    final channel = _postsChannel;
    _postsChannel = null;
    liveConnectedNotifier.value = false;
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

  Future<List<CommunityPost>> _buildHydratedPosts(
    SupabaseClient client,
    String? uid,
    List<dynamic> rows,
  ) async {
    _syncLikedUserScope(uid);
    final postMaps = rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
    if (postMaps.isEmpty) return const [];

    final postIds = postMaps
        .map((row) => row['id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
    final authorIds = postMaps
        .map((row) => row['author_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();

    final likesFuture = uid == null
        ? Future<Set<String>?>.value(<String>{})
        : _fetchMyLikedPostIds(client, uid, postIds);
    final badgesFuture =
        ReferralVerificationService.instance.fetchAuthorBadges(authorIds);
    final awardsFuture =
        GardenContestService.instance.fetchAuthorAwards(authorIds);

    final fetchedLikedIds = await likesFuture;
    final authorBadges = await badgesFuture;
    final authorAwards = await awardsFuture;
    final effectiveLikedIds =
        fetchedLikedIds ?? Set<String>.from(_verifiedLikedPostIds);

    return postMaps
        .map(
          (row) => CommunityPost.fromMap(
            row,
            currentUserId: uid,
            likedPostIds: effectiveLikedIds,
            authorBadges: authorBadges,
            authorAwards: authorAwards,
          ),
        )
        .toList();
  }

  Future<Set<String>?> _fetchMyLikedPostIds(
    SupabaseClient client,
    String uid,
    Iterable<String> postIds,
  ) async {
    _syncLikedUserScope(uid);
    final targetIds = postIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (targetIds.isEmpty) return <String>{};

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final rows = await client
            .from('community_post_likes')
            .select('post_id')
            .eq('user_id', uid)
            .inFilter('post_id', targetIds)
            .timeout(const Duration(seconds: 10));
        final fetched = (rows as List<dynamic>)
            .whereType<Map>()
            .map((r) => r['post_id']?.toString() ?? '')
            .where((id) => id.isNotEmpty)
            .toSet();
        for (final id in targetIds) {
          if (fetched.contains(id)) {
            _verifiedLikedPostIds.add(id);
          } else {
            _verifiedLikedPostIds.remove(id);
          }
          _unverifiedLikedPostIds.remove(id);
        }
        return fetched;
      } catch (e) {
        if (attempt == 1) {
          debugPrint('Failed loading user post likes: $e');
        }
      }
    }

    _unverifiedLikedPostIds.addAll(targetIds);
    return null;
  }

  Future<List<CommunityPost>> fetchMyPosts() async {
    final client = _client;
    final uid = client?.auth.currentUser?.id;
    _syncLikedUserScope(uid);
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

    return _buildHydratedPosts(
      client,
      uid,
      rows as List<dynamic>,
    );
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
        bool wasAlreadySynced,
      })> toggleLike(
    String postId, {
    bool expectedCurrentLiked = false,
  }) async {
    final client = _client;
    final uid = client?.auth.currentUser?.id;
    if (client == null || !hasAuthenticatedSession || uid == null) {
      throw const CommunityException('يرجى ربط حساب Google أولاً للإعجاب.');
    }
    _syncLikedUserScope(uid);
    try {
      if (_unverifiedLikedPostIds.contains(postId)) {
        final verified = await _fetchMyLikedPostIds(client, uid, [postId]);
        if (verified == null) {
          throw const CommunityException(
            'تعذر التحقق من حالة الإعجاب الآن، حاول مرة أخرى.',
          );
        }
        final serverLiked = verified.contains(postId);
        if (serverLiked != expectedCurrentLiked) {
          final postRow = await client
              .from('community_posts')
              .select('likes_count')
              .eq('id', postId)
              .maybeSingle()
              .timeout(const Duration(seconds: 8));
          final freshCount = (postRow?['likes_count'] as num?)?.toInt();
          return (
            liked: serverLiked,
            likesCount: freshCount ?? -1,
            challengeCount: 0,
            challengeTarget: 10,
            challengeClaimed: false,
            challengeJustGranted: false,
            wasAlreadySynced: true,
          );
        }
      }

      final res = await client
          .rpc('toggle_community_post_like', params: {'p_post_id': postId})
          .timeout(const Duration(seconds: 10));
      if (res is Map) {
        final liked = res['liked'] == true;
        _unverifiedLikedPostIds.remove(postId);
        if (liked) {
          _verifiedLikedPostIds.add(postId);
        } else {
          _verifiedLikedPostIds.remove(postId);
        }
        return (
          liked: liked,
          likesCount: (res['likes_count'] as num?)?.toInt() ?? 0,
          challengeCount: (res['challenge_count'] as num?)?.toInt() ?? 0,
          challengeTarget: (res['challenge_target'] as num?)?.toInt() ?? 10,
          challengeClaimed: res['challenge_claimed'] == true,
          challengeJustGranted: res['challenge_just_granted'] == true,
          wasAlreadySynced: false,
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
