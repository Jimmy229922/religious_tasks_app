import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _dispatchBubbleWakeFromRemoteMessage(RemoteMessage message) async {
  final mode = message.data['wake_bubble_mode']?.toString().trim() ?? '';
  if (mode != 'ATHKAR_MORNING' &&
      mode != 'ATHKAR_EVENING' &&
      mode != 'SURAH_MULK') {
    return;
  }

  final delaySeconds =
      (int.tryParse(message.data['delay_seconds']?.toString() ?? '5') ?? 5)
          .clamp(0, 20);
  try {
    await HomeWidget.saveWidgetData<String>('pending_fcm_wake_mode', mode);
    await HomeWidget.saveWidgetData<String>(
      'pending_fcm_wake_delay_ms',
      (delaySeconds * 1000).toString(),
    );
    await HomeWidget.updateWidget(
      qualifiedAndroidName: 'com.jimmy.religiousapp.AthkarBubbleWakeReceiver',
    );
  } catch (e) {
    debugPrint('Failed triggering FCM bubble wake receiver: $e');
  }
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  await _dispatchBubbleWakeFromRemoteMessage(message);
}

class FcmPushService {
  FcmPushService._internal();
  static final FcmPushService instance = FcmPushService._internal();

  static const String _topicAllUsers = 'all_users';
  static const String _topicPrefKey = 'fcm_subscribed_all_users_v1';
  static const String _lastTokenPrefKey = 'fcm_last_synced_token_v1';
  static const String _lastUidPrefKey = 'fcm_last_synced_uid_v1';
  static const String _lastSyncAtPrefKey = 'fcm_last_synced_at_ms_v1';
  static const String _pendingScheduleKey = 'fcm_pending_schedule_json_v1';
  static const String _lastSyncedScheduleKey = 'fcm_last_synced_schedule_json_v1';
  static const Duration _resyncInterval = Duration(hours: 24);

  final ValueNotifier<Map<String, dynamic>?> pendingTapDataNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> incomingPushDataNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<int> incomingPushTickNotifier = ValueNotifier<int>(0);

  bool _initialized = false;
  bool _initializing = false;
  String? _lastSyncedToken;
  String? _lastSyncedUserId;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedAppSub;

  Future<void> initialize() async {
    if (_initialized || _initializing) return;
    _initializing = true;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;

      _onMessageSub ??= FirebaseMessaging.onMessage.listen((message) {
        final data = _normalizeMessageData(message);
        final eventType = data['event_type']?.toString() ?? '';
        if (eventType == 'athkar_wake') {
          unawaited(_dispatchBubbleWakeFromRemoteMessage(message));
          incomingPushDataNotifier.value = data;
          return;
        }
        if (eventType == 'community_approved' ||
            eventType == 'community_likes_milestone') {
          incomingPushDataNotifier.value = data;
          return;
        }
        incomingPushTickNotifier.value = incomingPushTickNotifier.value + 1;
      });

      _onOpenedAppSub ??=
          FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _handleMessageTap(message);
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleMessageTap(initialMessage);
      }

      _tokenRefreshSub ??= messaging.onTokenRefresh.listen((newToken) {
        unawaited(_syncTokenToSupabase(newToken, force: true));
      });

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _syncTokenToSupabase(token);
      }

      _bindAuthListener();
      await _ensureTopicSubscribed(messaging);
      _initialized = true;
      unawaited(_flushPendingSchedule(force: false));
    } catch (e) {
      debugPrint('FCM init failed: $e');
    } finally {
      _initializing = false;
    }
  }

  Map<String, dynamic> _normalizeMessageData(RemoteMessage message) {
    final data = Map<String, dynamic>.from(message.data);
    if (message.notification != null) {
      data.putIfAbsent('title', () => message.notification?.title);
      data.putIfAbsent('body', () => message.notification?.body);
    }
    return data;
  }

  void _handleMessageTap(RemoteMessage message) {
    pendingTapDataNotifier.value = _normalizeMessageData(message);
  }

  void consumePendingTap() {
    pendingTapDataNotifier.value = null;
  }

  void consumeIncomingPushData() {
    incomingPushDataNotifier.value = null;
  }

  void _bindAuthListener() {
    if (_authSub != null) return;
    try {
      final client = Supabase.instance.client;
      _authSub = client.auth.onAuthStateChange.listen((data) async {
        if (data.event == AuthChangeEvent.initialSession) return;
        final token =
            _lastSyncedToken ?? await FirebaseMessaging.instance.getToken();
        if (token != null && token.isNotEmpty) {
          await _syncTokenToSupabase(token);
        }
      });
    } catch (_) {}
  }

  Future<void> _ensureTopicSubscribed(FirebaseMessaging messaging) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_topicPrefKey) == true) return;
      await messaging.subscribeToTopic(_topicAllUsers);
      await prefs.setBool(_topicPrefKey, true);
    } catch (e) {
      debugPrint('FCM topic subscription failed: $e');
    }
  }

  Future<void> _syncTokenToSupabase(String token, {bool force = false}) async {
    final cleanToken = token.trim();
    if (cleanToken.isEmpty) return;

    try {
      final client = Supabase.instance.client;
      final currentUid = client.auth.currentUser?.id ?? '';
      if (!force &&
          _lastSyncedToken == cleanToken &&
          _lastSyncedUserId == currentUid) {
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      if (!force) {
        final savedToken = prefs.getString(_lastTokenPrefKey);
        final savedUid = prefs.getString(_lastUidPrefKey) ?? '';
        final savedAtMs = prefs.getInt(_lastSyncAtPrefKey) ?? 0;
        final elapsedMs = DateTime.now().millisecondsSinceEpoch - savedAtMs;
        if (savedToken == cleanToken &&
            savedUid == currentUid &&
            elapsedMs >= 0 &&
            elapsedMs < _resyncInterval.inMilliseconds) {
          _lastSyncedToken = cleanToken;
          _lastSyncedUserId = currentUid;
          return;
        }
      }

      await client.rpc(
        'upsert_push_token',
        params: {
          'p_token': cleanToken,
          'p_platform': 'android',
        },
      ).timeout(const Duration(seconds: 10));

      _lastSyncedToken = cleanToken;
      _lastSyncedUserId = currentUid;
      await prefs.setString(_lastTokenPrefKey, cleanToken);
      await prefs.setString(_lastUidPrefKey, currentUid);
      await prefs.setInt(
        _lastSyncAtPrefKey,
        DateTime.now().millisecondsSinceEpoch,
      );
      unawaited(_flushPendingSchedule(force: true));
    } catch (e) {
      debugPrint('Failed syncing FCM token: $e');
    }
  }

  Future<bool> syncAthkarSchedule({
    required bool morningEnabled,
    required String morningUtcHhmm,
    required bool eveningEnabled,
    required String eveningUtcHhmm,
    required bool surahMulkEnabled,
    required String? surahMulkUtcHhmm,
    required bool autoFullscreen,
    bool force = false,
  }) async {
    final payload = <String, dynamic>{
      'p_morning_enabled': morningEnabled,
      'p_morning_utc_hhmm': morningUtcHhmm,
      'p_evening_enabled': eveningEnabled,
      'p_evening_utc_hhmm': eveningUtcHhmm,
      'p_surah_mulk_enabled': surahMulkEnabled,
      'p_surah_mulk_utc_hhmm': surahMulkUtcHhmm,
      'p_auto_fullscreen': autoFullscreen,
    };
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingScheduleKey, jsonEncode(payload));
      return await _flushPendingSchedule(force: force);
    } catch (e) {
      debugPrint('Failed saving pending FCM schedule: $e');
      return false;
    }
  }

  Future<bool> _flushPendingSchedule({bool force = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingScheduleKey);
      if (raw == null || raw.isEmpty) return false;

      if (!_initialized && !_initializing) {
        try {
          await initialize().timeout(const Duration(seconds: 6));
        } catch (_) {}
      }

      String? token = _lastSyncedToken ?? prefs.getString(_lastTokenPrefKey);
      if (token == null || token.trim().isEmpty) {
        token = await FirebaseMessaging.instance
            .getToken()
            .timeout(const Duration(seconds: 6));
      }
      final cleanToken = token?.trim() ?? '';
      if (cleanToken.isEmpty) return false;

      final combinedSignature = '$cleanToken|$raw';
      if (!force && prefs.getString(_lastSyncedScheduleKey) == combinedSignature) {
        return true;
      }

      final client = Supabase.instance.client;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      await client.rpc(
        'upsert_push_schedule',
        params: <String, dynamic>{
          'p_token': cleanToken,
          ...decoded,
        },
      ).timeout(const Duration(seconds: 10));

      _lastSyncedToken = cleanToken;
      await prefs.setString(_lastSyncedScheduleKey, combinedSignature);
      return true;
    } catch (e) {
      debugPrint('Failed flushing FCM schedule to Supabase: $e');
      return false;
    }
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _authSub?.cancel();
    await _onMessageSub?.cancel();
    await _onOpenedAppSub?.cancel();
  }
}
