import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/core/services/backup_service.dart';
import '../models/support_ticket.dart';

class SupportException implements Exception {
  final String message;
  final String? code;

  const SupportException(this.message, {this.code});

  @override
  String toString() => message;
}

class SupportDeviceInfo {
  final String appVersion;
  final String deviceModel;
  final String osVersion;

  const SupportDeviceInfo({
    required this.appVersion,
    required this.deviceModel,
    required this.osVersion,
  });
}

class SupportService {
  SupportService._internal();
  static final SupportService instance = SupportService._internal();

  static const MethodChannel _nativeChannel = MethodChannel(
    'religious_tasks_app/native_adhan',
  );

  SupportDeviceInfo? _cachedDeviceInfo;
  RealtimeChannel? _channel;

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get hasAuthenticatedSession => _client?.auth.currentSession != null;

  String? get currentUserId => _client?.auth.currentUser?.id;

  String? get currentUserEmail => _client?.auth.currentUser?.email;

  Future<SupportDeviceInfo> loadDeviceInfo() async {
    if (_cachedDeviceInfo != null) return _cachedDeviceInfo!;
    var appVersion = '';
    try {
      final info = await PackageInfo.fromPlatform().timeout(
        const Duration(seconds: 2),
      );
      appVersion = '${info.version}+${info.buildNumber}';
    } catch (_) {}

    var deviceModel = Platform.operatingSystem;
    if (Platform.isAndroid) {
      try {
        final label = await _nativeChannel
            .invokeMethod<String>('getDeviceLabel')
            .timeout(const Duration(seconds: 2));
        if (label != null && label.trim().isNotEmpty) {
          deviceModel = label.trim();
        }
      } catch (_) {}
    }

    final osVersion =
        '${Platform.operatingSystem} ${Platform.operatingSystemVersion}'.trim();

    _cachedDeviceInfo = SupportDeviceInfo(
      appVersion: appVersion,
      deviceModel: deviceModel,
      osVersion: osVersion,
    );
    return _cachedDeviceInfo!;
  }

  Future<List<SupportTicket>> fetchMyTickets() async {
    final client = _client;
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null || !hasAuthenticatedSession) {
      return const [];
    }
    try {
      final rows = await client
          .from('support_tickets')
          .select(
            'id, short_id, category, subject, message, status, admin_reply, app_version, device_model, created_at, replied_at, closed_at',
          )
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(30)
          .timeout(const Duration(seconds: 12));

      return (rows as List)
          .whereType<Map>()
          .map((m) => SupportTicket.fromMap(Map<String, dynamic>.from(m)))
          .toList(growable: false);
    } catch (e) {
      if (BackupService.isSessionReplacedError(e)) {
        unawaited(BackupService.handleSessionReplacedOnAnotherDevice());
      }
      throw const SupportException(
        'تعذر تحميل رسائل الدعم الآن، تحقق من الإنترنت وحاول مجدداً.',
      );
    }
  }

  Future<SupportTicket> submitTicket({
    required SupportCategory category,
    required String subject,
    required String message,
  }) async {
    final client = _client;
    final accessToken = client?.auth.currentSession?.accessToken;
    if (client == null || accessToken == null || accessToken.isEmpty) {
      throw const SupportException(
        'يرجى ربط حساب Google (Gmail) أولاً لإرسال رسالة دعم.',
        code: 'AUTH_REQUIRED',
      );
    }

    final cleanSubject = subject.trim();
    final cleanMessage = message.trim();
    if (cleanSubject.length < 3 || cleanSubject.length > 120) {
      throw const SupportException(
        'يرجى كتابة عنوان مختصر بين ٣ و ١٢٠ حرفاً.',
        code: 'INVALID_INPUT',
      );
    }
    if (cleanMessage.length < 10 || cleanMessage.length > 1500) {
      throw const SupportException(
        'يرجى كتابة تفاصيل الرسالة بين ١٠ و ١٥٠٠ حرف.',
        code: 'INVALID_INPUT',
      );
    }

    final info = await loadDeviceInfo();
    final endpoint = Uri.parse('$kSupabaseUrl/functions/v1/submit-support-ticket');

    try {
      final res = await http
          .post(
            endpoint,
            headers: <String, String>{
              'Content-Type': 'application/json',
              'apikey': kSupabasePublishableKey,
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode(<String, dynamic>{
              'category': category.key,
              'subject': cleanSubject,
              'message': cleanMessage,
              'app_version': info.appVersion,
              'device_model': info.deviceModel,
              'os_version': info.osVersion,
            }),
          )
          .timeout(const Duration(seconds: 15));

      Map<String, dynamic> decoded = <String, dynamic>{};
      try {
        final raw = jsonDecode(res.body);
        if (raw is Map) {
          decoded = Map<String, dynamic>.from(raw);
        }
      } catch (_) {}

      if (res.statusCode >= 200 && res.statusCode < 300 && decoded['ok'] == true) {
        final ticketMap = decoded['ticket'];
        if (ticketMap is Map) {
          return SupportTicket.fromMap(Map<String, dynamic>.from(ticketMap));
        }
      }

      final code = decoded['code']?.toString() ?? '';
      if (res.statusCode == 409 || code == 'OPEN_TICKET_EXISTS') {
        throw const SupportException(
          'لديك رسالة دعم مفتوحة بالفعل بانتظار الرد، يمكنك إرسال رسالة جديدة فور الرد عليها.',
          code: 'OPEN_TICKET_EXISTS',
        );
      }
      if (res.statusCode == 403 || code == 'GOOGLE_IDENTITY_REQUIRED') {
        throw const SupportException(
          'يرجى ربط حساب Google (Gmail) موثّق لإرسال رسالة دعم.',
          code: 'GOOGLE_IDENTITY_REQUIRED',
        );
      }
      if (res.statusCode == 401 || code == 'AUTH_REQUIRED') {
        throw const SupportException(
          'انتهت جلستك، يرجى إعادة ربط حساب Google والمحاولة مجدداً.',
          code: 'AUTH_REQUIRED',
        );
      }
      if (res.statusCode == 400 || code == 'INVALID_INPUT') {
        throw const SupportException(
          'تأكد من كتابة عنوان (٣ أحرف فأكثر) وتفاصيل كافية للرسالة (١٠ أحرف فأكثر).',
          code: 'INVALID_INPUT',
        );
      }
      throw const SupportException(
        'تعذر إرسال رسالتك حالياً، يرجى المحاولة لاحقاً.',
      );
    } on SupportException {
      rethrow;
    } catch (e) {
      if (BackupService.isSessionReplacedError(e)) {
        unawaited(BackupService.handleSessionReplacedOnAnotherDevice());
      }
      throw const SupportException(
        'تعذر الاتصال بالخادم، تحقق من الإنترنت وحاول مجدداً.',
      );
    }
  }

  void subscribeMyTickets(VoidCallback onChanged) {
    unsubscribe();
    final client = _client;
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null || uid.isEmpty) return;

    try {
      _channel = client
          .channel('support_tickets_$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'support_tickets',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: uid,
            ),
            callback: (_) => onChanged(),
          )
          .subscribe();
    } catch (_) {}
  }

  void unsubscribe() {
    final existing = _channel;
    _channel = null;
    if (existing != null) {
      try {
        unawaited(existing.unsubscribe());
      } catch (_) {}
    }
  }
}
