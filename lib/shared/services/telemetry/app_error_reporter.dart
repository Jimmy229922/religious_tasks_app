import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/core/navigation/app_route_tracker.dart';

class AppErrorReporter {
  AppErrorReporter._();
  static final AppErrorReporter instance = AppErrorReporter._();

  static const MethodChannel _nativeChannel = MethodChannel(
    'religious_tasks_app/native_adhan',
  );
  static const String _pendingQueueKey = 'pending_app_error_reports_v1';
  static const String _fallbackDeviceIdKey = 'backup_device_install_id_v1';
  static const int _maxQueuedItems = 20;
  static const int _maxReportsPerSession = 15;
  static const Duration _fingerprintCooldown = Duration(minutes: 15);

  final Map<String, DateTime> _recentFingerprints = <String, DateTime>{};
  int _sessionSentCount = 0;
  bool _isReporting = false;
  bool _isFlushing = false;
  String? _cachedAppVersion;
  String? _cachedDeviceId;
  String? _cachedDeviceModel;
  String? _cachedOsVersion;

  void recordFlutterError(FlutterErrorDetails details) {
    try {
      final exception = details.exception;
      final stack = details.stack ?? StackTrace.current;
      final library = details.library?.trim() ?? '';
      final contextDesc = details.context?.toDescription().trim() ?? '';
      reportSilent(
        exception,
        stack,
        source: library.isNotEmpty ? 'FlutterError:$library' : 'FlutterError',
        layer: 'flutter_ui',
        severity: 'error',
        context: contextDesc.isNotEmpty
            ? <String, Object?>{'widget_context': contextDesc}
            : null,
      );
    } catch (_) {}
  }

  void recordAsyncError(
    Object error,
    StackTrace stack, {
    String source = 'PlatformDispatcher',
  }) {
    try {
      reportSilent(
        error,
        stack,
        source: source,
        layer: 'dart_async',
        severity: 'fatal',
      );
    } catch (_) {}
  }

  static bool isTransientNetworkError(
    Object error, {
    String source = '',
    String stackTrace = '',
  }) {
    final lowerMsg = error.toString().toLowerCase();
    final lowerSrc = source.toLowerCase();
    final lowerStack = stackTrace.toLowerCase();

    if (error is SocketException) return true;

    final hasSocketNoise = lowerMsg.contains('failed host lookup') ||
        lowerMsg.contains('no address associated with hostname') ||
        lowerMsg.contains('network is unreachable') ||
        lowerMsg.contains('connection timed out') ||
        lowerMsg.contains('connection refused') ||
        lowerMsg.contains('connection reset by peer') ||
        lowerMsg.contains('connection closed before full header') ||
        lowerMsg.contains('connection closed while receiving data') ||
        lowerMsg.contains('connection terminated during handshake') ||
        lowerMsg.contains('software caused connection abort') ||
        lowerMsg.contains('broken pipe') ||
        lowerMsg.contains('errno = 7') ||
        lowerMsg.contains('errno = 101') ||
        lowerMsg.contains('errno = 110') ||
        lowerMsg.contains('errno = 111') ||
        lowerMsg.contains('errno = 113');

    if (hasSocketNoise) return true;

    if (error is HttpException &&
        (lowerMsg.contains('connection closed') ||
            lowerMsg.contains('connection reset') ||
            lowerMsg.contains('broken pipe'))) {
      return true;
    }

    if (lowerMsg.contains('authretryablefetchexception') &&
        lowerMsg.contains('statuscode: null') &&
        (lowerMsg.contains('socketexception') ||
            lowerMsg.contains('clientexception') ||
            lowerMsg.contains('timeout'))) {
      return true;
    }

    if (lowerMsg.contains('failed to load font') &&
        (lowerMsg.contains('fonts.gstatic.com') ||
            lowerMsg.contains('socketexception') ||
            lowerMsg.contains('clientexception'))) {
      return true;
    }

    final isMapTile = lowerSrc.contains('image resource service') ||
        lowerStack.contains('flutter_map') ||
        lowerStack.contains('network_tile_provider');
    if (isMapTile &&
        (lowerMsg.contains('arcgisonline.com') ||
            lowerMsg.contains('openstreetmap.org') ||
            lowerMsg.contains('socketexception') ||
            lowerMsg.contains('clientexception') ||
            lowerMsg.contains('timeout'))) {
      return true;
    }

    final isFcmTransient = (lowerMsg.contains('firebase_messaging') ||
            lowerSrc.contains('fcmpushservice') ||
            lowerStack.contains('firebase_messaging')) &&
        (lowerMsg.contains('service_not_available') ||
            lowerMsg.contains('fis_auth_error'));
    if (isFcmTransient) {
      return true;
    }

    final isNetworkTimeout =
        error is TimeoutException || lowerMsg.contains('timeoutexception');
    if (isNetworkTimeout) {
      final isKnownNetworkSource = lowerSrc.contains('fcmpushservice') ||
          lowerSrc.contains('dhikrgardenservice') ||
          lowerSrc.contains('backupservice') ||
          lowerSrc.contains('image resource service');
      final isKnownNetworkStack = lowerStack.contains('postgrest') ||
          lowerStack.contains('gotrue') ||
          lowerStack.contains('supabase') ||
          lowerStack.contains('package:http/') ||
          lowerStack.contains('flutter_map') ||
          lowerStack.contains('google_fonts');
      if (isKnownNetworkSource || isKnownNetworkStack) {
        return true;
      }
    }

    return false;
  }

  void reportSilent(
    Object error,
    StackTrace? stack, {
    required String source,
    String layer = 'service',
    String severity = 'error',
    Map<String, Object?>? context,
  }) {
    if (_isReporting) return;
    try {
      final rawMsg = error.toString();
      final rawStack = stack?.toString() ?? '';
      if (_shouldIgnore(error, rawMsg, source, rawStack)) return;

      final errorType = error.runtimeType.toString();
      final stackStr = _sanitizeText(rawStack, maxLen: 5000);
      final cleanMsg = _sanitizeText(rawMsg, maxLen: 900);
      final cleanSource = _sanitizeText(source, maxLen: 80);
      final cleanLayer = _normalizeLayer(layer);
      final cleanSeverity = _normalizeSeverity(severity);
      final fingerprint = _buildFingerprint(
        layer: cleanLayer,
        source: cleanSource,
        errorType: errorType,
        message: cleanMsg,
        stackTrace: stackStr,
      );

      final now = DateTime.now();
      final lastAt = _recentFingerprints[fingerprint];
      if (lastAt != null && now.difference(lastAt) < _fingerprintCooldown) {
        return;
      }
      if (_sessionSentCount >= _maxReportsPerSession) {
        return;
      }

      _recentFingerprints[fingerprint] = now;
      if (_recentFingerprints.length > 60) {
        final oldestKey = _recentFingerprints.keys.first;
        _recentFingerprints.remove(oldestKey);
      }
      _sessionSentCount++;

      final route = AppRouteTracker.instance.currentRouteName ?? '/';
      final payload = <String, dynamic>{
        'fingerprint': fingerprint,
        'layer': cleanLayer,
        'severity': cleanSeverity,
        'source': cleanSource,
        'error_type': _sanitizeText(errorType, maxLen: 160),
        'title': _buildTitle(errorType, cleanSource, cleanMsg),
        'message': cleanMsg,
        'stack_trace': stackStr,
        'route': _sanitizeText(route, maxLen: 120),
        'context': _sanitizeContext(context),
        'occurred_at_ms': now.millisecondsSinceEpoch,
      };

      unawaited(_sendOrQueue(payload));
    } catch (_) {}
  }

  Future<void> initializeAndFlush() async {
    if (_isFlushing) return;
    _isFlushing = true;
    try {
      await _warmEnvironment();
      await _collectPendingNativeCrashes();
      await _flushQueue();
    } catch (_) {
    } finally {
      _isFlushing = false;
    }
  }

  Future<void> _collectPendingNativeCrashes() async {
    if (!Platform.isAndroid) return;
    try {
      final rawList = await _nativeChannel
          .invokeMethod<List<dynamic>>('consumePendingNativeCrashes')
          .timeout(const Duration(seconds: 3));
      if (rawList == null || rawList.isEmpty) return;

      final prefs = await SharedPreferences.getInstance();
      final queue = _readQueue(prefs);

      for (final entry in rawList) {
        if (entry is! Map) continue;
        final m = Map<String, dynamic>.from(entry);
        final errType = _sanitizeText(
          (m['errorType'] ?? 'NativeThrowable').toString(),
          maxLen: 160,
        );
        final source = _sanitizeText(
          (m['source'] ?? 'NativeAndroid').toString(),
          maxLen: 80,
        );
        final msg = _sanitizeText(
          (m['message'] ?? '').toString(),
          maxLen: 900,
        );
        final stack = _sanitizeText(
          (m['stackTrace'] ?? '').toString(),
          maxLen: 5000,
        );
        final severity = _normalizeSeverity(
          (m['severity'] ?? 'fatal').toString(),
        );
        final fp = _buildFingerprint(
          layer: 'native_android',
          source: source,
          errorType: errType,
          message: msg,
          stackTrace: stack,
        );

        queue.add(<String, dynamic>{
          'fingerprint': fp,
          'layer': 'native_android',
          'severity': severity,
          'source': source,
          'error_type': errType,
          'title': _buildTitle(errType, source, msg),
          'message': msg,
          'stack_trace': stack,
          'route': '/native',
          'app_version': _sanitizeText(
            (m['appVersion'] ?? _cachedAppVersion ?? '').toString(),
            maxLen: 48,
          ),
          'os_version': _sanitizeText(
            (m['osVersion'] ?? _cachedOsVersion ?? '').toString(),
            maxLen: 64,
          ),
          'device_model': _sanitizeText(
            (m['deviceModel'] ?? _cachedDeviceModel ?? '').toString(),
            maxLen: 80,
          ),
          'context': <String, dynamic>{
            if ((m['threadName'] ?? '').toString().isNotEmpty)
              'thread': m['threadName'].toString(),
          },
          'occurred_at_ms': m['occurredAtMs'] ?? DateTime.now().millisecondsSinceEpoch,
        });
      }

      await _writeQueue(prefs, queue);
    } catch (_) {}
  }

  Future<void> _sendOrQueue(Map<String, dynamic> payload) async {
    _isReporting = true;
    try {
      await _warmEnvironment();
      payload.putIfAbsent('app_version', () => _cachedAppVersion ?? '');
      payload.putIfAbsent('os_version', () => _cachedOsVersion ?? '');
      payload.putIfAbsent('device_model', () => _cachedDeviceModel ?? '');
      payload.putIfAbsent('device_id', () => _cachedDeviceId ?? '');

      final sent = await _dispatchSinglePayload(payload);
      if (!sent) {
        final prefs = await SharedPreferences.getInstance();
        final queue = _readQueue(prefs);
        queue.add(payload);
        await _writeQueue(prefs, queue);
      }
    } catch (_) {
    } finally {
      _isReporting = false;
    }
  }

  Future<void> _flushQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final queue = _readQueue(prefs);
      if (queue.isEmpty) return;

      final remaining = <Map<String, dynamic>>[];
      var sentNow = 0;

      for (final item in queue) {
        if (sentNow >= 6) {
          remaining.add(item);
          continue;
        }
        item.putIfAbsent('app_version', () => _cachedAppVersion ?? '');
        item.putIfAbsent('os_version', () => _cachedOsVersion ?? '');
        item.putIfAbsent('device_model', () => _cachedDeviceModel ?? '');
        item.putIfAbsent('device_id', () => _cachedDeviceId ?? '');

        final ok = await _dispatchSinglePayload(item);
        if (ok) {
          sentNow++;
        } else {
          remaining.add(item);
        }
      }

      await _writeQueue(prefs, remaining);
    } catch (_) {}
  }

  Future<bool> _dispatchSinglePayload(Map<String, dynamic> payload) async {
    try {
      final client = _trySupabaseClient();
      final accessToken = client?.auth.currentSession?.accessToken;
      final endpoint = Uri.parse('$kSupabaseUrl/functions/v1/report-app-error');

      final res = await http
          .post(
            endpoint,
            headers: <String, String>{
              'Content-Type': 'application/json',
              'apikey': kSupabasePublishableKey,
              'Authorization':
                  'Bearer ${accessToken ?? kSupabasePublishableKey}',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return true;
      }

      if (client != null &&
          (res.statusCode == 401 ||
              res.statusCode == 404 ||
              res.statusCode >= 500)) {
        await client.rpc(
          'report_app_error',
          params: <String, dynamic>{
            'p_fingerprint': payload['fingerprint'] ?? '',
            'p_layer': payload['layer'] ?? 'service',
            'p_severity': payload['severity'] ?? 'error',
            'p_source': payload['source'] ?? 'app',
            'p_error_type': payload['error_type'] ?? 'UnknownError',
            'p_title': payload['title'] ?? '',
            'p_message': payload['message'] ?? '',
            'p_stack_trace': payload['stack_trace'] ?? '',
            'p_app_version': payload['app_version'] ?? '',
            'p_os_version': payload['os_version'] ?? '',
            'p_device_model': payload['device_model'] ?? '',
            'p_route': payload['route'] ?? '',
            'p_device_id': payload['device_id'] ?? '',
            'p_context': payload['context'] ?? <String, dynamic>{},
          },
        ).timeout(const Duration(seconds: 8));
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  SupabaseClient? _trySupabaseClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<void> _warmEnvironment() async {
    if (_cachedAppVersion == null) {
      try {
        final info = await PackageInfo.fromPlatform().timeout(
          const Duration(seconds: 2),
        );
        _cachedAppVersion = '${info.version}+${info.buildNumber}';
      } catch (_) {
        _cachedAppVersion = '';
      }
    }

    _cachedOsVersion ??=
        '${Platform.operatingSystem} ${Platform.operatingSystemVersion}'.trim();

    if (_cachedDeviceModel == null && Platform.isAndroid) {
      try {
        _cachedDeviceModel = (await _nativeChannel
                    .invokeMethod<String>('getDeviceLabel')
                    .timeout(const Duration(seconds: 2)) ??
                '')
            .trim();
      } catch (_) {
        _cachedDeviceModel = 'Android';
      }
    } else {
      _cachedDeviceModel ??= Platform.operatingSystem;
    }

    if (_cachedDeviceId == null || _cachedDeviceId!.isEmpty) {
      if (Platform.isAndroid) {
        try {
          _cachedDeviceId = (await _nativeChannel
                      .invokeMethod<String>('getAndroidId')
                      .timeout(const Duration(seconds: 2)) ??
                  '')
              .trim();
        } catch (_) {}
      }
      if (_cachedDeviceId == null || _cachedDeviceId!.isEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final existing = prefs.getString(_fallbackDeviceIdKey)?.trim() ?? '';
          if (existing.isNotEmpty) {
            _cachedDeviceId = existing;
          } else {
            final gen =
                'err_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(9999)}';
            await prefs.setString(_fallbackDeviceIdKey, gen);
            _cachedDeviceId = gen;
          }
        } catch (_) {
          _cachedDeviceId = 'unknown';
        }
      }
    }
  }

  List<Map<String, dynamic>> _readQueue(SharedPreferences prefs) {
    final raw = prefs.getString(_pendingQueueKey);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Map<String, dynamic>>[];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  Future<void> _writeQueue(
    SharedPreferences prefs,
    List<Map<String, dynamic>> queue,
  ) async {
    final capped = queue.length > _maxQueuedItems
        ? queue.sublist(queue.length - _maxQueuedItems)
        : queue;
    if (capped.isEmpty) {
      await prefs.remove(_pendingQueueKey);
    } else {
      await prefs.setString(_pendingQueueKey, jsonEncode(capped));
    }
  }

  bool _shouldIgnore(
    Object error,
    String message,
    String source,
    String stackTrace,
  ) {
    final lowerMsg = message.toLowerCase();
    final lowerSrc = source.toLowerCase();
    if (lowerMsg.contains('report-app-error') ||
        lowerMsg.contains('report_app_error') ||
        lowerSrc.contains('apperrorreporter')) {
      return true;
    }
    if (lowerMsg.contains('session_replaced') ||
        lowerMsg.contains('sign_in_canceled') ||
        lowerMsg.contains('cancelled by user') ||
        lowerMsg.contains('canceled')) {
      return true;
    }
    if (isTransientNetworkError(
      error,
      source: source,
      stackTrace: stackTrace,
    )) {
      return true;
    }
    return false;
  }

  String _normalizeLayer(String raw) {
    switch (raw) {
      case 'flutter_ui':
      case 'dart_async':
      case 'service':
      case 'native_android':
        return raw;
      default:
        return 'service';
    }
  }

  String _normalizeSeverity(String raw) {
    switch (raw) {
      case 'fatal':
      case 'error':
      case 'warning':
        return raw;
      default:
        return 'error';
    }
  }

  Map<String, String> _sanitizeContext(Map<String, Object?>? context) {
    if (context == null || context.isEmpty) return const <String, String>{};
    final out = <String, String>{};
    for (final entry in context.entries) {
      if (out.length >= 12) break;
      final k = entry.key.trim();
      if (k.isEmpty) continue;
      if (RegExp(
        r'(token|secret|password|authorization|apikey|cookie|email)',
        caseSensitive: false,
      ).hasMatch(k)) {
        continue;
      }
      out[_sanitizeText(k, maxLen: 48)] = _sanitizeText(
        entry.value?.toString() ?? '',
        maxLen: 240,
      );
    }
    return out;
  }

  String _sanitizeText(String input, {required int maxLen}) {
    if (input.isEmpty) return '';
    var cleaned = input
        .replaceAll(
          RegExp(r'Bearer\s+[A-Za-z0-9\-._~+/]+=*', caseSensitive: false),
          'Bearer [REDACTED]',
        )
        .replaceAll(
          RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*'),
          '[JWT_REDACTED]',
        )
        .replaceAll(
          RegExp(
            r'(apikey|authorization|x-webhook-secret|refresh_token|access_token)\s*[:=]\s*\S+',
            caseSensitive: false,
          ),
          r'$1=[REDACTED]',
        )
        .replaceAll(
          RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'),
          '[EMAIL]',
        )
        .trim();
    if (cleaned.length > maxLen) {
      cleaned = '${cleaned.substring(0, maxLen - 3)}...';
    }
    return cleaned;
  }

  String _buildTitle(String errorType, String source, String message) {
    final cleanFirstLine = message.split('\n').first.trim();
    final raw = cleanFirstLine.isNotEmpty
        ? '$source • $cleanFirstLine'
        : '$source • $errorType';
    return _sanitizeText(raw, maxLen: 240);
  }

  String _buildFingerprint({
    required String layer,
    required String source,
    required String errorType,
    required String message,
    required String stackTrace,
  }) {
    final topFrame = _extractTopAppFrame(stackTrace);
    final normalizedMsg = message
        .replaceAll(
          RegExp(
            r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
            caseSensitive: false,
          ),
          '{uuid}',
        )
        .replaceAll(RegExp(r'#[0-9a-fA-F]{4,}'), '#{hex}')
        .replaceAll(RegExp(r'\b\d{4,}\b'), '{num}');
    final base = topFrame.isNotEmpty
        ? '$layer|$errorType|$topFrame'
        : '$layer|$source|$errorType|${normalizedMsg.length > 140 ? normalizedMsg.substring(0, 140) : normalizedMsg}';
    return '$layer:${_fnv1aHex(base)}';
  }

  String _extractTopAppFrame(String stackTrace) {
    if (stackTrace.isEmpty) return '';
    final lines = stackTrace.split('\n');
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.contains('package:religious_tasks_app/') ||
          trimmed.contains('com.jimmy.religiousapp')) {
        return trimmed
            .replaceAll(RegExp(r'^#\d+\s+'), '')
            .replaceAll(RegExp(r':\d+\)$'), ')');
      }
    }
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        return trimmed
            .replaceAll(RegExp(r'^#\d+\s+'), '')
            .replaceAll(RegExp(r':\d+\)$'), ')');
      }
    }
    return '';
  }

  String _fnv1aHex(String input) {
    var hash = 0x811c9dc5;
    for (var i = 0; i < input.length; i++) {
      hash ^= input.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    var hash2 = 0x811c9dc5 ^ input.length;
    for (var i = input.length - 1; i >= 0; i--) {
      hash2 ^= input.codeUnitAt(i);
      hash2 = (hash2 * 0x01000193) & 0xffffffff;
    }
    return '${hash.toRadixString(16).padLeft(8, '0')}${hash2.toRadixString(16).padLeft(8, '0')}';
  }
}
