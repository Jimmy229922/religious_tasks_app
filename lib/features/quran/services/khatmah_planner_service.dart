import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';

class KhatmahPosition {
  final int savedPage;
  final int lastReadPage;
  final int surahNumber;
  final String surahName;

  const KhatmahPosition({
    this.savedPage = 1,
    this.lastReadPage = 1,
    this.surahNumber = 1,
    this.surahName = 'الفاتحة',
  });

  bool get hasUncommittedBrowse => lastReadPage != savedPage;
}

class KhatmahPrayerSlice {
  final String key;
  final String label;
  final int startPage;
  final int endPage;

  const KhatmahPrayerSlice({
    required this.key,
    required this.label,
    required this.startPage,
    required this.endPage,
  });

  int get pageCount => max(0, endPage - startPage + 1);
}

class KhatmahCompletionRecord {
  final int index;
  final int startPage;
  final int totalDays;
  final int startDateMillis;
  final int completedDateMillis;

  const KhatmahCompletionRecord({
    required this.index,
    required this.startPage,
    required this.totalDays,
    required this.startDateMillis,
    required this.completedDateMillis,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'index': index,
        'startPage': startPage,
        'totalDays': totalDays,
        'startDateMillis': startDateMillis,
        'completedDateMillis': completedDateMillis,
      };

  factory KhatmahCompletionRecord.fromJson(Map<String, dynamic> json) {
    return KhatmahCompletionRecord(
      index: (json['index'] as num?)?.toInt() ?? 1,
      startPage: (json['startPage'] as num?)?.toInt() ?? 1,
      totalDays: (json['totalDays'] as num?)?.toInt() ?? 30,
      startDateMillis: (json['startDateMillis'] as num?)?.toInt() ?? 0,
      completedDateMillis: (json['completedDateMillis'] as num?)?.toInt() ?? 0,
    );
  }
}

class KhatmahReminderSettings {
  final bool enabled;
  final int hour;
  final int minute;

  const KhatmahReminderSettings({
    this.enabled = false,
    this.hour = 20,
    this.minute = 0,
  });

  KhatmahReminderSettings copyWith({
    bool? enabled,
    int? hour,
    int? minute,
  }) {
    return KhatmahReminderSettings(
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
    );
  }
}

class KhatmahDailyLog {
  final Map<String, int> dailyPagesRead;
  final int currentStreak;
  final int todayPages;

  const KhatmahDailyLog({
    required this.dailyPagesRead,
    required this.currentStreak,
    required this.todayPages,
  });

  List<({String dateKey, String weekdayLabel, int pages})> last7Days({
    DateTime? now,
  }) {
    const weekdayLabels = <int, String>{
      DateTime.saturday: 'سبت',
      DateTime.sunday: 'أحد',
      DateTime.monday: 'إثنين',
      DateTime.tuesday: 'ثلاثاء',
      DateTime.wednesday: 'أربعاء',
      DateTime.thursday: 'خميس',
      DateTime.friday: 'جمعة',
    };
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    return List.generate(7, (i) {
      final day = today.subtract(Duration(days: 6 - i));
      final key = KhatmahPlannerService.dateKeyFor(day);
      return (
        dateKey: key,
        weekdayLabel: weekdayLabels[day.weekday] ?? '',
        pages: dailyPagesRead[key] ?? 0,
      );
    }, growable: false);
  }
}

class KhatmahPlan {
  final int targetDays;
  final int startPage;
  final int startDateMillis;

  const KhatmahPlan({
    required this.targetDays,
    required this.startPage,
    required this.startDateMillis,
  });

  static const List<({String key, String label})> prayerOrder = [
    (key: 'fajr', label: 'الفجر'),
    (key: 'dhuhr', label: 'الظهر'),
    (key: 'asr', label: 'العصر'),
    (key: 'maghrib', label: 'المغرب'),
    (key: 'isha', label: 'العشاء'),
  ];

  int get totalPlanPages => (605 - startPage).clamp(1, 604);
  int get pagesPerDay => (totalPlanPages / targetDays).ceil();
  int get pagesPerPrayer => (pagesPerDay / 5).ceil();

  int elapsedDays({DateTime? now}) {
    final startDate = DateTime.fromMillisecondsSinceEpoch(startDateMillis);
    final today = now ?? DateTime.now();
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    final currentDay = DateTime(today.year, today.month, today.day);
    return max(0, currentDay.difference(startDay).inDays);
  }

  int remainingDays({DateTime? now}) {
    return max(0, targetDays - elapsedDays(now: now));
  }

  DateTime expectedEndDate() {
    final startDate = DateTime.fromMillisecondsSinceEpoch(startDateMillis);
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    return startDay.add(Duration(days: max(0, targetDays - 1)));
  }

  double planProgressRatio(int currentPage) {
    final clamped = currentPage.clamp(1, 604);
    if (clamped < startPage) return 0.0;
    return ((clamped - startPage + 1) / totalPlanPages).clamp(0.0, 1.0);
  }

  ({int firstPage, int lastPage, bool isCompleted}) getTodayRange({
    DateTime? now,
  }) {
    final elapsed = elapsedDays(now: now);
    final firstPage = startPage + (elapsed * pagesPerDay);
    if (firstPage > 604) {
      return (firstPage: 604, lastPage: 604, isCompleted: true);
    }
    final lastPage = min(604, firstPage + pagesPerDay - 1);
    return (firstPage: firstPage, lastPage: lastPage, isCompleted: false);
  }

  List<KhatmahPrayerSlice> getPrayerSlices({DateTime? now}) {
    final range = getTodayRange(now: now);
    if (range.isCompleted) return const [];
    final total = range.lastPage - range.firstPage + 1;
    if (total <= 0) return const [];

    final baseCount = total ~/ prayerOrder.length;
    final remainder = total % prayerOrder.length;
    final slices = <KhatmahPrayerSlice>[];
    int cursor = range.firstPage;

    for (int i = 0; i < prayerOrder.length; i++) {
      final count = baseCount + (i < remainder ? 1 : 0);
      if (count <= 0) continue;
      final end = min(range.lastPage, cursor + count - 1);
      slices.add(
        KhatmahPrayerSlice(
          key: prayerOrder[i].key,
          label: prayerOrder[i].label,
          startPage: cursor,
          endPage: end,
        ),
      );
      cursor = end + 1;
      if (cursor > range.lastPage) break;
    }
    return slices;
  }

  ({
    int remainingPages,
    int remainingDays,
    int fitRemainingDaysDaily,
    int extendDurationDays,
    int extendDailyPages,
    bool shouldSuggestExtension,
  }) previewRebalance(int currentPage, {DateTime? now}) {
    final clampedPage = currentPage.clamp(1, 604);
    final remPages = (605 - clampedPage).clamp(1, 604);
    final remDays = max(1, remainingDays(now: now));
    final fitDaily = (remPages / remDays).ceil();
    final comfortablePace = max(4, pagesPerDay);
    final extendDays = (remPages / comfortablePace).ceil().clamp(1, 90);
    final extendDaily = (remPages / extendDays).ceil();
    final shouldExtend = fitDaily > max(30, (comfortablePace * 1.5).ceil()) ||
        (remDays <= 1 && remPages > comfortablePace);

    return (
      remainingPages: remPages,
      remainingDays: remDays,
      fitRemainingDaysDaily: fitDaily,
      extendDurationDays: extendDays,
      extendDailyPages: extendDaily,
      shouldSuggestExtension: shouldExtend,
    );
  }

  String getTodayRequirement({DateTime? now}) {
    final range = getTodayRange(now: now);
    if (range.isCompleted) {
      return "اكتملت مدة خطة الختمة. يمكنك بدء خطة جديدة.";
    }
    final pageCount = range.lastPage - range.firstPage + 1;
    return "وردك اليوم: من الصفحة ${range.firstPage} إلى ${range.lastPage} ($pageCount صفحة • نحو $pagesPerPrayer صفحات بعد كل صلاة)";
  }
}

class KhatmahPlannerService {
  static const String _daysKey = 'khatmah_target_days';
  static const String _startPageKey = 'khatmah_start_page';
  static const String _startDateKey = 'khatmah_start_date';
  static const String _prayerChecksPrefix = 'khatmah_prayer_checks_';
  static const String _dailyPagesKey = 'khatmah_daily_pages_v1';
  static const String _completedHistoryKey = 'khatmah_completed_history_v1';
  static const String _reminderEnabledKey = 'khatmah_reminder_enabled_v1';
  static const String _reminderHourKey = 'khatmah_reminder_hour_v1';
  static const String _reminderMinuteKey = 'khatmah_reminder_minute_v1';
  static const String _savedPageKey = 'khatmah_saved_page_v1';
  static const String _lastReadPageKey = 'khatmah_last_read_page_v1';
  static const String _savedSurahNumKey = 'khatmah_saved_surah_number_v1';
  static const String _savedSurahNameKey = 'khatmah_saved_surah_name_v1';

  static Future<KhatmahPosition> loadKhatmahPosition({
    int? fallbackStartPage,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final savedPage =
        (prefs.getInt(_savedPageKey) ?? fallbackStartPage ?? 1).clamp(1, 604);
    final lastReadPage =
        (prefs.getInt(_lastReadPageKey) ?? savedPage).clamp(1, 604);
    final range = QuranPageMapping.getPageRange(savedPage);
    final surahNum = prefs.getInt(_savedSurahNumKey) ?? range.startSurah;
    final resolvedSurah = QuranData.surahs.firstWhere(
      (s) => s.number == surahNum,
      orElse: () => QuranData.surahs.first,
    );
    final surahName =
        prefs.getString(_savedSurahNameKey) ?? resolvedSurah.name;

    return KhatmahPosition(
      savedPage: savedPage,
      lastReadPage: lastReadPage,
      surahNumber: resolvedSurah.number,
      surahName: surahName,
    );
  }

  static Future<KhatmahPosition> saveKhatmahPosition(
    int page, {
    int? surahNumber,
    String? surahName,
    bool alsoUpdateLastRead = true,
    bool recordProgress = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final clampedPage = page.clamp(1, 604);
    final previousSaved = prefs.getInt(_savedPageKey) ?? 1;
    final delta = clampedPage - previousSaved;

    final range = QuranPageMapping.getPageRange(clampedPage);
    final effectiveSurahNum = surahNumber ?? range.startSurah;
    final resolvedSurah = QuranData.surahs.firstWhere(
      (s) => s.number == effectiveSurahNum,
      orElse: () => QuranData.surahs.first,
    );
    final effectiveSurahName = surahName ?? resolvedSurah.name;

    await prefs.setInt(_savedPageKey, clampedPage);
    await prefs.setInt(_savedSurahNumKey, resolvedSurah.number);
    await prefs.setString(_savedSurahNameKey, effectiveSurahName);

    final int effectiveLastRead;
    if (alsoUpdateLastRead) {
      effectiveLastRead = clampedPage;
      await prefs.setInt(_lastReadPageKey, clampedPage);
    } else {
      effectiveLastRead =
          (prefs.getInt(_lastReadPageKey) ?? clampedPage).clamp(1, 604);
    }

    if (recordProgress && delta > 0) {
      await recordPagesRead(delta);
    }

    final plan = await loadPlan();
    if (plan != null) {
      await syncPrayerChecksWithPage(clampedPage, plan);
    }

    return KhatmahPosition(
      savedPage: clampedPage,
      lastReadPage: effectiveLastRead,
      surahNumber: resolvedSurah.number,
      surahName: effectiveSurahName,
    );
  }

  static Future<void> saveKhatmahLastReadPage(int page) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastReadPageKey, page.clamp(1, 604));
  }

  static String dateKeyFor(DateTime date) {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${date.year}-$m-$d';
  }

  static Future<void> savePlan(
    int targetDays, {
    int startPage = 1,
    int? startDateMillis,
  }) async {
    if (targetDays < 1 || targetDays > 90) {
      throw ArgumentError.value(targetDays, 'targetDays');
    }
    if (startPage < 1 || startPage > 604) {
      throw ArgumentError.value(startPage, 'startPage');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_daysKey, targetDays);
    await prefs.setInt(_startPageKey, startPage);
    await prefs.setInt(
      _startDateKey,
      startDateMillis ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  static Future<KhatmahPlan?> loadPlan() async {
    final prefs = await SharedPreferences.getInstance();
    final days = prefs.getInt(_daysKey);
    final startPage = prefs.getInt(_startPageKey) ?? 1;
    final startDate = prefs.getInt(_startDateKey);

    if (days == null ||
        days < 1 ||
        days > 90 ||
        startPage < 1 ||
        startPage > 604 ||
        startDate == null ||
        startDate <= 0) {
      return null;
    }
    return KhatmahPlan(
      targetDays: days,
      startPage: startPage,
      startDateMillis: startDate,
    );
  }

  static Future<void> clearPlan() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_daysKey);
    await prefs.remove(_startPageKey);
    await prefs.remove(_startDateKey);
  }

  static Future<KhatmahPlan> rebalancePlan(
    int currentPage, {
    required bool extendDuration,
    DateTime? now,
  }) async {
    final currentPlan = await loadPlan();
    final currentTime = now ?? DateTime.now();
    final clampedPage = currentPage.clamp(1, 604);
    final preview = currentPlan?.previewRebalance(clampedPage, now: currentTime);
    final targetDays = extendDuration
        ? (preview?.extendDurationDays ?? 30)
        : (preview?.remainingDays ?? 30);
    final millis = currentTime.millisecondsSinceEpoch;
    await savePlan(
      targetDays.clamp(1, 90),
      startPage: clampedPage,
      startDateMillis: millis,
    );
    return KhatmahPlan(
      targetDays: targetDays.clamp(1, 90),
      startPage: clampedPage,
      startDateMillis: millis,
    );
  }

  static Future<Set<String>> loadTodayPrayerChecks({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_prayerChecksPrefix${dateKeyFor(now ?? DateTime.now())}';
    final list = prefs.getStringList(key);
    return list != null ? list.toSet() : <String>{};
  }

  static Future<Set<String>> setPrayerCheck(
    String prayerKey,
    bool checked, {
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_prayerChecksPrefix${dateKeyFor(now ?? DateTime.now())}';
    final current = (prefs.getStringList(key) ?? const <String>[]).toSet();
    if (checked) {
      current.add(prayerKey);
    } else {
      current.remove(prayerKey);
    }
    await prefs.setStringList(key, current.toList(growable: false));
    return current;
  }

  static Future<Set<String>> syncPrayerChecksWithPage(
    int currentPage,
    KhatmahPlan plan, {
    DateTime? now,
  }) async {
    final slices = plan.getPrayerSlices(now: now);
    if (slices.isEmpty) return loadTodayPrayerChecks(now: now);
    final prefs = await SharedPreferences.getInstance();
    final key = '$_prayerChecksPrefix${dateKeyFor(now ?? DateTime.now())}';
    final current = (prefs.getStringList(key) ?? const <String>[]).toSet();
    bool changed = false;
    for (final slice in slices) {
      if (currentPage >= slice.endPage && !current.contains(slice.key)) {
        current.add(slice.key);
        changed = true;
      }
    }
    if (changed) {
      await prefs.setStringList(key, current.toList(growable: false));
    }
    return current;
  }

  static Future<void> recordPagesRead(int pagesDelta, {DateTime? now}) async {
    if (pagesDelta <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_dailyPagesKey);
    final Map<String, int> map = _decodePagesMap(raw);
    final current = now ?? DateTime.now();
    final todayKey = dateKeyFor(current);
    map[todayKey] = ((map[todayKey] ?? 0) + pagesDelta).clamp(0, 604);
    final pruned = _pruneOldDays(map, current);
    await prefs.setString(_dailyPagesKey, jsonEncode(pruned));
  }

  static Future<KhatmahDailyLog> loadDailyLog({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final map = _decodePagesMap(prefs.getString(_dailyPagesKey));
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final todayKey = dateKeyFor(today);
    final todayPages = map[todayKey] ?? 0;

    int streak = 0;
    DateTime cursor = todayPages > 0 ? today : today.subtract(const Duration(days: 1));
    while ((map[dateKeyFor(cursor)] ?? 0) > 0) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    return KhatmahDailyLog(
      dailyPagesRead: map,
      currentStreak: streak,
      todayPages: todayPages,
    );
  }

  static Future<List<KhatmahCompletionRecord>> loadCompletedKhatmahs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_completedHistoryKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => KhatmahCompletionRecord.fromJson(
              Map<String, dynamic>.from(e)))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Future<List<KhatmahCompletionRecord>> completeKhatmah({
    int startPage = 1,
    int? startDateMillis,
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await loadCompletedKhatmahs();
    final current = now ?? DateTime.now();
    final startMillis = startDateMillis ?? current.millisecondsSinceEpoch;
    final startDate = DateTime.fromMillisecondsSinceEpoch(startMillis);
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    final endDay = DateTime(current.year, current.month, current.day);
    final daysTaken = max(1, endDay.difference(startDay).inDays + 1);

    final record = KhatmahCompletionRecord(
      index: existing.length + 1,
      startPage: startPage.clamp(1, 604),
      totalDays: daysTaken,
      startDateMillis: startMillis,
      completedDateMillis: current.millisecondsSinceEpoch,
    );

    final updated = <KhatmahCompletionRecord>[record, ...existing];
    await prefs.setString(
      _completedHistoryKey,
      jsonEncode(updated.map((r) => r.toJson()).toList(growable: false)),
    );
    await clearPlan();
    return updated;
  }

  static Future<KhatmahReminderSettings> loadReminderSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return KhatmahReminderSettings(
      enabled: prefs.getBool(_reminderEnabledKey) ?? false,
      hour: (prefs.getInt(_reminderHourKey) ?? 20).clamp(0, 23),
      minute: (prefs.getInt(_reminderMinuteKey) ?? 0).clamp(0, 59),
    );
  }

  static Future<void> saveReminderSettings(
    KhatmahReminderSettings settings,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_reminderEnabledKey, settings.enabled);
    await prefs.setInt(_reminderHourKey, settings.hour.clamp(0, 23));
    await prefs.setInt(_reminderMinuteKey, settings.minute.clamp(0, 59));
  }

  static Map<String, int> _decodePagesMap(String? raw) {
    if (raw == null || raw.isEmpty) return <String, int>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, int>{};
      final result = <String, int>{};
      decoded.forEach((k, v) {
        if (k is String && v is num) {
          result[k] = v.toInt();
        }
      });
      return result;
    } catch (_) {
      return <String, int>{};
    }
  }

  static Map<String, int> _pruneOldDays(Map<String, int> map, DateTime now) {
    final cutoff = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 60));
    final cutoffKey = dateKeyFor(cutoff);
    final pruned = <String, int>{};
    map.forEach((k, v) {
      if (k.compareTo(cutoffKey) >= 0) {
        pruned[k] = v;
      }
    });
    return pruned;
  }
}
