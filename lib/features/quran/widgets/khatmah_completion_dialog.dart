import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' as intl;
import 'package:share_plus/share_plus.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/services/khatmah_planner_service.dart';
import 'package:religious_tasks_app/shared/services/growth/in_app_review_service.dart';
import 'package:religious_tasks_app/shared/widgets/completion_growth_banner.dart';

const String _khatmahDuaText =
    'اللَّهُمَّ ارْحَمْنِي بِالْقُرْآنِ وَاجْعَلْهُ لِي إِمَامًا وَنُورًا وَهُدًى وَرَحْمَةً.\n'
    'اللَّهُمَّ ذَكِّرْنِي مِنْهُ مَا نُسِّيتُ، وَعَلِّمْنِي مِنْهُ مَا جَهِلْتُ، وَارْزُقْنِي تِلَاوَتَهُ آنَاءَ اللَّيْلِ وَأَطْرَافَ النَّهَارِ، وَاجْعَلْهُ لِي حُجَّةً يَا رَبَّ الْعَالَمِينَ.\n'
    'اللَّهُمَّ أَصْلِحْ لِي دِينِيَ الَّذِي هُوَ عِصْمَةُ أَمْرِي، وَأَصْلِحْ لِي دُنْيَايَ الَّتِي فِيهَا مَعَاشِي، وَأَصْلِحْ لِي آخِرَتِي الَّتِي فِيهَا مَعَادِي، وَاجْعَلِ الْحَيَاةَ زِيَادَةً لِي فِي كُلِّ خَيْرٍ، وَاجْعَلِ الْمَوْتَ رَاحَةً لِي مِنْ كُلِّ شَرٍّ.\n'
    'اللَّهُمَّ اجْعَلْ خَيْرَ عُمْرِي آخِرَهُ، وَخَيْرَ عَمَلِي خَوَاتِمَهُ، وَخَيْرَ أَيَّامِي يَوْمَ أَلْقَاكَ فِيهِ.\n'
    'اللَّهُمَّ إِنِّي أَسْأَلُكَ عِيشَةً هَنِيَّةً، وَمِيتَةً سَوِيَّةً، وَمَرَدًّا غَيْرَ مُخْزٍ وَلَا فَاضِحٍ.\n'
    'اللَّهُمَّ اقْسِمْ لَنَا مِنْ خَشْيَتِكَ مَا تَحُولُ بِهِ بَيْنَنَا وَبَيْنَ مَعْصِيَتِكَ، وَمِنْ طَاعَتِكَ مَا تُبَلِّغُنَا بِهِ جَنَّتَكَ، وَمِنَ الْيَقِينِ مَا تُهَوِّنُ بِهِ عَلَيْنَا مَصَائِبَ الدُّنْيَا.\n'
    'اللَّهُمَّ تَقَبَّلْ مِنَّا خَتْمَ كِتَابِكَ، وَاجْعَلْنَا مِنْ أَهْلِ الْقُرْآنِ الَّذِينَ هُمْ أَهْلُكَ وَخَاصَّتُكَ، وَصَلِّ اللَّهُمَّ وَسَلِّمْ وَبَارِكْ عَلَى نَبِيِّنَا مُحَمَّدٍ وَعَلَى آلِهِ وَصَحْبِهِ أَجْمَعِينَ.';

Future<void> showKhatmahCompletionDialog(
  BuildContext context, {
  required int khatmahNumber,
  required int daysTaken,
  VoidCallback? onStartNewKhatmah,
  bool isDuaOnlyView = false,
}) {
  if (!isDuaOnlyView) {
    InAppReviewService.instance.recordPositiveMoment();
  }
  return showDialog<void>(
    context: context,
    builder: (ctx) => _KhatmahCompletionDialog(
      khatmahNumber: khatmahNumber,
      daysTaken: daysTaken,
      onStartNewKhatmah: onStartNewKhatmah,
      isDuaOnlyView: isDuaOnlyView,
    ),
  );
}

Future<void> showKhatmahArchiveSheet(
  BuildContext context, {
  required List<KhatmahCompletionRecord> records,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _KhatmahArchiveSheet(records: records),
  );
}

class _KhatmahCompletionDialog extends StatelessWidget {
  final int khatmahNumber;
  final int daysTaken;
  final VoidCallback? onStartNewKhatmah;
  final bool isDuaOnlyView;

  const _KhatmahCompletionDialog({
    required this.khatmahNumber,
    required this.daysTaken,
    this.onStartNewKhatmah,
    this.isDuaOnlyView = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    const gold = Color(0xFFD4AF37);
    final arabicCount =
        QuranTextFormatter.toArabicDigits(khatmahNumber.toString());
    final arabicDays = QuranTextFormatter.toArabicDigits(daysTaken.toString());

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131D2B) : Colors.white,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: gold.withValues(alpha: isDark ? 0.55 : 0.7),
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? const [Color(0xFF0E2926), Color(0xFF132234)]
                        : [accent, context.primaryDarkColor],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: gold.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                        border: Border.all(color: gold.withValues(alpha: 0.7)),
                      ),
                      child: const Icon(
                        Icons.workspace_premium_rounded,
                        color: Colors.amberAccent,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isDuaOnlyView
                          ? 'دعاء ختم القرآن الكريم'
                          : 'تقبّل الله ختمتك المباركة',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 17.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    if (!isDuaOnlyView) ...[
                      const SizedBox(height: 4),
                      Text(
                        'الختمة رقم $arabicCount • أُتمت في $arabicDays يوماً',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.amber.shade200,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!isDuaOnlyView)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              const Icon(Icons.auto_awesome_rounded,
                                  size: 18, color: gold),
                              const SizedBox(width: 6),
                              Text(
                                'دعاء ختم القرآن الكريم',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.amberAccent : accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1A2636)
                              : const Color(0xFFFDF8EC),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: gold.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _khatmahDuaText,
                          textAlign: TextAlign.justify,
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 18.5,
                            height: 1.9,
                            color: isDark
                                ? const Color(0xFFF8FAFC)
                                : const Color(0xFF1E293B),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  const ClipboardData(text: _khatmahDuaText),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    content: Text(
                                      'تم نسخ دعاء ختم القرآن ✓',
                                      style: TextStyle(fontFamily: 'Cairo'),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 17),
                              label: const Text(
                                'نسخ الدعاء',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                SharePlus.instance.share(
                                  ShareParams(text: _khatmahDuaText),
                                );
                              },
                              icon: const Icon(Icons.share_rounded, size: 17),
                              label: const Text(
                                'مشاركة',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!isDuaOnlyView) ...[
                        const SizedBox(height: 12),
                        CompletionGrowthActions(
                          achievementTitle: 'تقبّل الله ختمتك المباركة 🕌',
                          achievementContent:
                              'أتممت بحمد الله الختمة رقم $arabicCount من القرآن الكريم في $arabicDays يوماً\n«خَيْرُكُمْ مَنْ تَعَلَّمَ الْقُرْآنَ وَعَلَّمَهُ»',
                          achievementSubtitle: 'شارك غيرك تشجيعاً على الختمة',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (onStartNewKhatmah != null)
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          onStartNewKhatmah!();
                        },
                        icon: const Icon(Icons.restart_alt_rounded, size: 20),
                        label: const Text(
                          'بدء ختمة جديدة من الفاتحة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text(
                        'إغلاق',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KhatmahArchiveSheet extends StatelessWidget {
  final List<KhatmahCompletionRecord> records;

  const _KhatmahArchiveSheet({required this.records});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    const gold = Color(0xFFD4AF37);
    final countArabic =
        QuranTextFormatter.toArabicDigits(records.length.toString());

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        expand: false,
        builder: (sheetCtx, scrollController) {
          return Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF121A24) : Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border(
                top: BorderSide(
                  color: gold.withValues(alpha: 0.55),
                  width: 1.5,
                ),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 18, 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: gold.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.emoji_events_rounded,
                          color: gold,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'سجل الختمات المكتملة',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 16.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'إجمالي الختمات: $countArabic',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                color: isDark
                                    ? Colors.white60
                                    : Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          showKhatmahCompletionDialog(
                            sheetCtx,
                            khatmahNumber: records.length,
                            daysTaken: 0,
                            isDuaOnlyView: true,
                          );
                        },
                        icon: Icon(Icons.menu_book_rounded,
                            size: 17, color: accent),
                        label: Text(
                          'دعاء الختم',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: isDark ? Colors.amberAccent : accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: records.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.auto_stories_rounded,
                                  size: 46,
                                  color: gold.withValues(alpha: 0.7),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'لم تُسجَّل ختمات مكتملة بعد',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'عند وصولك لآخر المصحف أو الضغط على زر إتمام الختمة ستُحفظ هنا مع تاريخها ومدتها.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12.5,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.all(16),
                          itemCount: records.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final rec = records[i];
                            final date = DateTime.fromMillisecondsSinceEpoch(
                              rec.completedDateMillis,
                            );
                            final formattedDate = intl.DateFormat(
                              'd MMMM y',
                              'ar',
                            ).format(date);
                            final numStr = QuranTextFormatter.toArabicDigits(
                              rec.index.toString(),
                            );
                            final daysStr = QuranTextFormatter.toArabicDigits(
                              rec.totalDays.toString(),
                            );
                            final startStr = QuranTextFormatter.toArabicDigits(
                              rec.startPage.toString(),
                            );

                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1A2535)
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: gold.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: gold.withValues(alpha: 0.18),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text(
                                        numStr,
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: isDark
                                              ? Colors.amberAccent
                                              : const Color(0xFF92400E),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'الختمة رقم $numStr',
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'أُتمت في $formattedDate • خلال $daysStr يوماً (من ص $startStr)',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 11.5,
                                            color: isDark
                                                ? Colors.white60
                                                : Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
