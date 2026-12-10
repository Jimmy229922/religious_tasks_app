import 'dart:async';
import 'dart:convert';

import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/features/athkar/models/athkar_time_helper.dart';
import 'package:religious_tasks_app/features/athkar/screens/surah_kahf_screen.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';
import 'package:religious_tasks_app/shared/services/notifications/notification_preferences_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_inbox_notification.dart';
import '../services/notifications_center_service.dart';

class NotificationsCenterViewModel extends ChangeNotifier {
  static const String _readIdsKey = 'app_inbox_read_ids_v1';
  static const String _alertedIdsKey = 'app_inbox_alerted_ids_v1';
  static const String _dismissedIdsKey = 'app_inbox_dismissed_ids_v1';
  static const String _smartAthkarLogKey = 'app_smart_athkar_log_v1';
  static const String _clickedIdsKey = 'app_inbox_clicked_ids_v1';
  static const String _completedIdsKey = 'app_inbox_completed_ids_v1';
  static const String _installCutoffKey = 'app_inbox_install_cutoff_v1';
  static const String _welcomeId = 'welcome_rafiq_v1';
  static const String _welcomeTitlePrefix = 'أهلاً بك في رفيق المسلم';
  static const int _maxStoredIds = 250;
  static const int _retentionDays = 15;

  final NotificationsCenterService _service = NotificationsCenterService();

  List<AppInboxNotification> _remoteNotifications = [];
  List<AppInboxNotification> _smartNotifications = [];
  final List<AppInboxNotification> _athkarNotifications = [];
  final Set<String> _readIds = <String>{};
  final Set<String> _alertedIds = <String>{};
  final Set<String> _dismissedIds = <String>{};
  DateTime? _installCutoff;
  PrayerTimes? _lastPrayerTimes;
  int? _morningCustomHour;
  int? _morningCustomMinute;
  int? _eveningCustomHour;
  int? _eveningCustomMinute;
  bool _isLoading = false;
  bool _realtimeSubscribed = false;
  bool _hasSyncedOnce = false;
  bool _isDisposed = false;
  int _deferredInitAttempts = 0;
  Timer? _deferredInitTimer;
  Timer? _realtimeDebounceTimer;
  Timer? _nextWindowTimer;
  StreamSubscription<AuthState>? _authSub;

  bool _isNotExpired(AppInboxNotification item, DateTime now) {
    final expiry =
        item.expiresAt ?? item.createdAt.add(const Duration(days: _retentionDays));
    return expiry.isAfter(now);
  }

  bool _isWelcomeNotification(AppInboxNotification item) {
    return item.title.trim().startsWith(_welcomeTitlePrefix);
  }

  bool _shouldIncludeRemoteNotification(AppInboxNotification item) {
    final cutoff = _installCutoff;
    if (cutoff == null) return true;
    if (item.isTargeted || _isWelcomeNotification(item)) return true;
    return !item.createdAt.isBefore(cutoff);
  }

  List<AppInboxNotification> get notifications {
    final now = DateTime.now();
    final filteredRemote = <AppInboxNotification>[
      for (final item in _remoteNotifications)
        if (_shouldIncludeRemoteNotification(item) &&
            !_dismissedIds.contains(item.id) &&
            _isNotExpired(item, now))
          item,
    ];
    final combined = <AppInboxNotification>[
      ...filteredRemote,
      for (final item in _athkarNotifications)
        if (!_dismissedIds.contains(item.id) && _isNotExpired(item, now)) item,
      for (final item in _smartNotifications)
        if (!_dismissedIds.contains(item.id) && _isNotExpired(item, now)) item,
    ];
    final cutoff = _installCutoff;
    if (cutoff != null &&
        !_dismissedIds.contains(_welcomeId) &&
        !_remoteNotifications.any(_isWelcomeNotification)) {
      final welcome = AppInboxNotification(
        id: _welcomeId,
        title: 'أهلاً بك في رفيق المسلم 🌙',
        body: 'السلام عليكم ورحمة الله وبركاته 🤍\n'
            'يسعدنا انضمامك لعائلة «رفيق المسلم»، رفيقك اليومي في طاعة الله.\n'
            '📿 مواقيت الصلاة والأذان، والأذكار، والقرآن الكريم، والتسبيح، وخواطر الخير… كلها في مكان واحد، بدون إعلانات.\n'
            'نسأل الله أن يجعله عوناً لك على الخير، وأن يتقبل منا ومنك صالح الأعمال 🤲',
        kind: AppNotificationKind.announcement,
        createdAt: cutoff,
        expiresAt: cutoff.add(const Duration(days: _retentionDays)),
      );
      if (_isNotExpired(welcome, now)) {
        combined.add(welcome);
      }
    }
    combined.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return combined;
  }

  bool get isLoading => _isLoading;

  bool isRead(String id) => _readIds.contains(id);

  int get unreadCount {
    int count = 0;
    for (final item in notifications) {
      if (!_readIds.contains(item.id) || item.hasPendingEditDecision) {
        count++;
      }
    }
    return count;
  }

  NotificationsCenterViewModel() {
    _loadLocalTracking();
    _loadStoredAthkarLog();
    _rebuildSmartNotifications();
    _listenAuth();
    Future<void>.microtask(refreshNotifications);
  }

  void _loadLocalTracking() {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    final reads = prefs.getStringList(_readIdsKey);
    if (reads != null) {
      _readIds.addAll(reads.where((id) => id.isNotEmpty));
    }
    final alerted = prefs.getStringList(_alertedIdsKey);
    if (alerted != null) {
      _alertedIds.addAll(alerted.where((id) => id.isNotEmpty));
    }
    final dismissed = prefs.getStringList(_dismissedIdsKey);
    if (dismissed != null) {
      _dismissedIds.addAll(dismissed.where((id) => id.isNotEmpty));
    }
    final rawCutoff = prefs.getString(_installCutoffKey);
    if (rawCutoff != null) {
      if (rawCutoff.isNotEmpty) {
        _installCutoff = DateTime.tryParse(rawCutoff)?.toLocal();
      }
    } else if (reads != null || alerted != null || dismissed != null) {
      prefs.setString(_installCutoffKey, '');
    } else {
      final now = DateTime.now();
      _installCutoff = now;
      prefs.setString(_installCutoffKey, now.toIso8601String());
    }
    _syncCustomAthkarTimesFromPrefs();
  }

  void _syncCustomAthkarTimesFromPrefs() {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    _morningCustomHour =
        prefs.getInt(NotificationPreferencesService.morningAthkarHourKey)
            ?.clamp(0, 23);
    _morningCustomMinute =
        prefs.getInt(NotificationPreferencesService.morningAthkarMinuteKey)
            ?.clamp(0, 59);
    _eveningCustomHour =
        prefs.getInt(NotificationPreferencesService.eveningAthkarHourKey)
            ?.clamp(0, 23);
    _eveningCustomMinute =
        prefs.getInt(NotificationPreferencesService.eveningAthkarMinuteKey)
            ?.clamp(0, 59);
  }

  DateTime? _customTimeForDate(DateTime day, int? hour, int? minute) {
    if (hour == null || minute == null) return null;
    return DateTime(day.year, day.month, day.day, hour, minute);
  }

  Future<void> _persistLocalTracking() async {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    List<String> trimList(Set<String> source) {
      final list = source.toList(growable: false);
      if (list.length <= _maxStoredIds) return list;
      return list.sublist(list.length - _maxStoredIds);
    }

    await prefs.setStringList(_readIdsKey, trimList(_readIds));
    await prefs.setStringList(_alertedIdsKey, trimList(_alertedIds));
    await prefs.setStringList(_dismissedIdsKey, trimList(_dismissedIds));
  }

  String _formatDateKey(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  AppInboxNotification _buildAthkarInboxItem({
    required String id,
    required bool isMorning,
    required DateTime createdAt,
    required DateTime expiresAt,
  }) {
    return AppInboxNotification(
      id: id,
      title: isMorning
          ? 'أذكار الصباح ☀️ حصّن يومك بذكر الله'
          : 'أذكار المساء 🌆 طمأنينة وحفظ لليلتك',
      body: isMorning
          ? 'أصبحنا وأصبح الملك لله؛ ابدأ صباحك بأذكار الصباح لتنال الحفظ والسكينة والبركة في يومك كله.'
          : 'أمسينا وأمسى الملك لله؛ اغتنم وقت المساء بقراءة أذكار المساء لتكون لك حرزاً وراحة قلب.',
      kind: AppNotificationKind.interactive,
      actionType: AppNotificationActionType.openRoute,
      actionTarget: isMorning ? 'adhkar_morning' : 'adhkar_evening',
      actionLabel: isMorning ? 'قراءة أذكار الصباح' : 'قراءة أذكار المساء',
      createdAt: createdAt,
      expiresAt: expiresAt,
      isLocalSmart: true,
    );
  }

  void _loadStoredAthkarLog() {
    _athkarNotifications.clear();
    if (!StorageService.isInitialized) return;
    final raw = StorageService.instance.prefs.getString(_smartAthkarLogKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final now = DateTime.now();
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final id = entry['id']?.toString() ?? '';
        final type = entry['type']?.toString() ?? '';
        final createdAt =
            DateTime.tryParse(entry['createdAt']?.toString() ?? '')?.toLocal();
        final expiresAt =
            DateTime.tryParse(entry['expiresAt']?.toString() ?? '')?.toLocal();
        if (id.isEmpty ||
            createdAt == null ||
            expiresAt == null ||
            !expiresAt.isAfter(now)) {
          continue;
        }
        _athkarNotifications.add(
          _buildAthkarInboxItem(
            id: id,
            isMorning: type == 'morning',
            createdAt: createdAt,
            expiresAt: expiresAt,
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _persistAthkarLog() async {
    if (!StorageService.isInitialized) return;
    final now = DateTime.now();
    final active = _athkarNotifications
        .where((n) => _isNotExpired(n, now))
        .take(32)
        .map(
          (n) => <String, dynamic>{
            'id': n.id,
            'type': n.actionTarget == 'adhkar_morning' ? 'morning' : 'evening',
            'createdAt': n.createdAt.toIso8601String(),
            'expiresAt': (n.expiresAt ??
                    n.createdAt.add(const Duration(days: _retentionDays)))
                .toIso8601String(),
          },
        )
        .toList(growable: false);
    await StorageService.instance.prefs.setString(
      _smartAthkarLogKey,
      jsonEncode(active),
    );
  }

  void _scheduleNextAthkarWindowRefresh(DateTime now) {
    _nextWindowTimer?.cancel();
    final times = _lastPrayerTimes;
    final morningToday =
        _customTimeForDate(now, _morningCustomHour, _morningCustomMinute) ??
            times?.fajr ??
            DateTime(now.year, now.month, now.day, 4);
    final eveningToday =
        _customTimeForDate(now, _eveningCustomHour, _eveningCustomMinute) ??
            times?.asr ??
            DateTime(now.year, now.month, now.day, 15);
    final morningTomorrow = morningToday.add(const Duration(days: 1));

    final candidates = [morningToday, eveningToday, morningTomorrow];
    DateTime? nextTrigger;
    for (final c in candidates) {
      if (c.isAfter(now)) {
        if (nextTrigger == null || c.isBefore(nextTrigger)) {
          nextTrigger = c;
        }
      }
    }
    if (nextTrigger == null) return;
    final delay = nextTrigger.difference(now) + const Duration(seconds: 2);
    _nextWindowTimer = Timer(delay, () {
      if (!_isDisposed) {
        unawaited(refreshNotifications());
      }
    });
  }

  void _rebuildSmartNotifications() {
    final now = DateTime.now();
    final times = _lastPrayerTimes;
    bool athkarChanged = false;

    _athkarNotifications.removeWhere((n) => !_isNotExpired(n, now));

    final fajr = times?.fajr;
    final dhuhr = times?.dhuhr;
    final asr = times?.asr;

    final effectiveMorningStart =
        _customTimeForDate(now, _morningCustomHour, _morningCustomMinute) ??
            fajr;
    final effectiveEveningStart =
        _customTimeForDate(now, _eveningCustomHour, _eveningCustomMinute) ??
            asr;

    final bool inMorning = (effectiveMorningStart != null && dhuhr != null)
        ? (!now.isBefore(effectiveMorningStart) && now.isBefore(dhuhr))
        : (effectiveMorningStart != null
            ? (!now.isBefore(effectiveMorningStart) &&
                now.isBefore(DateTime(now.year, now.month, now.day, 13)))
            : AthkarTimeHelper.isMorningWindow(now));

    final bool inEvening = (effectiveEveningStart != null)
        ? (!now.isBefore(effectiveEveningStart) ||
            (effectiveMorningStart != null
                ? now.isBefore(effectiveMorningStart)
                : now.hour < 4))
        : AthkarTimeHelper.isEveningWindow(now, fajrTime: fajr);

    if (inMorning) {
      final morningId = 'smart_athkar_morning_${_formatDateKey(now)}';
      final exists = _athkarNotifications.any((n) => n.id == morningId);
      if (!exists && !_dismissedIds.contains(morningId)) {
        final start = (effectiveMorningStart != null &&
                !effectiveMorningStart.isAfter(now))
            ? effectiveMorningStart
            : now;
        _athkarNotifications.add(
          _buildAthkarInboxItem(
            id: morningId,
            isMorning: true,
            createdAt: start,
            expiresAt: start.add(const Duration(days: _retentionDays)),
          ),
        );
        athkarChanged = true;
      }
    } else if (inEvening) {
      final isPreFajrNight = effectiveMorningStart != null
          ? now.isBefore(effectiveMorningStart)
          : now.hour < 4;
      final eveningBaseDate =
          isPreFajrNight ? now.subtract(const Duration(days: 1)) : now;
      final eveningId =
          'smart_athkar_evening_${_formatDateKey(eveningBaseDate)}';
      final exists = _athkarNotifications.any((n) => n.id == eveningId);
      if (!exists && !_dismissedIds.contains(eveningId)) {
        final DateTime start;
        if (!isPreFajrNight &&
            effectiveEveningStart != null &&
            !effectiveEveningStart.isAfter(now)) {
          start = effectiveEveningStart;
        } else if (isPreFajrNight) {
          start = _customTimeForDate(
                eveningBaseDate,
                _eveningCustomHour,
                _eveningCustomMinute,
              ) ??
              DateTime(
                eveningBaseDate.year,
                eveningBaseDate.month,
                eveningBaseDate.day,
                15,
                30,
              );
        } else {
          start = now;
        }
        _athkarNotifications.add(
          _buildAthkarInboxItem(
            id: eveningId,
            isMorning: false,
            createdAt: start,
            expiresAt: start.add(const Duration(days: _retentionDays)),
          ),
        );
        athkarChanged = true;
      }
    }

    if (athkarChanged) {
      unawaited(_persistAthkarLog());
    }
    _scheduleNextAthkarWindowRefresh(now);

    if (now.weekday != DateTime.friday) {
      _smartNotifications = const [];
      return;
    }

    final todayKey = SurahKahfScreen.todayDateKey();
    final kahfDone = StorageService.isInitialized &&
        StorageService.instance.prefs
                .getString(SurahKahfScreen.fridayDismissedDateKey) ==
            todayKey;
    if (kahfDone) {
      _smartNotifications = const [];
      return;
    }

    final fridayStart = DateTime(now.year, now.month, now.day, 6);
    _smartNotifications = [
      AppInboxNotification(
        id: 'smart_friday_kahf_$todayKey',
        title: 'جمعة مباركة 🕌 قراءة سورة الكهف',
        body: 'لا تنسَ نور ما بين الجمعتين اليوم. اضغط هنا لقراءة سورة الكهف واستماعها أو إحياء سنن الجمعة.',
        kind: AppNotificationKind.interactive,
        actionType: AppNotificationActionType.openRoute,
        actionTarget: 'surah_kahf',
        actionLabel: 'قراءة سورة الكهف الآن',
        createdAt: fridayStart,
        expiresAt: fridayStart.add(const Duration(days: _retentionDays)),
        isLocalSmart: true,
      ),
    ];
  }

  void _listenAuth() {
    if (_authSub != null || !_service.isReady) return;
    _authSub = _service.authStateChanges.listen((_) {
      unawaited(refreshNotifications());
    });
  }

  void _scheduleDeferredInitRetry() {
    if (_isDisposed || _service.isReady) return;
    if (_deferredInitTimer != null || _deferredInitAttempts >= 15) return;
    _deferredInitAttempts++;
    _deferredInitTimer = Timer(const Duration(milliseconds: 400), () {
      _deferredInitTimer = null;
      if (_isDisposed) return;
      if (_service.isReady) {
        _listenAuth();
        unawaited(refreshNotifications());
      } else {
        _scheduleDeferredInitRetry();
      }
    });
  }

  void _ensureRealtimeSubscribed() {
    if (_realtimeSubscribed || !_service.isReady || _isDisposed) return;
    _service.subscribeToChanges(_onRealtimeChanged);
    _realtimeSubscribed = true;
  }

  void _onRealtimeChanged() {
    if (_isDisposed) return;
    _realtimeDebounceTimer?.cancel();
    _realtimeDebounceTimer = Timer(const Duration(milliseconds: 450), () {
      if (_isDisposed) return;
      unawaited(refreshNotifications());
    });
  }

  Future<void> refreshNotifications({PrayerTimes? prayerTimes}) async {
    if (_isDisposed) return;
    if (prayerTimes != null) {
      _lastPrayerTimes = prayerTimes;
    }
    _syncCustomAthkarTimesFromPrefs();
    _rebuildSmartNotifications();
    if (!_service.isReady) {
      _scheduleDeferredInitRetry();
      notifyListeners();
      return;
    }

    _listenAuth();
    _ensureRealtimeSubscribed();
    _isLoading = true;
    notifyListeners();

    try {
      final fetched = (await _service.fetchNotifications())
          .where(_shouldIncludeRemoteNotification)
          .toList();
      if (_isDisposed) return;

      final toAlert = <AppInboxNotification>[];
      bool alertedChanged = false;
      for (final item in fetched) {
        final isNewAlertTarget = item.isTargeted || _hasSyncedOnce;
        if (isNewAlertTarget &&
            !_readIds.contains(item.id) &&
            !_alertedIds.contains(item.id) &&
            (item.kind != AppNotificationKind.communityEditRequest ||
                item.responseStatus == CommunityEditResponseStatus.pending)) {
          _alertedIds.add(item.id);
          alertedChanged = true;
          toAlert.add(item);
        } else if (!_hasSyncedOnce && _alertedIds.add(item.id)) {
          alertedChanged = true;
        }
      }

      _hasSyncedOnce = true;
      _remoteNotifications = fetched;
      if (alertedChanged) {
        await _persistLocalTracking();
      }

      for (final item in toAlert) {
        unawaited(
          AppNotificationService().showInboxNotificationAlert(
            notificationId: item.id,
            title: item.title,
            body: item.body,
          ),
        );
      }
    } catch (e) {
      debugPrint('Failed loading inbox notifications: $e');
    } finally {
      _isLoading = false;
      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  Future<void> markAsRead(String id) async {
    if (_readIds.add(id)) {
      notifyListeners();
      await _persistLocalTracking();
    }
  }

  Future<void> markAllAsRead() async {
    bool changed = false;
    for (final item in notifications) {
      if (_readIds.add(item.id)) {
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      await _persistLocalTracking();
    }
  }

  Future<void> _trackUniqueEvent({
    required String notificationId,
    required String storageKey,
    required String eventType,
  }) async {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    final recorded = (prefs.getStringList(storageKey) ?? const <String>[]).toSet();
    if (recorded.contains(notificationId)) return;

    try {
      await _service.trackEvent(
        notificationId: notificationId,
        eventType: eventType,
      );
      recorded.add(notificationId);
      final list = recorded.toList(growable: false);
      await prefs.setStringList(
        storageKey,
        list.length > _maxStoredIds
            ? list.sublist(list.length - _maxStoredIds)
            : list,
      );
    } catch (_) {}
  }

  Future<void> recordNotificationClicked(AppInboxNotification item) async {
    if (item.isLocalSmart) return;
    await _trackUniqueEvent(
      notificationId: item.id,
      storageKey: _clickedIdsKey,
      eventType: 'click',
    );
  }

  Future<void> recordKahfCompletedFromApp() async {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    for (final item in _remoteNotifications) {
      if ((item.actionTarget == 'surah_kahf' ||
              item.actionTarget == 'friday_sunan') &&
          item.createdAt.isAfter(cutoff)) {
        await _trackUniqueEvent(
          notificationId: item.id,
          storageKey: _completedIdsKey,
          eventType: 'complete',
        );
      }
    }
    await refreshNotifications();
  }

  Future<void> dismissNotification(String id) async {
    final changedDismissed = _dismissedIds.add(id);
    final changedRead = _readIds.add(id);
    if (changedDismissed || changedRead) {
      notifyListeners();
      await _persistLocalTracking();
    }
  }

  Future<void> submitCommunityEdit({
    required AppInboxNotification notification,
    required String editedContent,
  }) async {
    await _service.respondToEditRequest(
      notificationId: notification.id,
      accept: true,
      editedContent: editedContent,
    );
    _updateLocalNotificationStatus(
      notification.id,
      CommunityEditResponseStatus.accepted,
    );
    await markAsRead(notification.id);
  }

  Future<void> cancelAndDeleteCommunityPost({
    required AppInboxNotification notification,
  }) async {
    await _service.respondToEditRequest(
      notificationId: notification.id,
      accept: false,
    );
    _updateLocalNotificationStatus(
      notification.id,
      CommunityEditResponseStatus.cancelled,
    );
    await markAsRead(notification.id);
  }

  void _updateLocalNotificationStatus(
    String notificationId,
    CommunityEditResponseStatus nextStatus,
  ) {
    _remoteNotifications = _remoteNotifications
        .map((n) =>
            n.id == notificationId ? n.copyWith(responseStatus: nextStatus) : n)
        .toList();
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _deferredInitTimer?.cancel();
    _realtimeDebounceTimer?.cancel();
    _nextWindowTimer?.cancel();
    _authSub?.cancel();
    unawaited(_service.unsubscribe());
    super.dispose();
  }
}
