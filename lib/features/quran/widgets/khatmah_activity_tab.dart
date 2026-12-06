import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;

import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/services/khatmah_planner_service.dart';

class KhatmahActivityTab extends StatelessWidget {
  final bool isDark;
  final Color emerald;
  final Color gold;
  final KhatmahDailyLog dailyLog;
  final List<KhatmahCompletionRecord> completedKhatmahs;
  final VoidCallback onOpenArchive;
  final VoidCallback onOpenDua;

  const KhatmahActivityTab({
    super.key,
    required this.isDark,
    required this.emerald,
    required this.gold,
    required this.dailyLog,
    required this.completedKhatmahs,
    required this.onOpenArchive,
    required this.onOpenDua,
  });

  @override
  Widget build(BuildContext context) {
    final days = dailyLog.last7Days();
    final maxPages = max(
      1,
      days.fold<int>(0, (prev, d) => max(prev, d.pages)),
    );
    final weeklyTotal = days.fold<int>(0, (prev, d) => prev + d.pages);
    final streakAr =
        QuranTextFormatter.toArabicDigits(dailyLog.currentStreak.toString());
    final todayPagesAr =
        QuranTextFormatter.toArabicDigits(dailyLog.todayPages.toString());
    final weeklyAr = QuranTextFormatter.toArabicDigits(weeklyTotal.toString());
    final totalKhatmahsAr =
        QuranTextFormatter.toArabicDigits(completedKhatmahs.length.toString());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_fire_department_rounded,
                      color: Colors.orange,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'الاستمرارية ونشاط الأسبوع',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'مجموع الأسبوع: $weeklyAr صفحة • اليوم: $todayPagesAr صفحة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            color:
                                isDark ? Colors.white60 : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '$streakAr يوم',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? Colors.orange.shade200
                            : Colors.deepOrange.shade700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: days.asMap().entries.map((entry) {
                  final isToday = entry.key == days.length - 1;
                  final d = entry.value;
                  final ratio = (d.pages / maxPages).clamp(0.0, 1.0);
                  final barHeight =
                      d.pages == 0 ? 8.0 : (14.0 + ratio * 46.0);
                  return Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (d.pages > 0)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              QuranTextFormatter.toArabicDigits(
                                d.pages.toString(),
                              ),
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10.5,
                                height: 1.15,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.amberAccent : emerald,
                              ),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Container(
                          width: 16,
                          height: barHeight,
                          decoration: BoxDecoration(
                            color: d.pages > 0
                                ? (isToday ? gold : emerald)
                                : (isDark
                                    ? Colors.white12
                                    : Colors.grey.shade200),
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            d.weekdayLabel,
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10.5,
                              height: 1.2,
                              fontWeight:
                                  isToday ? FontWeight.bold : FontWeight.normal,
                              color: isToday
                                  ? (isDark ? Colors.amberAccent : emerald)
                                  : (isDark
                                      ? Colors.white60
                                      : Colors.grey.shade600),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: gold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child:
                        Icon(Icons.emoji_events_rounded, color: gold, size: 21),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'سجل الختمات ودعاء الختم',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'إجمالي الختمات المكتملة: $totalKhatmahsAr',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            color:
                                isDark ? Colors.white60 : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (completedKhatmahs.isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildLatestRecordBanner(completedKhatmahs.first),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onOpenArchive,
                      icon: const Icon(Icons.history_edu_rounded, size: 18),
                      label: const Text(
                        'سجل الختمات',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isDark ? Colors.tealAccent : emerald,
                        side: BorderSide(color: emerald.withValues(alpha: 0.45)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onOpenDua,
                      icon: const Icon(Icons.menu_book_rounded, size: 18),
                      label: const Text(
                        'دعاء الختم',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: emerald,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLatestRecordBanner(KhatmahCompletionRecord rec) {
    final date = DateTime.fromMillisecondsSinceEpoch(rec.completedDateMillis);
    final formattedDate = intl.DateFormat('d MMMM y', 'ar').format(date);
    final numAr = QuranTextFormatter.toArabicDigits(rec.index.toString());
    final daysAr = QuranTextFormatter.toArabicDigits(rec.totalDays.toString());

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2B3C) : const Color(0xFFFDF8EC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: gold.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_rounded, color: gold, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'آخر ختمة: رقم $numAr • في $formattedDate ($daysAr يوماً)',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.amber.shade200 : const Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: isDark ? const Color(0xFF172231) : Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : emerald.withValues(alpha: 0.14),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.04),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }
}
