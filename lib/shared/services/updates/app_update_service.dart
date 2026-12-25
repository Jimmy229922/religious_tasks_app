import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppUpdateService {
  static const String snoozedDateKey = 'update_notice_snoozed_date_v1';
  static const String snoozedBuildKey = 'update_notice_snoozed_build_v1';

  static Completer<void>? _supabaseInitCompleter;

  static void beginSupabaseInit() {
    if (_supabaseInitCompleter == null || _supabaseInitCompleter!.isCompleted) {
      _supabaseInitCompleter = Completer<void>();
    }
  }

  static void completeSupabaseInit() {
    final completer = _supabaseInitCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  static SupabaseClient? _tryClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  static String todayDateKey([DateTime? now]) {
    final dt = now ?? DateTime.now();
    final month = dt.month.toString().padLeft(2, '0');
    final day = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$month-$day';
  }

  static bool shouldShowUpdateDialog(
    SharedPreferences prefs, {
    Map<String, dynamic>? updateInfo,
    DateTime? now,
  }) {
    if (updateInfo?['isForceUpdate'] == true) {
      return true;
    }
    final snoozedDate = prefs.getString(snoozedDateKey);
    if (snoozedDate != todayDateKey(now)) {
      return true;
    }
    final targetBuild = (updateInfo?['buildNumber'] as num?)?.toInt() ?? 0;
    if (targetBuild > 0 && prefs.getInt(snoozedBuildKey) != targetBuild) {
      return true;
    }
    return false;
  }

  static Future<void> snoozeUntilTomorrow(
    SharedPreferences prefs, {
    int buildNumber = 0,
    DateTime? now,
  }) async {
    await prefs.setString(snoozedDateKey, todayDateKey(now));
    if (buildNumber > 0) {
      await prefs.setInt(snoozedBuildKey, buildNumber);
    } else {
      await prefs.remove(snoozedBuildKey);
    }
  }

  static Future<void> clearSnooze(SharedPreferences prefs) async {
    await prefs.remove(snoozedDateKey);
    await prefs.remove(snoozedBuildKey);
  }

  static Future<Map<String, dynamic>?> checkForUpdate() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = packageInfo.version.trim();
    final currentBuildNumber = int.tryParse(packageInfo.buildNumber) ?? 0;

    final cloudResult = await _checkSupabaseVersionConfig(
      currentVersion: currentVersion,
      currentBuildNumber: currentBuildNumber,
    );
    if (cloudResult != null) {
      return cloudResult;
    }

    if (!kIsWeb && Platform.isAndroid) {
      try {
        final info = await InAppUpdate.checkForUpdate();
        if (info.updateAvailability == UpdateAvailability.updateAvailable) {
          final availableCode =
              info.availableVersionCode ?? (currentBuildNumber + 1);
          if (availableCode > currentBuildNumber) {
            return <String, dynamic>{
              'version': '',
              'buildNumber': availableCode,
              'minSupportedBuild': 0,
              'isForceUpdate': false,
              'releaseNotes': null,
              'source': 'play_store',
            };
          }
        }
      } catch (e) {
        debugPrint('Play Store InAppUpdate check skipped: $e');
      }
    }

    return null;
  }

  static Future<Map<String, dynamic>?> _checkSupabaseVersionConfig({
    required String currentVersion,
    required int currentBuildNumber,
  }) async {
    SupabaseClient? client = _tryClient();
    if (client == null && _supabaseInitCompleter != null) {
      await _supabaseInitCompleter!.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () {},
      );
      client = _tryClient();
    }
    if (client == null) return null;

    try {
      final row = await client
          .from('app_version_config')
          .select(
            'is_active,latest_version,latest_build_number,force_update_enabled,min_supported_build_number,release_notes',
          )
          .eq('id', 1)
          .maybeSingle()
          .timeout(const Duration(seconds: 8));
      if (row == null || row['is_active'] != true) return null;

      final latestVersion = (row['latest_version'] as String? ?? '').trim();
      final latestBuildNumber =
          (row['latest_build_number'] as num?)?.toInt() ?? 0;
      final forceEnabled = row['force_update_enabled'] == true;
      final minSupportedBuild =
          (row['min_supported_build_number'] as num?)?.toInt() ?? 0;
      final releaseNotes = (row['release_notes'] as String? ?? '').trim();

      final isForceUpdate = forceEnabled &&
          minSupportedBuild > 0 &&
          currentBuildNumber < minSupportedBuild;

      final hasNewer = latestVersion.isNotEmpty
          ? isUpdateAvailable(
              latestVersion: latestVersion,
              latestBuildNumber: latestBuildNumber,
              currentVersion: currentVersion,
              currentBuildNumber: currentBuildNumber,
            )
          : latestBuildNumber > currentBuildNumber;

      if (!isForceUpdate && !hasNewer) return null;

      final effectiveBuild =
          latestBuildNumber > 0 ? latestBuildNumber : minSupportedBuild;

      return <String, dynamic>{
        'version': latestVersion,
        'buildNumber': effectiveBuild,
        'minSupportedBuild': minSupportedBuild,
        'isForceUpdate': isForceUpdate,
        'releaseNotes': releaseNotes.isNotEmpty ? releaseNotes : null,
        'source': 'supabase',
      };
    } catch (e) {
      debugPrint('Supabase version config check skipped: $e');
      return null;
    }
  }

  static bool isVersionGreater(String latest, String current) {
    final latestParts =
        latest.split('.').map((part) => int.tryParse(part) ?? 0).toList();
    final currentParts =
        current.split('.').map((part) => int.tryParse(part) ?? 0).toList();
    final partCount = latestParts.length > currentParts.length
        ? latestParts.length
        : currentParts.length;

    for (var i = 0; i < partCount; i++) {
      final latestPart = i < latestParts.length ? latestParts[i] : 0;
      final currentPart = i < currentParts.length ? currentParts[i] : 0;
      if (latestPart > currentPart) return true;
      if (latestPart < currentPart) return false;
    }
    return false;
  }

  static bool isUpdateAvailable({
    required String latestVersion,
    required int latestBuildNumber,
    required String currentVersion,
    required int currentBuildNumber,
  }) {
    if (isVersionGreater(latestVersion, currentVersion)) return true;
    if (isVersionGreater(currentVersion, latestVersion)) return false;
    return latestBuildNumber > currentBuildNumber;
  }
}
