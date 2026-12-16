import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/creator_video.dart';

class VideosService {
  VideosService._internal();
  static final VideosService instance = VideosService._internal();

  static const String _cacheKey = 'islamic_videos_feed_cache_v1';

  final ValueNotifier<List<FeaturedCreator>> creatorsNotifier =
      ValueNotifier<List<FeaturedCreator>>(const []);
  final ValueNotifier<List<CreatorVideo>> videosNotifier =
      ValueNotifier<List<CreatorVideo>>(const []);
  final ValueNotifier<bool> isLoadingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String?> errorNotifier = ValueNotifier<String?>(null);

  RealtimeChannel? _videosChannel;
  RealtimeChannel? _creatorsChannel;
  bool _cacheLoaded = false;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  void loadLocalCacheIfNeeded() {
    if (_cacheLoaded || !StorageService.isInitialized) return;
    _cacheLoaded = true;
    try {
      final raw = StorageService.instance.prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final rawCreators = decoded['creators'];
      final rawVideos = decoded['videos'];
      if (rawCreators is List) {
        creatorsNotifier.value = rawCreators
            .whereType<Map>()
            .map((e) => FeaturedCreator.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (rawVideos is List) {
        videosNotifier.value = rawVideos
            .whereType<Map>()
            .map((e) => CreatorVideo.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}
  }

  Future<void> _persistCache(
    List<FeaturedCreator> creators,
    List<CreatorVideo> videos,
  ) async {
    if (!StorageService.isInitialized) return;
    try {
      await StorageService.instance.prefs.setString(
        _cacheKey,
        jsonEncode({
          'creators': creators.map((e) => e.toMap()).toList(),
          'videos': videos.map((e) => e.toMap()).toList(),
        }),
      );
    } catch (_) {}
  }

  Future<void> fetchFeed({bool forceRefresh = false}) async {
    loadLocalCacheIfNeeded();
    if (isLoadingNotifier.value && !forceRefresh) return;

    final client = _client;
    if (client == null) {
      errorNotifier.value = 'الخدمة السحابية غير متاحة حالياً.';
      return;
    }

    isLoadingNotifier.value = true;
    errorNotifier.value = null;

    try {
      final creatorsFuture = client
          .from('featured_creators')
          .select(
            'id, name, title_badge, bio, avatar_url, is_verified, sort_order, youtube_url, facebook_url, tiktok_url, instagram_url, telegram_url, website_url',
          )
          .eq('is_active', true)
          .order('sort_order', ascending: true)
          .order('created_at', ascending: true)
          .timeout(const Duration(seconds: 12));

      final videosFuture = client
          .from('creator_videos')
          .select(
            'id, creator_id, title, description, video_url, platform, thumbnail_url, category, duration_label, is_featured, sort_order, clicks_count, created_at',
          )
          .eq('is_active', true)
          .order('is_featured', ascending: false)
          .order('sort_order', ascending: true)
          .order('created_at', ascending: false)
          .limit(120)
          .timeout(const Duration(seconds: 12));

      final results = await Future.wait<dynamic>([creatorsFuture, videosFuture]);
      final creatorsRows = results[0] as List<dynamic>;
      final videosRows = results[1] as List<dynamic>;

      final creators = creatorsRows
          .whereType<Map>()
          .map((e) => FeaturedCreator.fromMap(Map<String, dynamic>.from(e)))
          .toList();
      final videos = videosRows
          .whereType<Map>()
          .map((e) => CreatorVideo.fromMap(Map<String, dynamic>.from(e)))
          .toList();

      creatorsNotifier.value = creators;
      videosNotifier.value = videos;
      await _persistCache(creators, videos);
    } catch (_) {
      if (videosNotifier.value.isEmpty) {
        errorNotifier.value = 'تعذّر تحميل الفيديوهات الآن — تأكد من اتصالك بالإنترنت.';
      }
    } finally {
      isLoadingNotifier.value = false;
    }
  }

  void subscribeRealtime() {
    final client = _client;
    if (client == null) return;

    _videosChannel?.unsubscribe();
    _videosChannel = client
        .channel('public:creator_videos')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'creator_videos',
          callback: (_) => unawaited(fetchFeed(forceRefresh: true)),
        )
        .subscribe();

    _creatorsChannel?.unsubscribe();
    _creatorsChannel = client
        .channel('public:featured_creators')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'featured_creators',
          callback: (_) => unawaited(fetchFeed(forceRefresh: true)),
        )
        .subscribe();
  }

  void unsubscribeRealtime() {
    _videosChannel?.unsubscribe();
    _videosChannel = null;
    _creatorsChannel?.unsubscribe();
    _creatorsChannel = null;
  }

  Future<void> trackVideoClick(String videoId) async {
    if (videoId.isEmpty) return;

    final updated = videosNotifier.value.map((v) {
      if (v.id == videoId) {
        return v.copyWith(clicksCount: v.clicksCount + 1);
      }
      return v;
    }).toList();
    videosNotifier.value = updated;

    final client = _client;
    if (client == null) return;
    try {
      await client.rpc(
        'track_creator_video_click',
        params: {'p_video_id': videoId},
      );
    } catch (_) {}
  }

  Future<bool> openExternalPlatform(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    try {
      final launchedExternal = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launchedExternal) return true;
      return await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (_) {
      try {
        return await launchUrl(uri, mode: LaunchMode.platformDefault);
      } catch (_) {
        return false;
      }
    }
  }
}
