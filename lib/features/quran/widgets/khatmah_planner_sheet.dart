import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:intl/intl.dart' as intl;

import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/services/khatmah_planner_service.dart';

Future<void> showKhatmahPlannerSheet(
  BuildContext context, {
  required Color emerald,
  required Color emeraldDark,
  required Color gold,
  required KhatmahPlan? existingPlan,
  required int currentSavedPage,
  required Future<void> Function(int targetDays, int startPage) onSavePlan,
  required Future<void> Function() onClearPlan,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => KhatmahPlannerSheet(
      emerald: emerald,
      emeraldDark: emeraldDark,
      gold: gold,
      existingPlan: existingPlan,
      currentSavedPage: currentSavedPage,
      onSavePlan: onSavePlan,
      onClearPlan: onClearPlan,
    ),
  );
}

class KhatmahPlannerSheet extends StatefulWidget {
  final Color emerald;
  final Color emeraldDark;
  final Color gold;
  final KhatmahPlan? existingPlan;
  final int currentSavedPage;
  final Future<void> Function(int targetDays, int startPage) onSavePlan;
  final Future<void> Function() onClearPlan;

  const KhatmahPlannerSheet({
    super.key,
    required this.emerald,
    required this.emeraldDark,
    required this.gold,
    required this.existingPlan,
    required this.currentSavedPage,
    required this.onSavePlan,
    required this.onClearPlan,
  });

  @override
  State<KhatmahPlannerSheet> createState() => _KhatmahPlannerSheetState();
}

class _KhatmahPlannerSheetState extends State<KhatmahPlannerSheet> {
  static const List<({int days, String title, String badge})> _presets = [
    (days: 7, title: 'ختمة أسبوعية', badge: 'مكثفة'),
    (days: 15, title: 'ختمة نصف شهرية', badge: 'متوسطة'),
    (days: 30, title: 'ختمة شهرية', badge: 'موصى به'),
    (days: 60, title: 'ختمة هادئة', badge: 'مريحة'),
  ];

  late double _targetDays;
  bool _startFromCurrentPage = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _targetDays = (widget.existingPlan?.targetDays ?? 30).clamp(5, 60).toDouble();
    _startFromCurrentPage = (widget.existingPlan?.startPage ?? 1) > 1 &&
        widget.currentSavedPage > 1;
  }

  Future<void> _handleSave(int days, int startPage) async {
    if (_isSubmitting) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSubmitting = true);
    try {
      await widget.onSavePlan(days, startPage);
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleClear() async {
    if (_isSubmitting) return;
    HapticFeedback.selectionClick();
    setState(() => _isSubmitting = true);
    try {
      await widget.onClearPlan();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final daysInt = _targetDays.toInt().clamp(5, 60);
    final startPage =
        _startFromCurrentPage ? widget.currentSavedPage.clamp(1, 604) : 1;
    final remainingPages = (605 - startPage).clamp(1, 604);
    final dailyPages = (remainingPages / daysInt).ceil();
    final pagesPerPrayer = (dailyPages / 5).ceil();

    final now = DateTime.now();
    final expectedEnd =
        DateTime(now.year, now.month, now.day).add(Duration(days: daysInt - 1));
    final expectedHijri = HijriCalendar.fromDate(expectedEnd);
    final expectedGreg = intl.DateFormat('d MMMM y', 'ar').format(expectedEnd);
    final expectedHijriText =
        '${QuranTextFormatter.toArabicDigits(expectedHijri.hDay.toString())} ${expectedHijri.getLongMonthName()} ${QuranTextFormatter.toArabicDigits(expectedHijri.hYear.toString())} هـ';

    final sheetBg = isDark ? const Color(0xFF0E1726) : const Color(0xFFF6FAF8);
    final cardBg = isDark ? const Color(0xFF162233) : Colors.white;
    final maxSheetHeight = MediaQuery.of(context).size.height * 0.90;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(
              color: widget.gold.withValues(alpha: isDark ? 0.55 : 0.45),
              width: 1.5,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(context, isDark),
            Flexible(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSectionLabel(
                      isDark: isDark,
                      icon: Icons.auto_awesome_rounded,
                      title: 'اختر باقة الختمة المناسبة',
                    ),
                    const SizedBox(height: 10),
                    _buildPresetGrid(
                      isDark: isDark,
                      cardBg: cardBg,
                      selectedDays: daysInt,
                      remainingPages: remainingPages,
                    ),
                    const SizedBox(height: 14),
                    _buildCustomSliderCard(
                      isDark: isDark,
                      cardBg: cardBg,
                      daysInt: daysInt,
                      expectedGreg: expectedGreg,
                      expectedHijriText: expectedHijriText,
                    ),
                    if (widget.currentSavedPage > 1) ...[
                      const SizedBox(height: 12),
                      _buildStartPointCard(isDark: isDark, cardBg: cardBg),
                    ],
                    const SizedBox(height: 14),
                    _buildLiveDistributionCard(
                      isDark: isDark,
                      cardBg: cardBg,
                      dailyPages: dailyPages,
                      pagesPerPrayer: pagesPerPrayer,
                      remainingPages: remainingPages,
                    ),
                  ],
                ),
              ),
            ),
            _buildBottomFooter(
              context: context,
              isDark: isDark,
              daysInt: daysInt,
              startPage: startPage,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0E2926), Color(0xFF132234)]
              : [widget.emerald, widget.emeraldDark],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(27)),
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 4.5,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: widget.gold.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: widget.gold.withValues(alpha: 0.65),
                  ),
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  color: Colors.amberAccent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'المنظم الذكي للختمة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'اضبط المدة وسنوزع وردك اليومي على الصلوات الخمس تلقائياً',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.84),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
                tooltip: 'إغلاق',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel({
    required bool isDark,
    required IconData icon,
    required String title,
  }) {
    return Row(
      children: [
        Icon(icon, size: 17, color: widget.gold),
        const SizedBox(width: 7),
        Text(
          title,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13.5,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  Widget _buildPresetGrid({
    required bool isDark,
    required Color cardBg,
    required int selectedDays,
    required int remainingPages,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: _presets.map((preset) {
            final isSelected = selectedDays == preset.days;
            final pace = (remainingPages / preset.days).ceil();
            final daysAr =
                QuranTextFormatter.toArabicDigits(preset.days.toString());
            final paceAr = QuranTextFormatter.toArabicDigits(pace.toString());

            return SizedBox(
              width: itemWidth,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _targetDays = preset.days.toDouble());
                },
                borderRadius: BorderRadius.circular(18),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? widget.emerald.withValues(alpha: isDark ? 0.24 : 0.1)
                        : cardBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isSelected
                          ? widget.emerald
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : widget.emerald.withValues(alpha: 0.16)),
                      width: isSelected ? 1.8 : 1,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: widget.emerald.withValues(alpha: 0.14),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$daysAr يوماً',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: isSelected
                                    ? (isDark
                                        ? Colors.tealAccent
                                        : widget.emeraldDark)
                                    : null,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: preset.days == 30
                                  ? widget.gold.withValues(alpha: 0.22)
                                  : widget.emerald.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              preset.badge,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: preset.days == 30
                                    ? (isDark
                                        ? Colors.amberAccent
                                        : const Color(0xFF92400E))
                                    : (isDark
                                        ? Colors.tealAccent
                                        : widget.emerald),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        preset.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          color: isDark ? Colors.white70 : Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$paceAr صفحة / يومياً',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.amberAccent : widget.emerald,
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
    );
  }

  Widget _buildCustomSliderCard({
    required bool isDark,
    required Color cardBg,
    required int daysInt,
    required String expectedGreg,
    required String expectedHijriText,
  }) {
    final daysAr = QuranTextFormatter.toArabicDigits(daysInt.toString());
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(isDark: isDark, cardBg: cardBg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'تخصيص عدد الأيام بدقة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              _buildStepButton(
                icon: Icons.remove_rounded,
                isDark: isDark,
                onTap: daysInt > 5
                    ? () => setState(() => _targetDays = (daysInt - 1).toDouble())
                    : null,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  '$daysAr يوماً',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.tealAccent : widget.emerald,
                  ),
                ),
              ),
              _buildStepButton(
                icon: Icons.add_rounded,
                isDark: isDark,
                onTap: daysInt < 60
                    ? () => setState(() => _targetDays = (daysInt + 1).toDouble())
                    : null,
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: widget.emerald,
              inactiveTrackColor: widget.emerald.withValues(alpha: 0.18),
              thumbColor: widget.gold,
              overlayColor: widget.gold.withValues(alpha: 0.16),
              trackHeight: 5,
            ),
            child: Slider(
              value: _targetDays,
              min: 5,
              max: 60,
              divisions: 55,
              onChanged: (val) => setState(() => _targetDays = val),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: widget.gold.withValues(alpha: isDark ? 0.12 : 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: widget.gold.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.event_available_rounded,
                    size: 18, color: widget.gold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'الختم المتوقع: $expectedGreg • $expectedHijriText',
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
        ],
      ),
    );
  }

  Widget _buildStepButton({
    required IconData icon,
    required bool isDark,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: onTap == null
              ? (isDark ? Colors.white10 : Colors.grey.shade200)
              : widget.emerald.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          icon,
          size: 18,
          color: onTap == null
              ? (isDark ? Colors.white24 : Colors.grey.shade400)
              : (isDark ? Colors.tealAccent : widget.emerald),
        ),
      ),
    );
  }

  Widget _buildStartPointCard({
    required bool isDark,
    required Color cardBg,
  }) {
    final savedAr =
        QuranTextFormatter.toArabicDigits(widget.currentSavedPage.toString());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: _cardDecoration(isDark: isDark, cardBg: cardBg),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        activeTrackColor: widget.emerald,
        secondary: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: widget.emerald.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(Icons.bookmark_rounded, size: 19, color: widget.emerald),
        ),
        title: Text(
          'البدء من موقفي المحفوظ (ص $savedAr)',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          _startFromCurrentPage
              ? 'سيتم حساب الخطة على الصفحات المتبقية من ص $savedAr'
              : 'سيتم بدء خطة جديدة كاملة من الصفحة ١',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            color: isDark ? Colors.white60 : Colors.grey.shade600,
          ),
        ),
        value: _startFromCurrentPage,
        onChanged: (val) => setState(() => _startFromCurrentPage = val),
        ),
      ),
    );
  }

  Widget _buildLiveDistributionCard({
    required bool isDark,
    required Color cardBg,
    required int dailyPages,
    required int pagesPerPrayer,
    required int remainingPages,
  }) {
    final dailyAr = QuranTextFormatter.toArabicDigits(dailyPages.toString());
    final prayerAr =
        QuranTextFormatter.toArabicDigits(pagesPerPrayer.toString());
    final remAr = QuranTextFormatter.toArabicDigits(remainingPages.toString());

    const prayers = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
    final baseCount = dailyPages ~/ prayers.length;
    final remainder = dailyPages % prayers.length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF132636), Color(0xFF162B2B)]
              : const [Color(0xFFECFDF5), Color(0xFFF0FDF4)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: widget.emerald.withValues(alpha: isDark ? 0.45 : 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, size: 18, color: widget.emerald),
              const SizedBox(width: 7),
              const Text(
                'معاينة خطتك اليومية وتوزيع الصلوات',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildSummaryTile(
                  isDark: isDark,
                  cardBg: cardBg,
                  label: 'الورد اليومي',
                  value: '$dailyAr صفحة',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSummaryTile(
                  isDark: isDark,
                  cardBg: cardBg,
                  label: 'بعد كل صلاة',
                  value: 'نحو $prayerAr ص',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSummaryTile(
                  isDark: isDark,
                  cardBg: cardBg,
                  label: 'إجمالي الخطة',
                  value: '$remAr ص',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: List.generate(prayers.length, (i) {
              final count = baseCount + (i < remainder ? 1 : 0);
              final countAr =
                  QuranTextFormatter.toArabicDigits(count.toString());
              return Expanded(
                child: Container(
                  margin: EdgeInsetsDirectional.only(
                    end: i < prayers.length - 1 ? 5 : 0,
                  ),
                  padding:
                      const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                  decoration: BoxDecoration(
                    color: cardBg.withValues(alpha: isDark ? 0.72 : 0.9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Text(
                        prayers[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10,
                          color: isDark ? Colors.white60 : Colors.grey.shade600,
                        ),
                      ),
                      Text(
                        '$countAr ص',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.tealAccent : widget.emerald,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryTile({
    required bool isDark,
    required Color cardBg,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 10,
              color: isDark ? Colors.white60 : Colors.grey.shade600,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomFooter({
    required BuildContext context,
    required bool isDark,
    required int daysInt,
    required int startPage,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0B131E) : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : widget.emerald.withValues(alpha: 0.14),
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed:
                  _isSubmitting ? null : () => _handleSave(daysInt, startPage),
              icon: const Icon(Icons.check_circle_rounded, size: 20),
              label: const Text(
                'اعتماد خطة الختمة الذكية',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.emerald,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: widget.existingPlan != null
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.center,
            children: [
              if (widget.existingPlan != null)
                TextButton.icon(
                  onPressed: _isSubmitting ? null : _handleClear,
                  icon: const Icon(Icons.stop_circle_outlined,
                      size: 17, color: Colors.redAccent),
                  label: const Text(
                    'إيقاف الخطة الحالية',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
              TextButton(
                onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                child: Text(
                  'إلغاء',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    color: isDark ? Colors.white70 : Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration({
    required bool isDark,
    required Color cardBg,
  }) {
    return BoxDecoration(
      color: cardBg,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : widget.emerald.withValues(alpha: 0.14),
      ),
    );
  }
}
