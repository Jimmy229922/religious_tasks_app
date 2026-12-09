import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SeasonalCampaign {
  final String id;
  final String hijriTitle;
  final String gregorianDate;
  final String nightNote;
  final String verseText;
  final String verseSource;
  final String shareCaption;
  final String? imageUrl;
  final DateTime startsAt;
  final DateTime expiresAt;

  const SeasonalCampaign({
    required this.id,
    required this.hijriTitle,
    required this.gregorianDate,
    required this.nightNote,
    required this.verseText,
    required this.verseSource,
    required this.shareCaption,
    required this.imageUrl,
    required this.startsAt,
    required this.expiresAt,
  });

  bool isActiveAt(DateTime utcNow) {
    return !utcNow.isBefore(startsAt.toUtc()) &&
        !utcNow.isAfter(expiresAt.toUtc());
  }

  static SeasonalCampaign? fromMap(Map<String, dynamic> map) {
    final id = map['id']?.toString().trim() ?? '';
    final hijriTitle = map['hijri_title']?.toString().trim() ?? '';
    final gregorianDate = map['gregorian_date']?.toString().trim() ?? '';
    final shareCaption = map['share_caption']?.toString().trim() ?? '';
    final startsAt = DateTime.tryParse(map['starts_at']?.toString() ?? '');
    final expiresAt = DateTime.tryParse(map['expires_at']?.toString() ?? '');

    if (id.isEmpty ||
        hijriTitle.isEmpty ||
        shareCaption.isEmpty ||
        startsAt == null ||
        expiresAt == null) {
      return null;
    }

    final rawImageUrl = map['image_url']?.toString().trim();

    return SeasonalCampaign(
      id: id,
      hijriTitle: hijriTitle,
      gregorianDate: gregorianDate,
      nightNote: map['night_note']?.toString().trim() ?? '',
      verseText: map['verse_text']?.toString().trim() ?? '',
      verseSource: map['verse_source']?.toString().trim() ?? '',
      shareCaption: shareCaption,
      imageUrl: (rawImageUrl != null && rawImageUrl.isNotEmpty)
          ? rawImageUrl
          : null,
      startsAt: startsAt,
      expiresAt: expiresAt,
    );
  }
}

class SeasonalCampaignService {
  static const String _dismissedIdsKey = 'dismissed_seasonal_campaigns_v1';
  static const String _viewedIdsKey = 'viewed_seasonal_campaigns_v1';
  static const String _sharedIdsKey = 'shared_seasonal_campaigns_v1';
  static final Set<String> _inFlightEvents = <String>{};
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

  static Future<SeasonalCampaign?> fetchActiveCampaign(
    SharedPreferences prefs,
  ) async {
    SupabaseClient? client = _tryClient();
    if (client == null && _supabaseInitCompleter != null) {
      await _supabaseInitCompleter!.future;
      client = _tryClient();
    }
    if (client == null) return null;

    try {
      final nowUtc = DateTime.now().toUtc();
      final nowIso = nowUtc.toIso8601String();
      final rows = await client
          .from('app_seasonal_campaigns')
          .select(
            'id, hijri_title, gregorian_date, night_note, verse_text, verse_source, share_caption, image_url, starts_at, expires_at',
          )
          .eq('is_active', true)
          .lte('starts_at', nowIso)
          .gte('expires_at', nowIso)
          .order('starts_at', ascending: false)
          .limit(3)
          .timeout(const Duration(seconds: 6));

      final dismissed =
          (prefs.getStringList(_dismissedIdsKey) ?? const <String>[]).toSet();

      for (final row in (rows as List<dynamic>)) {
        if (row is! Map) continue;
        final campaign =
            SeasonalCampaign.fromMap(Map<String, dynamic>.from(row));
        if (campaign == null) continue;
        if (!campaign.isActiveAt(nowUtc)) continue;
        if (dismissed.contains(campaign.id)) continue;
        return campaign;
      }
      return null;
    } catch (e) {
      debugPrint('Seasonal campaign check skipped: $e');
      return null;
    }
  }

  static Future<void> markDismissed(
    SharedPreferences prefs,
    String campaignId,
  ) async {
    final existing =
        (prefs.getStringList(_dismissedIdsKey) ?? const <String>[]).toSet();
    if (!existing.add(campaignId)) return;
    final list = existing.toList(growable: false);
    final trimmed =
        list.length > 30 ? list.sublist(list.length - 30) : list;
    await prefs.setStringList(_dismissedIdsKey, trimmed);
  }

  static Future<void> recordViewed(
    SharedPreferences prefs,
    String campaignId,
  ) {
    return _recordEventOnce(
      prefs,
      storageKey: _viewedIdsKey,
      campaignId: campaignId,
      eventType: 'view',
    );
  }

  static Future<void> recordShared(
    SharedPreferences prefs,
    String campaignId,
  ) {
    return _recordEventOnce(
      prefs,
      storageKey: _sharedIdsKey,
      campaignId: campaignId,
      eventType: 'share',
    );
  }

  static Future<void> _recordEventOnce(
    SharedPreferences prefs, {
    required String storageKey,
    required String campaignId,
    required String eventType,
  }) async {
    final existing =
        (prefs.getStringList(storageKey) ?? const <String>[]).toSet();
    if (existing.contains(campaignId)) return;

    final flightKey = '$eventType:$campaignId';
    if (!_inFlightEvents.add(flightKey)) return;

    final client = _tryClient();
    try {
      if (client == null) return;
      await client
          .rpc(
            'track_seasonal_campaign_event',
            params: {
              'p_campaign_id': campaignId,
              'p_event_type': eventType,
            },
          )
          .timeout(const Duration(seconds: 5));

      existing.add(campaignId);
      final list = existing.toList(growable: false);
      final trimmed = list.length > 30 ? list.sublist(list.length - 30) : list;
      await prefs.setStringList(storageKey, trimmed);
    } catch (e) {
      debugPrint('Seasonal campaign $eventType tracking skipped: $e');
    } finally {
      _inFlightEvents.remove(flightKey);
    }
  }
}
