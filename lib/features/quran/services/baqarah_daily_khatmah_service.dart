import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/features/quran/data/qcf_mushaf_repository.dart';
import 'package:religious_tasks_app/features/quran/data/quran_repository.dart';

class BaqarahQcfToken {
  final String fontFamily;
  final String glyph;
  final bool isPureAyahOrnament;
  final bool hasTrailingAyahOrnament;
  final bool isDivineReference;

  const BaqarahQcfToken({
    required this.fontFamily,
    required this.glyph,
    required this.isPureAyahOrnament,
    required this.hasTrailingAyahOrnament,
    required this.isDivineReference,
  });
}

class BaqarahSection {
  final int number;
  final int startAyah;
  final int endAyah;
  final int startMushafPage;
  final int endMushafPage;
  final String title;
  final String summary;

  const BaqarahSection({
    required this.number,
    required this.startAyah,
    required this.endAyah,
    required this.startMushafPage,
    required this.endMushafPage,
    required this.title,
    required this.summary,
  });

  int get ayahCount => endAyah - startAyah + 1;
}

class BaqarahVerseItem {
  final int number;
  final String text;
  final List<BaqarahQcfToken> qcfTokens;

  const BaqarahVerseItem({
    required this.number,
    required this.text,
    this.qcfTokens = const <BaqarahQcfToken>[],
  });
}

class BaqarahDailyState {
  final String dateKey;
  final Set<int> completedSections;
  final Map<int, int> bookmarkedAyahs;
  final int totalCompletedCount;
  final String? lastCompletedDateKey;
  final int? missedYesterdayCount;

  const BaqarahDailyState({
    required this.dateKey,
    required this.completedSections,
    this.bookmarkedAyahs = const <int, int>{},
    required this.totalCompletedCount,
    this.lastCompletedDateKey,
    this.missedYesterdayCount,
  });

  int get completedCount => completedSections.length;

  bool get isTodayCompleted =>
      completedSections.length >= BaqarahDailyKhatmahService.sections.length;

  double get progressRatio {
    final total = BaqarahDailyKhatmahService.sections.length;
    if (total <= 0) return 0;
    return (completedSections.length / total).clamp(0.0, 1.0);
  }
}

class BaqarahDailyKhatmahService {
  static const String _activeDateKey = 'baqarah_daily_active_date_v1';
  static const String _completedSectionsKey =
      'baqarah_daily_completed_sections_v1';
  static const String _bookmarksKey = 'baqarah_daily_bookmarks_v1';
  static const String _totalCountKey = 'baqarah_daily_total_completed_v1';
  static const String _lastCompletedDateKey =
      'baqarah_daily_last_completed_date_v1';
  static const String _missedCountKey = 'baqarah_daily_missed_yesterday_count_v1';
  static const String _missedForDateKey = 'baqarah_daily_missed_for_date_v1';
  static const String _readerFontSizeKey = 'baqarah_reader_font_size_v1';

  static final RegExp _bismillahPattern = RegExp(
    r'^بِسۡمِ\s+ٱللَّهِ\s+ٱلرَّحۡمَٰنِ\s+ٱلرَّحِيمِ\s*|^بِسْمِ\s+ٱللَّهِ\s+ٱلرَّحْمَٰنِ\s+ٱلرَّحِيمِ\s*|^بِسْمِ\s+اللَّهِ\s+الرَّحْمَٰنِ\s+الرَّحِيمِ\s*',
  );

  static const List<BaqarahSection> sections = <BaqarahSection>[
    BaqarahSection(
      number: 1,
      startAyah: 1,
      endAyah: 39,
      startMushafPage: 2,
      endMushafPage: 7,
      title: 'فاتحة السورة وقصة آدم',
      summary: 'أصناف الناس، دلائل التوحيد، واستخلاف آدم عليه السلام',
    ),
    BaqarahSection(
      number: 2,
      startAyah: 40,
      endAyah: 74,
      startMushafPage: 7,
      endMushafPage: 11,
      title: 'نداء بني إسرائيل وقصة البقرة',
      summary: 'تذكيرهم بنعم الله، قصة موسى معهم، وقصة ذبح البقرة',
    ),
    BaqarahSection(
      number: 3,
      startAyah: 75,
      endAyah: 107,
      startMushafPage: 11,
      endMushafPage: 17,
      title: 'عهد أهل الكتاب وآيات النسخ',
      summary: 'جدال أهل الكتاب، أخذ الميثاق، وبيان النسخ وملك الله',
    ),
    BaqarahSection(
      number: 4,
      startAyah: 108,
      endAyah: 141,
      startMushafPage: 17,
      endMushafPage: 21,
      title: 'قصة إبراهيم وبناء البيت',
      summary: 'إمامة إبراهيم ورفع القواعد مع إسماعيل — ختام الجزء ١',
    ),
    BaqarahSection(
      number: 5,
      startAyah: 142,
      endAyah: 176,
      startMushafPage: 22,
      endMushafPage: 26,
      title: 'تحويل القبلة ووسطية الأمة',
      summary: 'الاستقبال إلى الكعبة، الصبر، وآيات التوحيد — بداية الجزء ٢',
    ),
    BaqarahSection(
      number: 6,
      startAyah: 177,
      endAyah: 196,
      startMushafPage: 27,
      endMushafPage: 30,
      title: 'آية البر والصيام وبداية الحج',
      summary: 'حقيقة البر، القصاص، تشريع الصيام، وأحكام العمرة والحج',
    ),
    BaqarahSection(
      number: 7,
      startAyah: 197,
      endAyah: 223,
      startMushafPage: 31,
      endMushafPage: 35,
      title: 'أشهر الحج وآداب المسلم والأسرة',
      summary: 'مناسك الحج، الدعاء الجامع، وأول تشريعات الأسرة والزواج',
    ),
    BaqarahSection(
      number: 8,
      startAyah: 224,
      endAyah: 242,
      startMushafPage: 35,
      endMushafPage: 39,
      title: 'أحكام الأيمان والطلاق والعدة',
      summary: 'اليمين والطلاق والخلع والرضاعة والعدة بالمعروف',
    ),
    BaqarahSection(
      number: 9,
      startAyah: 243,
      endAyah: 260,
      startMushafPage: 39,
      endMushafPage: 44,
      title: 'قصة طالوت وآية الكرسي',
      summary: 'مواجهة جالوت، آية الكرسي، وقصص إحياء الموتى',
    ),
    BaqarahSection(
      number: 10,
      startAyah: 261,
      endAyah: 286,
      startMushafPage: 44,
      endMushafPage: 49,
      title: 'الإنفاق والربا وخواتيم البقرة',
      summary: 'فضل الصدقة، حرمة الربا، آية الدَّيْن، وخواتيم السورة',
    ),
  ];

  static String todayDateKey([DateTime? now]) {
    final d = now ?? DateTime.now();
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static Future<BaqarahDailyState> loadState({
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final todayKey = todayDateKey(now);
    final storedDate = p.getString(_activeDateKey);
    final totalCount = p.getInt(_totalCountKey) ?? 0;
    final lastCompletedDate = p.getString(_lastCompletedDateKey);

    Set<int> completed = (p.getStringList(_completedSectionsKey) ?? const [])
        .map(int.tryParse)
        .whereType<int>()
        .where((n) => n >= 1 && n <= sections.length)
        .toSet();
    Map<int, int> bookmarks = _decodeBookmarks(p.getString(_bookmarksKey));

    int? missedCount;
    if (storedDate != null && storedDate.isNotEmpty && storedDate != todayKey) {
      if (completed.isNotEmpty && completed.length < sections.length) {
        missedCount = completed.length;
        await p.setInt(_missedCountKey, missedCount);
        await p.setString(_missedForDateKey, todayKey);
      } else {
        await p.remove(_missedCountKey);
        await p.remove(_missedForDateKey);
      }
      completed = <int>{};
      bookmarks = <int, int>{};
      await p.setStringList(_completedSectionsKey, const <String>[]);
      await p.remove(_bookmarksKey);
      await p.setString(_activeDateKey, todayKey);
    } else {
      if (storedDate == null || storedDate.isEmpty) {
        await p.setString(_activeDateKey, todayKey);
      }
      final missedForDate = p.getString(_missedForDateKey);
      if (missedForDate == todayKey) {
        final rawMissed = p.getInt(_missedCountKey);
        if (rawMissed != null && rawMissed > 0 && rawMissed < sections.length) {
          missedCount = rawMissed;
        }
      } else if (missedForDate != null) {
        await p.remove(_missedCountKey);
        await p.remove(_missedForDateKey);
      }
    }

    return BaqarahDailyState(
      dateKey: todayKey,
      completedSections: completed,
      bookmarkedAyahs: bookmarks,
      totalCompletedCount: totalCount,
      lastCompletedDateKey: lastCompletedDate,
      missedYesterdayCount: missedCount,
    );
  }

  static Map<int, int> _decodeBookmarks(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return <int, int>{};
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return <int, int>{};
      final result = <int, int>{};
      decoded.forEach((key, value) {
        final secNum = int.tryParse(key.toString());
        final ayah = (value is num) ? value.toInt() : int.tryParse(value.toString());
        if (secNum == null ||
            ayah == null ||
            secNum < 1 ||
            secNum > sections.length) {
          return;
        }
        final section = sections[secNum - 1];
        if (ayah >= section.startAyah && ayah <= section.endAyah) {
          result[secNum] = ayah;
        }
      });
      return result;
    } catch (_) {
      return <int, int>{};
    }
  }

  static Future<void> _persistBookmarks(
    SharedPreferences prefs,
    Map<int, int> bookmarks,
  ) async {
    if (bookmarks.isEmpty) {
      await prefs.remove(_bookmarksKey);
      return;
    }
    final serialized = <String, int>{};
    bookmarks.forEach((k, v) => serialized[k.toString()] = v);
    await prefs.setString(_bookmarksKey, jsonEncode(serialized));
  }

  static Future<BaqarahDailyState> setSectionBookmark(
    int sectionNumber,
    int? ayahNumber, {
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final current = await loadState(prefs: p, now: now);
    final clampedSec = sectionNumber.clamp(1, sections.length);
    final section = sections[clampedSec - 1];
    final nextBookmarks = Map<int, int>.from(current.bookmarkedAyahs);

    if (ayahNumber == null) {
      nextBookmarks.remove(clampedSec);
    } else {
      nextBookmarks[clampedSec] =
          ayahNumber.clamp(section.startAyah, section.endAyah);
    }

    await _persistBookmarks(p, nextBookmarks);

    return BaqarahDailyState(
      dateKey: current.dateKey,
      completedSections: current.completedSections,
      bookmarkedAyahs: nextBookmarks,
      totalCompletedCount: current.totalCompletedCount,
      lastCompletedDateKey: current.lastCompletedDateKey,
      missedYesterdayCount: current.missedYesterdayCount,
    );
  }

  static Future<({BaqarahDailyState state, bool justCompletedKhatmah})>
      setSectionCompleted(
    int sectionNumber,
    bool isCompleted, {
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final current = await loadState(prefs: p, now: now);
    final clampedSec = sectionNumber.clamp(1, sections.length);
    final nextSet = Set<int>.from(current.completedSections);
    final nextBookmarks = Map<int, int>.from(current.bookmarkedAyahs);
    if (isCompleted) {
      nextSet.add(clampedSec);
      nextBookmarks.remove(clampedSec);
    } else {
      nextSet.remove(clampedSec);
    }

    final sortedStrings = (nextSet.toList()..sort())
        .map((n) => n.toString())
        .toList(growable: false);
    await p.setStringList(_completedSectionsKey, sortedStrings);
    await _persistBookmarks(p, nextBookmarks);
    await p.setString(_activeDateKey, current.dateKey);

    var totalCount = current.totalCompletedCount;
    var lastCompleted = current.lastCompletedDateKey;
    var justCompleted = false;

    if (nextSet.length >= sections.length &&
        lastCompleted != current.dateKey) {
      totalCount += 1;
      lastCompleted = current.dateKey;
      justCompleted = true;
      await p.setInt(_totalCountKey, totalCount);
      await p.setString(_lastCompletedDateKey, current.dateKey);
      await p.remove(_missedCountKey);
      await p.remove(_missedForDateKey);
    }

    return (
      state: BaqarahDailyState(
        dateKey: current.dateKey,
        completedSections: nextSet,
        bookmarkedAyahs: nextBookmarks,
        totalCompletedCount: totalCount,
        lastCompletedDateKey: lastCompleted,
        missedYesterdayCount:
            justCompleted ? null : current.missedYesterdayCount,
      ),
      justCompletedKhatmah: justCompleted,
    );
  }

  static Future<void> resetTodayAttempt({
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final todayKey = todayDateKey(now);
    await p.setString(_activeDateKey, todayKey);
    await p.setStringList(_completedSectionsKey, const <String>[]);
    await p.remove(_bookmarksKey);
    await p.remove(_missedCountKey);
    await p.remove(_missedForDateKey);
  }

  static Future<double> loadReaderFontSize() async {
    try {
      final p = await SharedPreferences.getInstance();
      final saved = p.getDouble(_readerFontSizeKey);
      if (saved != null && saved >= 17 && saved <= 32) return saved;
    } catch (_) {}
    return 22.0;
  }

  static Future<void> saveReaderFontSize(double fontSize) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setDouble(_readerFontSizeKey, fontSize.clamp(17.0, 32.0));
    } catch (_) {}
  }

  static Future<String?> loadBaqarahBasmalaGlyph() async {
    try {
      final page2 = await QcfMushafRepository.loadPage(2, onlySurahNumber: 2);
      for (final line in page2.lines) {
        if (line.type == 'basmala' &&
            line.qpcV1 != null &&
            line.qpcV1!.isNotEmpty) {
          return line.qpcV1;
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<List<BaqarahVerseItem>> loadSectionVerses(
    BaqarahSection section,
  ) async {
    try {
      final pageNumbers = List<int>.generate(
        section.endMushafPage - section.startMushafPage + 1,
        (i) => section.startMushafPage + i,
      );
      final pages = await Future.wait(
        pageNumbers.map(
          (p) => QcfMushafRepository.loadPage(p, onlySurahNumber: 2),
        ),
      );

      final tokensByAyah = <int, List<BaqarahQcfToken>>{};
      final wordsByAyah = <int, List<String>>{};

      for (final pageData in pages) {
        for (final line in pageData.lines) {
          if (line.type != 'text') continue;
          for (final word in line.words) {
            if (word.surahNumber != 2) continue;
            final ayah = word.ayahNumber;
            if (ayah < section.startAyah || ayah > section.endAyah) continue;

            tokensByAyah.putIfAbsent(ayah, () => <BaqarahQcfToken>[]).add(
                  BaqarahQcfToken(
                    fontFamily: pageData.fontFamily,
                    glyph: word.glyph,
                    isPureAyahOrnament: word.isPureAyahOrnament,
                    hasTrailingAyahOrnament: word.hasTrailingAyahOrnament,
                    isDivineReference: word.isDivineReference,
                  ),
                );

            final rawWord = word.arabicWord.trim();
            if (rawWord.isNotEmpty) {
              wordsByAyah.putIfAbsent(ayah, () => <String>[]).add(rawWord);
            }
          }
        }
      }

      if (tokensByAyah.length == section.ayahCount) {
        return List<BaqarahVerseItem>.generate(section.ayahCount, (i) {
          final ayahNum = section.startAyah + i;
          return BaqarahVerseItem(
            number: ayahNum,
            text: (wordsByAyah[ayahNum] ?? const <String>[]).join(' '),
            qcfTokens: tokensByAyah[ayahNum] ?? const <BaqarahQcfToken>[],
          );
        }, growable: false);
      }
    } catch (_) {}

    final surahs = await QuranRepository.loadQuran();
    Map<String, dynamic>? baqarah;
    for (final s in surahs) {
      if (s is Map && s['id'] == 2) {
        baqarah = Map<String, dynamic>.from(s);
        break;
      }
    }
    if (baqarah == null || baqarah['verses'] is! List) {
      return const <BaqarahVerseItem>[];
    }

    final verses = baqarah['verses'] as List;
    final items = <BaqarahVerseItem>[];
    for (final raw in verses) {
      if (raw is! Map) continue;
      final id = (raw['id'] as num?)?.toInt();
      if (id == null || id < section.startAyah || id > section.endAyah) {
        continue;
      }
      var text = (raw['text']?.toString() ?? '').trim();
      if (id == 1) {
        text = text.replaceFirst(_bismillahPattern, '').trim();
      }
      items.add(BaqarahVerseItem(number: id, text: text));
    }
    return items;
  }
}
