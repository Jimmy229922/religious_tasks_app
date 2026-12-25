import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/verification_badge.dart';

class ReferralException implements Exception {
  final String message;
  final bool isRetryable;

  const ReferralException(this.message, {this.isRetryable = false});

  @override
  String toString() => message;
}

class ReferralVerificationService {
  ReferralVerificationService._internal();
  static final ReferralVerificationService instance =
      ReferralVerificationService._internal();

  static const MethodChannel _nativeChannel =
      MethodChannel('religious_tasks_app/native_adhan');

  static const String defaultPlayStoreUrl =
      'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp';
  static const String _pendingReferralCodeKey =
      'pending_install_referral_code_v1';
  static const String _installReferrerCheckedKey =
      'install_referrer_checked_v1';
  static const String _installReferrerAttemptsKey =
      'install_referrer_attempts_v1';
  static const int _maxInstallReferrerAttempts = 6;
  static final RegExp _referralCodePattern = RegExp(r'^[A-Z0-9-]{4,24}$');

  final ValueNotifier<ReferralProfileStatus?> profileNotifier =
      ValueNotifier<ReferralProfileStatus?>(null);
  final ValueNotifier<String?> autoRedeemedCodeNotifier =
      ValueNotifier<String?>(null);

  String? _cachedDeviceId;
  bool _isAutoRedeeming = false;
  bool _isCapturingReferrer = false;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get hasAuthenticatedSession => _client?.auth.currentSession != null;

  static String normalizeReferralCode(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), '').toUpperCase();

  static String buildInviteStoreUrl({
    String? baseUrl,
    String? referralCode,
  }) {
    final rawBase = baseUrl?.trim() ?? '';
    final base = rawBase.isNotEmpty ? rawBase : defaultPlayStoreUrl;
    final code = normalizeReferralCode(referralCode ?? '');
    if (code.isEmpty || !_referralCodePattern.hasMatch(code)) return base;
    final uri = Uri.tryParse(base);
    if (uri == null || !uri.hasScheme) return base;
    final params = Map<String, String>.from(uri.queryParameters)
      ..remove('referrer');
    params['referrer'] = code;
    return uri.replace(queryParameters: params).toString();
  }

  String get myInviteStoreUrl {
    final profile = profileNotifier.value;
    return buildInviteStoreUrl(
      baseUrl: profile?.playStoreUrl,
      referralCode: profile?.referralCode,
    );
  }

  static String? parseReferralCodeFromReferrer(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (!trimmed.contains('=')) {
      String decoded;
      try {
        decoded = Uri.decodeComponent(trimmed);
      } catch (_) {
        decoded = trimmed;
      }
      final direct = normalizeReferralCode(decoded);
      return _referralCodePattern.hasMatch(direct) ? direct : null;
    }
    Map<String, String> params;
    try {
      params = Uri.splitQueryString(trimmed);
    } catch (_) {
      return null;
    }
    final candidate =
        normalizeReferralCode(params['rm_ref'] ?? params['utm_content'] ?? '');
    if (candidate.isEmpty || !_referralCodePattern.hasMatch(candidate)) {
      return null;
    }
    return candidate;
  }

  String? get pendingInstallReferralCode {
    if (!StorageService.isInitialized) return null;
    final code =
        StorageService.instance.prefs.getString(_pendingReferralCodeKey) ?? '';
    final normalized = normalizeReferralCode(code);
    return normalized.isEmpty ? null : normalized;
  }

  Future<void> _clearPendingReferralCode() async {
    if (!StorageService.isInitialized) return;
    await StorageService.instance.prefs.remove(_pendingReferralCodeKey);
  }

  Future<void> captureInstallReferrer() async {
    if (kIsWeb || !Platform.isAndroid || !StorageService.isInitialized) return;
    if (_isCapturingReferrer) return;
    final prefs = StorageService.instance.prefs;
    if (prefs.getBool(_installReferrerCheckedKey) ?? false) {
      unawaited(tryAutoRedeemPendingReferral());
      return;
    }
    final attempts = prefs.getInt(_installReferrerAttemptsKey) ?? 0;
    if (attempts >= _maxInstallReferrerAttempts) {
      await prefs.setBool(_installReferrerCheckedKey, true);
      return;
    }
    _isCapturingReferrer = true;
    try {
      final raw = await _nativeChannel
          .invokeMethod<String>('getInstallReferrer')
          .timeout(const Duration(seconds: 12));
      final code = parseReferralCodeFromReferrer(raw ?? '');
      if (code != null) {
        await prefs.setString(_pendingReferralCodeKey, code);
      }
      await prefs.setBool(_installReferrerCheckedKey, true);
    } catch (e) {
      await prefs.setInt(_installReferrerAttemptsKey, attempts + 1);
      debugPrint('Install referrer capture skipped: $e');
      return;
    } finally {
      _isCapturingReferrer = false;
    }
    await tryAutoRedeemPendingReferral();
  }

  Future<void> tryAutoRedeemPendingReferral() async {
    if (_isAutoRedeeming) return;
    final code = pendingInstallReferralCode;
    if (code == null || !hasAuthenticatedSession) return;
    _isAutoRedeeming = true;
    try {
      final profile = profileNotifier.value ?? await fetchMyProfile();
      if (profile == null) return;
      if ((profile.email ?? '').trim().isEmpty) return;
      if (profile.hasRedeemedReferral ||
          normalizeReferralCode(profile.referralCode) == code) {
        await _clearPendingReferralCode();
        return;
      }
      await redeemReferralCode(code);
      await _clearPendingReferralCode();
      autoRedeemedCodeNotifier.value = code;
    } on ReferralException catch (e) {
      if (!e.isRetryable) {
        await _clearPendingReferralCode();
      }
    } catch (e) {
      debugPrint('Auto referral redeem skipped: $e');
    } finally {
      _isAutoRedeeming = false;
    }
  }

  void clearCachedProfile() {
    profileNotifier.value = null;
  }

  Future<void> handleAuthChanged(String? uid) async {
    if (uid == null || uid.isEmpty) {
      clearCachedProfile();
      return;
    }
    await fetchMyProfile();
  }

  Future<String?> _getDeviceId() async {
    if (_cachedDeviceId != null) return _cachedDeviceId;
    try {
      final raw = await _nativeChannel.invokeMethod<String>('getAndroidId');
      final cleaned = raw?.trim() ?? '';
      if (cleaned.isNotEmpty) {
        _cachedDeviceId = cleaned;
        return cleaned;
      }
    } catch (_) {}
    return null;
  }

  Future<ReferralProfileStatus?> fetchMyProfile({
    bool throwOnError = false,
  }) async {
    final client = _client;
    if (client == null || client.auth.currentSession == null) {
      profileNotifier.value = null;
      return null;
    }

    try {
      final res = await client
          .rpc('ensure_my_verification_profile')
          .timeout(const Duration(seconds: 12));
      if (res is Map) {
        final parsed = ReferralProfileStatus.fromMap(
          Map<String, dynamic>.from(res),
        );
        profileNotifier.value = parsed;
        if (!_isAutoRedeeming && pendingInstallReferralCode != null) {
          unawaited(tryAutoRedeemPendingReferral());
        }
        return parsed;
      }
      return null;
    } catch (e) {
      debugPrint('Failed fetching verification profile: $e');
      if (throwOnError) {
        throw ReferralException(_mapError(e));
      }
      return profileNotifier.value;
    }
  }

  Future<ReferralProfileStatus> redeemReferralCode(String rawCode) async {
    final client = _client;
    if (client == null || client.auth.currentSession == null) {
      throw const ReferralException(
        'يرجى ربط حساب Google أولاً لتتمكن من تفعيل رمز الدعوة.',
      );
    }

    final normalized =
        rawCode.trim().replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (normalized.length < 4) {
      throw const ReferralException('يرجى إدخال رمز دعوة صحيح.');
    }

    try {
      final deviceId = await _getDeviceId();
      final res = await client
          .rpc(
            'redeem_referral_code',
            params: {
              'p_code': normalized,
              'p_device_id': deviceId,
            },
          )
          .timeout(const Duration(seconds: 12));

      if (res is Map) {
        final parsed = ReferralProfileStatus.fromMap(
          Map<String, dynamic>.from(res),
        );
        profileNotifier.value = parsed;
        return parsed;
      }
      throw const ReferralException(
        'تعذر التحقق من رمز الدعوة الآن.',
        isRetryable: true,
      );
    } catch (e) {
      if (e is ReferralException) rethrow;
      throw ReferralException(
        _mapError(e),
        isRetryable: _isRetryableError(e),
      );
    }
  }

  bool _isRetryableError(Object error) {
    final raw = error.toString();
    const terminalCodes = <String>[
      'REFERRAL_ALREADY_USED',
      'INVALID_REFERRAL_CODE',
      'SELF_REFERRAL_NOT_ALLOWED',
      'CIRCULAR_REFERRAL_NOT_ALLOWED',
      'DEVICE_ALREADY_REFERRED',
    ];
    return !terminalCodes.any(raw.contains);
  }

  Future<Map<String, AccountBadgeStatus>> fetchAuthorBadges(
    Iterable<String> userIds,
  ) async {
    final client = _client;
    if (client == null) return const {};

    final uniqueIds = userIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .take(120)
        .toList(growable: false);
    if (uniqueIds.isEmpty) return const {};

    try {
      final res = await client
          .rpc(
            'get_community_author_badges',
            params: {'p_user_ids': uniqueIds},
          )
          .timeout(const Duration(seconds: 10));

      if (res is! List) return const {};
      final result = <String, AccountBadgeStatus>{};
      for (final row in res) {
        if (row is! Map) continue;
        final uid = row['user_id']?.toString() ?? '';
        if (uid.isEmpty) continue;
        result[uid] = AccountBadgeStatus.fromString(
          row['badge_status']?.toString(),
        );
      }
      return result;
    } catch (e) {
      debugPrint('Failed loading author badges: $e');
      return const {};
    }
  }

  String _mapError(Object error) {
    final raw = error.toString();
    if (raw.contains('REFERRAL_ALREADY_USED')) {
      return 'تم استخدام رمز دعوة لهذا الحساب من قبل؛ لا يمكن إدخال أكثر من رمز.';
    }
    if (raw.contains('INVALID_REFERRAL_CODE')) {
      return 'رمز الدعوة غير صحيح. تأكد من كتابة الرمز كما وصلك من صديقك.';
    }
    if (raw.contains('SELF_REFERRAL_NOT_ALLOWED')) {
      return 'لا يمكنك استخدام رمز الدعوة الخاص بحسابك لنفسك.';
    }
    if (raw.contains('CIRCULAR_REFERRAL_NOT_ALLOWED')) {
      return 'لا يمكن إدخال رمز دعوة صديق سبق أن استخدم رمزك.';
    }
    if (raw.contains('DEVICE_ALREADY_REFERRED')) {
      return 'تم تسجيل رمز دعوة من هذا الجهاز مسبقاً بحساب آخر.';
    }
    if (raw.contains('AUTH_REQUIRED') ||
        raw.contains('GOOGLE_IDENTITY_REQUIRED')) {
      return 'يرجى ربط حساب Google الموثق أولاً من الإعدادات.';
    }
    return 'تعذر الاتصال بالخادم، تحقق من الإنترنت وحاول مرة أخرى.';
  }
}
