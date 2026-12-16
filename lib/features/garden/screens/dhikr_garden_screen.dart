import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/athkar/models/athkar_time_helper.dart';
import 'package:religious_tasks_app/features/athkar/screens/athkar_details_screen.dart';
import 'package:religious_tasks_app/features/athkar/screens/shared_dhikr_circles_screen.dart';
import 'package:religious_tasks_app/features/community/models/verification_badge.dart';
import 'package:religious_tasks_app/features/community/screens/community_posts_screen.dart';
import 'package:religious_tasks_app/shared/widgets/app_refresh_indicator.dart';
import '../models/dhikr_garden.dart';
import '../providers/dhikr_garden_view_model.dart';
import '../services/dhikr_garden_service.dart';
import '../services/garden_ambient_sound_service.dart';
import '../widgets/garden_scene_canvas.dart';
import '../widgets/garden_share_card_renderer.dart';
import 'garden_visit_screen.dart';

class DhikrGardenScreen extends StatefulWidget {
  final bool embedded;

  const DhikrGardenScreen({super.key, this.embedded = false});

  @override
  State<DhikrGardenScreen> createState() => _DhikrGardenScreenState();
}

class _DhikrGardenScreenState extends State<DhikrGardenScreen>
    with TickerProviderStateMixin {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  static const String _moodPrefKey = 'dhikr_garden_mood_override_v1';

  late final TabController _tabController;
  late final PageController _realmPageController;
  late final AnimationController _cooldownController;
  final TextEditingController _searchController = TextEditingController();
  bool _contemplationMode = false;
  final GradualHeaderController _headerController = GradualHeaderController();

  bool _isSharingCard = false;
  bool _isRealmDetailsExpanded = false;
  int _selectedRealm = 1;
  int _knownUnlockedRealms = 1;
  GardenTimeMood? _moodOverride;

  @override
  void initState() {
    super.initState();
    _loadSavedMood();
    final initialUnlocked =
        DhikrGardenService.instance.myGardenNotifier.value.unlockedRealmsCount;
    _knownUnlockedRealms = initialUnlocked;
    _selectedRealm = initialUnlocked;
    _realmPageController = PageController(
      initialPage: (initialUnlocked - 1).clamp(0, 999),
    );
    DhikrGardenService.instance.myGardenNotifier
        .addListener(_onGardenProfileChanged);
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_headerController.visibility < 1.0 && mounted) {
        _headerController.show();
      }
      if (_tabController.index == 1 && !_tabController.indexIsChanging) {
        final vm = Provider.of<DhikrGardenViewModel>(context, listen: false);
        if (vm.publicGardens.isEmpty && !vm.isLoadingPublic) {
          unawaited(vm.loadPublicGardens());
        }
      }
    });
    _cooldownController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  void _selectRealm(int realmNumber) {
    final maxRealm =
        DhikrGardenService.instance.myGardenNotifier.value.unlockedRealmsCount;
    final target = realmNumber.clamp(1, maxRealm);
    if (_selectedRealm != target) {
      setState(() => _selectedRealm = target);
    }
    final targetPage = target - 1;
    if (_realmPageController.hasClients &&
        _realmPageController.page?.round() != targetPage) {
      unawaited(
        _realmPageController.animateToPage(
          targetPage,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  void _onGardenProfileChanged() {
    if (!mounted) return;
    final nextUnlocked =
        DhikrGardenService.instance.myGardenNotifier.value.unlockedRealmsCount;
    if (nextUnlocked == _knownUnlockedRealms) return;
    final expanded = nextUnlocked > _knownUnlockedRealms;
    setState(() {
      _knownUnlockedRealms = nextUnlocked;
      _selectedRealm = nextUnlocked;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_realmPageController.hasClients) return;
      final pageIdx = (nextUnlocked - 1).clamp(0, 999);
      if (_realmPageController.page?.round() != pageIdx) {
        _realmPageController.jumpToPage(pageIdx);
      }
    });
    if (expanded) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF0A3D2E),
          content: Text(
            '🌿 ما شاء الله! فُتحت لك ${DhikrGardenProfile.realmTitleFor(nextUnlocked)} للتو ✨',
            style: GoogleFonts.cairo(
              color: _goldLight,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }
  }

  void _loadSavedMood() {
    if (!StorageService.isInitialized) return;
    final raw = StorageService.instance.prefs.getString(_moodPrefKey);
    if (raw == null || raw.isEmpty) return;
    for (final m in GardenTimeMood.values) {
      if (m.name == raw) {
        _moodOverride = m;
        break;
      }
    }
  }

  void _setMoodOverride(GardenTimeMood? mood) {
    setState(() => _moodOverride = mood);
    if (!StorageService.isInitialized) return;
    if (mood == null) {
      unawaited(StorageService.instance.prefs.remove(_moodPrefKey));
    } else {
      unawaited(StorageService.instance.prefs.setString(_moodPrefKey, mood.name));
    }
  }

  @override
  void dispose() {
    DhikrGardenService.instance.myGardenNotifier
        .removeListener(_onGardenProfileChanged);
    if (GardenAmbientSoundService.instance.isPlayingNotifier.value) {
      unawaited(GardenAmbientSoundService.instance.setEnabled(false));
    }
    unawaited(DhikrGardenService.instance.syncWithCloud());
    _tabController.dispose();
    _realmPageController.dispose();
    _cooldownController.dispose();
    _searchController.dispose();
    _headerController.dispose();
    super.dispose();
  }

  Future<void> _openTimedDailyAthkar(DhikrGardenViewModel vm) async {
    final now = DateTime.now();
    final isMorning = AthkarTimeHelper.isMorningWindow(now) ||
        (!AthkarTimeHelper.isEveningWindow(now) &&
            now.hour >= 4 &&
            now.hour < 15);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AthkarDetailsScreen(
          title: isMorning ? kAthkarMorning : kAthkarEvening,
          isMorning: isMorning,
        ),
      ),
    );
    if (!mounted) return;
    unawaited(vm.refreshMyGarden());
  }

  Future<void> _promptGoogleLink(DhikrGardenViewModel vm) async {
    if (vm.isLinking) return;
    final email = await vm.linkGoogleAccount();
    if (email != null && mounted) {
      await ensureCommunityDisplayNameIfMissing(
        context,
        forceRefresh: true,
      );
    }
  }

  Future<void> _showRequireGoogleDialog(DhikrGardenViewModel vm) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              const Icon(Icons.account_circle_rounded, color: _gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'يلزم ربط حساب Google',
                  style: GoogleFonts.cairo(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'يمكنك استعراض البستان بحرية، لكن للبدء في التسبيح والغرس وحفظ ذكرك في السحابة يرجى ربط حساب Google (Gmail) أولاً.',
            style: GoogleFonts.cairo(fontSize: 13, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('لاحقاً', style: GoogleFonts.cairo()),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                unawaited(_promptGoogleLink(vm));
              },
              icon: const Icon(Icons.link_rounded, size: 18),
              label: Text(
                'ربط حساب Gmail الآن',
                style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showBanDialog(DhikrGardenViewModel vm, int banMinutes) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              const Icon(
                Icons.block_rounded,
                color: Color(0xFFEF4444),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'لقد تم حظرك مؤقتاً لمدة ${_arDigits(banMinutes)} دقائق',
                  style: GoogleFonts.cairo(
                    fontWeight: FontWeight.bold,
                    fontSize: 15.5,
                    color: const Color(0xFFEF4444),
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'لقد قمت بالضغط السريع المتكرر على زر «اغرس» قبل إتمام قراءة الذكر.\n\n'
            'النقر السريع دون قراءة الذكر باللسان واستحضار القلب أمر غير صحيح ولا يوافق أدب الذكر، فالغرض هو التسبيح الواعي لنيل الأجر كاملاً.\n\n'
            'سيُعاد تفعيل الذكر تلقائياً بعد انتهاء مدة ${_arDigits(banMinutes)} دقائق.',
            style: GoogleFonts.cairo(fontSize: 13, height: 1.65),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'فهمت، سأتمهّل عند العودة',
                style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _handlePlantTap(DhikrGardenViewModel vm) {
    final wasBannedBefore = vm.isCurrentlyBanned;
    final requiredMs = vm.myGarden.cooldownMsFor(vm.selectedDhikr);
    final outcome = vm.plantSelected();
    if (outcome.requiresGoogleLink) {
      unawaited(_showRequireGoogleDialog(vm));
      return;
    }
    if (outcome.isBanned) {
      _cooldownController.stop();
      HapticFeedback.heavyImpact();
      if (!wasBannedBefore) {
        unawaited(_showBanDialog(vm, vm.myGarden.spamBanMinutes));
      }
      return;
    }
    if (outcome.requiresHumanCheck) {
      unawaited(_showHumanChallengeDialog(vm));
      return;
    }
    if (outcome.accepted) {
      HapticFeedback.lightImpact();
      _cooldownController.duration = Duration(milliseconds: requiredMs);
      _cooldownController.forward(from: 0.0);
    } else if (outcome.cooldownRemainingMs > 0 && !_cooldownController.isAnimating) {
      _cooldownController.duration =
          Duration(milliseconds: outcome.cooldownRemainingMs);
      _cooldownController.forward(from: 0.0);
    }
  }

  Future<void> _showHumanChallengeDialog(DhikrGardenViewModel vm) async {
    final icons = [
      ('🌴', 'النخلة'),
      ('💎', 'الكنز'),
      ('🏰', 'القصر'),
    ]..shuffle(math.Random());
    final target = icons.first;

    final passed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'تأكيد الذكر بوعي 🤍',
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'لضمان خلو البستان من النقر الآلي، اختر رمز «${target.$2}» للمتابعة:',
                style: GoogleFonts.cairo(fontSize: 13),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: icons.map((item) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.pop(ctx, item.$1 == target.$1),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _gold.withValues(alpha: 0.5)),
                      ),
                      child: Text(item.$1, style: const TextStyle(fontSize: 28)),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
    if (passed == true) {
      vm.completeHumanCheck();
    }
  }

  void _showZoneDetails(GardenElementZone zone, DhikrGardenProfile profile) {
    final (title, stage, countText, hadith) = switch (zone) {
      GardenElementZone.palace => (
          '🏰 قصور وبيوت البستان',
          profile.palaceTierTitle,
          'لديك ${QuranTextFormatter.toArabicDigits(profile.palacesCount.toString())} قصراً (التطور القادم عند ${QuranTextFormatter.toArabicDigits(profile.nextPalaceTierTarget.toString())})',
          GardenDhikrType.ikhlas.hadithReference,
        ),
      GardenElementZone.palm => (
          '🌴 واحة النخيل',
          profile.palmTierTitle,
          'غُرِس لك ${QuranTextFormatter.toArabicDigits(profile.palmsCount.toString())} نخلة',
          GardenDhikrType.palm.hadithReference,
        ),
      GardenElementZone.tree => (
          '🌳 غراس الجنة',
          profile.treeTierTitle,
          'عدد الأشجار: ${QuranTextFormatter.toArabicDigits(profile.treesCount.toString())}',
          GardenDhikrType.tree.hadithReference,
        ),
      GardenElementZone.rose => (
          '🌸 ورود الصلاة على النبي ﷺ',
          'ورود مسكية وطيور نور',
          'عدد الصلوات المسجلة: ${QuranTextFormatter.toArabicDigits(profile.salawatRosesCount.toString())}',
          GardenDhikrType.salawat.hadithReference,
        ),
      GardenElementZone.treasure => (
          '💎 كنوز الحوقلة',
          profile.treasureTierTitle,
          'عدد الكنوز: ${QuranTextFormatter.toArabicDigits(profile.treasuresCount.toString())}',
          GardenDhikrType.treasure.hadithReference,
        ),
      GardenElementZone.river => (
          '💧 نهر النور وسقيا الأذكار',
          profile.riverTierTitle,
          'إتمام الأذكار اليومية: ${QuranTextFormatter.toArabicDigits(profile.morningEveningCompletions.toString())} مرة',
          'إتمام أذكار الصباح والمساء يوسّع مجرى النهر في بستانك.',
        ),
      GardenElementZone.bridge => (
          '🌉 جسر النور المذهّب',
          profile.hasGoldenBridge ? 'مبنيّ فوق مجرى الكوثر' : 'قيد الإنشاء',
          'يُبنى عند إتمام أذكار الصباح والمساء ١٠ مرات أو تشييد ٢٠ قصراً.',
          '«أَحَبُّ الأَعْمَالِ إِلَى اللَّهِ أَدْوَمُهَا وَإِنْ قَلَّ» — دوامك على الأذكار يصنع المعالم المضيئة في بستانك.',
        ),
      GardenElementZone.fountain => (
          '⛲ نافورة الكوثر الرخامية',
          profile.fountainsCount >= 2 ? 'النافورتان التوأم' : 'النافورة الأولى',
          'تُفتح الأولى عند ١٢ كنزاً أو ١٨ شجرة أو ٦ قصور، والتوأم عند ٢٨ كنزاً أو ٣٥ شجرة أو ١٨ قصراً.',
          '«لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ كَنْزٌ مِنْ كُنُوزِ الْجَنَّةِ» — كل ذكر يضيف حياةً وجمالاً لبستانك.',
        ),
      GardenElementZone.lantern => (
          '🏮 قنديل البستان المضيء',
          'أعمدة النور السماوي',
          'يُضاء العمود الأول عند قصرين أو ١٠ نخلات، والثاني عند ٨ قصور أو ٦٠ غرساً في جميع الروضات.',
          '«وَبَشِّرِ الْمَشَّائِينَ فِي الظُّلَمِ إِلَى الْمَسَاجِدِ بِالنُّورِ التَّامِّ يَوْمَ الْقِيَامَةِ»',
        ),
      GardenElementZone.waterfall => (
          '🌊 شلال الندى السماوي',
          'معلم حصري في ربوة الندى والضباب',
          'يتدفق عبر هضاب الروضة الثالثة عند إحياء ورد الأذكار اليومية.',
          '«أَلَمْ تَرَ أَنَّ اللَّهَ أَنْزَلَ مِنَ السَّمَاءِ مَاءً فَسَلَكَهُ يَنَابِيعَ فِي الْأَرْضِ»',
        ),
      GardenElementZone.floralArch => (
          '🌺 قوس الورد والمرمر الملكي',
          'بوابة الورود والمرمر',
          'يزيّن مدخل البستان في جميع الروضات عند غرس ١٥ وردة أو تشييد ٥ قصور.',
          '«مَنْ صَلَّى عَلَيَّ وَاحِدَةً صَلَّى اللَّهُ عَلَيْهِ عَشْرًا» — ورودٌ وعطرٌ يملأ أرجاء الروضة.',
        ),
      GardenElementZone.light => (
          '✨ نور ما بين الجمعتين',
          profile.hasActiveKahfLight ? 'مضيء بنور سورة الكهف' : 'أتمم سورة الكهف يوم الجمعة',
          'يُضاء الأفق أسبوعاً كاملاً عند قراءة سورة الكهف',
          '«مَنْ قَرَأَ سُورَةَ الْكَهْفِ فِي يَوْمِ الْجُمُعَةِ أَضَاءَ لَهُ مِنَ النُّورِ مَا بَيْنَ الْجُمُعَتَيْنِ»',
        ),
    };

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C1E18) : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(
                top: BorderSide(color: _gold.withValues(alpha: 0.5), width: 1.4),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: GoogleFonts.cairo(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'المرحلة الحالية: $stage',
                  style: GoogleFonts.cairo(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: _gold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  countText,
                  style: GoogleFonts.cairo(fontSize: 13),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    hadith,
                    style: GoogleFonts.amiri(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showBlessingsSheet(DhikrGardenProfile profile) async {
    if (profile.recentBlessings.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C1E18) : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(
                top: BorderSide(color: _gold.withValues(alpha: 0.5), width: 1.4),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '💧 غيث دعاء إخوتك لبستانك',
                  style: GoogleFonts.cairo(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                ...profile.recentBlessings.take(5).map((b) {
                  final preset = GardenDuaPreset.byKey(b.duaKey);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _gold.withValues(alpha: 0.32)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${b.senderName} • ${preset.title}',
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isDark ? _goldLight : context.primaryColor,
                          ),
                        ),
                        Text(
                          preset.text,
                          style: GoogleFonts.cairo(fontSize: 11),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openMoodPickerSheet(DhikrGardenProfile profile) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final options = <(GardenTimeMood?, String, String)>[
          (null, '🕒 تلقائي حسب توقيت اليوم', 'يتبدّل أفق البستان بين الفجر والنهار والغروب والليل'),
          (GardenTimeMood.day, '☀️ صباح الفردوس المشرق', 'سماء صافية وأشعة شمس دافئة على المرج الأخضر'),
          (GardenTimeMood.sunset, '🌅 غروب الرحمة الذهبي', 'أفق عنبري هادئ لوقت المساء والاستغفار'),
          (GardenTimeMood.night, '🌙 ليلة السَّحَر المضيئة', 'هلال منير وسماء مرصّعة بالنجوم الهادئة'),
        ];

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C1E18) : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(
                top: BorderSide(color: _gold.withValues(alpha: 0.5), width: 1.4),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '🎨 اختيار أفق ومناخ البستان',
                  style: GoogleFonts.cairo(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                ...options.map((opt) {
                  final selected = _moodOverride == opt.$1;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        _setMoodOverride(opt.$1);
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? _gold.withValues(alpha: 0.18)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? _gold
                                : _gold.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    opt.$2,
                                    style: GoogleFonts.cairo(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    opt.$3,
                                    style: GoogleFonts.cairo(
                                      fontSize: 10.5,
                                      color: isDark ? Colors.white70 : Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selected)
                              const Icon(
                                Icons.check_circle_rounded,
                                color: _gold,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openPreferencesDialog(DhikrGardenViewModel vm) async {
    if (!vm.isAuthenticated) {
      final email = await vm.linkGoogleAccount();
      if (email != null && mounted) {
        await ensureCommunityDisplayNameIfMissing(context, forceRefresh: true);
      }
      return;
    }
    final cur = vm.myGarden;
    final nameCtrl = TextEditingController(text: cur.displayName);
    final intentionCtrl = TextEditingController(text: cur.intentionBanner);
    bool isPublic = cur.isPublic;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: Text(
              'تخصيص بستاني ونيتي 🌿',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    maxLength: 35,
                    decoration: const InputDecoration(
                      labelText: 'الاسم الظاهر في البساتين',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: intentionCtrl,
                    maxLength: 120,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'راية النية (مثلاً: اللهم اجعله لي ولوالديّ)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isPublic,
                    title: Text(
                      'إظهار بستاني في بساتين الإخوة',
                      style: GoogleFonts.cairo(fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                    onChanged: (v) => setS(() => isPublic = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: Text('إلغاء', style: GoogleFonts.cairo()),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        setS(() => saving = true);
                        try {
                          await vm.updatePreferences(
                            isPublic: isPublic,
                            intentionBanner: intentionCtrl.text,
                            displayName: nameCtrl.text,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          setS(() => saving = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(e.toString())),
                            );
                          }
                        }
                      },
                child: Text(saving ? 'جاري الحفظ...' : 'حفظ', style: GoogleFonts.cairo()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _shareMyGardenCard(DhikrGardenProfile profile) async {
    if (_isSharingCard) return;
    HapticFeedback.selectionClick();
    setState(() => _isSharingCard = true);
    try {
      final file = await GardenShareCardRenderer.renderGardenCardPng(profile);
      const url = 'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp';
      final msg =
          '🌴 بستان الذكر الخاص بي في تطبيق «رفيق المسلم» (${profile.realmRankTitle})!\n'
          'حمّل التطبيق واغرس بذكرك نخلاً وقصوراً:\n$url';
      if (file != null) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(file.path)], text: msg, subject: 'بستان الذكر'),
        );
      } else {
        await SharePlus.instance.share(ShareParams(text: msg));
      }
    } finally {
      if (mounted) {
        setState(() => _isSharingCard = false);
      }
    }
  }

  bool _handleBodyScrollNotification(ScrollNotification notification) {
    _headerController.handleScrollNotification(notification);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final vm = Provider.of<DhikrGardenViewModel>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final profile = vm.myGarden;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: widget.embedded ? Colors.transparent : context.appScaffoldBg,
        body: SafeArea(
          top: !widget.embedded,
          bottom: false,
          child: Column(
            children: [
              GradualCollapsibleHeader(
                controller: _headerController,
                child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDark
                              ? const [Color(0xFF061512), Color(0xFF0A2E26)]
                              : [context.primaryDarkColor, accent],
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: 52,
                            child: Row(
                              children: [
                                if (!widget.embedded)
                                  IconButton(
                                    onPressed: () => Navigator.maybePop(context),
                                    icon: const Icon(
                                      Icons.arrow_back_rounded,
                                      color: Colors.white,
                                    ),
                                  )
                                else
                                  const SizedBox(width: 48),
                                Expanded(
                                  child: Text(
                                    'بستان الذكر التفاعلي',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.arefRuqaa(
                                      fontSize: 23,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: vm.isAmbientPlaying
                                      ? 'إيقاف صوت الماء'
                                      : 'صوت نسيم وماء هادئ',
                                  onPressed: vm.toggleAmbientSound,
                                  icon: Icon(
                                    vm.isAmbientPlaying
                                        ? Icons.volume_up_rounded
                                        : Icons.volume_off_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'مشاركة صورة بستاني',
                                  onPressed: _isSharingCard
                                      ? null
                                      : () => _shareMyGardenCard(profile),
                                  icon: const Icon(
                                    Icons.ios_share_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TabBar(
                            controller: _tabController,
                            indicatorColor: _goldLight,
                            labelColor: _goldLight,
                            unselectedLabelColor: Colors.white70,
                            labelStyle: GoogleFonts.cairo(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                            tabs: const [
                              Tab(text: '🌿 بستاني'),
                              Tab(text: '🌍 بساتين الإخوة'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: _handleBodyScrollNotification,
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildMyGardenTab(vm, profile, isDark, accent),
                      _buildCommunityGardensTab(vm, isDark, accent),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _arDigits(int value) =>
      QuranTextFormatter.toArabicDigits(value.toString());

  Widget _buildMyGardenTab(
    DhikrGardenViewModel vm,
    DhikrGardenProfile profile,
    bool isDark,
    Color accent,
  ) {
    final selected = vm.selectedDhikr;
    final activeRealm = _selectedRealm.clamp(1, profile.unlockedRealmsCount);
    final selectedProgress = profile.realmDhikrProgress(activeRealm, selected);

    return AppRefreshIndicator(
      onRefresh: vm.refreshMyGarden,
      child: ListView(
        physics: kAppPullToRefreshPhysics,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: _gold.withValues(alpha: isDark ? 0.13 : 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _gold.withValues(alpha: 0.35)),
          ),
          child: Text(
            '✨ مشهد تخيلي للتشجيع على ذكر الله — «فِيهَا مَا لَا عَيْنٌ رَأَتْ وَلَا أُذُنٌ سَمِعَتْ»',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: isDark ? _goldLight : const Color(0xFF92400E),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Stack(
          children: [
            SizedBox(
              height: _contemplationMode ? 360 : 235,
              child: PageView.builder(
                controller: _realmPageController,
                itemCount: profile.unlockedRealmsCount,
                physics: profile.unlockedRealmsCount > 1
                    ? const BouncingScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                onPageChanged: (pageIndex) {
                  final nextRealm = pageIndex + 1;
                  if (_selectedRealm != nextRealm) {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedRealm = nextRealm);
                  }
                },
                itemBuilder: (context, index) {
                  return GardenSceneCanvas(
                    profile: profile,
                    height: _contemplationMode ? 360 : 235,
                    burstNonce: vm.burstNonce,
                    lastPlantedType: vm.lastPlantedType,
                    moodOverride: _moodOverride,
                    realmNumber: index + 1,
                    onZoneTap: (z) => _showZoneDetails(z, profile),
                    onBlessingsTap: () => _showBlessingsSheet(profile),
                  );
                },
              ),
            ),
            Positioned(
              top: 10,
              left: 10,
              child: Row(
                children: [
                  Material(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _openMoodPickerSheet(profile),
                      child: const Padding(
                        padding: EdgeInsets.all(7),
                        child: Icon(
                          Icons.wb_twilight_rounded,
                          color: _goldLight,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Material(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () =>
                          setState(() => _contemplationMode = !_contemplationMode),
                      child: Padding(
                        padding: const EdgeInsets.all(7),
                        child: Icon(
                          _contemplationMode
                              ? Icons.fullscreen_exit_rounded
                              : Icons.fullscreen_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              left: 92,
              child: Align(
                alignment: Alignment.topRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _gold.withValues(alpha: 0.6)),
                  ),
                  child: Text(
                    '${profile.realmRankTitle} • ${profile.isWateredToday ? "مسقي بالذكر اليوم 💧" : "بانتظار سُقيا اليوم"}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.cairo(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: _goldLight,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildRealmNavigatorBar(vm, profile, activeRealm, isDark, accent),
        const SizedBox(height: 8),
        _buildNextMilestoneBar(profile, isDark, accent),
        const SizedBox(height: 10),
        if (!vm.isAuthenticated)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _gold.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                const Icon(Icons.cloud_off_rounded, size: 18, color: _gold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'التسبيح والغرس متاح بعد ربط حساب Google (Gmail)؛ يمكنك تصفح البستان والربط الآن 🤍',
                    style: GoogleFonts.cairo(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: vm.isLinking ? null : () => _promptGoogleLink(vm),
                  child: Text(
                    'ربط الآن',
                    style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ...GardenDhikrType.values.map((t) {
                final isSel = selected == t;
                final itemProgress = profile.realmDhikrProgress(activeRealm, t);
                final chipLabel = itemProgress.isCompleted
                    ? '${t.shortLabel} • تم ✓'
                    : '${t.shortLabel} (${_arDigits(itemProgress.cappedCurrent)}/${_arDigits(itemProgress.target)})';
                return Padding(
                  padding: const EdgeInsets.only(left: 7),
                  child: ChoiceChip(
                    label: Text(
                      chipLabel,
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isSel
                            ? Colors.white
                            : (itemProgress.isCompleted
                                ? (isDark
                                    ? const Color(0xFF6EE7B7)
                                    : const Color(0xFF047857))
                                : null),
                      ),
                    ),
                    selected: isSel,
                    selectedColor: accent,
                    backgroundColor: itemProgress.isCompleted
                        ? const Color(0xFF10B981)
                            .withValues(alpha: isDark ? 0.14 : 0.10)
                        : null,
                    side: itemProgress.isCompleted && !isSel
                        ? BorderSide(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.6),
                          )
                        : null,
                    onSelected: (_) => vm.selectDhikr(t),
                  ),
                );
              }),
              Padding(
                padding: const EdgeInsets.only(left: 7),
                child: ActionChip(
                  avatar: const Icon(
                    Icons.water_drop_rounded,
                    size: 16,
                    color: Color(0xFF06B6D4),
                  ),
                  label: Text(
                    'النهر (أذكار الصباح والمساء)',
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isDark ? const Color(0xFF67E8F9) : const Color(0xFF0E7490),
                    ),
                  ),
                  backgroundColor: const Color(0xFF06B6D4).withValues(alpha: 0.12),
                  side: BorderSide(
                    color: const Color(0xFF06B6D4).withValues(alpha: 0.45),
                  ),
                  onPressed: () => unawaited(_openTimedDailyAthkar(vm)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: context.appCardGradient),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _gold.withValues(alpha: 0.45)),
          ),
          child: Column(
            children: [
              Text(
                selected.dhikrPhrase,
                textAlign: TextAlign.center,
                style: GoogleFonts.amiri(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  height: 1.6,
                  color: isDark ? _goldLight : accent,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                selected.hadithReference,
                textAlign: TextAlign.center,
                style: GoogleFonts.cairo(
                  fontSize: 10.5,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: selectedProgress.isCompleted
                      ? const Color(0xFF10B981)
                          .withValues(alpha: isDark ? 0.16 : 0.12)
                      : _gold.withValues(alpha: isDark ? 0.13 : 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selectedProgress.isCompleted
                        ? const Color(0xFF10B981).withValues(alpha: 0.55)
                        : _gold.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  selectedProgress.isCompleted
                      ? 'تم إتمام المطلوب لهذه الروضة (${_arDigits(selectedProgress.target)} / ${_arDigits(selectedProgress.target)} ${selected.unitLabelAr}) ✅${selectedProgress.extraCount > 0 ? ' • إضافي +${_arDigits(selectedProgress.extraCount)}' : ''}'
                      : 'المطلوب لهذه الروضة: ${_arDigits(selectedProgress.cappedCurrent)} من ${_arDigits(selectedProgress.target)} ${selected.unitLabelAr} • متبقي ${_arDigits(selectedProgress.remaining)}',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: selectedProgress.isCompleted
                        ? (isDark
                            ? const Color(0xFF6EE7B7)
                            : const Color(0xFF047857))
                        : (isDark ? _goldLight : const Color(0xFF92400E)),
                  ),
                ),
              ),
              if (selected == GardenDhikrType.ikhlas) ...[
                const SizedBox(height: 6),
                Text(
                  'تقدم القصر القادم: ${_arDigits(profile.ikhlasRemainder)} / ١٠ قراءات لسورة الإخلاص',
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: _gold,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (vm.isCurrentlyBanned && profile.spamBanUntil != null)
                RepaintBoundary(
                  child: _SpamBanNoticeCard(
                    banUntil: profile.spamBanUntil!,
                    clockOffset: vm.serverClockOffset,
                    banMinutes: profile.spamBanMinutes,
                    banReason: profile.lastBanReason,
                    isRefreshing: vm.isLoadingMyGarden,
                    onRefreshStatus: vm.refreshMyGarden,
                    onExpired: vm.clearExpiredBan,
                  ),
                )
              else
                GestureDetector(
                  onTap: () => _handlePlantTap(vm),
                  child: AnimatedBuilder(
                    animation: _cooldownController,
                    builder: (context, _) {
                      final waiting = _cooldownController.isAnimating;
                      final completed = selectedProgress.isCompleted;
                      final needsGoogle = !vm.isAuthenticated;
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 106,
                            height: 106,
                            child: CircularProgressIndicator(
                              value: needsGoogle
                                  ? 0.0
                                  : (waiting
                                      ? _cooldownController.value
                                      : (completed
                                          ? 1.0
                                          : selectedProgress.progress)),
                              strokeWidth: 4.5,
                              backgroundColor: _gold.withValues(alpha: 0.18),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                waiting
                                    ? accent
                                    : (completed
                                        ? const Color(0xFF10B981)
                                        : _gold),
                              ),
                            ),
                          ),
                          Container(
                            width: 92,
                            height: 92,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: needsGoogle
                                    ? (isDark
                                        ? const [
                                            Color(0xFF2B2416),
                                            Color(0xFF17130C),
                                          ]
                                        : const [
                                            Color(0xFFB45309),
                                            Color(0xFF78350F),
                                          ])
                                    : (completed
                                        ? (isDark
                                            ? const [
                                                Color(0xFF0B3B2E),
                                                Color(0xFF062019),
                                              ]
                                            : [
                                                const Color(0xFF059669),
                                                context.primaryDarkColor,
                                              ])
                                        : (isDark
                                            ? const [
                                                Color(0xFF0E392E),
                                                Color(0xFF071D17),
                                              ]
                                            : [accent, context.primaryDarkColor])),
                              ),
                              border: Border.all(
                                color: completed && !needsGoogle
                                    ? const Color(0xFF10B981)
                                    : _gold,
                                width: 1.8,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  needsGoogle
                                      ? Icons.link_rounded
                                      : (completed
                                          ? Icons.check_circle_rounded
                                          : Icons.touch_app_rounded),
                                  color: completed && !needsGoogle
                                      ? const Color(0xFF6EE7B7)
                                      : _goldLight,
                                  size: 22,
                                ),
                                Text(
                                  needsGoogle
                                      ? 'اربط Gmail'
                                      : (waiting
                                          ? 'تمهّل...'
                                          : (completed ? 'تم ✓' : 'اغرس')),
                                  style: GoogleFonts.cairo(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    height: 1.2,
                                  ),
                                ),
                                Text(
                                  needsGoogle
                                      ? 'لبدء التسبيح'
                                      : '${_arDigits(selectedProgress.cappedCurrent)} / ${_arDigits(selectedProgress.target)}${selected == GardenDhikrType.ikhlas ? ' قصر' : ''}',
                                  style: GoogleFonts.cairo(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: completed && !needsGoogle
                                        ? const Color(0xFFA7F3D0)
                                        : _goldLight,
                                    height: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              if (vm.tapFeedback != null && !vm.isCurrentlyBanned) ...[
                const SizedBox(height: 8),
                Text(
                  vm.tapFeedback!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: vm.tapFeedback!.contains('حظر')
                        ? const Color(0xFFF59E0B)
                        : (isDark ? _goldLight : accent),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openPreferencesDialog(vm),
                icon: const Icon(Icons.edit_note_rounded, size: 18),
                label: Text(
                  'تخصيص النية والخصوصية',
                  style: GoogleFonts.cairo(fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SharedDhikrCirclesScreen(),
                  ),
                ),
                icon: const Icon(Icons.groups_rounded, size: 18),
                label: Text(
                  'حلقات الصدقة الجارية',
                  style: GoogleFonts.cairo(fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            await vm.markRawatibCompleted();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'بُني بيت في بستانك لإتمام ١٢ ركعة من السنن الرواتب اليوم 🏰✨',
                    style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                  ),
                ),
              );
            }
          },
          icon: const Icon(Icons.mosque_rounded, size: 18, color: _gold),
          label: Text(
            'أتممت ١٢ ركعة سنن رواتب اليوم (بناء قصر 🏰)',
            style: GoogleFonts.cairo(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'إحصائيات بستاني',
          style: GoogleFonts.cairo(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: 1.32,
          children: [
            _statCard('🌴 النخيل', profile.palmsCount, isDark),
            _statCard('🌳 الأشجار', profile.treesCount, isDark),
            _statCard('🌸 الورود', profile.salawatRosesCount, isDark),
            _statCard('💎 الكنوز', profile.treasuresCount, isDark),
            _statCard('🏰 القصور', profile.palacesCount, isDark),
            _statCard(
              '💧 الأنهار',
              profile.morningEveningCompletions,
              isDark,
              subtitle: 'أذكار الصباح/المساء',
              onTap: () => _showZoneDetails(GardenElementZone.river, profile),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'أوسمة البستان',
          style: GoogleFonts.cairo(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: profile.badges.map((b) {
            return Tooltip(
              message: b.description,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: b.unlocked
                      ? _gold.withValues(alpha: 0.16)
                      : (isDark ? Colors.white10 : Colors.grey.shade200),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: b.unlocked ? _gold : Colors.transparent,
                  ),
                ),
                child: Text(
                  '${b.iconEmoji} ${b.title}',
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: b.unlocked
                        ? (isDark ? _goldLight : accent)
                        : (isDark ? Colors.white38 : Colors.black38),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    ),
    );
  }

  Widget _buildCommunityGardensTab(
    DhikrGardenViewModel vm,
    bool isDark,
    Color accent,
  ) {
    const boards = [
      ('weekly', 'فرسان الأسبوع 🏆'),
      ('overall', 'الأعلى غرساً 🌴'),
      ('palaces', 'أهل القصور 🏰'),
      ('recent', 'الأحدث ✨'),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            children: [
              TextField(
                controller: _searchController,
                onSubmitted: vm.setSearchQuery,
                decoration: InputDecoration(
                  hintText: 'ابحث باسم صاحب البستان...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: () => vm.setSearchQuery(_searchController.text),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: boards.map((b) {
                    final sel = vm.activeBoard == b.$1;
                    return Padding(
                      padding: const EdgeInsets.only(left: 7),
                      child: ChoiceChip(
                        label: Text(
                          b.$2,
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: sel ? Colors.white : null,
                          ),
                        ),
                        selected: sel,
                        selectedColor: accent,
                        onSelected: (_) => vm.setBoard(b.$1),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: vm.isLoadingPublic
              ? const Center(child: CircularProgressIndicator())
              : vm.publicError != null
                  ? Center(
                      child: Text(
                        vm.publicError!,
                        style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                      ),
                    )
                  : vm.publicGardens.isEmpty
                      ? Center(
                          child: Text(
                            'لا توجد بساتين عامة حالياً؛ كن أول الغارسين 🌴',
                            style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                          ),
                        )
                      : AppRefreshIndicator(
                          onRefresh: vm.loadPublicGardens,
                          child: ListView.builder(
                            physics: kAppPullToRefreshPhysics,
                            padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                            itemCount: vm.publicGardens.length,
                            itemBuilder: (context, index) {
                              final g = vm.publicGardens[index];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: context.appCardGradient,
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: _gold.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: ListTile(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => GardenVisitScreen(
                                        ownerUserId: g.userId,
                                        initialDisplayName: g.displayName,
                                      ),
                                    ),
                                  ),
                                  leading: CircleAvatar(
                                    backgroundColor: _gold.withValues(alpha: 0.18),
                                    child: Text(
                                      QuranTextFormatter.toArabicDigits(
                                        (index + 1).toString(),
                                      ),
                                      style: GoogleFonts.cairo(
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? _goldLight : accent,
                                      ),
                                    ),
                                  ),
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          g.displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.cairo(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                      if (g.badgeStatus != AccountBadgeStatus.none) ...[
                                        const SizedBox(width: 4),
                                        VerificationBadgeIcon(
                                          status: g.badgeStatus,
                                          size: 16,
                                        ),
                                      ],
                                    ],
                                  ),
                                  subtitle: Text(
                                    '🌴 ${QuranTextFormatter.toArabicDigits(g.palmsCount.toString())}  •  🌳 ${QuranTextFormatter.toArabicDigits(g.treesCount.toString())}  •  🏰 ${QuranTextFormatter.toArabicDigits(g.palacesCount.toString())}  •  🤲 ${QuranTextFormatter.toArabicDigits(g.blessingsCount.toString())}',
                                    style: GoogleFonts.cairo(fontSize: 11),
                                  ),
                                  trailing: const Icon(Icons.chevron_right_rounded),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildRealmNavigatorBar(
    DhikrGardenViewModel vm,
    DhikrGardenProfile profile,
    int activeRealm,
    bool isDark,
    Color accent,
  ) {
    final totalRealms = profile.unlockedRealmsCount;
    final realmPct = profile.realmCompletionPercent(activeRealm);
    final remainingItems = profile
        .realmDhikrProgressList(activeRealm)
        .where((e) => !e.isCompleted)
        .toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                onPressed: activeRealm > 1
                    ? () => _selectRealm(activeRealm - 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 22),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(
                    () => _isRealmDetailsExpanded = !_isRealmDetailsExpanded,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${DhikrGardenProfile.realmTitleFor(activeRealm)} (${_arDigits(activeRealm)}/${_arDigits(totalRealms)})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: isDark ? _goldLight : accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: remainingItems.isEmpty
                                ? const Color(0xFF10B981).withValues(alpha: 0.18)
                                : _gold.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            remainingItems.isEmpty
                                ? '١٠٠٪ ✓'
                                : '${_arDigits(realmPct)}٪',
                            style: GoogleFonts.cairo(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: remainingItems.isEmpty
                                  ? (isDark
                                      ? const Color(0xFF6EE7B7)
                                      : const Color(0xFF047857))
                                  : (isDark ? _goldLight : accent),
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _isRealmDetailsExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: isDark ? _goldLight : accent,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                onPressed: activeRealm < totalRealms
                    ? () => _selectRealm(activeRealm + 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
              ),
            ],
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            firstCurve: Curves.easeOut,
            secondCurve: Curves.easeIn,
            sizeCurve: Curves.easeOutCubic,
            crossFadeState: _isRealmDetailsExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
              child: remainingItems.isEmpty
                  ? Text(
                      '١٠٠٪ • اكتملت هذه الروضة وتم فتح ${DhikrGardenProfile.realmTitleFor(activeRealm + 1)} بنجاح ✨',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDark ? const Color(0xFF6EE7B7) : accent,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${_arDigits(realmPct)}٪ لفتح ${DhikrGardenProfile.realmTitleFor(activeRealm + 1)} — المتبقي:',
                          textAlign: TextAlign.center,
                          softWrap: true,
                          style: GoogleFonts.cairo(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 5,
                          runSpacing: 5,
                          alignment: WrapAlignment.center,
                          children: remainingItems.map((item) {
                            final isSelected = vm.selectedDhikr == item.type;
                            return InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => vm.selectDhikr(item.type),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.06)
                                      : _gold.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isSelected
                                        ? _gold
                                        : _gold.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  '${item.type.iconEmoji} ${_arDigits(item.remaining)} ${item.type.clearRemainingLabelAr}',
                                  softWrap: true,
                                  style: GoogleFonts.cairo(
                                    fontSize: 9.8,
                                    height: 1.25,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? _goldLight
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNextMilestoneBar(
    DhikrGardenProfile profile,
    bool isDark,
    Color accent,
  ) {
    final milestone = profile.nextVisualMilestone;
    final pct = milestone.current >= milestone.target
        ? 100
        : (milestone.progress * 100).floor().clamp(0, 99);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _gold.withValues(alpha: isDark ? 0.11 : 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'الهدف القادم: ${milestone.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '${QuranTextFormatter.toArabicDigits(milestone.current.toString())} / ${QuranTextFormatter.toArabicDigits(milestone.target.toString())} (${QuranTextFormatter.toArabicDigits(pct.toString())}٪)',
                style: GoogleFonts.cairo(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? _goldLight : accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: milestone.progress,
              minHeight: 5.5,
              backgroundColor: _gold.withValues(alpha: 0.16),
              valueColor: AlwaysStoppedAnimation<Color>(
                isDark ? _goldLight : accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statCard(
    String label,
    int val,
    bool isDark, {
    String? subtitle,
    VoidCallback? onTap,
  }) {
    final child = Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _gold.withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.cairo(fontSize: 10.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            QuranTextFormatter.toArabicDigits(val.toString()),
            style: GoogleFonts.cairo(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? _goldLight : context.primaryColor,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.cairo(
                fontSize: 8.5,
                color: isDark ? const Color(0xFF67E8F9) : const Color(0xFF0E7490),
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return child;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: child,
    );
  }
}

class _SpamBanNoticeCard extends StatefulWidget {
  final DateTime banUntil;
  final Duration clockOffset;
  final int banMinutes;
  final String banReason;
  final bool isRefreshing;
  final VoidCallback onRefreshStatus;
  final VoidCallback onExpired;

  const _SpamBanNoticeCard({
    required this.banUntil,
    required this.clockOffset,
    required this.banMinutes,
    required this.banReason,
    required this.isRefreshing,
    required this.onRefreshStatus,
    required this.onExpired,
  });

  @override
  State<_SpamBanNoticeCard> createState() => _SpamBanNoticeCardState();
}

class _SpamBanNoticeCardState extends State<_SpamBanNoticeCard> {
  Timer? _timer;
  Duration _remaining = Duration.zero;
  bool _expiredNotified = false;

  @override
  void initState() {
    super.initState();
    _syncRemaining();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _syncRemaining());
  }

  @override
  void didUpdateWidget(covariant _SpamBanNoticeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.banUntil != widget.banUntil ||
        oldWidget.clockOffset != widget.clockOffset) {
      _expiredNotified = false;
      _syncRemaining();
    }
  }

  void _syncRemaining() {
    final effectiveNow = DateTime.now().add(widget.clockOffset);
    final diff = widget.banUntil.difference(effectiveNow);
    if (!diff.isNegative && diff.inSeconds > 0) {
      if (mounted) {
        setState(() => _remaining = diff);
      }
    } else {
      if (mounted) {
        setState(() => _remaining = Duration.zero);
      }
      if (!_expiredNotified) {
        _expiredNotified = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onExpired();
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalSecs = _remaining.inSeconds.clamp(0, 86400);
    final minsStr = QuranTextFormatter.toArabicDigits(
      (totalSecs ~/ 60).toString().padLeft(2, '0'),
    );
    final secsStr = QuranTextFormatter.toArabicDigits(
      (totalSecs % 60).toString().padLeft(2, '0'),
    );
    final banMinsAr =
        QuranTextFormatter.toArabicDigits(widget.banMinutes.toString());
    final reasonText = widget.banReason.trim().isNotEmpty
        ? widget.banReason.trim()
        : 'الضغط السريع المتكرر على زر التسبيح دون قراءة الذكر أو تدبّره';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.55),
          width: 1.4,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.block_rounded,
                color: Color(0xFFEF4444),
                size: 20,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'لقد تم حظرك مؤقتاً لمدة $banMinsAr دقائق',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFFB91C1C),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'السبب: $reasonText.\n'
            'النقر السريع دون قراءة الذكر لا يصح؛ الذكر عبادة باللسان والقلب لنيل الأجر كاملاً.',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 11.5,
              height: 1.55,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1F1215)
                  : Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFEF4444).withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              'سيُعاد تفعيل الذكر تلقائياً بعد: $minsStr:$secsStr',
              style: GoogleFonts.cairo(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isDark
                    ? const Color(0xFFFECACA)
                    : const Color(0xFFDC2626),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: widget.isRefreshing ? null : widget.onRefreshStatus,
            icon: widget.isRefreshing
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 16),
            label: Text(
              'التحقق من حالة الحظر',
              style: GoogleFonts.cairo(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
