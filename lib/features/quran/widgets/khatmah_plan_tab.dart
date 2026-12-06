import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:intl/intl.dart' as intl;

import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/services/khatmah_planner_service.dart';

class KhatmahPlanTab extends StatelessWidget {
  final bool isDark;
  final Color emerald;
  final Color emeraldDark;
  final Color gold;
  final KhatmahPlan? plan;
  final int currentPage;
  final String todayBoundaryLabel;
  final Set<String> todayPrayerChecks;
  final KhatmahReminderSettings reminderSettings;
  final VoidCallback onOpenPlanner;
  final VoidCallback onOpenRebalance;
  final void Function(String prayerKey, bool nextValue, List<KhatmahPrayerSlice> slices)
      onTogglePrayerSlice;
  final void Function(int targetPage) onOpenTodayWird;
  final ValueChanged<bool> onToggleReminder;
  final VoidCallback onPickReminderTime;
  final Future<void> Function(int days) onQuickStartPlan;
  final VoidCallback onJumpToManualTab;
  final VoidCallback onOpenArchive;
  final VoidCallback onOpenDua;

  const KhatmahPlanTab({
    super.key,
    required this.isDark,
    required this.emerald,
    required this.emeraldDark,
    required this.gold,
    required this.plan,
    required this.currentPage,
    required this.todayBoundaryLabel,
    required this.todayPrayerChecks,
    required this.reminderSettings,
    required this.onOpenPlanner,
    required this.onOpenRebalance,
    required this.onTogglePrayerSlice,
    required this.onOpenTodayWird,
    required this.onToggleReminder,
    required this.onPickReminderTime,
    required this.onQuickStartPlan,
    required this.onJumpToManualTab,
    required this.onOpenArchive,
    required this.onOpenDua,
  });

  static const Map<String, IconData> _prayerIcons = <String, IconData>{
    'fajr': Icons.wb_twilight_rounded,
    'dhuhr': Icons.wb_sunny_rounded,
    'asr': Icons.light_mode_rounded,
    'maghrib': Icons.nights_stay_rounded,
    'isha': Icons.bedtime_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final activePlan = plan;
    final todayRange = activePlan?.getTodayRange();
    final slices =
        activePlan?.getPrayerSlices() ?? const <KhatmahPrayerSlice>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activePlan != null && todayRange != null) ...[
          _buildPlanSummaryCard(activePlan),
          const SizedBox(height: 14),
          _buildTodayWirdCard(activePlan, todayRange),
          if (!todayRange.isCompleted && slices.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildPrayerChecklistCard(slices),
          ],
        ] else
          _buildEmptyPlanCard(),
        const SizedBox(height: 14),
        _buildReminderCard(),
        if (activePlan == null) ...[
          const SizedBox(height: 14),
          _buildQuickToolsAndGuideCard(),
        ],
      ],
    );
  }

  Widget _buildEmptyPlanCard() {
    const presets = <({int days, String title, String badge})>[
      (days: 7, title: 'مكثفة • ٧ أيام', badge: 'أسبوع'),
      (days: 15, title: 'متوسطة • ١٥ يوماً', badge: 'نصف شهر'),
      (days: 30, title: 'شهرية • ٣٠ يوماً', badge: 'موصى به'),
      (days: 60, title: 'مريحة • ٦٠ يوماً', badge: 'هادئة'),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: gold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.event_note_rounded, color: gold, size: 22),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'خطة الختمة الذكية',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'ابدأ فوراً بإحدى الباقات الجاهزة أو خصّص مدتك بنفسك',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: presets.map((p) {
                  final daily = (604 / p.days).ceil();
                  final dailyAr =
                      QuranTextFormatter.toArabicDigits(daily.toString());
                  final isRecommended = p.days == 30;

                  return SizedBox(
                    width: itemWidth,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onQuickStartPlan(p.days);
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: isRecommended
                              ? emerald.withValues(alpha: isDark ? 0.2 : 0.08)
                              : (isDark
                                  ? const Color(0xFF1E2B3C)
                                  : const Color(0xFFF8FAFC)),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isRecommended
                                ? emerald.withValues(alpha: 0.55)
                                : (isDark
                                    ? Colors.white10
                                    : Colors.grey.shade200),
                            width: isRecommended ? 1.4 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    p.badge,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: isRecommended
                                          ? (isDark
                                              ? Colors.amberAccent
                                              : const Color(0xFF92400E))
                                          : (isDark
                                              ? Colors.white60
                                              : Colors.grey.shade600),
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 11,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.grey.shade400,
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              p.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: isRecommended
                                    ? (isDark ? Colors.tealAccent : emeraldDark)
                                    : null,
                              ),
                            ),
                            Text(
                              '$dailyAr صفحة / يومياً',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.tealAccent : emerald,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: onOpenPlanner,
            icon: const Icon(Icons.tune_rounded, size: 19),
            label: const Text(
              'تخصيص خطة عبر المنظم الذكي',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: emerald,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickToolsAndGuideCard() {
    const steps = <({String numAr, String title, String desc})>[
      (
        numAr: '١',
        title: 'اضبط خطتك أو صفحتك',
        desc: 'اختر مدة الختمة أو احفظ الصفحة التي وصلت إليها يدوياً',
      ),
      (
        numAr: '٢',
        title: 'اقرأ واحفظ بوضع الختمة',
        desc: 'التصفح منفصل عن القرآن الرئيسي ولا يتغير موقفك إلا بالحفظ',
      ),
      (
        numAr: '٣',
        title: 'تنبيه فوري لهدف اليوم',
        desc: 'عند بلوغ صفحة نهاية ورد اليوم يظهر لك خيار الحفظ والإتمام',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.auto_stories_rounded, size: 18, color: gold),
              const SizedBox(width: 8),
              const Text(
                'كيف تعمل متابعة الختمة؟',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < steps.length; i++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: emerald.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      steps[i].numAr,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.tealAccent : emerald,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        steps[i].title,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        steps[i].desc,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: isDark ? Colors.white60 : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (i < steps.length - 1) const SizedBox(height: 9),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildShortcutPill(
                  icon: Icons.edit_location_alt_rounded,
                  label: 'تحديد ص يدوياً',
                  onTap: onJumpToManualTab,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildShortcutPill(
                  icon: Icons.emoji_events_rounded,
                  label: 'سجل الختمات',
                  onTap: onOpenArchive,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildShortcutPill(
                  icon: Icons.favorite_rounded,
                  label: 'دعاء الختم',
                  onTap: onOpenDua,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildShortcutPill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E2B3C) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.white10 : emerald.withValues(alpha: 0.16),
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 17, color: isDark ? Colors.tealAccent : emerald),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlanSummaryCard(KhatmahPlan activePlan) {
    final elapsedDay =
        (activePlan.elapsedDays() + 1).clamp(1, activePlan.targetDays);
    final expectedEnd = activePlan.expectedEndDate();
    final expectedHijri = HijriCalendar.fromDate(expectedEnd);
    final expectedGreg = intl.DateFormat('d MMMM', 'ar').format(expectedEnd);

    return Container(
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
                child: Icon(Icons.event_note_rounded, color: gold, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'خطة الختمة الذكية',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'خطة ${QuranTextFormatter.toArabicDigits(activePlan.targetDays.toString())} يوماً • اليوم ${QuranTextFormatter.toArabicDigits(elapsedDay.toString())}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: onOpenPlanner,
                icon: Icon(Icons.edit_rounded, size: 16, color: emerald),
                label: Text(
                  'تعديل',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: isDark ? Colors.tealAccent : emerald,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: gold.withValues(alpha: isDark ? 0.12 : 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.event_available_rounded, size: 17, color: gold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'الختم المتوقع: $expectedGreg (${QuranTextFormatter.toArabicDigits(expectedHijri.hDay.toString())} ${expectedHijri.getLongMonthName()})',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: isDark
                          ? Colors.amber.shade200
                          : const Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMetricBox(
                  icon: Icons.auto_stories_rounded,
                  label: 'الورد اليومي',
                  value:
                      '${QuranTextFormatter.toArabicDigits(activePlan.pagesPerDay.toString())} صفحة',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricBox(
                  icon: Icons.mosque_rounded,
                  label: 'بعد كل صلاة',
                  value:
                      '${QuranTextFormatter.toArabicDigits(activePlan.pagesPerPrayer.toString())} صفحات',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTodayWirdCard(
    KhatmahPlan activePlan,
    ({int firstPage, int lastPage, bool isCompleted}) todayRange,
  ) {
    final shouldShowRebalance =
        (todayRange.isCompleted && currentPage < 604) ||
            (!todayRange.isCompleted &&
                (currentPage < todayRange.firstPage ||
                    currentPage > todayRange.lastPage + 5));

    final targetPage =
        currentPage >= todayRange.firstPage && currentPage <= todayRange.lastPage
            ? currentPage
            : todayRange.firstPage;

    final int totalToday =
        (todayRange.lastPage - todayRange.firstPage + 1).clamp(1, 604);
    final double todayRatio = todayRange.isCompleted
        ? 1.0
        : currentPage < todayRange.firstPage
            ? 0.0
            : ((currentPage - todayRange.firstPage + 1) / totalToday)
                .clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: emerald.withValues(alpha: isDark ? 0.35 : 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.today_rounded, size: 19, color: emerald),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  todayRange.isCompleted
                      ? 'اكتملت مدة خطة الختمة'
                      : 'ورد اليوم: من صفحة ${QuranTextFormatter.toArabicDigits(todayRange.firstPage.toString())} إلى ${QuranTextFormatter.toArabicDigits(todayRange.lastPage.toString())}',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.tealAccent : emeraldDark,
                  ),
                ),
              ),
            ],
          ),
          if (!todayRange.isCompleted && todayBoundaryLabel.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              todayBoundaryLabel,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: isDark ? Colors.white70 : Colors.grey.shade700,
              ),
            ),
          ],
          if (!todayRange.isCompleted) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: todayRatio,
                minHeight: 6,
                backgroundColor: isDark
                    ? Colors.white12
                    : emerald.withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation<Color>(emerald),
              ),
            ),
            const SizedBox(height: 8),
            _buildTodayStatusRow(
              firstPage: todayRange.firstPage,
              lastPage: todayRange.lastPage,
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => onOpenTodayWird(targetPage),
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              label: Text(
                'افتح ورد اليوم (ص ${QuranTextFormatter.toArabicDigits(targetPage.toString())})',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13.5,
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
          ],
          if (shouldShowRebalance) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onOpenRebalance,
              icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
              label: const Text(
                'إعادة توزيع المتبقي بذكاء',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: isDark ? Colors.amberAccent : gold,
                side: BorderSide(color: gold.withValues(alpha: 0.65)),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPrayerChecklistCard(List<KhatmahPrayerSlice> slices) {
    final completedCount =
        slices.where((s) => todayPrayerChecks.contains(s.key)).length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.mosque_rounded, size: 19, color: emerald),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'توزيع الورد بعد الصلوات الخمس',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: emerald.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${QuranTextFormatter.toArabicDigits(completedCount.toString())} / ${QuranTextFormatter.toArabicDigits(slices.length.toString())}',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.tealAccent : emerald,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < slices.length; i++) ...[
            _buildPrayerSliceRow(slices[i], slices),
            if (i < slices.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildPrayerSliceRow(
    KhatmahPrayerSlice slice,
    List<KhatmahPrayerSlice> allSlices,
  ) {
    final checked = todayPrayerChecks.contains(slice.key);
    final pStart = QuranTextFormatter.toArabicDigits(slice.startPage.toString());
    final pEnd = QuranTextFormatter.toArabicDigits(slice.endPage.toString());
    final rangeLabel =
        slice.startPage == slice.endPage ? 'صفحة $pStart' : 'من ص $pStart إلى $pEnd';

    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTogglePrayerSlice(slice.key, !checked, allSlices);
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: checked
              ? emerald.withValues(alpha: isDark ? 0.22 : 0.1)
              : (isDark ? const Color(0xFF1E2B3C) : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: checked
                ? emerald.withValues(alpha: 0.65)
                : (isDark ? Colors.white10 : Colors.grey.shade200),
          ),
        ),
        child: Row(
          children: [
            Icon(
              _prayerIcons[slice.key] ?? Icons.mosque_rounded,
              size: 19,
              color: checked
                  ? (isDark ? Colors.tealAccent : emerald)
                  : (isDark ? Colors.white60 : Colors.grey.shade600),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'صلاة ${slice.label}',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: checked
                      ? (isDark ? Colors.white : emeraldDark)
                      : null,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? Colors.black26 : Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                rangeLabel,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.grey.shade700,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              checked
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 22,
              color: checked
                  ? (isDark ? Colors.tealAccent : emerald)
                  : (isDark ? Colors.white30 : Colors.grey.shade400),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReminderCard() {
    final reminderTimeText = intl.DateFormat('h:mm a', 'ar').format(
      DateTime(2026, 1, 1, reminderSettings.hour, reminderSettings.minute),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: emerald.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.notifications_active_outlined,
              size: 20,
              color: emerald,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تذكير الورد اليومي',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                InkWell(
                  onTap: onPickReminderTime,
                  child: Text(
                    reminderSettings.enabled
                        ? 'يومياً الساعة $reminderTimeText (اضغط للتعديل)'
                        : 'معطّل • اضغط لتحديد موعد التذكير',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      color: isDark ? Colors.tealAccent : emerald,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: reminderSettings.enabled,
            activeTrackColor: emerald,
            onChanged: onToggleReminder,
          ),
        ],
      ),
    );
  }

  Widget _buildTodayStatusRow({
    required int firstPage,
    required int lastPage,
  }) {
    final String msg;
    final Color color;
    final IconData icon;

    if (currentPage >= lastPage) {
      msg = 'ما شاء الله! وصلت لهدف ورد اليوم وأتممته';
      color = isDark ? Colors.greenAccent : Colors.green.shade700;
      icon = Icons.check_circle_rounded;
    } else if (currentPage >= firstPage) {
      final left = lastPage - currentPage + 1;
      msg =
          'أنت في المسار الصحيح • متبقي ${QuranTextFormatter.toArabicDigits(left.toString())} صفحات لإتمام ورد اليوم';
      color = isDark ? Colors.amberAccent : const Color(0xFFB45309);
      icon = Icons.trending_up_rounded;
    } else {
      final behind = firstPage - currentPage;
      msg =
          'متأخر بـ ${QuranTextFormatter.toArabicDigits(behind.toString())} صفحة عن بداية ورد اليوم';
      color = isDark ? Colors.orangeAccent : Colors.deepOrange.shade700;
      icon = Icons.schedule_rounded;
    }

    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            msg,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricBox({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2B3C) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: emerald),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10.5,
                    color: isDark ? Colors.white54 : Colors.grey.shade600,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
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
