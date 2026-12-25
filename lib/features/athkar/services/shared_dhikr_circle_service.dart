import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/features/community/services/referral_verification_service.dart';
import 'package:religious_tasks_app/shared/services/anti_spam_guard.dart';
import '../models/shared_dhikr_circle.dart';

class SharedCircleException implements Exception {
  final String message;

  const SharedCircleException(this.message);

  @override
  String toString() => message;
}

class SharedDhikrCircleService {
  SharedDhikrCircleService._internal();
  static final SharedDhikrCircleService instance =
      SharedDhikrCircleService._internal();

  static const String _savedCirclesKey = 'shared_dhikr_saved_circles_v1';
  static const String _fallbackDeviceKey = 'shared_dhikr_fallback_device_v1';
  static const String _banStateKey = 'shared_circle_ban_state_v1';
  static const MethodChannel _nativeChannel =
      MethodChannel('religious_tasks_app/native_adhan');

  final AntiSpamGuard _banGuard = AntiSpamGuard(
    prefPrefix: 'shared_circle_ban_',
    scopeLabel: 'حلقات الصدقة الجارية والذكر',
    banReasonText:
        'الضغط السريع المتكرر في حلقات الصدقة الجارية دون قراءة الذكر',
    actionVerb: 'التسبيح',
    requireGoogleMessage: '',
    humanCheckEmoji: '📿',
  );

  final ValueNotifier<SpamBanState> banNotifier =
      ValueNotifier<SpamBanState>(const SpamBanState());

  bool _localInitDone = false;
  String? _cachedDeviceId;

  Duration get serverClockOffset => _banGuard.serverClockOffset;
  bool get isCurrentlyBanned =>
      banNotifier.value.hasActiveBan(_banGuard.serverClockOffset);

  void initBanGuard() {
    if (_localInitDone || !StorageService.isInitialized) return;
    _localInitDone = true;
    _banGuard.loadPrefs();
    final raw = StorageService.instance.prefs.getString(_banStateKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          var parsed = SpamBanState.fromMap(
            Map<String, dynamic>.from(decoded),
          );
          if (_banGuard.hasPendingUnsyncedBan) {
            parsed = _banGuard.reconcileServerBan(parsed);
          }
          _commitBanState(parsed);
        }
      } catch (_) {}
    } else if (_banGuard.hasPendingUnsyncedBan) {
      _commitBanState(
        _banGuard.reconcileServerBan(const SpamBanState()),
      );
    }
  }

  void _commitBanState(SpamBanState next) {
    banNotifier.value = next;
    if (StorageService.isInitialized) {
      unawaited(
        StorageService.instance.prefs.setString(
          _banStateKey,
          jsonEncode(next.toMap()),
        ),
      );
    }
  }

  void clearExpiredBan() {
    final reset = _banGuard.clearExpiredBanIfNeeded(banNotifier.value);
    if (reset != null) {
      _commitBanState(reset);
    }
  }

  void completeHumanCheck() {
    _banGuard.verifyHumanCheck();
  }

  AntiSpamTapOutcome registerTap() {
    initBanGuard();
    final res = _banGuard.evaluateTap(
      currentState: banNotifier.value,
      requiredCooldownMs: banNotifier.value.shortCooldownMs,
      hasAuthenticatedSession: true,
      requireAuth: false,
    );
    if (res.updatedState != banNotifier.value) {
      _commitBanState(res.updatedState);
    }
    if (res.outcome.triggeredNewBan) {
      unawaited(
        _reportBanToCloud(res.outcome.banReason ?? _banGuard.banReasonText),
      );
    }
    return res.outcome;
  }

  Future<SpamBanState> refreshBanStatus() async {
    initBanGuard();
    final client = _client;
    if (client == null) {
      return banNotifier.value;
    }
    try {
      final deviceId = await _getDeviceId();
      final res = await client
          .rpc(
            'get_shared_circle_ban_status',
            params: {'p_device_id': deviceId},
          )
          .timeout(const Duration(seconds: 10));
      if (res is Map) {
        final parsed = SpamBanState.fromMap(Map<String, dynamic>.from(res));
        final reconciled = _banGuard.reconcileServerBan(
          parsed,
          onUnsyncedLocalBan: (reason) => unawaited(_reportBanToCloud(reason)),
        );
        _commitBanState(reconciled);
        return reconciled;
      }
    } catch (e) {
      debugPrint('refreshBanStatus (circle) failed: $e');
    }
    return banNotifier.value;
  }

  Future<void> _reportBanToCloud(String reason) async {
    final client = _client;
    if (client == null) return;
    try {
      final deviceId = await _getDeviceId();
      final res = await client
          .rpc(
            'report_shared_circle_spam_ban',
            params: {
              'p_device_id': deviceId,
              'p_reason': reason,
            },
          )
          .timeout(const Duration(seconds: 10));
      if (res is Map) {
        _banGuard.markBanSynced();
        final parsed = SpamBanState.fromMap(Map<String, dynamic>.from(res));
        _commitBanState(_banGuard.reconcileServerBan(parsed));
      }
    } catch (e) {
      debugPrint('_reportBanToCloud (circle) failed: $e');
    }
  }

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  String buildShareMessage(SharedDhikrCircle circle) {
    final intentionLine = circle.intentionText.trim().isNotEmpty
        ? '\n🤍 ${circle.intentionText.trim()}'
        : '';
    final storeUrl = ReferralVerificationService.instance.myInviteStoreUrl;
    return '🤲 شارك معنا في «${circle.title}»$intentionLine\n'
        '🔑 كود الحلقة: ${circle.shareCode}\n\n'
        'حمّل تطبيق «رفيق المسلم» وادخل على «حلقات الصدقة الجارية» بالكود:\n'
        '$storeUrl';
  }

  Future<String> _getDeviceId() async {
    if (_cachedDeviceId != null && _cachedDeviceId!.isNotEmpty) {
      return _cachedDeviceId!;
    }
    try {
      final raw = await _nativeChannel.invokeMethod<String>('getAndroidId');
      final cleaned = raw?.trim() ?? '';
      if (cleaned.isNotEmpty) {
        _cachedDeviceId = cleaned;
        return cleaned;
      }
    } catch (_) {}

    if (StorageService.isInitialized) {
      final prefs = StorageService.instance.prefs;
      final saved = prefs.getString(_fallbackDeviceKey) ?? '';
      if (saved.isNotEmpty) {
        _cachedDeviceId = saved;
        return saved;
      }
      final generated = 'dev_${DateTime.now().microsecondsSinceEpoch}';
      await prefs.setString(_fallbackDeviceKey, generated);
      _cachedDeviceId = generated;
      return generated;
    }
    return 'dev_${DateTime.now().millisecondsSinceEpoch}';
  }

  List<SharedDhikrCircle> loadLocalCircles() {
    if (!StorageService.isInitialized) return const [];
    final raw = StorageService.instance.prefs.getString(_savedCirclesKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => SharedDhikrCircle.fromMap(Map<String, dynamic>.from(m)))
          .where((c) => c.shareCode.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveLocalCircles(List<SharedDhikrCircle> circles) async {
    if (!StorageService.isInitialized) return;
    final trimmed = circles.take(20).map((c) => c.toMap()).toList();
    await StorageService.instance.prefs.setString(
      _savedCirclesKey,
      jsonEncode(trimmed),
    );
  }

  Future<List<SharedDhikrCircle>> upsertLocalCircle(
    SharedDhikrCircle circle,
  ) async {
    final existing = List<SharedDhikrCircle>.from(loadLocalCircles());
    existing.removeWhere((c) => c.shareCode == circle.shareCode);
    existing.insert(0, circle);
    await _saveLocalCircles(existing);
    return existing;
  }

  Future<List<SharedDhikrCircle>> removeLocalCircle(String shareCode) async {
    final clean = shareCode.trim().toUpperCase();
    final existing = List<SharedDhikrCircle>.from(loadLocalCircles());
    existing.removeWhere((c) => c.shareCode == clean);
    await _saveLocalCircles(existing);
    return existing;
  }

  Future<SharedDhikrCircle> createCircle({
    required String title,
    required String dhikrPhrase,
    String intentionText = '',
    String creatorName = 'فاعل خير',
    int targetCount = 1000,
  }) async {
    final client = _client;
    if (client == null) {
      throw const SharedCircleException(
        'تعذر الاتصال بالخادم حالياً، يرجى المحاولة لاحقاً.',
      );
    }

    try {
      final deviceId = await _getDeviceId();
      final res = await client
          .rpc(
            'create_shared_dhikr_circle',
            params: {
              'p_title': title.trim(),
              'p_dhikr_phrase': dhikrPhrase.trim(),
              'p_intention_text': intentionText.trim(),
              'p_creator_name': creatorName.trim().isEmpty
                  ? 'فاعل خير'
                  : creatorName.trim(),
              'p_target_count': targetCount.clamp(33, 1000000),
              'p_device_id': deviceId,
            },
          )
          .timeout(const Duration(seconds: 12));

      if (res is Map) {
        final circle = SharedDhikrCircle.fromMap(
          Map<String, dynamic>.from(res),
        );
        await upsertLocalCircle(circle);
        return circle;
      }
      throw const SharedCircleException('تعذر إنشاء الحلقة الآن.');
    } catch (e) {
      if (e is SharedCircleException) rethrow;
      throw SharedCircleException(_mapError(e));
    }
  }

  Future<SharedDhikrCircle> fetchCircle(String rawCode) async {
    final client = _client;
    if (client == null) {
      throw const SharedCircleException(
        'تعذر الاتصال بالخادم حالياً، يرجى المحاولة لاحقاً.',
      );
    }

    final clean =
        rawCode.trim().replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (clean.length < 4) {
      throw const SharedCircleException('يرجى إدخال كود حلقة صحيح.');
    }

    try {
      final res = await client
          .rpc(
            'get_shared_dhikr_circle',
            params: {'p_share_code': clean},
          )
          .timeout(const Duration(seconds: 10));

      if (res is Map) {
        final circle = SharedDhikrCircle.fromMap(
          Map<String, dynamic>.from(res),
        );
        await upsertLocalCircle(circle);
        return circle;
      }
      throw const SharedCircleException('لم يتم العثور على الحلقة.');
    } catch (e) {
      if (e is SharedCircleException) rethrow;
      throw SharedCircleException(_mapError(e));
    }
  }

  Future<SharedDhikrCircle> contribute({
    required String shareCode,
    required int increment,
  }) async {
    final client = _client;
    if (client == null) {
      throw const SharedCircleException('غير متصل بالخادم.');
    }
    final clean =
        shareCode.trim().replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final safeIncrement = increment.clamp(1, 100);

    try {
      final deviceId = await _getDeviceId();
      final res = await client
          .rpc(
            'contribute_shared_dhikr_circle',
            params: {
              'p_share_code': clean,
              'p_device_id': deviceId,
              'p_increment': safeIncrement,
            },
          )
          .timeout(const Duration(seconds: 10));

      if (res is Map) {
        final circle = SharedDhikrCircle.fromMap(
          Map<String, dynamic>.from(res),
        );
        await upsertLocalCircle(circle);
        return circle;
      }
      throw const SharedCircleException('تعذر تسجيل المشاركة.');
    } catch (e) {
      if (e is SharedCircleException) rethrow;
      if (e.toString().contains('SPAM_BANNED')) {
        unawaited(refreshBanStatus());
        throw const SharedCircleException(
          'تم إيقاف المشاركة مؤقتاً بسبب الضغط السريع المتكرر.',
        );
      }
      throw SharedCircleException(_mapError(e));
    }
  }

  String _mapError(Object error) {
    final raw = error.toString();
    if (raw.contains('SPAM_BANNED')) {
      return 'تم إيقاف المشاركة مؤقتاً بسبب الضغط السريع المتكرر.';
    }
    if (raw.contains('Circle increment rate exceeded')) {
      return 'يرجى التمهّل في التسبيح قليلاً قبل المتابعة.';
    }
    if (error is PostgrestException && error.message.trim().isNotEmpty) {
      return error.message.trim();
    }
    if (raw.contains('SocketException') || raw.contains('TimeoutException')) {
      return 'تحقق من اتصال الإنترنت ثم حاول مرة أخرى.';
    }
    return 'حدث خطأ أثناء الاتصال بالخادم، حاول مجدداً.';
  }
}
