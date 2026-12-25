import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'storage_service.dart';

class HomeAnnouncementConfig {
  final bool isActive;
  final String message;
  final String badgeLabel;
  final String tone;
  final String actionTarget;
  final bool isDismissible;
  final int revision;
  final DateTime? expiresAt;

  const HomeAnnouncementConfig({
    this.isActive = false,
    this.message = '',
    this.badgeLabel = 'تنويه',
    this.tone = 'gold',
    this.actionTarget = 'none',
    this.isDismissible = true,
    this.revision = 1,
    this.expiresAt,
  });

  bool get isVisibleNow {
    if (!isActive || message.trim().isEmpty) return false;
    final exp = expiresAt;
    if (exp != null && !exp.isAfter(DateTime.now().toUtc())) return false;
    return true;
  }

  factory HomeAnnouncementConfig.fromMap(Map<String, dynamic> map) {
    return HomeAnnouncementConfig(
      isActive: map['is_active'] == true,
      message: (map['message']?.toString() ?? '').trim(),
      badgeLabel: (map['badge_label']?.toString() ?? '').trim(),
      tone: (map['tone']?.toString() ?? 'gold').trim(),
      actionTarget: (map['action_target']?.toString() ?? 'none').trim(),
      isDismissible: map['is_dismissible'] != false,
      revision: (map['revision'] as num?)?.toInt() ?? 1,
      expiresAt: map['expires_at'] != null
          ? DateTime.tryParse(map['expires_at'].toString())?.toUtc()
          : null,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'is_active': isActive,
        'message': message,
        'badge_label': badgeLabel,
        'tone': tone,
        'action_target': actionTarget,
        'is_dismissible': isDismissible,
        'revision': revision,
        'expires_at': expiresAt?.toIso8601String(),
      };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HomeAnnouncementConfig &&
        other.isActive == isActive &&
        other.message == message &&
        other.badgeLabel == badgeLabel &&
        other.tone == tone &&
        other.actionTarget == actionTarget &&
        other.isDismissible == isDismissible &&
        other.revision == revision &&
        other.expiresAt == expiresAt;
  }

  @override
  int get hashCode => Object.hash(
        isActive,
        message,
        badgeLabel,
        tone,
        actionTarget,
        isDismissible,
        revision,
        expiresAt,
      );
}

class HomeAnnouncementService {
  HomeAnnouncementService._();
  static final HomeAnnouncementService instance = HomeAnnouncementService._();

  static const String _cacheKey = 'home_announcement_bar_cache_v1';
  static const String _dismissedRevKey = 'home_announcement_dismissed_rev_v1';
  static const Duration _refreshCooldown = Duration(seconds: 30);

  final ValueNotifier<HomeAnnouncementConfig?> activeAnnouncementNotifier =
      ValueNotifier<HomeAnnouncementConfig?>(null);

  HomeAnnouncementConfig? _latestConfig;
  bool _initialized = false;
  bool _isFetching = false;
  DateTime? _lastFetchedAt;
  RealtimeChannel? _channel;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  void initLocal() {
    if (_initialized || !StorageService.isInitialized) return;
    _initialized = true;
    final raw = StorageService.instance.prefs.getString(_cacheKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _latestConfig = HomeAnnouncementConfig.fromMap(
          Map<String, dynamic>.from(decoded),
        );
        _publishVisible();
      }
    } catch (_) {}
  }

  Future<void> refreshFromCloud({bool force = false}) async {
    initLocal();
    final client = _client;
    if (client == null || _isFetching) return;
    final now = DateTime.now();
    if (!force &&
        _lastFetchedAt != null &&
        now.difference(_lastFetchedAt!) < _refreshCooldown) {
      _publishVisible();
      return;
    }

    _isFetching = true;
    try {
      final row = await client
          .from('home_announcement_bar')
          .select(
            'is_active,message,badge_label,tone,action_target,is_dismissible,revision,expires_at',
          )
          .eq('id', 1)
          .maybeSingle()
          .timeout(const Duration(seconds: 8));
      _lastFetchedAt = DateTime.now();
      if (row != null) {
        _commitConfig(
          HomeAnnouncementConfig.fromMap(Map<String, dynamic>.from(row)),
        );
      }
    } catch (e) {
      debugPrint('HomeAnnouncementService refresh failed: $e');
    } finally {
      _isFetching = false;
    }
  }

  void subscribeRealtime() {
    final client = _client;
    if (client == null || _channel != null) return;
    try {
      _channel = client
          .channel('public:home_announcement_bar')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'home_announcement_bar',
            callback: (payload) {
              if (payload.newRecord.isNotEmpty) {
                _lastFetchedAt = DateTime.now();
                _commitConfig(
                  HomeAnnouncementConfig.fromMap(
                    Map<String, dynamic>.from(payload.newRecord),
                  ),
                );
              }
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('HomeAnnouncementService realtime failed: $e');
    }
  }

  Future<void> dismissCurrent() async {
    final current = _latestConfig;
    if (current == null || !current.isDismissible) return;
    if (StorageService.isInitialized) {
      await StorageService.instance.prefs.setInt(
        _dismissedRevKey,
        current.revision,
      );
    }
    _publishVisible();
  }

  void _commitConfig(HomeAnnouncementConfig next) {
    _latestConfig = next;
    _publishVisible();
    if (StorageService.isInitialized) {
      unawaited(
        StorageService.instance.prefs.setString(
          _cacheKey,
          jsonEncode(next.toMap()),
        ),
      );
    }
  }

  void _publishVisible() {
    final cfg = _latestConfig;
    if (cfg == null || !cfg.isVisibleNow) {
      if (activeAnnouncementNotifier.value != null) {
        activeAnnouncementNotifier.value = null;
      }
      return;
    }
    final dismissedRev = StorageService.isInitialized
        ? (StorageService.instance.prefs.getInt(_dismissedRevKey) ?? 0)
        : 0;
    final nextVisible =
        (cfg.isDismissible && dismissedRev == cfg.revision) ? null : cfg;
    if (activeAnnouncementNotifier.value != nextVisible) {
      activeAnnouncementNotifier.value = nextVisible;
    }
  }
}
