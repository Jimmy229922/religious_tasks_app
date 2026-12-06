import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/features/quran/theme/mushaf_reader_theme.dart';

enum MushafMarkCategory {
  waqfAndWasl,
  diacriticsAndSymbols,
}

class MushafExampleSegment {
  final String text;
  final bool highlight;

  const MushafExampleSegment(
    this.text, {
    this.highlight = false,
  });
}

class MushafMarkItem {
  final String symbol;
  final String? shortLabel;
  final double symbolVerticalOffset;
  final String title;
  final String description;
  final List<MushafExampleSegment> exampleSegments;
  final MushafMarkCategory category;

  const MushafMarkItem({
    required this.symbol,
    this.shortLabel,
    this.symbolVerticalOffset = 0,
    required this.title,
    required this.description,
    required this.exampleSegments,
    required this.category,
  });
}

const List<MushafMarkItem> _waqfAndWaslMarks = <MushafMarkItem>[
  MushafMarkItem(
    symbol: '  \u0640\u06D8  ',
    shortLabel: 'مـ',
    symbolVerticalOffset: 16,
    title: 'الوقف اللازم',
    description:
        'يلزم الوقف عند هذه العلامة؛ لأن وصل الكلمة بما بعدها يُغيّر المعنى المقصود.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿إِنَّمَا يَسْتَجِيبُ ٱلَّذِينَ '),
      MushafExampleSegment('يَسْمَعُونَ\u06D8', highlight: true),
      MushafExampleSegment(' وَٱلْمَوْتَىٰ يَبْعَثُهُمُ ٱللَّهُ﴾'),
    ],
    category: MushafMarkCategory.waqfAndWasl,
  ),
  MushafMarkItem(
    symbol: '  \u0640\u06D9  ',
    shortLabel: 'لا',
    symbolVerticalOffset: 17,
    title: 'عدم الوقف اختيارًا',
    description:
        'تُفيد النهي عن الوقف في وسط الكلام؛ لتعلّق ما بعدها بما قبلها لفظًا ومعنى.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿ٱلَّذِينَ تَتَوَفَّىٰهُمُ ٱلْمَلَـٰٓئِكَةُ '),
      MushafExampleSegment('طَيِّبِينَ\u06D9', highlight: true),
      MushafExampleSegment(' يَقُولُونَ سَلَـٰمٌ عَلَيْكُمُ﴾'),
    ],
    category: MushafMarkCategory.waqfAndWasl,
  ),
  MushafMarkItem(
    symbol: '  \u0640\u06DA  ',
    shortLabel: 'ج',
    symbolVerticalOffset: 17,
    title: 'جواز الوقف والوصل',
    description:
        'علامة الوقف الجائز مستوي الطرفين؛ يجوز عندها الوقف ويجوز الوصل على حدّ سواء.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿فِى قُلُوبِهِم '),
      MushafExampleSegment('مَّرَضٌ\u06DA', highlight: true),
      MushafExampleSegment(' فَزَادَهُمُ ٱللَّهُ مَرَضًا﴾'),
    ],
    category: MushafMarkCategory.waqfAndWasl,
  ),
  MushafMarkItem(
    symbol: '  \u0640\u06D6  ',
    shortLabel: 'صلى',
    symbolVerticalOffset: 17,
    title: 'الوصل أولى مع جواز الوقف',
    description:
        'يجوز الوقف عند هذه العلامة، ولكن وصل القراءة بما بعدها أولى وأحسن.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿إِنَّ ٱلْمُتَّقِينَ فِى جَنَّـٰتٍ '),
      MushafExampleSegment('وَنَهَرٍ\u06D6', highlight: true),
      MushafExampleSegment(' فِى مَقْعَدِ صِدْقٍ﴾'),
    ],
    category: MushafMarkCategory.waqfAndWasl,
  ),
  MushafMarkItem(
    symbol: '  \u0640\u06D7  ',
    shortLabel: 'قلى',
    symbolVerticalOffset: 18,
    title: 'الوقف أولى مع جواز الوصل',
    description:
        'يجوز الوصل عند هذه العلامة، ولكن الوقف عندها أولى وأتمّ للمعنى.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿أُو۟لَـٰٓئِكَ عَلَىٰ هُدًى مِّن '),
      MushafExampleSegment('رَّبِّهِمْ\u06D7', highlight: true),
      MushafExampleSegment(' وَأُو۟لَـٰٓئِكَ هُمُ ٱلْمُفْلِحُونَ﴾'),
    ],
    category: MushafMarkCategory.waqfAndWasl,
  ),
  MushafMarkItem(
    symbol: '  \u0640\u06DB  \u0640\u06DB  ',
    shortLabel: 'تعانق',
    symbolVerticalOffset: 16,
    title: 'تعانق الوقف',
    description:
        'تأتي في موضعين متجاورين؛ فإذا وقف القارئ عند إحدى العلامتين فلا يقف عند الأخرى.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿ذَٰلِكَ ٱلْكِتَـٰبُ لَا '),
      MushafExampleSegment('رَيْبَ\u06DB', highlight: true),
      MushafExampleSegment(' '),
      MushafExampleSegment('فِيهِ\u06DB', highlight: true),
      MushafExampleSegment(' هُدًى لِّلْمُتَّقِينَ﴾'),
    ],
    category: MushafMarkCategory.waqfAndWasl,
  ),
  MushafMarkItem(
    symbol: '  ا\u06DC  ',
    shortLabel: 'س',
    symbolVerticalOffset: 16,
    title: 'السكتة القصيرة',
    description:
        'تُرسم في مصحف المدينة سينًا صغيرة فوق الحرف؛ وتُفيد قطع الصوت زمنًا يسيرًا دون تنفس ثم متابعة القراءة.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿وَلَمْ يَجْعَل لَّهُۥ '),
      MushafExampleSegment('عِوَجَا\u06DC', highlight: true),
      MushafExampleSegment(' ۝ قَيِّمًا﴾'),
    ],
    category: MushafMarkCategory.waqfAndWasl,
  ),
];

const List<MushafMarkItem> _diacriticsAndSymbolsMarks = <MushafMarkItem>[
  MushafMarkItem(
    symbol: '\u06E9',
    title: 'موضع سجود التلاوة',
    description:
        'تُشير إلى موضع سجدة التلاوة المستحبة عند قراءة الآية أو استماعها.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿فَٱسْجُدُوا۟ لِلَّهِ '),
      MushafExampleSegment('وَٱعْبُدُوا۟ \u06E9', highlight: true),
      MushafExampleSegment('﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: '\u06DE',
    title: 'بداية الحزب أو ربعه',
    description:
        'علامة زخرفية تُبيّن بداية الحزب أو ربعه أو نصفه أو ثلاثة أرباعه في المصحف.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿'),
      MushafExampleSegment('\u06DE', highlight: true),
      MushafExampleSegment(' أَتَأْمُرُونَ ٱلنَّاسَ بِٱلْبِرِّ﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: '\u06DD',
    title: 'نهاية الآية',
    description:
        'الفاصلة القرآنية التي تدل على انتهاء الآية ويُكتب بداخلها رقم الآية.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ '),
      MushafExampleSegment('۝٢', highlight: true),
      MushafExampleSegment('﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: ' \u0640\u0653 ',
    symbolVerticalOffset: 4,
    title: 'علامة المد',
    description:
        'توضع فوق حرف المد للدلالة على إطالة الصوت به زيادةً على المد الطبيعي.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿'),
      MushafExampleSegment('وَٱلسَّمَآءِ', highlight: true),
      MushafExampleSegment(' وَٱلطَّارِقِ﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: ' ا\u06DF ',
    symbolVerticalOffset: 4,
    title: 'الصفر المستدير',
    description:
        'دائرة مستديرة توضع فوق حرف العلة (الألف أو الواو أو الياء)؛ فلا يُنطق الحرف وقفًا ولا وصلًا.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿'),
      MushafExampleSegment('أُو۟لَـٰٓئِكَ', highlight: true),
      MushafExampleSegment(' هُمُ ٱلْمُفْلِحُونَ﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: ' ا\u06E0 ',
    symbolVerticalOffset: 4,
    title: 'الصفر المستطيل',
    description:
        'شكل مستطيل قائم فوق الألف؛ تُنطق الألف عند الوقف عليها ولا تُنطق عند الوصل بما بعدها.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿'),
      MushafExampleSegment('لَّـٰكِنَّا۠', highlight: true),
      MushafExampleSegment(' هُوَ ٱللَّهُ رَبِّى﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: ' ن\u06E2 ',
    symbolVerticalOffset: 4,
    title: 'الإقلاب مع الغنة',
    description:
        'ميم صغيرة توضع فوق النون الساكنة أو مع التنوين قبل الباء؛ لقلبهما ميمًا مخفاةً بغنة.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿'),
      MushafExampleSegment('مِنۢ بَعْدِ', highlight: true),
      MushafExampleSegment(' مَا جَآءَتْكُمُ ٱلْبَيِّنَـٰتُ﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: ' ب\u06E1 ',
    symbolVerticalOffset: 4,
    title: 'السكون والإظهار',
    description:
        'رأس خاء صغيرة بدون نقطة في مصحف المدينة؛ تدل على سكون الحرف وإظهاره في النطق.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿صِرَٰطَ ٱلَّذِينَ '),
      MushafExampleSegment('أَنۡعَمۡتَ عَلَيۡهِمۡ', highlight: true),
      MushafExampleSegment('﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: ' \u0640\u0670 ',
    symbolVerticalOffset: 4,
    title: 'الألف الخنجرية',
    description:
        'ألف صغيرة تُرسم فوق الحرف أو بعده؛ وتُنطق ألفًا مدية محذوفة في الرسم العثماني.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿بِسْمِ ٱللَّهِ '),
      MushafExampleSegment('ٱلرَّحْمَـٰنِ', highlight: true),
      MushafExampleSegment(' ٱلرَّحِيمِ﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: '\u06E5',
    title: 'الواو الصغيرة',
    description:
        'واو صغيرة تدل على مدّ صلة هاء الضمير المضمومة، أو على واو متروكة في الرسم العثماني.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿'),
      MushafExampleSegment('إِنَّهُۥ', highlight: true),
      MushafExampleSegment(' كَانَ تَوَّابًا﴾ • ﴿'),
      MushafExampleSegment('دَاوُۥدَ', highlight: true),
      MushafExampleSegment('﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: '\u06E6',
    title: 'الياء الصغيرة',
    description:
        'ياء صغيرة تدل على مدّ صلة هاء الضمير المكسورة وصلًا أو ياء محذوفة في الرسم.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿فَأَخْرَجَ '),
      MushafExampleSegment('بِهِۦ', highlight: true),
      MushafExampleSegment(' مِنَ ٱلثَّمَرَٰتِ﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: '\u0671',
    title: 'همزة الوصل',
    description:
        'ألف فوقها رأس صاد صغيرة؛ تُنطق همزةً عند البدء بها وتسقط لفظًا عند وصلها بما قبلها.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿'),
      MushafExampleSegment('ٱهْدِنَا', highlight: true),
      MushafExampleSegment(' '),
      MushafExampleSegment('ٱلصِّرَٰطَ', highlight: true),
      MushafExampleSegment(' '),
      MushafExampleSegment('ٱلْمُسْتَقِيمَ', highlight: true),
      MushafExampleSegment('﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: ' ر\u06EA ',
    symbolVerticalOffset: -5,
    title: 'الإمالة',
    description:
        'نقطة معيّنة مفرغة تحت الحرف في رواية حفص؛ تفيد إمالة الفتحة نحو الكسرة والألف نحو الياء في موضع واحد.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿بِسْمِ ٱللَّهِ '),
      MushafExampleSegment('مَجْر۪ىٰهَا', highlight: true),
      MushafExampleSegment(' وَمُرْسَىٰهَا﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: ' ن\u06EB ',
    symbolVerticalOffset: 2,
    title: 'الإشمام',
    description:
        'نقطة معيّنة مفرغة فوق الحرف؛ تشير إلى ضمّ الشفتين دون صوت أثناء النطق في موضع واحد لحفص.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿مَا لَكَ لَا '),
      MushafExampleSegment('تَأْمَ۫نَّا', highlight: true),
      MushafExampleSegment(' عَلَىٰ يُوسُفَ﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
  MushafMarkItem(
    symbol: ' ا\u06EC ',
    symbolVerticalOffset: 4,
    title: 'التسهيل',
    description:
        'نقطة مستديرة مسدودة فوق الألف؛ تدل على نطق الهمزة الثانية مُسهّلةً بين الهمزة والألف في موضع واحد لحفص.',
    exampleSegments: <MushafExampleSegment>[
      MushafExampleSegment('﴿'),
      MushafExampleSegment('ءَا۬عْجَمِىٌّ', highlight: true),
      MushafExampleSegment(' وَعَرَبِىٌّ﴾'),
    ],
    category: MushafMarkCategory.diacriticsAndSymbols,
  ),
];

class MushafMarksGuideButton extends StatelessWidget {
  final bool isDark;
  final Color? iconColor;

  const MushafMarksGuideButton({
    super.key,
    required this.isDark,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final readerTheme = MushafReaderTheme.of(isDark);
    return IconButton(
      visualDensity: VisualDensity.compact,
      icon: Icon(
        Icons.info_outline_rounded,
        color: iconColor ?? readerTheme.actionIcon,
      ),
      tooltip: 'دليل علامات المصحف',
      onPressed: () {
        HapticFeedback.selectionClick();
        showMushafMarksGuideSheet(context, isDark: isDark);
      },
    );
  }
}

Future<void> showMushafMarksGuideSheet(
  BuildContext context, {
  required bool isDark,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MushafMarksGuideSheet(isDark: isDark),
  );
}

class _MushafMarksGuideSheet extends StatelessWidget {
  final bool isDark;

  const _MushafMarksGuideSheet({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final readerTheme = MushafReaderTheme.of(isDark);
    final accent = context.primaryColor;
    const gold = Color(0xFFD4AF37);
    final sheetBg = isDark ? const Color(0xFF121A22) : const Color(0xFFFBF7EE);
    final cardBg = isDark ? const Color(0xFF1A2430) : Colors.white;
    final cardBorder = isDark
        ? readerTheme.divider.withValues(alpha: 0.75)
        : readerTheme.divider.withValues(alpha: 0.9);
    final symbolBoxBg =
        isDark ? const Color(0xFF202C3A) : const Color(0xFFF5EFE3);
    final subtleTextColor = readerTheme.secondaryText;

    final entries = <_GuideListEntry>[
      const _GuideListEntry.header(
        title: 'أولًا: علامات الوقف والوصل',
        subtitle: 'علامات إرشادية تضبط مواضع الوقف والابتداء لتحقيق المعنى',
        icon: Icons.pause_circle_outline_rounded,
      ),
      ..._waqfAndWaslMarks.map(_GuideListEntry.item),
      const _GuideListEntry.header(
        title: 'ثانيًا: علامات الضبط والرموز',
        subtitle: 'رموز الضبط العثماني في مصحف المدينة النبوية',
        icon: Icons.auto_awesome_rounded,
      ),
      ..._diacriticsAndSymbolsMarks.map(_GuideListEntry.item),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.82,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (sheetContext, scrollController) {
          return Container(
            decoration: BoxDecoration(
              color: sheetBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border(
                top: BorderSide(
                  color: gold.withValues(alpha: isDark ? 0.55 : 0.7),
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
                    color: readerTheme.divider,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: gold.withValues(alpha: isDark ? 0.16 : 0.18),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: gold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Icon(
                          Icons.menu_book_rounded,
                          color: isDark ? gold : readerTheme.actionIcon,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'دليل علامات المصحف',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: readerTheme.primaryText,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'مصحف المدينة النبوية • رواية حفص عن عاصم',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: subtleTextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        onPressed: () => Navigator.pop(sheetContext),
                        style: IconButton.styleFrom(
                          backgroundColor: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : readerTheme.divider.withValues(alpha: 0.35),
                        ),
                        icon: Icon(
                          Icons.close_rounded,
                          color: readerTheme.primaryText,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: cardBorder),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    itemCount: entries.length,
                    itemBuilder: (_, index) {
                      final entry = entries[index];
                      if (entry.isHeader) {
                        return Padding(
                          padding: EdgeInsets.only(
                            top: index == 0 ? 4 : 16,
                            bottom: 10,
                          ),
                          child: _SectionHeaderTile(
                            title: entry.headerTitle!,
                            subtitle: entry.headerSubtitle!,
                            icon: entry.headerIcon!,
                            isDark: isDark,
                            accent: accent,
                            readerTheme: readerTheme,
                          ),
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _MushafMarkCard(
                          item: entry.item!,
                          isDark: isDark,
                          accent: accent,
                          cardBg: cardBg,
                          cardBorder: cardBorder,
                          symbolBoxBg: symbolBoxBg,
                          readerTheme: readerTheme,
                        ),
                      );
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  decoration: BoxDecoration(
                    color: sheetBg,
                    border: Border(
                      top: BorderSide(color: cardBorder),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.menu_book_rounded, size: 19),
                        label: const Text(
                          'متابعة القراءة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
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

class _GuideListEntry {
  final bool isHeader;
  final String? headerTitle;
  final String? headerSubtitle;
  final IconData? headerIcon;
  final MushafMarkItem? item;

  const _GuideListEntry.header({
    required String title,
    required String subtitle,
    required IconData icon,
  })  : isHeader = true,
        headerTitle = title,
        headerSubtitle = subtitle,
        headerIcon = icon,
        item = null;

  const _GuideListEntry.item(MushafMarkItem this.item)
      : isHeader = false,
        headerTitle = null,
        headerSubtitle = null,
        headerIcon = null;
}

class _SectionHeaderTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isDark;
  final Color accent;
  final MushafReaderTheme readerTheme;

  const _SectionHeaderTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isDark,
    required this.accent,
    required this.readerTheme,
  });

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isDark
            ? accent.withValues(alpha: 0.14)
            : accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: gold.withValues(alpha: isDark ? 0.35 : 0.45),
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: isDark ? gold : accent,
            size: 21,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: readerTheme.primaryText,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    color: readerTheme.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MushafMarkCard extends StatelessWidget {
  final MushafMarkItem item;
  final bool isDark;
  final Color accent;
  final Color cardBg;
  final Color cardBorder;
  final Color symbolBoxBg;
  final MushafReaderTheme readerTheme;

  const _MushafMarkCard({
    required this.item,
    required this.isDark,
    required this.accent,
    required this.cardBg,
    required this.cardBorder,
    required this.symbolBoxBg,
    required this.readerTheme,
  });

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    final symbolColor =
        isDark ? const Color(0xFFFDE68A) : const Color(0xFF6B4A20);
    final highlightColor =
        isDark ? const Color(0xFFFBBF24) : accent;
    final highlightBgColor = highlightColor.withValues(alpha: isDark ? 0.18 : 0.12);

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 78,
              constraints: const BoxConstraints(minHeight: 84),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              decoration: BoxDecoration(
                color: symbolBoxBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: gold.withValues(alpha: isDark ? 0.4 : 0.55),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: item.shortLabel != null ? 44 : 56,
                    width: double.infinity,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Transform.translate(
                          offset: Offset(0, item.symbolVerticalOffset),
                          child: Text(
                            item.symbol,
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 25,
                              height: 1.4,
                              fontWeight: FontWeight.bold,
                              color: symbolColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (item.shortLabel != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      item.shortLabel!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: readerTheme.secondaryText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: readerTheme.primaryText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.description,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    height: 1.6,
                    color: readerTheme.secondaryText,
                  ),
                ),
                const SizedBox(height: 7),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : const Color(0xFFFDF8EC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: gold.withValues(alpha: isDark ? 0.2 : 0.35),
                    ),
                  ),
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 17.5,
                        height: 1.7,
                        color: readerTheme.primaryText,
                      ),
                      children: item.exampleSegments
                          .map(
                            (seg) => TextSpan(
                              text: seg.text,
                              style: seg.highlight
                                  ? TextStyle(
                                      color: highlightColor,
                                      fontWeight: FontWeight.bold,
                                      backgroundColor: highlightBgColor,
                                    )
                                  : null,
                            ),
                          )
                          .toList(growable: false),
                    ),
                    textDirection: TextDirection.rtl,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
