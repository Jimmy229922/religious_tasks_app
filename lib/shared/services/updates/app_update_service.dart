import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppUpdateService {
  static const String githubUser = "jimmy229922";
  static const String githubRepo = "religious_tasks_app";
  static const String? githubToken = null;
  static const String snoozedDateKey = 'update_notice_snoozed_date_v1';

  static String todayDateKey([DateTime? now]) {
    final dt = now ?? DateTime.now();
    final month = dt.month.toString().padLeft(2, '0');
    final day = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$month-$day';
  }

  static bool shouldShowUpdateDialog(
    SharedPreferences prefs, {
    DateTime? now,
  }) {
    final snoozedDate = prefs.getString(snoozedDateKey);
    return snoozedDate != todayDateKey(now);
  }

  static Future<void> snoozeUntilTomorrow(
    SharedPreferences prefs, {
    DateTime? now,
  }) async {
    await prefs.setString(snoozedDateKey, todayDateKey(now));
  }

  static Future<void> clearSnooze(SharedPreferences prefs) async {
    await prefs.remove(snoozedDateKey);
  }

  static Future<Map<String, dynamic>?> checkForUpdate() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final info = await InAppUpdate.checkForUpdate();
        if (info.updateAvailability == UpdateAvailability.updateAvailable) {
          final packageInfo = await PackageInfo.fromPlatform();
          final currentBuild = int.tryParse(packageInfo.buildNumber) ?? 0;
          final availableCode = info.availableVersionCode ?? (currentBuild + 1);
          if (availableCode > currentBuild) {
            return <String, dynamic>{
              'version': '',
              'buildNumber': availableCode,
              'releaseNotes': null,
              'source': 'play_store',
            };
          }
        }
      } catch (e) {
        debugPrint('Play Store InAppUpdate check skipped: $e');
      }
    }

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;
      final currentBuildNumber = int.tryParse(packageInfo.buildNumber) ?? 0;

      final url = Uri.parse(
        'https://api.github.com/repos/$githubUser/$githubRepo/releases/latest',
      );
      final headers = {
        'Accept': 'application/vnd.github.v3+json',
        if (githubToken != null) 'Authorization': 'token $githubToken',
      };

      final response = await http
          .get(url, headers: headers)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is! Map || data['tag_name'] is! String) return null;
        final latestTag = data['tag_name'] as String;

        final parts = latestTag.replaceAll('v', '').split('+');
        final latestVersion = parts[0];
        final latestBuildNumber =
            parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;

        if (isUpdateAvailable(
          latestVersion: latestVersion,
          latestBuildNumber: latestBuildNumber,
          currentVersion: currentVersion,
          currentBuildNumber: currentBuildNumber,
        )) {
          return <String, dynamic>{
            'version': latestVersion,
            'buildNumber': latestBuildNumber,
            'releaseNotes': data['body'],
            'source': 'github',
          };
        }
      }
    } catch (e) {
      debugPrint('Error checking for update: $e');
    }
    return null;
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
