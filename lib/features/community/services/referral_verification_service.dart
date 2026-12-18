import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/verification_badge.dart';

class ReferralException implements Exception {
  final String message;

  const ReferralException(this.message);

  @override
  String toString() => message;
}

class ReferralVerificationService {
  ReferralVerificationService._internal();
  static final ReferralVerificationService instance =
      ReferralVerificationService._internal();

  static const MethodChannel _nativeChannel =
      MethodChannel('religious_tasks_app/native_adhan');

  final ValueNotifier<ReferralProfileStatus?> profileNotifier =
      ValueNotifier<ReferralProfileStatus?>(null);

  String? _cachedDeviceId;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get hasAuthenticatedSession => _client?.auth.currentSession != null;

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
      throw const ReferralException('تعذر التحقق من رمز الدعوة الآن.');
    } catch (e) {
      if (e is ReferralException) rethrow;
      throw ReferralException(_mapError(e));
    }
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
