import 'dart:math';

import 'package:flutter/material.dart';

import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';

enum KhatmahManualMode {
  pageNumber,
  surahStart,
  juzAndHizb,
}

class KhatmahManualJuzTab extends StatelessWidget {
  final bool isDark;
  final Color emerald;
  final Color gold;
  final KhatmahManualMode manualMode;
  final SurahInfo selectedSurah;
  final TextEditingController pageController;
  final int selectedManualJuz;
  final int selectedManualHizb;
  final int currentJuz;
  final int currentPage;
  final bool isSavingManual;
  final List<int> juzStartPages;
  final List<int> hizbStartPages;
  final ValueChanged<KhatmahManualMode> onModeChanged;
  final VoidCallback onPickSurah;
  final ValueChanged<int> onPageStep;
  final VoidCallback onPageTextChanged;
  final ValueChanged<int> onJuzChanged;
  final ValueChanged<int> onHizbChanged;
  final VoidCallback onSaveManual;
  final ValueChanged<int> onOpenJuzStartPage;

  const KhatmahManualJuzTab({
    super.key,
    required this.isDark,
    required this.emerald,
    required this.gold,
    required this.manualMode,
    required this.selectedSurah,
    required this.pageController,
    required this.selectedManualJuz,
    required this.selectedManualHizb,
    required this.currentJuz,
    required this.currentPage,
    required this.isSavingManual,
    required this.juzStartPages,
    required this.hizbStartPages,
    required this.onModeChanged,
    required this.onPickSurah,
    required this.onPageStep,
    required this.onPageTextChanged,
    required this.onJuzChanged,
    required this.onHizbChanged,
    required this.onSaveManual,
    required this.onOpenJuzStartPage,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildManualUpdateCard(),
        const SizedBox(height: 14),
        _buildJuzOverviewCard(),
      ],
    );
  }

  Widget _buildManualUpdateCard() {
    final surahStartPage =
        (QuranPageMapping.surahStartPage[selectedSurah.number] ?? 1)
            .clamp(1, 604);
    final surahStartJuz = QuranPageMapping.getJuzForPage(surahStartPage);
    final hizbStartPage =
        hizbStartPages[(selectedManualHizb - 1).clamp(0, 59)];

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
                  color: emerald.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.edit_location_alt_rounded,
                    color: emerald, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'تحديث موضع الختمة بالصفحة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'حدّد الصفحة المحفوظة في ختمتك يدوياً دون التأثير على القرآن الرئيسي',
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
          Row(
            children: [
              _buildManualModeTab(
                mode: KhatmahManualMode.pageNumber,
                label: 'رقم الصفحة',
              ),
              const SizedBox(width: 6),
              _buildManualModeTab(
                mode: KhatmahManualMode.surahStart,
                label: 'بداية السورة',
              ),
              const SizedBox(width: 6),
              _buildManualModeTab(
                mode: KhatmahManualMode.juzAndHizb,
                label: 'الجزء والحزب',
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (manualMode == KhatmahManualMode.pageNumber) ...[
            Builder(
              builder: (_) {
                final previewPage = (QuranTextFormatter.parseVerseNumber(
                          pageController.text,
                        ) ??
                        1)
                    .clamp(1, 604);
                final previewRange =
                    QuranPageMapping.getPageRange(previewPage);
                final previewSurah = QuranData.surahs.firstWhere(
                  (s) => s.number == previewRange.startSurah,
                  orElse: () => QuranData.surahs.first,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        _buildStepperButton(
                          icon: Icons.remove_rounded,
                          onTap: () {
                            final curr = QuranTextFormatter.parseVerseNumber(
                                  pageController.text,
                                ) ??
                                1;
                            onPageStep((curr - 1).clamp(1, 604));
                          },
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: pageController,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: _manualInputDecoration(
                              labelText: 'رقم الصفحة (١ - ٦٠٤)',
                            ),
                            onChanged: (_) => onPageTextChanged(),
                            onSubmitted: (_) => onSaveManual(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _buildStepperButton(
                          icon: Icons.add_rounded,
                          onTap: () {
                            final curr = QuranTextFormatter.parseVerseNumber(
                                  pageController.text,
                                ) ??
                                1;
                            onPageStep((curr + 1).clamp(1, 604));
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'ص ${QuranTextFormatter.toArabicDigits(previewPage.toString())} • الجزء ${QuranTextFormatter.toArabicDigits(previewRange.juz.toString())} • سورة ${previewSurah.name}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.tealAccent : emerald,
                      ),
                    ),
                  ],
                );
              },
            ),
          ] else if (manualMode == KhatmahManualMode.surahStart) ...[
            InkWell(
              onTap: onPickSurah,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E2B3C)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: emerald.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: emerald.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          QuranTextFormatter.toArabicDigits(
                              selectedSurah.number.toString()),
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: emerald,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'سورة ${selectedSurah.name}',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'تبدأ من صفحة ${QuranTextFormatter.toArabicDigits(surahStartPage.toString())} • الجزء ${QuranTextFormatter.toArabicDigits(surahStartJuz.toString())}',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              color: isDark
                                  ? Colors.white54
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: isDark ? Colors.white70 : emerald,
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InputDecorator(
                        decoration: _manualInputDecoration(labelText: 'الجزء'),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: selectedManualJuz,
                            isExpanded: true,
                            isDense: true,
                            items: List.generate(30, (i) {
                              final j = i + 1;
                              return DropdownMenuItem<int>(
                                value: j,
                                child: Text(
                                  'الجزء ${QuranTextFormatter.toArabicDigits(j.toString())}',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              );
                            }),
                            onChanged: (val) {
                              if (val != null) onJuzChanged(val);
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InputDecorator(
                        decoration: _manualInputDecoration(labelText: 'الحزب'),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: selectedManualHizb,
                            isExpanded: true,
                            isDense: true,
                            items: List.generate(60, (i) {
                              final h = i + 1;
                              return DropdownMenuItem<int>(
                                value: h,
                                child: Text(
                                  'الحزب ${QuranTextFormatter.toArabicDigits(h.toString())}',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              );
                            }),
                            onChanged: (val) {
                              if (val != null) onHizbChanged(val);
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'يبدأ من الصفحة ${QuranTextFormatter.toArabicDigits(hizbStartPage.toString())}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.tealAccent : emerald,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: isSavingManual ? null : onSaveManual,
            icon: isSavingManual
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.bookmark_added_rounded, size: 20),
            label: const Text(
              'حفظ كموضع الختمة',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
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

  Widget _buildJuzOverviewCard() {
    final juzStart = juzStartPages[(currentJuz - 1).clamp(0, 29)];
    final juzEnd = currentJuz < 30 ? juzStartPages[currentJuz] - 1 : 604;
    final juzLength = max(1, juzEnd - juzStart + 1);
    final currentJuzProgress =
        ((currentPage - juzStart + 1) / juzLength).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: emerald.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.grid_view_rounded,
                        color: emerald, size: 19),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'خريطة الأجزاء (٣٠ جزءاً)',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Text(
                'الجزء ${QuranTextFormatter.toArabicDigits(currentJuz.toString())} / ٣٠',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.amberAccent : emerald,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 30,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 6,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.05,
            ),
            itemBuilder: (_, index) {
              final juzNum = index + 1;
              final isCompleted = juzNum < currentJuz;
              final isCurrent = juzNum == currentJuz;

              final Color bg;
              final Color fg;
              Border? border;

              if (isCurrent) {
                bg = gold;
                fg = const Color(0xFF0F172A);
                border = Border.all(color: Colors.amber.shade200, width: 1.5);
              } else if (isCompleted) {
                bg = emerald;
                fg = Colors.white;
              } else {
                bg = isDark
                    ? const Color(0xFF1E2B3C)
                    : const Color(0xFFF1F5F9);
                fg = isDark ? Colors.white60 : Colors.grey.shade700;
              }

              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onOpenJuzStartPage(juzStartPages[index]),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(10),
                    border: border,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        QuranTextFormatter.toArabicDigits(juzNum.toString()),
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: fg,
                        ),
                      ),
                      if (isCurrent) ...[
                        const SizedBox(height: 3),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: currentJuzProgress,
                            minHeight: 3,
                            backgroundColor:
                                Colors.black.withValues(alpha: 0.15),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFF0F172A),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildLegendItem(emerald, 'مكتمل'),
              const SizedBox(width: 14),
              _buildLegendItem(gold, 'الحالي'),
              const SizedBox(width: 14),
              _buildLegendItem(
                isDark ? const Color(0xFF1E2B3C) : const Color(0xFFF1F5F9),
                'قادم',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            color: isDark ? Colors.white60 : Colors.grey.shade600,
          ),
        ),
      ],
    );
  }

  Widget _buildManualModeTab({
    required KhatmahManualMode mode,
    required String label,
  }) {
    final selected = manualMode == mode;
    return Expanded(
      child: InkWell(
        onTap: () => onModeChanged(mode),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: selected
                ? emerald
                : (isDark
                    ? const Color(0xFF1E2B3C)
                    : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: selected
                    ? Colors.white
                    : (isDark ? Colors.white70 : Colors.grey.shade700),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _manualInputDecoration({required String labelText}) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: TextStyle(
        fontFamily: 'Cairo',
        fontSize: 12,
        color: isDark ? Colors.tealAccent : emerald,
      ),
      filled: true,
      fillColor: isDark ? const Color(0xFF1E2B3C) : const Color(0xFFF8FAFC),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: emerald.withValues(alpha: 0.35)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: emerald.withValues(alpha: 0.35)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: emerald, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
    );
  }

  Widget _buildStepperButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 48,
        height: 50,
        decoration: BoxDecoration(
          color: emerald.withValues(alpha: isDark ? 0.22 : 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: emerald.withValues(alpha: 0.35)),
        ),
        child: Icon(
          icon,
          color: isDark ? Colors.tealAccent : emerald,
        ),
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
