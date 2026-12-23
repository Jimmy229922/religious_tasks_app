import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:intl/intl.dart' as intl;
import 'package:religious_tasks_app/core/services/global_challenge_service.dart';
import 'package:religious_tasks_app/features/community/services/referral_verification_service.dart';
import 'package:religious_tasks_app/features/garden/services/dhikr_garden_service.dart';
import 'package:religious_tasks_app/shared/services/telemetry/app_error_reporter.dart';

class BackupService {
  static final ValueNotifier<String?> linkedGoogleEmailNotifier =
      ValueNotifier<String?>(null);
  static final ValueNotifier<int> backupRestoredTickNotifier =
      ValueNotifier<int>(0);
  static final ValueNotifier<String?> remoteSessionKickedNotifier =
      ValueNotifier<String?>(null);
  static StreamSubscription<AuthState>? _authSub;
  static RealtimeChannel? _activeSessionChannel;
  static String? _subscribedSessionUid;
  static String? _lastSyncedSessionUid;
  static String? _cachedLocalSessionToken;
  static String? _cachedDeviceId;
  static String? _cachedDeviceLabel;
  static bool _isInteractiveSignInInProgress = false;
  static bool _isHandlingRemoteKick = false;
  static Future<bool>? _inFlightVerifyFuture;
  static DateTime? _lastSessionVerifiedAt;

  static const String _backupHeader = 'RELIGIOUS_APP_BACKUP_V1';
  static const String _googleAccountKey = 'saved_google_account_email';
  static const String _lastBackupTimeKey = 'last_cloud_backup_time';
  static const String _autoSyncEnabledKey = 'auto_cloud_sync_enabled';
  static const String _sessionTokenKey = 'active_auth_session_token_v1';
  static const String _fallbackDeviceIdKey = 'active_auth_fallback_device_id_v1';
  static const Duration _verifyCooldown = Duration(seconds: 15);
  static const MethodChannel _nativeChannel =
      MethodChannel('religious_tasks_app/native_adhan');
  static const int _maxBackupBytes = 512 * 1024;
  static const String _googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '84728157458-of471dh59h2922nlcltndchoniqfvvr8.apps.googleusercontent.com',
  );

  static const Set<String> _allowedBackupKeys = {
    'app_theme_mode_v1',
    'app_theme_mode',
    'quran_theme_mode_v1',
    'app_accent_color_v1',
    'app_text_scale_v1',
    'app_oled_black_v1',
    'hijri_date_offset_v1',
    'khatmah_target_days',
    'khatmah_start_page',
    'khatmah_start_date',
    'khatmah_daily_pages_v1',
    'khatmah_completed_history_v1',
    'khatmah_reminder_enabled_v1',
    'khatmah_reminder_hour_v1',
    'khatmah_reminder_minute_v1',
    'khatmah_saved_page_v1',
    'khatmah_last_read_page_v1',
    'khatmah_saved_surah_number_v1',
    'khatmah_saved_surah_name_v1',
    'athkar_morning_done_dates',
    'athkar_evening_done_dates',
    'athkar_morning_date',
    'athkar_morning_progress',
    'athkar_evening_date',
    'athkar_evening_progress',
    'athkar_sleep_date',
    'athkar_sleep_progress',
    'athkar_font_scale',
    'custom_user_athkar_v1',
    'last_opened_date_v2',
    'saved_tasks_v2',
    'athkar_streaks_v1',
    'earned_badges_v1',
    'total_dhikr_count_v1',
    'gratitude_count_v1',
    'quran_last_surah',
    'quran_last_ayah',
    'quran_last_surah_number',
    'quran_last_page',
    'quran_last_verse_text',
    'last_read_page_number',
    'last_read_surah_number',
    'last_read_surah_name',
    'quran_page_bookmark_number',
    'quran_page_bookmark_surah_name',
    'quran_page_bookmark_surah_number',
    'quran_verse_bookmark_page',
    'quran_verse_bookmark_verse',
    'quran_verse_bookmark_surah_name',
    'quran_verse_bookmark_surah_number',
    'quran_global_bookmark_page',
    'quran_global_bookmark_verse',
    'quran_global_bookmark_surah_name',
    'quran_global_bookmark_surah_number',
    'quran_global_bookmark_snippet',
    'quran_global_bookmark_full_text',
    'quran_global_bookmark_type',
    'kahf_page_bookmark_number',
    'kahf_verse_bookmark_page',
    'kahf_verse_bookmark_verse',
    'kahf_bookmark_page',
    'kahf_bookmark_verse',
    'kahf_bookmark_snippet',
    'kahf_bookmark_type',
    'friday_kahf_dismissed_date_v1',
    'prophet_prayer_counter',
    'custom_tasbeeh_athkar',
    'total_tasbeeh_count_v1',
    'favorite_radio_stations',
    'recent_radio_stations_v1',
    'radio_volume_v1',
    'calculation_method',
    'adhan_sound_type_v1',
    'hourly_dhikr_enabled_v1',
    'hourly_dhikr_interval_minutes_v1',
    'morning_athkar_reminder_enabled_v1',
    'evening_athkar_reminder_enabled_v1',
    'surah_mulk_bubble_enabled_v1',
    'surah_mulk_hour_v1',
    'surah_mulk_minute_v1',
    'floating_dhikr_enabled_v1',
    'selected_moazzen_id_v1',
    'salawat_reminder_enabled_v1',
    'salawat_interval_minutes_v1',
    'stop_adhan_on_volume_btn_v1',
    'stop_salawat_on_volume_btn_v1',
    'pre_adhan_reminder_minutes_v1',
    'post_adhan_reminder_enabled_v1',
    'post_adhan_reminder_minutes_v1',
    'happiness_jar_enabled_v1',
    'happiness_jar_hour_v1',
    'happiness_jar_minute_v1',
    'happiness_jar_favorites_v1',
    'user_custom_dhikrs_v1',
    'dhikr_cycle_start_time',
    'salawat_cycle_start_time',
    'moazzen_setup_banner_dismissed',
    'dhikr_garden_mood_override_v1',
    'dhikr_garden_realm_baselines_v1',
    'baqarah_daily_active_date_v1',
    'baqarah_daily_bookmarks_v1',
    'baqarah_daily_completed_sections_v1',
    'baqarah_daily_last_completed_date_v1',
    'baqarah_daily_missed_for_date_v1',
    'baqarah_daily_missed_yesterday_count_v1',
    'baqarah_daily_total_completed_v1',
    'baqarah_reader_font_size_v1',
    'friday_dua_counters_v1',
    'friday_sunan_checked_ids_v1',
    'friday_sunan_week_date_v1',
    'auto_athkar_fullscreen_enabled_v1',
    'dhikr_display_mode_v1',
    'evening_athkar_hour_v1',
    'evening_athkar_minute_v1',
    'moazzen_user_selected_v1',
    'morning_athkar_hour_v1',
    'morning_athkar_minute_v1',
    'quiet_hours_enabled_v1',
    'quiet_hours_end_hour_v1',
    'quiet_hours_end_minute_v1',
    'quiet_hours_start_hour_v1',
    'quiet_hours_start_minute_v1',
    'quran_preferred_reciter_id',
    'last_latitude',
    'last_longitude',
    'last_location_name',
    'shared_dhikr_saved_circles_v1',
    'community_seen_post_ids_v1',
    'app_inbox_read_ids_v1',
    'app_inbox_completed_ids_v1',
    'app_inbox_dismissed_ids_v1',
    'app_smart_athkar_log_v1',
  };

  static const Set<String> _allowedBackupKeyPrefixes = {
    'adhan_enabled_',
    'prayer_offset_',
    'saved_tasks_v2_last_date_',
    'khatmah_prayer_checks_',
  };

  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const ['email'],
    serverClientId: _googleWebClientId.isEmpty ? null : _googleWebClientId,
  );

  static bool _isAllowedBackupKey(String key) {
    return _allowedBackupKeys.contains(key) ||
        _allowedBackupKeyPrefixes.any(key.startsWith);
  }

  static String _normalizedEmail(String email) => email.trim().toLowerCase();

  static void clearRemoteSessionKickedNotice() {
    remoteSessionKickedNotifier.value = null;
  }

  static bool isSessionReplacedError(Object error) {
    return error.toString().contains('SESSION_REPLACED');
  }

  static Future<void> handleSessionReplacedIfError(Object error) async {
    if (isSessionReplacedError(error)) {
      await handleSessionReplacedOnAnotherDevice();
    }
  }

  static String _generateSessionToken() {
    final rng = Random.secure();
    return List<String>.generate(
      24,
      (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static Future<String> _getOrCreateLocalSessionToken({
    bool rotate = false,
  }) async {
    if (!rotate &&
        _cachedLocalSessionToken != null &&
        _cachedLocalSessionToken!.length >= 8) {
      return _cachedLocalSessionToken!;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!rotate) {
      final saved = prefs.getString(_sessionTokenKey)?.trim() ?? '';
      if (saved.length >= 8) {
        _cachedLocalSessionToken = saved;
        return saved;
      }
    }
    final nextToken = _generateSessionToken();
    _cachedLocalSessionToken = nextToken;
    await prefs.setString(_sessionTokenKey, nextToken);
    return nextToken;
  }

  static Future<String> _getDeviceId() async {
    if (_cachedDeviceId != null && _cachedDeviceId!.length >= 2) {
      return _cachedDeviceId!;
    }
    try {
      final raw = await _nativeChannel.invokeMethod<String>('getAndroidId');
      final cleaned = raw?.trim() ?? '';
      if (cleaned.length >= 2) {
        _cachedDeviceId = cleaned;
        return cleaned;
      }
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_fallbackDeviceIdKey)?.trim() ?? '';
    if (saved.length >= 2) {
      _cachedDeviceId = saved;
      return saved;
    }
    final generated =
        'dev_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(9999)}';
    await prefs.setString(_fallbackDeviceIdKey, generated);
    _cachedDeviceId = generated;
    return generated;
  }

  static Future<String> _getDeviceLabel() async {
    if (_cachedDeviceLabel != null && _cachedDeviceLabel!.isNotEmpty) {
      return _cachedDeviceLabel!;
    }
    try {
      final raw = await _nativeChannel.invokeMethod<String>('getDeviceLabel');
      final cleaned = raw?.trim() ?? '';
      if (cleaned.isNotEmpty) {
        _cachedDeviceLabel = cleaned;
        return cleaned;
      }
    } catch (_) {}
    final fallback = Platform.isAndroid
        ? 'Android'
        : Platform.isIOS
            ? 'iPhone'
            : Platform.operatingSystem;
    _cachedDeviceLabel = fallback;
    return fallback;
  }

  static void _subscribeActiveSessionRealtime(String uid) {
    if (uid.isEmpty) return;
    if (_subscribedSessionUid == uid && _activeSessionChannel != null) return;
    try {
      final client = Supabase.instance.client;
      unawaited(_unsubscribeActiveSessionRealtime());
      _subscribedSessionUid = uid;
      _activeSessionChannel = client
          .channel('user_active_session:$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'user_active_sessions',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: uid,
            ),
            callback: (payload) {
              if (_isInteractiveSignInInProgress || _isHandlingRemoteKick) {
                return;
              }
              if (payload.newRecord.isEmpty) return;
              final nextToken =
                  payload.newRecord['session_token']?.toString().trim() ?? '';
              final status =
                  payload.newRecord['status']?.toString().trim() ?? 'active';
              final activeLabel =
                  payload.newRecord['device_label']?.toString().trim() ?? '';
              final localToken = _cachedLocalSessionToken;
              if (localToken != null &&
                  (status != 'active' ||
                      (nextToken.isNotEmpty && nextToken != localToken))) {
                unawaited(
                  handleSessionReplacedOnAnotherDevice(
                    activeDeviceLabel: activeLabel,
                    verified: true,
                  ),
                );
              }
            },
          )
          .subscribe((status, [error]) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          unawaited(verifyActiveSession(force: true));
        }
      });
    } catch (_) {}
  }

  static Future<void> _unsubscribeActiveSessionRealtime() async {
    final channel = _activeSessionChannel;
    _activeSessionChannel = null;
    _subscribedSessionUid = null;
    if (channel != null) {
      try {
        await channel.unsubscribe();
      } catch (_) {}
    }
  }

  static Future<void> _claimActiveSessionOnServer() async {
    final client = Supabase.instance.client;
    final token = await _getOrCreateLocalSessionToken(rotate: true);
    final deviceId = await _getDeviceId();
    final deviceLabel = await _getDeviceLabel();
    await client
        .rpc(
          'claim_active_user_session',
          params: {
            'p_session_token': token,
            'p_device_id': deviceId,
            'p_device_label': deviceLabel,
          },
        )
        .timeout(const Duration(seconds: 12));
    _lastSessionVerifiedAt = DateTime.now();
  }

  static Future<bool> verifyActiveSession({bool force = false}) async {
    if (_isInteractiveSignInInProgress || _isHandlingRemoteKick) {
      return true;
    }
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentSession == null ||
          client.auth.currentUser == null) {
        return false;
      }
      if (!force &&
          _lastSessionVerifiedAt != null &&
          DateTime.now().difference(_lastSessionVerifiedAt!) <
              _verifyCooldown) {
        return true;
      }
      final inFlight = _inFlightVerifyFuture;
      if (inFlight != null) {
        return inFlight;
      }
      final future = _performVerifyActiveSession(client);
      _inFlightVerifyFuture = future;
      try {
        return await future;
      } finally {
        if (identical(_inFlightVerifyFuture, future)) {
          _inFlightVerifyFuture = null;
        }
      }
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _performVerifyActiveSession(SupabaseClient client) async {
    try {
      final uid = client.auth.currentUser?.id;
      if (uid == null || uid.isEmpty) return false;
      final token = await _getOrCreateLocalSessionToken();
      final deviceId = await _getDeviceId();
      final deviceLabel = await _getDeviceLabel();
      final res = await client
          .rpc(
            'verify_or_register_active_session',
            params: {
              'p_session_token': token,
              'p_device_id': deviceId,
              'p_device_label': deviceLabel,
            },
          )
          .timeout(const Duration(seconds: 10));

      if (_isInteractiveSignInInProgress || client.auth.currentUser?.id != uid) {
        return true;
      }
      if (res is Map) {
        final status = res['status']?.toString().trim() ?? 'active';
        if (status == 'replaced' || status == 'signed_out') {
          await handleSessionReplacedOnAnotherDevice(
            activeDeviceLabel: res['active_device_label']?.toString() ?? '',
            verified: true,
          );
          return false;
        }
        _lastSessionVerifiedAt = DateTime.now();
        return true;
      }
      return true;
    } catch (e) {
      if (isSessionReplacedError(e)) {
        await handleSessionReplacedOnAnotherDevice(verified: true);
        return false;
      }
      return true;
    }
  }

  static Future<void> handleSessionReplacedOnAnotherDevice({
    String activeDeviceLabel = '',
    bool verified = false,
  }) async {
    if (_isInteractiveSignInInProgress || _isHandlingRemoteKick) return;
    SupabaseClient? client;
    try {
      client = Supabase.instance.client;
    } catch (_) {}
    if (client?.auth.currentSession == null &&
        linkedGoogleEmailNotifier.value == null) {
      return;
    }

    if (!verified &&
        activeDeviceLabel.trim().isEmpty &&
        client?.auth.currentSession != null) {
      await verifyActiveSession(force: true);
      return;
    }

    _isHandlingRemoteKick = true;
    try {
      _cachedLocalSessionToken = null;
      _lastSessionVerifiedAt = null;
      await _unsubscribeActiveSessionRealtime();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_sessionTokenKey);
        await prefs.remove(_googleAccountKey);
      } catch (_) {}
      try {
        if (await _googleSignIn.isSignedIn()) {
          await _googleSignIn.signOut();
        }
      } catch (_) {}
      try {
        await client?.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
      await _handleSignedOutState();
      final cleanLabel = activeDeviceLabel.trim();
      remoteSessionKickedNotifier.value = cleanLabel.isNotEmpty
          ? 'تم تسجيل الدخول بنفس حساب Google من جهاز آخر ($cleanLabel)، ولا يُسمح بتشغيل بستان الذكر والحساب على أكثر من جهاز في نفس الوقت، لذلك تم تسجيل الخروج من هذا الجهاز.'
          : 'تم تسجيل الدخول بنفس حساب Google من جهاز آخر، ولا يُسمح بتشغيل بستان الذكر والحساب على أكثر من جهاز في نفس الوقت، لذلك تم تسجيل الخروج من هذا الجهاز.';
    } finally {
      _isHandlingRemoteKick = false;
    }
  }

  static void bindAuthListener() {
    if (_authSub != null) return;
    try {
      final client = Supabase.instance.client;
      _syncCurrentSessionState(client.auth.currentUser);
      _authSub = client.auth.onAuthStateChange.listen((data) {
        if (_isInteractiveSignInInProgress) return;
        if (data.event == AuthChangeEvent.signedOut) {
          if (!_isHandlingRemoteKick) {
            unawaited(_handleSignedOutState());
          }
        } else {
          unawaited(_syncCurrentSessionState(data.session?.user));
        }
      });
    } catch (_) {}
  }

  static Future<void> _handleSignedOutState() async {
    _lastSyncedSessionUid = null;
    _lastSessionVerifiedAt = null;
    _cachedLocalSessionToken = null;
    linkedGoogleEmailNotifier.value = null;
    await _unsubscribeActiveSessionRealtime();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_googleAccountKey);
      await prefs.remove(_sessionTokenKey);
    } catch (_) {}
    await DhikrGardenService.instance.clearLocalGarden();
    await GlobalChallengeService().handleSessionChanged(null);
    ReferralVerificationService.instance.clearCachedProfile();
  }

  static Future<void> _syncCurrentSessionState(User? user) async {
    if (_isInteractiveSignInInProgress) return;
    final email = user?.email?.trim();
    if (user == null || email == null || email.isEmpty) {
      if (linkedGoogleEmailNotifier.value != null) {
        linkedGoogleEmailNotifier.value = null;
      }
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_googleAccountKey);
      if (saved == null || _normalizedEmail(saved) != _normalizedEmail(email)) {
        await prefs.setString(_googleAccountKey, email);
      }
    } catch (_) {}
    if (linkedGoogleEmailNotifier.value != email) {
      linkedGoogleEmailNotifier.value = email;
    }
    _subscribeActiveSessionRealtime(user.id);
    if (_lastSyncedSessionUid != user.id) {
      _lastSyncedSessionUid = user.id;
      await verifyActiveSession(force: true);
      if (Supabase.instance.client.auth.currentUser?.id != user.id) {
        return;
      }
      await DhikrGardenService.instance.handleSessionChanged(user.id);
      await GlobalChallengeService().handleSessionChanged(user.id);
      unawaited(ReferralVerificationService.instance.handleAuthChanged(user.id));
    }
  }

  // Get saved Gmail / Google account email
  static Future<String?> getSavedGoogleAccount() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      final email = user?.email?.trim();
      if (user == null || email == null || email.isEmpty) {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.containsKey(_googleAccountKey)) {
          await prefs.remove(_googleAccountKey);
        }
        linkedGoogleEmailNotifier.value = null;
        return null;
      }
      final prefs = await SharedPreferences.getInstance();
      final savedEmail = prefs.getString(_googleAccountKey);
      if (savedEmail == null ||
          _normalizedEmail(savedEmail) != _normalizedEmail(email)) {
        await prefs.setString(_googleAccountKey, email);
      }
      linkedGoogleEmailNotifier.value = email;
      return email;
    } catch (_) {
      return null;
    }
  }

  // Save Gmail / Google account email
  static Future<void> saveGoogleAccount(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_googleAccountKey, email);
    linkedGoogleEmailNotifier.value = email;
  }

  // Unlink / Remove saved Google account
  static Future<void> unlinkGoogleAccount() async {
    _lastSyncedSessionUid = null;
    _lastSessionVerifiedAt = null;
    linkedGoogleEmailNotifier.value = null;
    await _unsubscribeActiveSessionRealtime();
    final prefs = await SharedPreferences.getInstance();
    final localToken =
        _cachedLocalSessionToken ?? prefs.getString(_sessionTokenKey) ?? '';
    _cachedLocalSessionToken = null;
    await prefs.remove(_googleAccountKey);
    await prefs.remove(_sessionTokenKey);
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentSession != null) {
        await client
            .rpc(
              'release_active_user_session',
              params: {'p_session_token': localToken},
            )
            .timeout(const Duration(seconds: 5));
      }
    } catch (_) {}
    await DhikrGardenService.instance.clearLocalGarden();
    await GlobalChallengeService().handleSessionChanged(null);
    ReferralVerificationService.instance.clearCachedProfile();
    try {
      if (await _googleSignIn.isSignedIn()) {
        await _googleSignIn.signOut();
      }
    } catch (_) {}
    try {
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
  }

  static Future<String?> selectGoogleAccount({
    bool autoRestoreLatest = true,
  }) async {
    if (_googleWebClientId.isEmpty) {
      debugPrint('Google authentication is not configured for this build.');
      return null;
    }

    _isInteractiveSignInInProgress = true;
    try {
      await _unsubscribeActiveSessionRealtime();
      _lastSyncedSessionUid = null;
      _lastSessionVerifiedAt = null;
      if (Supabase.instance.client.auth.currentSession == null) {
        try {
          if (await _googleSignIn.isSignedIn()) {
            await _googleSignIn.signOut();
          }
        } catch (_) {}
      }

      final account = await _googleSignIn.signIn();
      if (account == null) return null;

      final googleAuth = await account.authentication;
      final idToken = googleAuth.idToken;
      final accessToken = googleAuth.accessToken;
      if (idToken == null ||
          idToken.isEmpty ||
          accessToken == null ||
          accessToken.isEmpty) {
        await _googleSignIn.signOut();
        return null;
      }

      final response = await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );
      final user = response.user;
      if (response.session == null ||
          user == null ||
          user.email == null ||
          _normalizedEmail(user.email!) != _normalizedEmail(account.email)) {
        await unlinkGoogleAccount();
        return null;
      }

      await _finalizeAuthenticatedSession(
        user,
        autoRestoreLatest: autoRestoreLatest,
      );
      return user.email;
    } catch (e, stack) {
      if (e is PlatformException) {
        final msg = e.message ?? '';
        if (e.code == 'sign_in_canceled' ||
            msg.contains('ApiException: 16') ||
            msg.contains('ApiException: 12501')) {
          return null;
        }
      }
      debugPrint('Google/Supabase authentication failed: $e');
      AppErrorReporter.instance.reportSilent(
        e,
        stack,
        source: 'BackupService.googleSignIn',
      );
      await unlinkGoogleAccount();
    } finally {
      _isInteractiveSignInInProgress = false;
    }
    return null;
  }

  static Future<void> _finalizeAuthenticatedSession(
    User user, {
    required bool autoRestoreLatest,
  }) async {
    clearRemoteSessionKickedNotice();
    await _claimActiveSessionOnServer();
    await Supabase.instance.client.rpc('claim_legacy_app_backup');
    final email = user.email!;
    await saveGoogleAccount(email);
    _lastSyncedSessionUid = user.id;
    _subscribeActiveSessionRealtime(user.id);
    await DhikrGardenService.instance.handleSessionChanged(user.id);
    await GlobalChallengeService().handleSessionChanged(user.id);
    unawaited(ReferralVerificationService.instance.handleAuthChanged(user.id));

    if (autoRestoreLatest) {
      try {
        final metadata = await getCloudBackupMetadata(email);
        if (metadata != null && metadata['jsonStr'] != null) {
          final restored =
              await restoreBackupData(metadata['jsonStr'].toString());
          if (restored) {
            await DhikrGardenService.instance.handleSessionChanged(user.id);
            await GlobalChallengeService().handleSessionChanged(user.id);
            backupRestoredTickNotifier.value =
                backupRestoredTickNotifier.value + 1;
          }
        } else {
          await uploadToCloud(email);
        }
      } catch (e, stack) {
        debugPrint('Auto sync/restore on auth link failed: $e');
        AppErrorReporter.instance.reportSilent(
          e,
          stack,
          source: 'BackupService.autoSyncRestore',
        );
      }
    }
  }

  static String? _authenticatedOwnerId(String googleEmail) {
    final auth = Supabase.instance.client.auth;
    final session = auth.currentSession;
    final user = auth.currentUser;
    if (session == null ||
        user == null ||
        user.email == null ||
        _normalizedEmail(user.email!) != _normalizedEmail(googleEmail)) {
      return null;
    }
    return user.id;
  }

  // Get last backup time formatted
  static Future<String?> getLastBackupFormattedTime() async {
    final prefs = await SharedPreferences.getInstance();
    final millis = prefs.getInt(_lastBackupTimeKey);
    if (millis == null) return null;
    final dt = DateTime.fromMillisecondsSinceEpoch(millis);
    return intl.DateFormat('yyyy/MM/dd - hh:mm a', 'ar').format(dt);
  }

  // Check if auto cloud sync is enabled
  static Future<bool> isAutoSyncEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoSyncEnabledKey) ?? true;
  }

  // Toggle auto cloud sync
  static Future<void> setAutoSyncEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoSyncEnabledKey, enabled);
  }

  static Future<void> syncIfAutoEnabled({
    Duration minInterval = const Duration(minutes: 15),
  }) async {
    try {
      if (!await isAutoSyncEnabled()) return;
      final email = await getSavedGoogleAccount();
      if (email == null) return;

      final prefs = await SharedPreferences.getInstance();
      final lastMillis = prefs.getInt(_lastBackupTimeKey) ?? 0;
      if (lastMillis > 0 &&
          DateTime.now().millisecondsSinceEpoch - lastMillis <
              minInterval.inMilliseconds) {
        return;
      }
      await uploadToCloud(email);
    } catch (_) {}
  }

  // Generate complete JSON string of all app preferences and progress
  static Future<String> exportBackupData() async {
    final prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> backupMap = {};

    for (final key in prefs.getKeys()) {
      if (!_isAllowedBackupKey(key)) continue;
      final value = prefs.get(key);
      backupMap[key] = value;
    }

    final Map<String, dynamic> fullPackage = {
      'header': _backupHeader,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': backupMap,
    };

    final encoded = jsonEncode(fullPackage);
    if (utf8.encode(encoded).length > _maxBackupBytes) {
      throw const FormatException('Backup data is too large.');
    }
    return encoded;
  }

  // Share Backup as .json file
  static Future<void> shareBackupFile() async {
    final jsonStr = await exportBackupData();
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/rafiq_almuslim_backup.json');
    await file.writeAsString(jsonStr);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'نسخة احتياطية - تطبيق رفيق المسلم',
        text: '🌿 نسخة احتياطية محفوظة من تطبيق رفيق المسلم',
      ),
    );
  }

  // Share Backup as Raw Text
  static Future<void> shareBackupData() async {
    final jsonStr = await exportBackupData();
    SharePlus.instance.share(
      ShareParams(
        text: jsonStr,
        subject: 'نسخة احتياطية - تطبيق رفيق المسلم',
      ),
    );
  }

  // Cloud Sync to Supabase / Remote storage using Google Account Email
  static Future<bool> uploadToCloud(String googleEmail) async {
    try {
      final ownerId = _authenticatedOwnerId(googleEmail);
      if (ownerId == null) return false;
      final isSessionValid = await verifyActiveSession();
      if (!isSessionValid) return false;

      await DhikrGardenService.instance.syncWithCloud();
      if (_authenticatedOwnerId(googleEmail) == null) return false;
      final jsonStr = await exportBackupData();

      final supabase = Supabase.instance.client;
      await supabase.from('app_backups').upsert({
        'owner_id': ownerId,
        'backup_data': jsonStr,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'owner_id').timeout(const Duration(seconds: 15));

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        _lastBackupTimeKey,
        DateTime.now().millisecondsSinceEpoch,
      );

      return true;
    } catch (e, stack) {
      debugPrint("Cloud backup upload error: $e");
      await handleSessionReplacedIfError(e);
      AppErrorReporter.instance.reportSilent(
        e,
        stack,
        source: 'BackupService.uploadToCloud',
      );
      return false;
    }
  }

  // Get Cloud Backup Metadata before restoring
  static Future<Map<String, dynamic>?> getCloudBackupMetadata(
      String googleEmail) async {
    try {
      final ownerId = _authenticatedOwnerId(googleEmail);
      if (ownerId == null) return null;

      final supabase = Supabase.instance.client;
      final response = await supabase
          .from('app_backups')
          .select('backup_data, updated_at')
          .eq('owner_id', ownerId)
          .maybeSingle()
          .timeout(const Duration(seconds: 15));

      if (response != null && response['backup_data'] != null) {
        final backupJson = response['backup_data'].toString();
        if (utf8.encode(backupJson).length > _maxBackupBytes) return null;
        final decoded = jsonDecode(backupJson);
        if (decoded is! Map<String, dynamic> ||
            decoded['header'] != _backupHeader) {
          return null;
        }
        final fullPackage = decoded;
        final int timestamp = fullPackage['timestamp'] ?? 0;
        final dt = DateTime.fromMillisecondsSinceEpoch(
            timestamp > 0 ? timestamp : DateTime.now().millisecondsSinceEpoch);
        final formattedDate =
            intl.DateFormat('yyyy/MM/dd - hh:mm a', 'ar').format(dt);

        return {
          'formattedDate': formattedDate,
          'jsonStr': backupJson,
        };
      }
      return null;
    } catch (e, stack) {
      debugPrint("Error fetching cloud backup metadata: $e");
      AppErrorReporter.instance.reportSilent(
        e,
        stack,
        source: 'BackupService.getCloudBackupMetadata',
      );
      return null;
    }
  }

  // Cloud Restore from Supabase / Remote storage using Google Account Email
  static Future<bool> restoreFromCloud(String googleEmail) async {
    try {
      if (_authenticatedOwnerId(googleEmail) == null) return false;
      final metadata = await getCloudBackupMetadata(googleEmail);

      if (metadata != null && metadata['jsonStr'] != null) {
        final ok = await restoreBackupData(metadata['jsonStr'].toString());
        if (ok) {
          await DhikrGardenService.instance.handleSessionChanged(
            _authenticatedOwnerId(googleEmail),
          );
        }
        return ok;
      }
      return false;
    } catch (e, stack) {
      debugPrint("Cloud backup restore error: $e");
      AppErrorReporter.instance.reportSilent(
        e,
        stack,
        source: 'BackupService.restoreFromCloud',
      );
      return false;
    }
  }

  // Delete Cloud Backup record & account from Supabase (Google Play Data Deletion Policy Compliance)
  static Future<bool> deleteCloudBackup(String googleEmail) async {
    try {
      final ownerId = _authenticatedOwnerId(googleEmail);
      if (ownerId == null) return false;

      final supabase = Supabase.instance.client;
      try {
        await supabase
            .rpc('delete_user_account')
            .timeout(const Duration(seconds: 15));
      } catch (e) {
        debugPrint("RPC delete_user_account fallback: $e");
        await supabase
            .from('app_backups')
            .delete()
            .eq('owner_id', ownerId)
            .timeout(const Duration(seconds: 15));
      }
      await unlinkGoogleAccount();
      return true;
    } catch (e) {
      debugPrint("Error deleting cloud backup: $e");
      return false;
    }
  }

  // Restore app data from JSON string
  static Future<bool> restoreBackupData(String jsonStr) async {
    try {
      if (utf8.encode(jsonStr).length > _maxBackupBytes) return false;

      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map<String, dynamic>) return false;
      final fullPackage = decoded;
      if (fullPackage['header'] != _backupHeader) {
        return false;
      }

      final rawData = fullPackage['data'];
      if (rawData is! Map) return false;
      final data = Map<String, dynamic>.from(rawData);
      final approvedEntries = data.entries
          .where((entry) => _isAllowedBackupKey(entry.key))
          .toList(growable: false);

      // Validate the complete approved payload before changing any local value.
      // This prevents a malformed late entry from leaving a partial restore.
      for (final entry in approvedEntries) {
        final val = entry.value;
        final isPrimitive =
            val is bool || val is int || val is double || val is String;
        final isStringList = val is List && val.every((item) => item is String);
        if (!isPrimitive && !isStringList) return false;
      }

      final prefs = await SharedPreferences.getInstance();

      for (final entry in approvedEntries) {
        final key = entry.key;
        final val = entry.value;

        if (val is bool) {
          await prefs.setBool(key, val);
        } else if (val is int) {
          await prefs.setInt(key, val);
        } else if (val is double) {
          await prefs.setDouble(key, val);
        } else if (val is String) {
          await prefs.setString(key, val);
        } else if (val is List) {
          await prefs.setStringList(
            key,
            List<String>.from(val),
          );
        }
      }

      return true;
    } catch (e) {
      debugPrint("Error restoring backup data: $e");
      return false;
    }
  }
}
