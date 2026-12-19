import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/islamic_card_generator_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/athkar/screens/prophet_prayers_screen.dart';
import 'package:religious_tasks_app/features/athkar/screens/surah_kahf_screen.dart';
import 'package:religious_tasks_app/features/notifications_center/providers/notifications_center_view_model.dart';

class _FridaySunnahItem {
  final String id;
  final String title;
  final String subtitle;
  final String timeHint;
  final IconData icon;
  final Color color;

  const _FridaySunnahItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.timeHint,
    required this.icon,
    required this.color,
  });
}

class _FridayVirtueCard {
  final String title;
  final String text;
  final String benefit;
  final IconData icon;

  const _FridayVirtueCard({
    required this.title,
    required this.text,
    required this.benefit,
    required this.icon,
  });
}

class _FridayDuaItem {
  final String title;
  final String text;
  final String note;
  final int targetCount;

  const _FridayDuaItem({
    required this.title,
    required this.text,
    required this.note,
    this.targetCount = 1,
  });
}

class FridaySunanScreen extends StatefulWidget {
  const FridaySunanScreen({super.key});

  @override
  State<FridaySunanScreen> createState() => _FridaySunanScreenState();
}

class _FridaySunanScreenState extends State<FridaySunanScreen>
    with SingleTickerProviderStateMixin {
  static const String _weeklyResetDateKey = 'friday_sunan_week_date_v1';
  static const String _checkedIdsKey = 'friday_sunan_checked_ids_v1';
  static const String _duaCountersKey = 'friday_dua_counters_v1';
  static const String _kahfSunnahId = 'kahf';

  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  static const Color _emerald = Color(0xFF10B981);

  late final TabController _tabController;
  Set<String> _checkedIds = <String>{};
  late List<int> _duaCounters;

  static const List<_FridaySunnahItem> _sunanItems = [
    _FridaySunnahItem(
      id: 'fajr_surahs',
      title: 'قراءة السجدة والإنسان في الفجر',
      subtitle: 'سنة نبوية كان النبي ﷺ يواظب عليها في صلاة فجر الجمعة.',
      timeHint: 'فجر الجمعة',
      icon: Icons.brightness_3_rounded,
      color: Color(0xFF6366F1),
    ),
    _FridaySunnahItem(
      id: 'ghusl',
      title: 'الاغتسال والتنظف والسواك',
      subtitle: 'غسل يوم الجمعة واجب على كل محتلم مع السواك وتقليم الأظافر.',
      timeHint: 'قبل الذهاب للصلاة',
      icon: Icons.water_drop_rounded,
      color: Color(0xFF0EA5E9),
    ),
    _FridaySunnahItem(
      id: 'perfume_clothes',
      title: 'التطيب ولبس أحسن الثياب',
      subtitle: 'استعمال الطيب وارتداء أجمل الثياب النظيفة تعظيماً ليوم الجمعة.',
      timeHint: 'قبل الخروج للمسجد',
      icon: Icons.auto_awesome_rounded,
      color: Color(0xFFD97706),
    ),
    _FridaySunnahItem(
      id: 'early_arrival',
      title: 'التبكير إلى صلاة الجمعة والمشي بخشوع',
      subtitle: 'من بكر في الساعة الأولى فكأنما قرّب بدنة، ولكل خطوة أجر عظيم.',
      timeHint: 'الساعات الأولى',
      icon: Icons.mosque_rounded,
      color: Color(0xFF059669),
    ),
    _FridaySunnahItem(
      id: _kahfSunnahId,
      title: 'قراءة سورة الكهف',
      subtitle: 'يُضيء بستانك بنور الجمعة من مغرب الخميس حتى مغرب الجمعة، وتُربط تلقائياً عند إتمامها.',
      timeHint: 'من مغرب الخميس لغروب الجمعة',
      icon: Icons.menu_book_rounded,
      color: Color(0xFF10B981),
    ),
    _FridaySunnahItem(
      id: 'salawat',
      title: 'الإكثار من الصلاة على النبي ﷺ',
      subtitle: 'أكثروا من الصلاة على النبي ﷺ ليلة الجمعة ويومها فإنها معروضة عليه.',
      timeHint: 'طوال اليوم والليلة',
      icon: Icons.favorite_rounded,
      color: Color(0xFFE11D48),
    ),
    _FridaySunnahItem(
      id: 'khutbah_listen',
      title: 'الإنصات للخطبة وتجنب اللغو',
      subtitle: 'صلاة ركعتي تحية المسجد ثم الاستماع للخطيب دون كلام أو عبث.',
      timeHint: 'وقت خطبة الجمعة',
      icon: Icons.hearing_rounded,
      color: Color(0xFF7C3AED),
    ),
    _FridaySunnahItem(
      id: 'response_hour',
      title: 'تحرّي ساعة الاستجابة بالدعاء',
      subtitle: 'أرجح أوقاتها آخر ساعة بعد صلاة العصر حتى غروب الشمس.',
      timeHint: 'آخر ساعة قبل المغرب',
      icon: Icons.volunteer_activism_rounded,
      color: Color(0xFFF59E0B),
    ),
  ];

  static const List<_FridayVirtueCard> _virtueCards = [
    _FridayVirtueCard(
      title: 'خير يوم طلعت عليه الشمس',
      icon: Icons.wb_sunny_rounded,
      text:
          'قَالَ رَسُولُ اللَّهِ ﷺ:\n'
          '«خَيْرُ يَوْمٍ طَلَعَتْ عَلَيْهِ الشَّمْسُ يَوْمُ الْجُمُعَةِ؛ فِيهِ خُلِقَ آدَمُ، وَفِيهِ أُدْخِلَ الْجَنَّةَ، وَفِيهِ أُخْرِجَ مِنْهَا، وَلَا تَقُومُ السَّاعَةُ إِلَّا فِي يَوْمِ الْجُمُعَةِ»\n'
          '[رواه مسلم]',
      benefit:
          'يوم الجمعة هو عيد الأسبوع وأفضل الأيام عند الله تعالى، فينبغي تعظيمه بالعبادة والذكر.',
    ),
    _FridayVirtueCard(
      title: 'نور ما بين الجمعتين (سورة الكهف)',
      icon: Icons.auto_stories_rounded,
      text:
          'قَالَ رَسُولُ اللَّهِ ﷺ:\n'
          '«مَنْ قَرَأَ سُورَةَ الْكَهْفِ فِي يَوْمِ الْجُمُعَةِ أَضَاءَ لَهُ مِنَ النُّورِ مَا بَيْنَ الْجُمُعَتَيْنِ»\n'
          '[رواه الحاكم والبيهقي وصححه الألباني]',
      benefit:
          'تُقرأ سورة الكهف في أي وقت من غروب شمس الخميس وحتى غروب شمس يوم الجمعة قراءةً أو استماعاً.',
    ),
    _FridayVirtueCard(
      title: 'فضل التبكير وساعات الرواح',
      icon: Icons.directions_walk_rounded,
      text:
          'قَالَ رَسُولُ اللَّهِ ﷺ:\n'
          '«مَنِ اغْتَسَلَ يَوْمَ الْجُمُعَةِ غُسْلَ الْجَنَابَةِ ثُمَّ رَاحَ فَكَأَنَّمَا قَرَّبَ بَدَنَةً، وَمَنْ رَاحَ فِي السَّاعَةِ الثَّانِيَةِ فَكَأَنَّمَا قَرَّبَ بَقَرَةً، وَمَنْ رَاحَ فِي السَّاعَةِ الثَّالِثَةِ فَكَأَنَّمَا قَرَّبَ كَبْشًا أَقْرَنَ، وَمَنْ رَاحَ فِي السَّاعَةِ الرَّابِعَةِ فَكَأَنَّمَا قَرَّبَ دَجَاجَةً، وَمَنْ رَاحَ فِي السَّاعَةِ الْخَامِسَةِ فَكَأَنَّمَا قَرَّبَ بَيْضَةً، فَإِذَا خَرَجَ الْإِمَامُ حَضَرَتِ الْمَلَائِكَةُ يَسْتَمِعُونَ الذِّكْرَ»\n'
          '[متفق عليه]',
      benefit:
          'التبكير إلى المسجد يضاعف الأجر ويكتبك في صفوف السابقين الذين تشهد لهم الملائكة.',
    ),
    _FridayVirtueCard(
      title: 'ساعة الاستجابة في يوم الجمعة',
      icon: Icons.access_time_filled_rounded,
      text:
          'قَالَ رَسُولُ اللَّهِ ﷺ:\n'
          '«فِي الْجُمُعَةِ سَاعَةٌ لَا يُوَافِقُهَا عَبْدٌ مُسْلِمٌ قَائِمٌ يُصَلِّي يَسْأَلُ اللَّهَ خَيْرًا إِلَّا أَعْطَاهُ إِيَّاهُ»\n'
          '[متفق عليه]\n\n'
          'وَعَنْ جَابِرٍ رَضِيَ اللَّهُ عَنْهُ عَنِ النَّبِيِّ ﷺ:\n'
          '«يَوْمُ الْجُمُعَةِ اثْنَتَا عَشْرَةَ سَاعَةً، فِيهَا سَاعَةٌ لَا يُوجَدُ عَبْدٌ مُسْلِمٌ يَسْأَلُ اللَّهَ شَيْئًا إِلَّا آتَاهُ إِيَّاهُ، فَالْتَمِسُوهَا آخِرَ سَاعَةٍ بَعْدَ الْعَصْرِ»\n'
          '[رواه أبو داود والنسائي]',
      benefit:
          'أرجح وقتين لساعة الاستجابة: وقت جلوس الإمام على المنبر حتى انتهاء الصلاة، وآخر ساعة قبل المغرب.',
    ),
    _FridayVirtueCard(
      title: 'مغفرة الذنوب بالغسل والإنصات',
      icon: Icons.mosque_rounded,
      text:
          'قَالَ رَسُولُ اللَّهِ ﷺ:\n'
          '«لَا يَغْتَسِلُ رَجُلٌ يَوْمَ الْجُمُعَةِ، وَيَتَطَهَّرُ مَا اسْتَطَاعَ مِنْ طُهْرٍ، وَيَدَّهِنُ مِنْ دُهْنِهِ، أَوْ يَمَسُّ مِنْ طِيبِ بَيْتِهِ، ثُمَّ يَخْرُجُ فَلَا يُفَرِّقُ بَيْنَ اثْنَيْنِ، ثُمَّ يُصَلِّي مَا كُتِبَ لَهُ، ثُمَّ يُنْصِتُ إِذَا تَكَلَّمَ الْإِمَامُ؛ إِلَّا غُفِرَ لَهُ مَا بَيْنَهُ وَبَيْنَ الْجُمُعَةِ الْأُخْرَى»\n'
          '[رواه البخاري]',
      benefit:
          'الالتزام بهذه الآداب الخمسة سبب لمغفرة الصغائر طوال الأسبوع بين الجمعتين.',
    ),
    _FridayVirtueCard(
      title: 'تنبيهات وآداب تُراعى يوم الجمعة',
      icon: Icons.info_outline_rounded,
      text:
          '• تجنّب تخطي رقاب المصلين أو التفريق بين اثنين في المسجد.\n'
          '• الإنصات التام أثناء الخطبة؛ فقولك لصاحبك «أنصت» والإمام يخطب يُعد من اللغو.\n'
          '• يُنهى عن إفراد يوم الجمعة بالصيام وحده إلا أن يصام يوم قبله أو بعده أو وافق عادةً معتادة.\n'
          '• الحرص على صلاة السُّنة البعدية بعد الجمعة: أربع ركعات في المسجد أو ركعتين في البيت.',
      benefit:
          'معرفة الآداب والمنهيّات تحفظ أجر صلاة الجمعة كاملاً دون نقصان.',
    ),
  ];

  static const List<_FridayDuaItem> _duaItems = [
    _FridayDuaItem(
      title: 'الصلاة الإبراهيمية على النبي ﷺ',
      text:
          'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ، كَمَا صَلَّيْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ، إِنَّكَ حَمِيدٌ مَجِيدٌ.\n'
          'اللَّهُمَّ بَارِكْ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ، كَمَا بَارَكْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ، إِنَّكَ حَمِيدٌ مَجِيدٌ.',
      note: 'أفضل صيغ الصلاة على النبي ﷺ وأصحّها في يوم الجمعة وليلته.',
      targetCount: 10,
    ),
    _FridayDuaItem(
      title: 'دعاء جامع في ساعة الاستجابة',
      text:
          'اللَّهُمَّ إِنِّي أَسْأَلُكَ مِنَ الْخَيْرِ كُلِّهِ عَاجِلِهِ وَآجِلِهِ، مَا عَلِمْتُ مِنْهُ وَمَا لَمْ أَعْلَمْ، وَأَعُوذُ بِكَ مِنَ الشَّرِّ كُلِّهِ عَاجِلِهِ وَآجِلِهِ، مَا عَلِمْتُ مِنْهُ وَمَا لَمْ أَعْلَمْ.\n'
          'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْجَنَّةَ وَمَا قَرَّبَ إِلَيْهَا مِنْ قَوْلٍ أَوْ عَمَلٍ، وَأَعُوذُ بِكَ مِنَ النَّارِ وَمَا قَرَّبَ إِلَيْهَا مِنْ قَوْلٍ أَوْ عَمَلٍ، وَأَسْأَلُكَ أَنْ تَجْعَلَ كُلَّ قَضَاءٍ قَضَيْتَهُ لِي خَيْرًا.',
      note: 'دعاء نبوي جامع علمه النبي ﷺ لأم المؤمنين عائشة رضي الله عنها.',
    ),
    _FridayDuaItem(
      title: 'دعاء تفريج الكرب وسعة الرزق',
      text:
          'اللَّهُمَّ رَبَّ السَّمَاوَاتِ وَرَبَّ الْأَرْضِ وَرَبَّ الْعَرْشِ الْعَظِيمِ، رَبَّنَا وَرَبَّ كُلِّ شَيْءٍ، فَالِقَ الْحَبِّ وَالنَّوَى، وَمُنْزِلَ التَّوْرَاةِ وَالْإِنْجِيلِ وَالْفُرْقَانِ، أَعُوذُ بِكَ مِنْ شَرِّ كُلِّ شَيْءٍ أَنْتَ آخِذٌ بِنَاصِيَتِهِ.\n'
          'اللَّهُمَّ أَنْتَ الْأَوَّلُ فَلَيْسَ قَبْلَكَ شَيْءٌ، وَأَنْتَ الْآخِرُ فَلَيْسَ بَعْدَكَ شَيْءٌ، اقْضِ عَنَّا الدَّيْنَ وَأَغْنِنَا مِنَ الْفَقْرِ.',
      note: 'من أجمع الأدعية لقضاء الدين وسعة الرزق والبركة.',
    ),
    _FridayDuaItem(
      title: 'دعاء الثبات والهداية وصلاح الحال',
      text:
          'اللَّهُمَّ أَصْلِحْ لِي دِينِي الَّذِي هُوَ عِصْمَةُ أَمْرِي، وَأَصْلِحْ لِي دُنْيَايَ الَّتِي فِيهَا مَعَاشِي، وَأَصْلِحْ لِي آخِرَتِي الَّتِي فِيهَا مَعَادِي، وَاجْعَلِ الْحَيَاةَ زِيَادَةً لِي فِي كُلِّ خَيْرٍ، وَاجْعَلِ الْمَوْتَ رَاحَةً لِي مِنْ كُلِّ شَرٍّ.',
      note: 'دعاء عظيم يشمل صلاح الدين والدنيا والآخرة في ساعة الإجابة.',
    ),
    _FridayDuaItem(
      title: 'سيد الاستغفار يوم الجمعة',
      text:
          'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ.',
      note: 'الإكثار من الاستغفار والتوبة يفتح أبواب الرزق واستجابة الدعاء.',
      targetCount: 3,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _duaCounters = List<int>.filled(_duaItems.length, 0);
    _loadFridayState();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _currentFridayWeekKey() {
    final now = DateTime.now();
    final daysSinceFriday = (now.weekday - DateTime.friday + 7) % 7;
    final latestFriday = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: daysSinceFriday));
    final m = latestFriday.month.toString().padLeft(2, '0');
    final d = latestFriday.day.toString().padLeft(2, '0');
    return '${latestFriday.year}-$m-$d';
  }

  int _daysUntilNextFriday() {
    final weekday = DateTime.now().weekday;
    if (weekday == DateTime.friday) return 0;
    return (DateTime.friday - weekday + 7) % 7;
  }

  Future<void> _loadFridayState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final weekKey = _currentFridayWeekKey();
      final savedWeek = prefs.getString(_weeklyResetDateKey);
      Set<String> checked;
      List<int> counters;

      if (savedWeek != weekKey) {
        checked = <String>{};
        counters = List<int>.filled(_duaItems.length, 0);
        await prefs.setString(_weeklyResetDateKey, weekKey);
        await prefs.setStringList(_checkedIdsKey, const <String>[]);
        await prefs.setStringList(
          _duaCountersKey,
          counters.map((c) => c.toString()).toList(),
        );
      } else {
        checked = (prefs.getStringList(_checkedIdsKey) ?? const <String>[])
            .toSet();
        final savedCounters = prefs.getStringList(_duaCountersKey) ?? const [];
        counters = List<int>.generate(
          _duaItems.length,
          (i) => i < savedCounters.length
              ? (int.tryParse(savedCounters[i]) ?? 0)
              : 0,
        );
      }

      final savedKahfDate = prefs.getString(SurahKahfScreen.fridayDismissedDateKey);
      final kahfDoneThisCycle = savedKahfDate != null &&
          (savedKahfDate == SurahKahfScreen.todayDateKey() ||
              savedKahfDate == weekKey ||
              savedKahfDate.compareTo(weekKey) >= 0);

      if (kahfDoneThisCycle) {
        checked.add(_kahfSunnahId);
      }

      if (!mounted) return;
      setState(() {
        _checkedIds = checked;
        _duaCounters = counters;
      });
    } catch (_) {}
  }

  Future<void> _toggleSunnah(String id) async {
    HapticFeedback.selectionClick();
    final next = Set<String>.from(_checkedIds);
    final nowChecked = !next.contains(id);
    if (nowChecked) {
      next.add(id);
    } else {
      next.remove(id);
    }
    setState(() {
      _checkedIds = next;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_weeklyResetDateKey, _currentFridayWeekKey());
      await prefs.setStringList(_checkedIdsKey, next.toList());
      if (id == _kahfSunnahId) {
        if (nowChecked) {
          await prefs.setString(
            SurahKahfScreen.fridayDismissedDateKey,
            SurahKahfScreen.todayDateKey(),
          );
          if (mounted) {
            try {
              await Provider.of<NotificationsCenterViewModel>(
                context,
                listen: false,
              ).recordKahfCompletedFromApp();
            } catch (_) {}
          }
        } else {
          await prefs.remove(SurahKahfScreen.fridayDismissedDateKey);
        }
      }
    } catch (_) {}
  }

  Future<void> _incrementDuaCounter(int index, int targetCount) async {
    HapticFeedback.lightImpact();
    setState(() {
      if (_duaCounters[index] < targetCount) {
        _duaCounters[index]++;
      } else {
        _duaCounters[index] = 0;
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_weeklyResetDateKey, _currentFridayWeekKey());
      await prefs.setStringList(
        _duaCountersKey,
        _duaCounters.map((c) => c.toString()).toList(),
      );
    } catch (_) {}
  }

  Future<void> _openSurahKahf() async {
    HapticFeedback.selectionClick();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SurahKahfScreen()),
    );
    await _loadFridayState();
  }

  Future<void> _openProphetPrayers() async {
    HapticFeedback.selectionClick();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProphetPrayersScreen()),
    );
  }

  void _copyToClipboard(String title, String text) {
    Clipboard.setData(ClipboardData(text: "$title\n\n$text"));
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم نسخ النص إلى الحافظة 📋',
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _shareContent(String title, String text) {
    SharePlus.instance.share(
      ShareParams(
        text: '🕌 $title\n\n$text\n\n- من تطبيق رفيق المسلم',
        subject: title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: context.appScaffoldBg,
        appBar: AppBar(
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          centerTitle: true,
          elevation: 0,
          title: Text(
            'يوم الجمعة وسننها',
            style: GoogleFonts.arefRuqaa(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          flexibleSpace: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [
                        Color(0xFF061512),
                        Color(0xFF0A2E26),
                        Color(0xFF103F34),
                      ]
                    : [
                        Color.lerp(const Color(0xFF064E3B), accent, 0.35)!,
                        Color.lerp(const Color(0xFF047857), accent, 0.45)!,
                      ],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
          ),
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: _goldLight,
            indicatorWeight: 3,
            labelColor: _goldLight,
            unselectedLabelColor: Colors.white70,
            labelStyle: GoogleFonts.cairo(
              fontWeight: FontWeight.bold,
              fontSize: 12.5,
            ),
            tabs: const [
              Tab(
                icon: Icon(Icons.checklist_rounded, size: 19),
                text: 'سنن الجمعة',
              ),
              Tab(
                icon: Icon(Icons.auto_awesome_rounded, size: 19),
                text: 'الفضل والآداب',
              ),
              Tab(
                icon: Icon(Icons.volunteer_activism_rounded, size: 19),
                text: 'أدعية وصلوات',
              ),
            ],
          ),
        ),
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: context.appBgGradient,
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Column(
            children: [
              _buildHeroBanner(isDark),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildSunanTab(isDark),
                    _buildVirtuesTab(isDark),
                    _buildDuasTab(isDark),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroBanner(bool isDark) {
    final isFriday = DateTime.now().weekday == DateTime.friday;
    final daysRemaining = _daysUntilNextFriday();
    final completedCount = _checkedIds.length;
    final totalCount = _sunanItems.length;
    final progress = totalCount > 0 ? completedCount / totalCount : 0.0;
    final arabicDone = QuranTextFormatter.toArabicDigits(completedCount.toString());
    final arabicTotal = QuranTextFormatter.toArabicDigits(totalCount.toString());
    final arabicDays = QuranTextFormatter.toArabicDigits(daysRemaining.toString());

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0A241E), Color(0xFF133A31)]
              : const [Color(0xFFECFDF5), Color(0xFFFFFBEB)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.45 : 0.65),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : _gold).withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: isDark ? 0.18 : 0.22),
                  shape: BoxShape.circle,
                  border: Border.all(color: _gold.withValues(alpha: 0.55)),
                ),
                child: Icon(
                  isFriday ? Icons.auto_awesome_rounded : Icons.mosque_rounded,
                  color: isDark ? _goldLight : const Color(0xFF92400E),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            isFriday
                                ? 'جمعة مباركة ✨ يوم عيد وذكر'
                                : 'الاستعداد ليوم الجمعة المباركة',
                            style: GoogleFonts.cairo(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? _goldLight
                                  : const Color(0xFF065F46),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isFriday
                          ? 'لا تنسَ سورة الكهف والإكثار من الصلاة على النبي ﷺ وساعة الإجابة بعد العصر'
                          : 'متبقي $arabicDays ${daysRemaining == 1 ? "يوم" : "أيام"} على الجمعة القادمة • تتجدد القائمة كل جمعة تلقائياً',
                      style: GoogleFonts.cairo(
                        fontSize: 10.8,
                        color: isDark ? Colors.white70 : const Color(0xFF334155),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      completedCount == totalCount ? _emerald : _gold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: (completedCount == totalCount ? _emerald : _gold)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (completedCount == totalCount ? _emerald : _gold)
                        .withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  '$arabicDone / $arabicTotal',
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: completedCount == totalCount
                        ? _emerald
                        : (isDark ? _goldLight : const Color(0xFF78350F)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKahfQuickCard(bool isDark) {
    final isKahfDone = _checkedIds.contains(_kahfSunnahId);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0C2D25), Color(0xFF144236)]
              : const [Color(0xFF065F46), Color(0xFF047857)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isKahfDone
              ? _emerald
              : _gold.withValues(alpha: 0.75),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF065F46).withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _gold.withValues(alpha: 0.55)),
                ),
                child: const Icon(
                  Icons.auto_stories_rounded,
                  color: _goldLight,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'سورة الكهف الشريفة',
                          style: GoogleFonts.cairo(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isKahfDone
                                ? _emerald.withValues(alpha: 0.28)
                                : _gold.withValues(alpha: 0.24),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: isKahfDone ? _emerald : _goldLight,
                            ),
                          ),
                          child: Text(
                            isKahfDone ? 'تمت القراءة ✓' : 'قراءة واستماع',
                            style: GoogleFonts.cairo(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'اقرأها كاملة بالمصحف الملوّن واستمع لتلاوتها آية بآية — تُحسب تلقائياً ضمن سنن الجمعة عند إتمامها.',
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.85),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: _openSurahKahf,
              icon: Icon(
                isKahfDone
                    ? Icons.replay_rounded
                    : Icons.menu_book_rounded,
                size: 19,
              ),
              label: Text(
                isKahfDone
                    ? 'مراجعة أو الاستماع لسورة الكهف'
                    : 'اقرأ واستمع لسورة الكهف الآن',
                style: GoogleFonts.cairo(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: isKahfDone ? _emerald : _gold,
                foregroundColor:
                    isKahfDone ? Colors.white : const Color(0xFF1E1B0C),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 40,
            child: OutlinedButton.icon(
              onPressed: () {
                HapticFeedback.selectionClick();
                showDialog<void>(
                  context: context,
                  builder: (_) => IslamicCardGeneratorDialog(
                    title: 'جمعة مباركة • سنن الجمعة 🕌',
                    content: isKahfDone
                        ? 'أتممت قراءة سورة الكهف اليوم بحمد الله 🌿\n«مَنْ قَرَأَ سُورَةَ الْكَهْفِ فِي يَوْمِ الْجُمُعَةِ أَضَاءَ لَهُ مِنَ النُّورِ مَا بَيْنَ الْجُمُعَتَيْنِ»'
                        : 'لا تنسَ سورة الكهف، وكثرة الصلاة على النبي ﷺ، وتحري ساعة الاستجابة قبل المغرب 🤲',
                    subtitle: 'ذكّر غيرك بسنن يوم الجمعة • رفيق المسلم',
                  ),
                );
              },
              icon: const Icon(
                Icons.style_rounded,
                size: 17,
                color: _goldLight,
              ),
              label: Text(
                'شارك بطاقة تذكير بسورة الكهف والجمعة 🎨',
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: _goldLight,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: _goldLight.withValues(alpha: 0.65)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSunanTab(bool isDark) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      physics: const BouncingScrollPhysics(),
      itemCount: _sunanItems.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _buildKahfQuickCard(isDark);
        }
        final item = _sunanItems[index - 1];
        final isChecked = _checkedIds.contains(item.id);
        final isKahf = item.id == _kahfSunnahId;
        final isSalawat = item.id == 'salawat';

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: context.appCardGradient,
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isChecked
                  ? _emerald.withValues(alpha: 0.75)
                  : _gold.withValues(alpha: isDark ? 0.35 : 0.55),
              width: isChecked ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark ? Colors.black : _gold).withValues(alpha: 0.06),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _toggleSunnah(item.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: isDark ? 0.18 : 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: item.color.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(
                      item.icon,
                      size: 20,
                      color: isDark ? _goldLight : item.color,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: GoogleFonts.cairo(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  decoration: isChecked
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: isChecked
                                      ? (isDark
                                          ? Colors.white60
                                          : const Color(0xFF64748B))
                                      : (isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A)),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _gold.withValues(
                                  alpha: isDark ? 0.16 : 0.15,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                item.timeHint,
                                style: GoogleFonts.cairo(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? _goldLight
                                      : const Color(0xFF78350F),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.subtitle,
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF475569),
                            height: 1.4,
                          ),
                        ),
                        if (isKahf || isSalawat) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: OutlinedButton.icon(
                              onPressed:
                                  isKahf ? _openSurahKahf : _openProphetPrayers,
                              icon: Icon(
                                isKahf
                                    ? Icons.menu_book_rounded
                                    : Icons.favorite_rounded,
                                size: 15,
                              ),
                              label: Text(
                                isKahf
                                    ? 'فتح سورة الكهف'
                                    : 'فتح ورد الصلاة على النبي ﷺ',
                                style: GoogleFonts.cairo(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                foregroundColor:
                                    isDark ? _goldLight : item.color,
                                side: BorderSide(
                                  color: (isDark ? _gold : item.color)
                                      .withValues(alpha: 0.55),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Icon(
                      isChecked
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: isChecked
                          ? _emerald
                          : (isDark ? Colors.white38 : Colors.grey.shade400),
                      size: 25,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVirtuesTab(bool isDark) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      physics: const BouncingScrollPhysics(),
      itemCount: _virtueCards.length,
      itemBuilder: (context, index) {
        final card = _virtueCards[index];
        final isKahfCard = index == 1;

        return Card(
          margin: const EdgeInsets.only(bottom: 14),
          elevation: isDark ? 1 : 2.5,
          color: isDark ? const Color(0xFF10221E) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: _gold.withValues(alpha: isDark ? 0.35 : 0.55),
              width: 1.1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        card.icon,
                        size: 19,
                        color: isDark ? _goldLight : const Color(0xFF92400E),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        card.title,
                        style: GoogleFonts.cairo(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? _goldLight
                              : const Color(0xFF065F46),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 19),
                      color: isDark ? Colors.white60 : Colors.teal.shade700,
                      onPressed: () => _copyToClipboard(card.title, card.text),
                      tooltip: 'نسخ',
                    ),
                    IconButton(
                      icon: const Icon(Icons.share_rounded, size: 19),
                      color: isDark ? Colors.white60 : Colors.teal.shade700,
                      onPressed: () => _shareContent(card.title, card.text),
                      tooltip: 'مشاركة',
                    ),
                  ],
                ),
                Divider(
                  height: 16,
                  color: _gold.withValues(alpha: 0.25),
                ),
                Text(
                  card.text,
                  style: GoogleFonts.cairo(
                    fontSize: 14.5,
                    height: 1.8,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.95)
                        : const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF081714)
                        : const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _emerald.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.lightbulb_rounded,
                        size: 17,
                        color: _gold,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          card.benefit,
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF065F46),
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (isKahfCard) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _openSurahKahf,
                      icon: const Icon(Icons.auto_stories_rounded, size: 18),
                      label: Text(
                        'قراءة واستماع سورة الكهف',
                        style: GoogleFonts.cairo(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _emerald,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDuasTab(bool isDark) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      physics: const BouncingScrollPhysics(),
      itemCount: _duaItems.length,
      itemBuilder: (context, index) {
        final item = _duaItems[index];
        final count = _duaCounters[index];
        final isCompleted = count >= item.targetCount;

        return Card(
          margin: const EdgeInsets.only(bottom: 14),
          elevation: isDark ? 1 : 2.5,
          color: isDark ? const Color(0xFF10221E) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: isCompleted && item.targetCount > 1
                  ? _emerald
                  : _gold.withValues(alpha: isDark ? 0.35 : 0.55),
              width: isCompleted && item.targetCount > 1 ? 1.6 : 1.1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        style: GoogleFonts.cairo(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? _goldLight
                              : const Color(0xFF065F46),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 19),
                      color: isDark ? Colors.white60 : Colors.teal.shade700,
                      onPressed: () => _copyToClipboard(item.title, item.text),
                      tooltip: 'نسخ',
                    ),
                    IconButton(
                      icon: const Icon(Icons.share_rounded, size: 19),
                      color: isDark ? Colors.white60 : Colors.teal.shade700,
                      onPressed: () => _shareContent(item.title, item.text),
                      tooltip: 'مشاركة',
                    ),
                  ],
                ),
                Divider(
                  height: 16,
                  color: _gold.withValues(alpha: 0.25),
                ),
                Text(
                  item.text,
                  style: GoogleFonts.amiri(
                    fontSize: 20,
                    height: 1.9,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.96)
                        : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF081714)
                        : const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _gold.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    item.note,
                    style: GoogleFonts.cairo(
                      fontSize: 11.5,
                      color: isDark
                          ? Colors.white70
                          : const Color(0xFF78350F),
                    ),
                  ),
                ),
                if (item.targetCount > 1) ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isCompleted
                            ? 'تقبل الله منك ✓'
                            : 'التكرار المقترح: ${QuranTextFormatter.toArabicDigits(item.targetCount.toString())}',
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isCompleted
                              ? _emerald
                              : (isDark ? Colors.white60 : Colors.grey.shade600),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () =>
                            _incrementDuaCounter(index, item.targetCount),
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              isCompleted ? _emerald : const Color(0xFF047857),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.touch_app_rounded, size: 17),
                        label: Text(
                          '${QuranTextFormatter.toArabicDigits(count.toString())} / ${QuranTextFormatter.toArabicDigits(item.targetCount.toString())}',
                          style: GoogleFonts.cairo(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
