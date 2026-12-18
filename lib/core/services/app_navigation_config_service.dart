import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'storage_service.dart';

class AppNavigationConfig {
  final bool showIbadat;
  final bool showServices;
  final bool showCommunity;
  final bool showGarden;
  final bool showVideos;

  const AppNavigationConfig({
    this.showIbadat = true,
    this.showServices = true,
    this.showCommunity = true,
    this.showGarden = true,
    this.showVideos = true,
  });

  List<int> get visibleLogicalTabs {
    final tabs = <int>[0];
    if (showIbadat) tabs.add(1);
    if (showServices) tabs.add(2);
    if (showCommunity) tabs.add(3);
    if (showGarden) tabs.add(4);
    if (showVideos) tabs.add(5);
    return tabs;
  }

  bool isLogicalTabVisible(int logicalIndex) => switch (logicalIndex) {
        0 => true,
        1 => showIbadat,
        2 => showServices,
        3 => showCommunity,
        4 => showGarden,
        5 => showVideos,
        _ => false,
      };

  factory AppNavigationConfig.fromMap(Map<String, dynamic> map) {
    return AppNavigationConfig(
      showIbadat: map['show_ibadat'] != false,
      showServices: map['show_services'] != false,
      showCommunity: map['show_community'] != false,
      showGarden: map['show_garden'] != false,
      showVideos: map['show_videos'] != false,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'show_ibadat': showIbadat,
        'show_services': showServices,
        'show_community': showCommunity,
        'show_garden': showGarden,
        'show_videos': showVideos,
      };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppNavigationConfig &&
        other.showIbadat == showIbadat &&
        other.showServices == showServices &&
        other.showCommunity == showCommunity &&
        other.showGarden == showGarden &&
        other.showVideos == showVideos;
  }

  @override
  int get hashCode => Object.hash(
        showIbadat,
        showServices,
        showCommunity,
        showGarden,
        showVideos,
      );
}

class AppNavigationConfigService {
  AppNavigationConfigService._();
  static final AppNavigationConfigService instance =
      AppNavigationConfigService._();

  static const String _cacheKey = 'app_navigation_config_v1';
  static const Duration _refreshCooldown = Duration(seconds: 25);

  final ValueNotifier<AppNavigationConfig> configNotifier =
      ValueNotifier<AppNavigationConfig>(const AppNavigationConfig());

  bool _initialized = false;
  DateTime? _lastFetchedAt;
  bool _isFetching = false;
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
        configNotifier.value = AppNavigationConfig.fromMap(
          Map<String, dynamic>.from(decoded),
        );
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
      return;
    }

    _isFetching = true;
    try {
      final row = await client
          .from('app_navigation_settings')
          .select(
            'show_ibadat,show_services,show_community,show_garden,show_videos',
          )
          .eq('id', 1)
          .maybeSingle()
          .timeout(const Duration(seconds: 8));
      _lastFetchedAt = DateTime.now();
      if (row != null) {
        final next = AppNavigationConfig.fromMap(
          Map<String, dynamic>.from(row),
        );
        _commitConfig(next);
      }
    } catch (e) {
      debugPrint('AppNavigationConfigService refresh failed: $e');
    } finally {
      _isFetching = false;
    }
  }

  void subscribeRealtime() {
    final client = _client;
    if (client == null || _channel != null) return;
    try {
      _channel = client
          .channel('public:app_navigation_settings')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'app_navigation_settings',
            callback: (payload) {
              if (payload.newRecord.isNotEmpty) {
                final next = AppNavigationConfig.fromMap(
                  Map<String, dynamic>.from(payload.newRecord),
                );
                _lastFetchedAt = DateTime.now();
                _commitConfig(next);
              }
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('AppNavigationConfigService realtime failed: $e');
    }
  }

  void _commitConfig(AppNavigationConfig next) {
    if (configNotifier.value != next) {
      configNotifier.value = next;
    }
    if (StorageService.isInitialized) {
      unawaited(
        StorageService.instance.prefs.setString(
          _cacheKey,
          jsonEncode(next.toMap()),
        ),
      );
    }
  }
}
