import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AthkarFocusGuardStatus {
  final bool enabled;
  final bool hasUsageAccess;
  final bool hasOverlayPermission;

  const AthkarFocusGuardStatus({
    this.enabled = false,
    this.hasUsageAccess = false,
    this.hasOverlayPermission = false,
  });

  bool get isFullyReady => enabled && hasUsageAccess && hasOverlayPermission;
}

class AthkarFocusGuardService {
  AthkarFocusGuardService._();
  static final AthkarFocusGuardService instance = AthkarFocusGuardService._();

  static const MethodChannel _channel =
      MethodChannel('religious_tasks_app/native_adhan');
  static const String enabledKey = 'athkar_focus_guard_enabled_v1';
  static const String disclosureAcceptedKey =
      'athkar_focus_guard_disclosure_ok_v1';

  Future<AthkarFocusGuardStatus> loadStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(enabledKey) ?? false;
    if (kIsWeb || !Platform.isAndroid) {
      return AthkarFocusGuardStatus(enabled: enabled);
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getFocusGuardPermissions',
      );
      return AthkarFocusGuardStatus(
        enabled: enabled,
        hasUsageAccess: res?['usageAccess'] == true,
        hasOverlayPermission: res?['overlay'] == true,
      );
    } catch (_) {
      return AthkarFocusGuardStatus(enabled: enabled);
    }
  }

  Future<bool> isDisclosureAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(disclosureAcceptedKey) ?? false;
  }

  Future<void> setDisclosureAccepted(bool accepted) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(disclosureAcceptedKey, accepted);
  }

  Future<void> openUsageAccessSettings() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openUsageAccessSettings');
    } catch (_) {}
  }

  Future<bool> requestOverlayPermission() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final status = await Permission.systemAlertWindow.request();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(enabledKey, enabled);
    await syncWithNative(prefsOverride: prefs);
  }

  Future<void> markCompleted({required bool isMorning}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>(
        'markFocusGuardAthkarDone',
        <String, dynamic>{'isMorning': isMorning},
      );
    } catch (_) {}
  }

  Future<void> syncWithNative({SharedPreferences? prefsOverride}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final enabled = prefs.getBool(enabledKey) ?? false;
    final morningHour = (prefs.getInt('morning_athkar_hour_v1') ?? 6).clamp(0, 23);
    final morningMin = (prefs.getInt('morning_athkar_minute_v1') ?? 0).clamp(0, 59);
    final eveningHour = (prefs.getInt('evening_athkar_hour_v1') ?? 16).clamp(0, 23);
    final eveningMin = (prefs.getInt('evening_athkar_minute_v1') ?? 0).clamp(0, 59);
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    bool isDoneToday(String key) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return false;
      try {
        final decoded = jsonDecode(raw);
        return decoded is List && decoded.contains(today);
      } catch (_) {
        return false;
      }
    }

    try {
      await _channel.invokeMethod<void>(
        'syncFocusGuardConfig',
        <String, dynamic>{
          'enabled': enabled,
          'morningStartMinutes': morningHour * 60 + morningMin,
          'eveningStartMinutes': eveningHour * 60 + eveningMin,
          'morningDoneToday': isDoneToday('athkar_morning_done_dates'),
          'eveningDoneToday': isDoneToday('athkar_evening_done_dates'),
        },
      );
    } catch (_) {}
  }
}
