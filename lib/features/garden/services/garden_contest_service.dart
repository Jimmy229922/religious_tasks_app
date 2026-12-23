import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/garden_contest.dart';

class GardenContestException implements Exception {
  final String message;

  const GardenContestException(this.message);

  @override
  String toString() => message;
}

class GardenContestService {
  GardenContestService._internal();
  static final GardenContestService instance = GardenContestService._internal();

  final ValueNotifier<GardenContestOverview?> overviewNotifier =
      ValueNotifier<GardenContestOverview?>(null);
  final ValueNotifier<bool> liveConnectedNotifier = ValueNotifier<bool>(false);

  RealtimeChannel? _channel;
  Timer? _realtimeDebounce;
  Timer? _fallbackTimer;
  int _activeSubscribers = 0;

  bool get hasActiveContest =>
      overviewNotifier.value?.contest?.isActive ?? false;

  void attachLiveListener() {
    _activeSubscribers++;
    _fallbackTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (_activeSubscribers > 0 && !liveConnectedNotifier.value) {
        unawaited(fetchOverview());
      }
    });
    if (_channel != null) return;
    final client = _client;
    if (client == null) return;
    _channel = client
        .channel('public:garden_contests_live')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'garden_contests',
          callback: (_) => _scheduleLiveRefresh(),
        )
        .subscribe((status, _) {
      liveConnectedNotifier.value =
          status == RealtimeSubscribeStatus.subscribed;
    });
  }

  void detachLiveListener() {
    if (_activeSubscribers > 0) _activeSubscribers--;
    if (_activeSubscribers > 0) return;
    _realtimeDebounce?.cancel();
    _realtimeDebounce = null;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _channel?.unsubscribe();
    _channel = null;
    liveConnectedNotifier.value = false;
  }

  void _scheduleLiveRefresh() {
    if (_realtimeDebounce?.isActive ?? false) return;
    _realtimeDebounce = Timer(const Duration(milliseconds: 900), () {
      _realtimeDebounce = null;
      if (_activeSubscribers > 0) {
        unawaited(fetchOverview());
      }
    });
  }

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  String? get currentUserId => _client?.auth.currentUser?.id;

  bool get isSignedIn {
    final user = _client?.auth.currentUser;
    return user != null && (user.email?.trim().isNotEmpty ?? false);
  }

  Future<GardenContestOverview?> fetchOverview() async {
    final client = _client;
    if (client == null) return overviewNotifier.value;
    try {
      final res = await client
          .rpc('get_garden_contest_overview')
          .timeout(const Duration(seconds: 12));
      if (res is Map) {
        final overview =
            GardenContestOverview.fromMap(Map<String, dynamic>.from(res));
        overviewNotifier.value = overview;
        return overview;
      }
    } catch (e) {
      debugPrint('GardenContestService.fetchOverview error: $e');
    }
    return overviewNotifier.value;
  }

  Future<void> joinContest(String contestId) async {
    final client = _client;
    if (client == null || !isSignedIn) {
      throw const GardenContestException(
        'يرجى تسجيل الدخول بحساب Google أولاً للمشاركة في المسابقة.',
      );
    }
    try {
      await client.rpc(
        'join_garden_contest',
        params: {'p_contest_id': contestId},
      ).timeout(const Duration(seconds: 12));
      await fetchOverview();
    } catch (e) {
      final raw = e.toString();
      if (raw.contains('EMAIL_REQUIRED') || raw.contains('AUTH_REQUIRED')) {
        throw const GardenContestException(
          'يرجى ربط حساب Google أولاً لتتمكن من التسجيل.',
        );
      }
      if (raw.contains('USER_BANNED')) {
        throw const GardenContestException(
          'لا يمكنك المشاركة حالياً بسبب وجود مخالفة نشطة في البستان.',
        );
      }
      if (raw.contains('USER_DISQUALIFIED')) {
        throw const GardenContestException(
          'تم استبعاد هذا الحساب من المسابقة من قبل الإدارة.',
        );
      }
      if (raw.contains('CONTEST_CLOSED')) {
        throw const GardenContestException(
          'انتهى باب المشاركة في هذه المسابقة.',
        );
      }
      throw const GardenContestException(
        'تعذر إتمام التسجيل حالياً، يرجى المحاولة لاحقاً.',
      );
    }
  }

  Future<Map<String, LegendaryAward>> fetchAuthorAwards(
    Set<String> userIds,
  ) async {
    final client = _client;
    final cleanIds =
        userIds.where((id) => id.trim().isNotEmpty).toList(growable: false);
    if (client == null || cleanIds.isEmpty) {
      return const <String, LegendaryAward>{};
    }
    try {
      final res = await client.rpc(
        'get_user_legendary_awards',
        params: {'p_user_ids': cleanIds},
      ).timeout(const Duration(seconds: 10));
      if (res is Map) {
        final out = <String, LegendaryAward>{};
        for (final entry in res.entries) {
          if (entry.value is Map) {
            out[entry.key.toString()] = LegendaryAward.fromMap(
              Map<String, dynamic>.from(entry.value as Map),
            );
          }
        }
        return out;
      }
    } catch (_) {}
    return const <String, LegendaryAward>{};
  }

  Future<List<LegendaryAward>> fetchOwnerAwards(String ownerUserId) async {
    final client = _client;
    if (client == null || ownerUserId.trim().isEmpty) {
      return const <LegendaryAward>[];
    }
    try {
      final res = await client.rpc(
        'get_garden_owner_awards',
        params: {'p_owner_user_id': ownerUserId},
      ).timeout(const Duration(seconds: 10));
      if (res is List) {
        return res
            .whereType<Map>()
            .map((e) => LegendaryAward.fromMap(Map<String, dynamic>.from(e)))
            .toList(growable: false);
      }
    } catch (_) {}
    return const <LegendaryAward>[];
  }

  Future<List<ContestCertificate>> fetchMyCertificates() async {
    final client = _client;
    if (client == null || !isSignedIn) {
      return const <ContestCertificate>[];
    }
    try {
      final res = await client
          .rpc('get_my_contest_certificates')
          .timeout(const Duration(seconds: 10));
      if (res is List) {
        return res
            .whereType<Map>()
            .map((e) =>
                ContestCertificate.fromMap(Map<String, dynamic>.from(e)))
            .toList(growable: false);
      }
    } catch (_) {}
    return const <ContestCertificate>[];
  }

  Future<bool> setFeaturedAward(String awardId) async {
    final client = _client;
    if (client == null || !isSignedIn) return false;
    try {
      await client.rpc(
        'set_featured_legendary_award',
        params: {'p_award_id': awardId},
      ).timeout(const Duration(seconds: 10));
      return true;
    } catch (_) {
      return false;
    }
  }
}
