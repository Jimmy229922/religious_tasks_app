import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/core/navigation/app_route_tracker.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/features/community/services/referral_verification_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/athkar/models/athkar_time_helper.dart';
import 'package:religious_tasks_app/features/athkar/screens/athkar_details_screen.dart';
import 'package:religious_tasks_app/features/athkar/screens/shared_dhikr_circles_screen.dart';
import 'package:religious_tasks_app/features/community/models/verification_badge.dart';
import 'package:religious_tasks_app/features/community/screens/community_posts_screen.dart';
import 'package:religious_tasks_app/features/tasbeeh/screens/custom_tasbeeh_screen.dart';
import 'package:religious_tasks_app/shared/widgets/app_refresh_indicator.dart';
import 'package:religious_tasks_app/shared/widgets/spam_ban_widgets.dart';
import '../models/dhikr_garden.dart';
import '../models/garden_contest.dart';
import '../services/garden_contest_service.dart';
import 'garden_contest_screen.dart';
import '../providers/dhikr_garden_view_model.dart';
import '../services/dhikr_garden_service.dart';
import '../services/garden_ambient_sound_service.dart';
import '../services/garden_theme_pack_service.dart';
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

  bool _isSharingCard = false;
  bool _isRealmDetailsExpanded = false;
  bool _isFloatingBubbleActive = false;
  int _innerTabIndex = 0;
  int _selectedRealm = 1;
  int _knownUnlockedRealms = 1;
  GardenTimeMood? _moodOverride;
  final Map<int, GlobalKey> _realmSceneKeys = <int, GlobalKey>{};

  GlobalKey _sceneKeyForRealm(int realmNumber) =>
      _realmSceneKeys.putIfAbsent(realmNumber, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _loadSavedMood();
    unawaited(DhikrGardenService.instance.consumeOverlayDeltas());
    _isFloatingBubbleActive =
        DhikrGardenService.instance.overlayActiveNotifier.value;
    DhikrGardenService.instance.overlayActiveNotifier
        .addListener(_onOverlayActiveChanged);
    if (Platform.isAndroid) {
      unawaited(DhikrGardenService.instance.refreshOverlayActiveState());
    }
    final initialUnlocked =
        DhikrGardenService.instance.myGardenNotifier.value.unlockedRealmsCount;
    _knownUnlockedRealms = initialUnlocked;
    _selectedRealm = initialUnlocked;
    unawaited(
      GardenThemePackService.instance.syncForUnlockedRealms(initialUnlocked),
    );
    unawaited(GardenContestService.instance.fetchOverview());
    GardenContestService.instance.attachLiveListener();
    DhikrGardenService.instance.attachLiveListener();
    _realmPageController = PageController(
      initialPage: (initialUnlocked - 1).clamp(0, DhikrGardenProfile.maxRealms - 1),
    );
    DhikrGardenService.instance.myGardenNotifier
        .addListener(_onGardenProfileChanged);
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && _innerTabIndex != _tabController.index) {
        setState(() => _innerTabIndex = _tabController.index);
      }
      if (_tabController.index == 1 && !_tabController.indexIsChanging) {
        final vm = Provider.of<DhikrGardenViewModel>(context, listen: false);
        if (vm.publicGardens.isEmpty && !vm.isLoadingPublic) {
          unawaited(vm.loadPublicGardens());
        }
      }
      if (_tabController.index == 2 && !_tabController.indexIsChanging) {
        unawaited(GardenContestService.instance.fetchOverview());
      }
    });
    _cooldownController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
      animationBehavior: AnimationBehavior.preserve,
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

  Future<void> _openRealmJumpDialog(int totalRealms, int activeRealm) async {
    final controller = TextEditingController(text: activeRealm.toString());
    int? chosen;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            'الانتقال السريع للروضة',
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 15.5),
          ),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'رقم الروضة (١ إلى ${_arDigits(totalRealms)})',
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (raw) {
              final n = int.tryParse(raw.trim());
              if (n != null && n >= 1 && n <= totalRealms) {
                chosen = n;
                Navigator.pop(ctx);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('إلغاء', style: GoogleFonts.cairo()),
            ),
            ElevatedButton(
              onPressed: () {
                final n = int.tryParse(controller.text.trim());
                if (n != null) {
                  chosen = n.clamp(1, totalRealms);
                }
                Navigator.pop(ctx);
              },
              child: Text('انتقال', style: GoogleFonts.cairo()),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
    if (chosen != null && mounted) {
      _selectRealm(chosen!);
    }
  }

  void _onGardenProfileChanged() {
    if (!mounted) return;
    final nextUnlocked =
        DhikrGardenService.instance.myGardenNotifier.value.unlockedRealmsCount;
    if (nextUnlocked == _knownUnlockedRealms) return;
    final expanded = nextUnlocked > _knownUnlockedRealms;
    unawaited(
      GardenThemePackService.instance.syncForUnlockedRealms(nextUnlocked),
    );
    setState(() {
      _knownUnlockedRealms = nextUnlocked;
      _selectedRealm = nextUnlocked;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_realmPageController.hasClients) return;
      final pageIdx = (nextUnlocked - 1).clamp(0, DhikrGardenProfile.maxRealms - 1);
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.embedded) {
      AppRouteTracker.instance.tagRoute(
        ModalRoute.of(context),
        AppRouteTracker.dhikrGardenRoute,
      );
    }
  }

  void _stopAmbientSoundIfPlaying() {
    if (GardenAmbientSoundService.instance.isPlayingNotifier.value) {
      unawaited(GardenAmbientSoundService.instance.setEnabled(false));
    }
  }

  void _onOverlayActiveChanged() {
    if (!mounted) return;
    final active = DhikrGardenService.instance.overlayActiveNotifier.value;
    if (_isFloatingBubbleActive != active) {
      setState(() => _isFloatingBubbleActive = active);
    }
  }

  @override
  void dispose() {
    DhikrGardenService.instance.overlayActiveNotifier
        .removeListener(_onOverlayActiveChanged);
    DhikrGardenService.instance.myGardenNotifier
        .removeListener(_onGardenProfileChanged);
    GardenContestService.instance.detachLiveListener();
    DhikrGardenService.instance.detachLiveListener();
    _stopAmbientSoundIfPlaying();
    DhikrGardenService.instance.flushLocalPersist();
    unawaited(DhikrGardenService.instance.syncWithCloud());
    _tabController.dispose();
    _realmPageController.dispose();
    _cooldownController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openTimedDailyAthkar(DhikrGardenViewModel vm) async {
    _stopAmbientSoundIfPlaying();
    final now = DateTime.now();
    final isMorning = AthkarTimeHelper.isMorningWindow(now) ||
        (!AthkarTimeHelper.isEveningWindow(now) &&
            now.hour >= 4 &&
            now.hour < 15);
    await AppRouteTracker.instance.pushNamedOrPopBackAsync(
      context: context,
      tag: AppRouteTracker.athkarRouteFor(isMorning: isMorning),
      builder: (_) => AthkarDetailsScreen(
        title: isMorning ? kAthkarMorning : kAthkarEvening,
        isMorning: isMorning,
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
    await showRequireGoogleAccountDialog(
      context,
      description:
          'يمكنك استعراض البستان بحرية، لكن للبدء في التسبيح والغرس وحفظ ذكرك في السحابة يرجى ربط حساب Google (Gmail) أولاً.',
      onLinkNow: () => unawaited(_promptGoogleLink(vm)),
    );
  }

  Future<void> _showBanDialog(DhikrGardenViewModel vm) async {
    final p = vm.myGarden;
    await showSpamBanDialog(
      context,
      scopeName: 'البستان',
      buttonLabel: 'اغرس',
      banStage: p.spamBanStage,
      isPermanentlyBanned: p.isPermanentlyBanned,
      banDurationMinutes: p.effectiveBanDurationMinutes,
    );
  }

  Future<void> _handleFloatingBubbleTap(DhikrGardenViewModel vm) async {
    if (!Platform.isAndroid) return;
    if (!vm.isAuthenticated) {
      await _showRequireGoogleDialog(vm);
      return;
    }
    if (vm.isCurrentlyBanned) {
      await _showBanDialog(vm);
      return;
    }
    final currentlyActive =
        await DhikrGardenService.instance.isGardenOverlayActive();
    if (currentlyActive) {
      await DhikrGardenService.instance.closeGardenOverlay();
      if (!mounted) return;
      setState(() => _isFloatingBubbleActive = false);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF0A3D2E),
          content: Text(
            'تم إغلاق فقاعة البستان العائمة.',
            style: GoogleFonts.cairo(
              color: _goldLight,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
      return;
    }
    final hasPerm = await DhikrGardenService.instance.hasOverlayPermission();
    if (!hasPerm) {
      if (!mounted) return;
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'فقاعة البستان العائمة 🌿',
              style: GoogleFonts.cairo(
                fontWeight: FontWeight.bold,
                fontSize: 15.5,
              ),
            ),
            content: Text(
              'لتظهر لك فقاعة البستان فوق الواتساب وباقي التطبيقات وتكمل تسبيحك بدون فتح البرنامج، يرجى تفعيل إذن «الظهور فوق التطبيقات الأخرى».',
              style: GoogleFonts.cairo(fontSize: 13, height: 1.55),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('لاحقاً', style: GoogleFonts.cairo()),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  'تفعيل الإذن',
                  style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      );
      if (openSettings == true) {
        await DhikrGardenService.instance.requestOverlayPermission();
      }
      return;
    }
    final activeRealm =
        _selectedRealm.clamp(1, vm.myGarden.unlockedRealmsCount);
    final shown = await DhikrGardenService.instance.launchGardenOverlay(
      selectedType: vm.selectedDhikr,
      realmNumber: activeRealm,
    );
    if (!mounted) return;
    setState(() => _isFloatingBubbleActive = shown);
    if (shown) {
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF0A3D2E),
          content: Text(
            '🌿 فقاعة البستان شغّالة الآن! اخرج للواتساب وكمّل تسبيحك بسهولة.',
            style: GoogleFonts.cairo(
              color: _goldLight,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }
  }

  void _handlePlantTap(DhikrGardenViewModel vm) {
    if (_isFloatingBubbleActive ||
        DhikrGardenService.instance.overlayActiveNotifier.value) {
      HapticFeedback.selectionClick();
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF0A3D2E),
          content: Text(
            'الفقاعة العائمة شغّالة الآن — سبّح منها أو اقفلها (✕) عشان ترجع تغرس من هنا.',
            style: GoogleFonts.cairo(
              color: _goldLight,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
      return;
    }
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
        unawaited(_showBanDialog(vm));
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
      if (_isFloatingBubbleActive) {
        unawaited(
          DhikrGardenService.instance.syncGardenOverlaySnapshot(
            selectedType: vm.selectedDhikr,
            realmNumber:
                _selectedRealm.clamp(1, vm.myGarden.unlockedRealmsCount),
          ),
        );
      }
    } else if (outcome.cooldownRemainingMs > 0 && !_cooldownController.isAnimating) {
      _cooldownController.duration =
          Duration(milliseconds: outcome.cooldownRemainingMs);
      _cooldownController.forward(from: 0.0);
    }
  }

  Future<void> _showHumanChallengeDialog(DhikrGardenViewModel vm) async {
    await showHumanVerificationDialog(
      context,
      scopeLabel: 'البستان',
      onVerified: vm.completeHumanCheck,
    );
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
          '💧 نهر النور وسقيا الروضات',
          profile.riverTierTitle,
          profile.challengeRiversCount > 0
              ? 'إجمالي الأنهار المفتوحة: ${QuranTextFormatter.toArabicDigits(profile.morningEveningCompletions.toString())} (منها ${QuranTextFormatter.toArabicDigits(profile.challengeRiversCount.toString())} بتحدي المليون)'
              : 'إتمام الأذكار اليومية: ${QuranTextFormatter.toArabicDigits(profile.morningEveningCompletions.toString())} مرة',
          'يُفتح النهر الأول بأذكار الصباح أو المساء، وكل ١٠٠ تسبيحة في «تحدي المليون» تفتح نهراً جديداً للروضة التالية.',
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
          '✨ نور الجمعة',
          profile.hasActiveKahfLight
              ? 'مضيء بنور سورة الكهف حتى مغرب الجمعة'
              : 'اقرأ سورة الكهف ما بين مغرب الخميس ومغرب الجمعة',
          'يُضاء بستانك بأشعة نور الجمعة حتى غروب شمس الجمعة، ويتجدد كل جمعة.',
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
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: 0.5),
                  offset: const Offset(0, -1.4),
                  blurRadius: 0,
                ),
              ],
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
                if (zone == GardenElementZone.river) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          profile.hasBaseRiver
                              ? 'تقدم النهر الجديد في تحدي المليون: ${QuranTextFormatter.toArabicDigits(profile.challengeTasbeehProgress.toString())} / ١٠٠ تسبيحة (متبقي ${QuranTextFormatter.toArabicDigits(profile.challengeTasbeehRemaining.toString())})'
                              : 'اقرأ أذكار الصباح أو المساء أولاً ليُفتح أول نهر، ثم أكمل ١٠٠ تسبيحة في تحدي المليون لكل نهر جديد.',
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (profile.hasBaseRiver) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: (profile.challengeTasbeehProgress / 100)
                                  .clamp(0.0, 1.0),
                              minHeight: 6,
                              backgroundColor: Colors.white12,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Color(0xFF38BDF8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _stopAmbientSoundIfPlaying();
                              unawaited(
                                AppRouteTracker.instance.pushNamedOrPopBackAsync(
                                  context: context,
                                  tag: AppRouteTracker.customTasbeehRoute,
                                  builder: (_) => const CustomTasbeehScreen(),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.groups_rounded,
                              size: 18,
                              color: Color(0xFF38BDF8),
                            ),
                            label: Text(
                              'إكمال الـ ١٠٠ تسبيحة في تحدي المليون 📿',
                              style: GoogleFonts.cairo(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: const Color(0xFF38BDF8)
                                    .withValues(alpha: 0.55),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ],
                      ],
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

  void _showBadgeDetails(GardenBadgeInfo badge) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final isPercent = badge.targetProgress == 100 &&
            badge.title == 'فاتح الروضات';
        final progressText = isPercent
            ? '${QuranTextFormatter.toArabicDigits(badge.currentProgress.toString())}٪ / ١٠٠٪'
            : '${QuranTextFormatter.toArabicDigits(badge.currentProgress.toString())} / ${QuranTextFormatter.toArabicDigits(badge.targetProgress.toString())}';
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C1E18) : Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: 0.55),
                  offset: const Offset(0, -1.4),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _gold.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        badge.iconEmoji,
                        style: const TextStyle(fontSize: 22),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            badge.title,
                            style: GoogleFonts.cairo(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            badge.description,
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badge.unlocked
                            ? const Color(0xFF10B981).withValues(alpha: 0.16)
                            : Colors.amber.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: badge.unlocked
                              ? const Color(0xFF10B981)
                              : _gold.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Text(
                        badge.unlocked ? 'مفتوح ✓' : 'مقفل 🔒',
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: badge.unlocked
                              ? const Color(0xFF10B981)
                              : (isDark ? _goldLight : const Color(0xFF92400E)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _gold.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'المطلوب للحصول على الوسم:',
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _gold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        badge.unlockRequirement,
                        style: GoogleFonts.cairo(
                          fontSize: 12.5,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'تقدّمك الحالي:',
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      progressText,
                      style: GoogleFonts.cairo(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: badge.unlocked
                            ? const Color(0xFF10B981)
                            : (isDark ? _goldLight : const Color(0xFF92400E)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: badge.progressRatio,
                    minHeight: 7,
                    backgroundColor: isDark ? Colors.white12 : Colors.black12,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      badge.unlocked ? const Color(0xFF10B981) : _gold,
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
    if (profile.recentBlessings.isEmpty && profile.blessingsCount <= 0) return;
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
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: 0.5),
                  offset: const Offset(0, -1.4),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '💧 غيث دعاء إخوتك لبستانك (${_arDigits(profile.blessingsCount)})',
                  style: GoogleFonts.cairo(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                if (profile.recentBlessings.isEmpty)
                  Text(
                    'وصلت لبستانك ${_arDigits(profile.blessingsCount)} من الدعوات الطيبة المباركة 🤍',
                    style: GoogleFonts.cairo(fontSize: 12.5),
                  )
                else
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
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: 0.5),
                  offset: const Offset(0, -1.4),
                  blurRadius: 0,
                ),
              ],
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
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _gold.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الاسم المعتمد: ${cur.displayName}',
                          style: GoogleFonts.cairo(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'يُعتمد هذا الاسم تلقائياً من صفحة «خواطر الخير» ويوحَّد في كامل البرنامج.',
                          style: GoogleFonts.cairo(
                            fontSize: 10.5,
                            color: Theme.of(ctx).brightness == Brightness.dark
                                ? Colors.white70
                                : Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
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
                      'إظهار بستاني في بساتين الذاكرين',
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
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      intentionCtrl.dispose();
    });
  }

  Future<ui.Image?> _captureActiveGardenScene(int activeRealm) async {
    try {
      if (_tabController.index != 0) {
        _tabController.animateTo(0);
        await Future<void>.delayed(const Duration(milliseconds: 420));
        if (!mounted) return null;
      }
      final key = _realmSceneKeys[activeRealm];
      var boundary = key?.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null || !boundary.hasSize) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return null;
        boundary = _realmSceneKeys[activeRealm]?.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
      }
      if (boundary == null || !boundary.hasSize) return null;
      return await boundary.toImage(pixelRatio: 3.0);
    } catch (e) {
      debugPrint('Capture active garden scene failed: $e');
      return null;
    }
  }

  Future<void> _shareMyGardenCard(DhikrGardenProfile profile) async {
    if (_isSharingCard) return;
    HapticFeedback.selectionClick();
    setState(() => _isSharingCard = true);
    ui.Image? sceneImage;
    try {
      final activeRealm = _selectedRealm.clamp(1, profile.unlockedRealmsCount);
      sceneImage = await _captureActiveGardenScene(activeRealm);
      final file = await GardenShareCardRenderer.renderGardenCardPng(
        profile,
        sceneImage: sceneImage,
        activeRealm: activeRealm,
      );
      final realmTitle = DhikrGardenProfile.realmTitleFor(activeRealm);
      final url = ReferralVerificationService.instance.myInviteStoreUrl;
      final msg =
          '🌴 $realmTitle في بستان الذكر بتطبيق «رفيق المسلم» (${profile.realmRankTitle})!\n'
          'حمّل التطبيق واغرس بذكرك نخلاً وقصوراً:\n$url';
      if (file != null) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(file.path)], text: msg, subject: 'بستان الذكر'),
        );
      } else {
        await SharePlus.instance.share(ShareParams(text: msg));
      }
    } finally {
      sceneImage?.dispose();
      if (mounted) {
        setState(() => _isSharingCard = false);
      }
    }
  }

  void _showDhikrHadithSheet(GardenDhikrType type) {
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
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: 0.5),
                  offset: const Offset(0, -1.4),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  type.titleAr,
                  style: GoogleFonts.cairo(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    type.hadithReference,
                    style: GoogleFonts.amiri(
                      fontSize: 16.5,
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
              Container(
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
                      height: 50,
                      child: Row(
                        children: [
                          if (!widget.embedded)
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 42,
                                minHeight: 42,
                              ),
                              onPressed: () => Navigator.maybePop(context),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                                size: 21,
                              ),
                            )
                          else
                            const SizedBox(width: 42),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'بستان الذكر التفاعلي',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.arefRuqaa(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    height: 1.08,
                                  ),
                                ),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        profile.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.cairo(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: _goldLight,
                                          height: 1.15,
                                        ),
                                      ),
                                    ),
                                    if (profile.badgeStatus !=
                                        AccountBadgeStatus.none) ...[
                                      const SizedBox(width: 3),
                                      VerificationBadgeIcon(
                                        status: profile.badgeStatus,
                                        size: 12,
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 38,
                            ),
                            tooltip: vm.isAmbientPlaying
                                ? 'إيقاف صوت الماء'
                                : 'صوت نسيم وماء هادئ',
                            onPressed: vm.toggleAmbientSound,
                            icon: Icon(
                              vm.isAmbientPlaying
                                  ? Icons.volume_up_rounded
                                  : Icons.volume_off_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 38,
                            ),
                            tooltip: 'مشاركة صورة بستاني',
                            onPressed: _isSharingCard
                                ? null
                                : () => _shareMyGardenCard(profile),
                            icon: const Icon(
                              Icons.ios_share_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 36,
                      child: ValueListenableBuilder<GardenContestOverview?>(
                        valueListenable:
                            GardenContestService.instance.overviewNotifier,
                        builder: (context, overview, _) {
                          final contest = overview?.contest;
                          final showDot = contest != null &&
                              (contest.isRegistration || contest.isActive);
                          return TabBar(
                            controller: _tabController,
                            indicatorColor: _goldLight,
                            labelColor: _goldLight,
                            unselectedLabelColor: Colors.white70,
                            labelPadding:
                                const EdgeInsets.symmetric(horizontal: 6),
                            labelStyle: GoogleFonts.cairo(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            tabs: [
                              const Tab(text: '🌿 بستاني'),
                              const Tab(text: '🌍 الذاكرين'),
                              Tab(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text('🏆 المسابقات'),
                                    if (showDot) ...[
                                      const SizedBox(width: 4),
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Color(0xFF34D399),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _KeepAliveGardenTab(
                      child: TickerMode(
                        enabled: _innerTabIndex == 0,
                        child: _buildMyGardenTab(vm, profile, isDark, accent),
                      ),
                    ),
                    _KeepAliveGardenTab(
                      child: _buildCommunityGardensTab(vm, isDark, accent),
                    ),
                    const _KeepAliveGardenTab(
                      child: GardenContestScreen(embedded: true),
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
      onRefresh: () async {
        await vm.refreshMyGarden();
        unawaited(
          GardenThemePackService.instance.syncForUnlockedRealms(
            vm.myGarden.unlockedRealmsCount,
            forceManifest: true,
          ),
        );
      },
      child: ListView(
        physics: kAppPullToRefreshPhysics,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        ValueListenableBuilder<GardenContestOverview?>(
          valueListenable: GardenContestService.instance.overviewNotifier,
          builder: (context, overview, _) {
            final contest = overview?.contest;
            if (contest == null ||
                (!contest.isRegistration &&
                    !contest.isActive &&
                    !contest.isEnded)) {
              return const SizedBox.shrink();
            }
            final joined = overview?.myEntry != null;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _tabController.animateTo(2),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      colors: isDark
                          ? const [Color(0xFF2B210B), Color(0xFF0A2E26)]
                          : const [Color(0xFF065F46), Color(0xFF0F766E)],
                    ),
                    border: Border.all(
                      color: _gold.withValues(alpha: 0.72),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Text('🏆', style: TextStyle(fontSize: 20)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              contest.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.cairo(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: _goldLight,
                              ),
                            ),
                            Text(
                              joined
                                  ? (contest.isActive
                                      ? 'مشارك ✅ • نقاطك: +${_arDigits(overview!.myEntry!.netScore)} • اضغط للترتيب'
                                      : (contest.isEnded
                                          ? 'انتهت المسابقة • جاري مراجعة النتائج وتتويج الأبطال'
                                          : 'تم تسجيلك ✅ • بانتظار بداية المسابقة'))
                                  : '${contest.statusLabelAr} • اضغط للتسجيل والفوز بألقاب فريدة',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.cairo(
                                fontSize: 10.5,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 14,
                        color: _goldLight,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Wrap(
                spacing: 5,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: isDark ? 0.14 : 0.11),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _gold.withValues(alpha: 0.42),
                      ),
                    ),
                    child: Text(
                      '${profile.realmRankTitle} • ${profile.isWateredToday ? "مسقي اليوم 💧" : "بانتظار السُقيا"}',
                      style: GoogleFonts.cairo(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isDark ? _goldLight : accent,
                      ),
                    ),
                  ),
                  if (profile.hasActiveKahfLight)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () =>
                          _showZoneDetails(GardenElementZone.light, profile),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _goldLight.withValues(alpha: 0.72),
                          ),
                        ),
                        child: Text(
                          '✨ نور الجمعة',
                          style: GoogleFonts.cairo(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isDark ? _goldLight : const Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ),
                  if (profile.blessingsCount >= activeRealm)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _showBlessingsSheet(profile),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF06B6D4).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFF67E8F9).withValues(alpha: 0.55),
                          ),
                        ),
                        child: Text(
                          '💧 غيث ${_arDigits(profile.blessingsCount - activeRealm + 1)}',
                          style: GoogleFonts.cairo(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? const Color(0xFFA5F3FC)
                                : const Color(0xFF0E7490),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (Platform.isAndroid) ...[
                  Material(
                    color: _isFloatingBubbleActive
                        ? _gold.withValues(alpha: 0.34)
                        : _gold.withValues(alpha: isDark ? 0.16 : 0.11),
                    borderRadius: BorderRadius.circular(9),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => unawaited(_handleFloatingBubbleTap(vm)),
                      child: Tooltip(
                        message: 'فقاعة التسبيح العائمة فوق التطبيقات',
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: Icon(
                            Icons.picture_in_picture_alt_rounded,
                            color: isDark ? _goldLight : accent,
                            size: 17,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Material(
                  color: _gold.withValues(alpha: isDark ? 0.16 : 0.11),
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => _openMoodPickerSheet(profile),
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Icon(
                        Icons.wb_twilight_rounded,
                        color: isDark ? _goldLight : accent,
                        size: 17,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Material(
                  color: _gold.withValues(alpha: isDark ? 0.16 : 0.11),
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () =>
                        setState(() => _contemplationMode = !_contemplationMode),
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Icon(
                        _contemplationMode
                            ? Icons.fullscreen_exit_rounded
                            : Icons.fullscreen_rounded,
                        color: isDark ? Colors.white : accent,
                        size: 17,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        RepaintBoundary(
          child: SizedBox(
            height: _contemplationMode ? 330 : 196,
            child: PageView.builder(
              controller: _realmPageController,
              allowImplicitScrolling: true,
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
                final realmNumber = index + 1;
                return RepaintBoundary(
                  key: _sceneKeyForRealm(realmNumber),
                  child: GardenSceneCanvas(
                    profile: profile,
                    height: _contemplationMode ? 330 : 196,
                    burstNonce: vm.burstNonce,
                    lastPlantedType: vm.lastPlantedType,
                    moodOverride: _moodOverride,
                    realmNumber: realmNumber,
                    isActive:
                        _innerTabIndex == 0 && realmNumber == activeRealm,
                    onZoneTap: (z) => _showZoneDetails(z, profile),
                    onBlessingsTap: () => _showBlessingsSheet(profile),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 6),
        _buildRealmNavigatorBar(vm, profile, activeRealm, isDark, accent),
        const SizedBox(height: 6),
        if (!vm.isAuthenticated)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _gold.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                const Icon(Icons.cloud_off_rounded, size: 16, color: _gold),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'اربط حساب Google (Gmail) لبدء التسبيح والغرس 🤍',
                    style: GoogleFonts.cairo(fontSize: 10.5, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: vm.isLinking ? null : () => _promptGoogleLink(vm),
                  child: Text(
                    'ربط الآن',
                    style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 11),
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
                  padding: const EdgeInsets.only(left: 5),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    label: Text(
                      chipLabel,
                      style: GoogleFonts.cairo(
                        fontSize: 10.5,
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
                    onSelected: (_) {
                      vm.selectDhikr(t);
                      unawaited(
                        DhikrGardenService.instance.syncGardenOverlaySnapshot(
                          selectedType: t,
                          realmNumber: activeRealm,
                        ),
                      );
                    },
                  ),
                );
              }),
              Padding(
                padding: const EdgeInsets.only(left: 5),
                child: ActionChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  avatar: const Icon(
                    Icons.water_drop_rounded,
                    size: 14,
                    color: Color(0xFF06B6D4),
                  ),
                  label: Text(
                    'النهر (أذكار الصباح والمساء)',
                    style: GoogleFonts.cairo(
                      fontSize: 10.5,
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
              if (profile.hasBaseRiver)
                Padding(
                  padding: const EdgeInsets.only(left: 5),
                  child: ActionChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    avatar: const Icon(
                      Icons.groups_rounded,
                      size: 14,
                      color: Color(0xFF38BDF8),
                    ),
                    label: Text(
                      'نهر الروضات (${QuranTextFormatter.toArabicDigits(profile.challengeTasbeehProgress.toString())}/١٠٠)',
                      style: GoogleFonts.cairo(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? const Color(0xFF7DD3FC)
                            : const Color(0xFF0369A1),
                      ),
                    ),
                    backgroundColor:
                        const Color(0xFF0284C7).withValues(alpha: 0.12),
                    side: BorderSide(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
                    ),
                    onPressed: () {
                      _stopAmbientSoundIfPlaying();
                      unawaited(
                        AppRouteTracker.instance.pushNamedOrPopBackAsync(
                          context: context,
                          tag: AppRouteTracker.customTasbeehRoute,
                          builder: (_) => const CustomTasbeehScreen(),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        RepaintBoundary(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: context.appCardGradient),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _gold.withValues(alpha: 0.45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (vm.isCurrentlyBanned &&
                    (profile.isPermanentlyBanned || profile.spamBanUntil != null))
                  SpamBanNoticeCard(
                    scopeName: 'البستان',
                    banUntil: profile.spamBanUntil,
                    clockOffset: vm.serverClockOffset,
                    banMinutes: profile.effectiveBanDurationMinutes,
                    banStage: profile.spamBanStage,
                    isPermanentlyBanned: profile.isPermanentlyBanned,
                    banReason: profile.lastBanReason,
                    isRefreshing: vm.isLoadingMyGarden,
                    onRefreshStatus: vm.refreshMyGarden,
                    onExpired: vm.clearExpiredBan,
                  )
                else
                  Row(
                    textDirection: TextDirection.ltr,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (selected == GardenDhikrType.ikhlas)
                              QuranTextFormatter.buildFormattedQuranText(
                                selected.dhikrPhrase,
                                textAlign: TextAlign.start,
                                badgeColor: _gold,
                                isDark: isDark,
                                baseStyle: GoogleFonts.amiri(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  height: 1.65,
                                  color: isDark ? _goldLight : accent,
                                ),
                              )
                            else
                              Text(
                                selected.dhikrPhrase,
                                style: GoogleFonts.amiri(
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.bold,
                                  height: 1.42,
                                  color: isDark ? _goldLight : accent,
                                ),
                              ),
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                if (!_isFloatingBubbleActive) ...[
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selectedProgress.isCompleted
                                            ? const Color(0xFF10B981).withValues(
                                                alpha: isDark ? 0.16 : 0.12,
                                              )
                                            : _gold.withValues(
                                                alpha: isDark ? 0.13 : 0.10,
                                              ),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: selectedProgress.isCompleted
                                              ? const Color(0xFF10B981)
                                                  .withValues(alpha: 0.55)
                                              : _gold.withValues(alpha: 0.4),
                                        ),
                                      ),
                                      child: Text(
                                        selectedProgress.isCompleted
                                            ? 'تم ✓ (${_arDigits(selectedProgress.target)}/${_arDigits(selectedProgress.target)})${selectedProgress.extraCount > 0 ? ' +${_arDigits(selectedProgress.extraCount)}' : ''}'
                                            : 'متبقي ${_arDigits(selectedProgress.remaining)} ${selected.unitLabelAr} (${_arDigits(selectedProgress.cappedCurrent)}/${_arDigits(selectedProgress.target)})',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.cairo(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: selectedProgress.isCompleted
                                              ? (isDark
                                                  ? const Color(0xFF6EE7B7)
                                                  : const Color(0xFF047857))
                                              : (isDark
                                                  ? _goldLight
                                                  : const Color(0xFF92400E)),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => _showDhikrHadithSheet(selected),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Icon(
                                      Icons.info_outline_rounded,
                                      size: 16,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (!_isFloatingBubbleActive &&
                                selected == GardenDhikrType.ikhlas) ...[
                              const SizedBox(height: 3),
                              Text(
                                'القصر القادم: ${_arDigits(profile.ikhlasRemainder)} / ١٠ قراءات',
                                style: GoogleFonts.cairo(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: _gold,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () => _handlePlantTap(vm),
                        child: AnimatedBuilder(
                          animation: _cooldownController,
                          builder: (context, _) {
                            final waiting = _cooldownController.isAnimating;
                            final completed = selectedProgress.isCompleted;
                            final needsGoogle = !vm.isAuthenticated;
                            final overlayLocked = _isFloatingBubbleActive;
                            return Opacity(
                              opacity: overlayLocked ? 0.65 : 1.0,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    width: 86,
                                    height: 86,
                                    child: CircularProgressIndicator(
                                      value: needsGoogle
                                          ? 0.0
                                          : (overlayLocked
                                              ? selectedProgress.progress
                                              : (waiting
                                                  ? _cooldownController.value
                                                  : (completed
                                                      ? 1.0
                                                      : selectedProgress.progress))),
                                      strokeWidth: 4,
                                      backgroundColor: overlayLocked
                                          ? Colors.white24
                                          : _gold.withValues(alpha: 0.18),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        overlayLocked
                                            ? Colors.white54
                                            : (waiting
                                                ? accent
                                                : (completed
                                                    ? const Color(0xFF10B981)
                                                    : _gold)),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 76,
                                    height: 76,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        colors: overlayLocked
                                            ? (isDark
                                                ? const [
                                                    Color(0xFF1F2F2B),
                                                    Color(0xFF121D1A),
                                                  ]
                                                : const [
                                                    Color(0xFF64748B),
                                                    Color(0xFF475569),
                                                  ])
                                            : (needsGoogle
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
                                                        : [
                                                            accent,
                                                            context.primaryDarkColor,
                                                          ]))),
                                      ),
                                      border: Border.all(
                                        color: overlayLocked
                                            ? Colors.white30
                                            : (completed && !needsGoogle
                                                ? const Color(0xFF10B981)
                                                : _gold),
                                        width: 1.6,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          overlayLocked
                                              ? Icons.picture_in_picture_alt_rounded
                                              : (needsGoogle
                                                  ? Icons.link_rounded
                                                  : (completed
                                                      ? Icons.check_circle_rounded
                                                      : Icons.touch_app_rounded)),
                                          color: overlayLocked
                                              ? Colors.white70
                                              : (completed && !needsGoogle
                                                  ? const Color(0xFF6EE7B7)
                                                  : _goldLight),
                                          size: 19,
                                        ),
                                        Text(
                                          overlayLocked
                                              ? 'الفقاعة'
                                              : (needsGoogle
                                                  ? 'اربط'
                                                  : (waiting
                                                      ? 'تمهّل...'
                                                      : (completed
                                                          ? 'تم ✓'
                                                          : 'اغرس'))),
                                          style: GoogleFonts.cairo(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                            height: 1.15,
                                          ),
                                        ),
                                        Text(
                                          overlayLocked
                                              ? 'نشطة'
                                              : (needsGoogle
                                                  ? 'Gmail'
                                                  : '${_arDigits(selectedProgress.cappedCurrent)}/${_arDigits(selectedProgress.target)}'),
                                          style: GoogleFonts.cairo(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: overlayLocked
                                                ? Colors.white70
                                                : (completed && !needsGoogle
                                                    ? const Color(0xFFA7F3D0)
                                                    : _goldLight),
                                            height: 1.15,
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
                if (vm.tapFeedback != null && !vm.isCurrentlyBanned) ...[
                  const SizedBox(height: 6),
                  Text(
                    vm.tapFeedback!,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.cairo(
                      fontSize: 11,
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
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? const [Color(0xFFF7D774), Color(0xFFC9971C)]
                            : const [Color(0xFFFDE68A), Color(0xFFD4AF37)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark ? _goldLight : const Color(0xFFB8860B),
                        width: 1.1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _gold.withValues(alpha: isDark ? 0.35 : 0.30),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => _openPreferencesDialog(vm),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.edit_note_rounded,
                                size: 17,
                                color: Color(0xFF064E3B),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'تخصيص النية والخصوصية',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: GoogleFonts.cairo(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF064E3B),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (vm.myGarden.intentionBanner.trim().isEmpty)
                    PositionedDirectional(
                      top: -3,
                      end: -2,
                      child: IgnorePointer(
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.6),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  _stopAmbientSoundIfPlaying();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SharedDhikrCirclesScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.groups_rounded, size: 16),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'حلقات الصدقة الجارية',
                    maxLines: 1,
                    softWrap: false,
                    style: GoogleFonts.cairo(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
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
              subtitle: 'أذكار + كل ١٠٠ تسبيحة',
              onTap: () => _showZoneDetails(GardenElementZone.river, profile),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(
              'أوسمة البستان',
              style: GoogleFonts.cairo(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 6),
            Text(
              '(اضغط على أي وسم لمعرفة شروطه)',
              style: GoogleFonts.cairo(
                fontSize: 10.5,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: profile.badges.map((b) {
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _showBadgeDetails(b),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: b.unlocked
                        ? _gold.withValues(alpha: 0.16)
                        : (isDark ? Colors.white10 : Colors.grey.shade200),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: b.unlocked
                          ? _gold
                          : (isDark ? Colors.white12 : Colors.black12),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${b.iconEmoji} ${b.title}',
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: b.unlocked
                              ? (isDark ? _goldLight : accent)
                              : (isDark ? Colors.white60 : Colors.black54),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        b.unlocked
                            ? Icons.check_circle_rounded
                            : Icons.info_outline_rounded,
                        size: 13,
                        color: b.unlocked
                            ? const Color(0xFF10B981)
                            : (isDark ? Colors.white38 : Colors.black38),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        Text(
          '✨ مشهد تخيلي للتشجيع على ذكر الله — «فِيهَا مَا لَا عَيْنٌ رَأَتْ وَلَا أُذُنٌ سَمِعَتْ»',
          textAlign: TextAlign.center,
          style: GoogleFonts.cairo(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white54 : Colors.black54,
          ),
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
      ('all_time', 'السبّاقون دائماً 👑'),
      ('recent', 'الأحدث ✨'),
      ('weekly', 'فرسان الأسبوع 🏆'),
      ('overall', 'الأعلى غرساً 🌴'),
      ('palaces', 'أهل القصور 🏰'),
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
                          child: _buildPublicGardensList(
                            vm,
                            isDark,
                            accent,
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildPublicGardensList(
    DhikrGardenViewModel vm,
    bool isDark,
    Color accent,
  ) {
    final gardens = vm.publicGardens;
    final showTopPodium = vm.searchQuery.trim().isEmpty &&
        vm.activeBoard != 'recent' &&
        gardens.isNotEmpty;
    final extraFooter = vm.hasMorePublicGardens ? 1 : 0;

    if (!showTopPodium) {
      return ListView.builder(
        physics: kAppPullToRefreshPhysics,
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        itemCount: gardens.length + extraFooter,
        itemBuilder: (context, index) {
          if (index >= gardens.length) {
            return _buildLoadMorePublicGardensButton(vm, isDark, accent);
          }
          return _buildStandardPublicGardenTile(
            gardens[index],
            index + 1,
            vm.activeBoard,
            isDark,
            accent,
          );
        },
      );
    }

    final topThree = gardens.take(3).toList(growable: false);
    final rest = gardens.skip(3).toList(growable: false);

    return ListView.builder(
      physics: kAppPullToRefreshPhysics,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      itemCount: rest.length + 1 + extraFooter,
      itemBuilder: (context, index) {
        if (index == 0) {
          return RepaintBoundary(
            child: _buildTopThreePodium(
              topThree,
              vm.activeBoard,
              isDark,
              accent,
            ),
          );
        }
        if (index - 1 >= rest.length) {
          return _buildLoadMorePublicGardensButton(vm, isDark, accent);
        }
        final g = rest[index - 1];
        return _buildStandardPublicGardenTile(
          g,
          index + 3,
          vm.activeBoard,
          isDark,
          accent,
        );
      },
    );
  }

  Widget _buildLoadMorePublicGardensButton(
    DhikrGardenViewModel vm,
    bool isDark,
    Color accent,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Center(
        child: OutlinedButton.icon(
          onPressed: vm.isLoadingMorePublic ? null : vm.loadMorePublicGardens,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
            side: BorderSide(color: _gold.withValues(alpha: 0.65)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: vm.isLoadingMorePublic
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: isDark ? _goldLight : accent,
                  ),
                )
              : Icon(
                  Icons.expand_more_rounded,
                  color: isDark ? _goldLight : accent,
                ),
          label: Text(
            vm.isLoadingMorePublic ? 'جاري التحميل...' : 'عرض المزيد من البساتين',
            style: GoogleFonts.cairo(
              fontWeight: FontWeight.bold,
              fontSize: 12.5,
              color: isDark ? _goldLight : accent,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopThreePodium(
    List<DhikrGardenProfile> topThree,
    String board,
    bool isDark,
    Color accent,
  ) {
    final first = topThree[0];
    final second = topThree.length > 1 ? topThree[1] : null;
    final third = topThree.length > 2 ? topThree[2] : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 14, top: 2),
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0xFF0E2924), Color(0xFF0B1722)]
              : const [Color(0xFFFDF8EA), Color(0xFFF2FBF7)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.5 : 0.45),
          width: 1.25,
        ),
        boxShadow: [
          BoxShadow(
            color: _gold.withValues(alpha: isDark ? 0.14 : 0.12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.workspace_premium_rounded, color: _gold, size: 17),
              const SizedBox(width: 6),
              Text(
                'صدارة بساتين الذاكرين',
                style: GoogleFonts.cairo(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? _goldLight : const Color(0xFF92400E),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.workspace_premium_rounded, color: _gold, size: 17),
            ],
          ),
          const SizedBox(height: 10),
          if (second == null)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 210),
                child: _buildPodiumCard(
                  first,
                  rank: 1,
                  board: board,
                  isDark: isDark,
                  accent: accent,
                ),
              ),
            )
          else if (third == null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  flex: 11,
                  child: _buildPodiumCard(
                    first,
                    rank: 1,
                    board: board,
                    isDark: isDark,
                    accent: accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 10,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: _buildPodiumCard(
                      second,
                      rank: 2,
                      board: board,
                      isDark: isDark,
                      accent: accent,
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  flex: 10,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: _buildPodiumCard(
                      second,
                      rank: 2,
                      board: board,
                      isDark: isDark,
                      accent: accent,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  flex: 12,
                  child: _buildPodiumCard(
                    first,
                    rank: 1,
                    board: board,
                    isDark: isDark,
                    accent: accent,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  flex: 10,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 30),
                    child: _buildPodiumCard(
                      third,
                      rank: 3,
                      board: board,
                      isDark: isDark,
                      accent: accent,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildPodiumCard(
    DhikrGardenProfile g, {
    required int rank,
    required String board,
    required bool isDark,
    required Color accent,
  }) {
    final Color primaryMetal;
    final Color secondaryMetal;
    final List<Color> bgColors;
    final String medalEmoji;
    final String rankTitle;
    final double verticalPad;

    if (rank == 1) {
      primaryMetal = const Color(0xFFD4AF37);
      secondaryMetal = const Color(0xFFFDE68A);
      bgColors = isDark
          ? const [Color(0xFF28200D), Color(0xFF142721)]
          : const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)];
      medalEmoji = '👑';
      rankTitle = 'المركز ١';
      verticalPad = 12;
    } else if (rank == 2) {
      primaryMetal = const Color(0xFF94A3B8);
      secondaryMetal = const Color(0xFFE2E8F0);
      bgColors = isDark
          ? const [Color(0xFF1E293B), Color(0xFF111927)]
          : const [Color(0xFFF8FAFC), Color(0xFFE2E8F0)];
      medalEmoji = '🥈';
      rankTitle = 'المركز ٢';
      verticalPad = 10;
    } else {
      primaryMetal = const Color(0xFFCD7F32);
      secondaryMetal = const Color(0xFFFDBA74);
      bgColors = isDark
          ? const [Color(0xFF291B12), Color(0xFF171311)]
          : const [Color(0xFFFFF7ED), Color(0xFFFED7AA)];
      medalEmoji = '🥉';
      rankTitle = 'المركز ٣';
      verticalPad = 9;
    }

    final String metricLabel = switch (board) {
      'weekly' =>
        '✨ ${_arDigits(g.weeklyPoints)} أسبوعي',
      'overall' =>
        '🌱 ${_arDigits(g.totalPlantings)} غرساً',
      'palaces' =>
        '🏰 ${_arDigits(g.palacesCount)} قصر',
      _ => '✨ ${_arDigits(g.totalScore)} نقطة',
    };

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GardenVisitScreen(
              ownerUserId: g.userId,
              initialDisplayName: g.displayName,
            ),
          ),
        ),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 7, vertical: verticalPad),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: bgColors,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: primaryMetal.withValues(alpha: rank == 1 ? 0.85 : 0.65),
              width: rank == 1 ? 1.6 : 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: primaryMetal.withValues(
                  alpha: rank == 1 ? (isDark ? 0.24 : 0.2) : 0.1,
                ),
                blurRadius: rank == 1 ? 12 : 6,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                medalEmoji,
                style: TextStyle(fontSize: rank == 1 ? 24 : 20, height: 1.1),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      primaryMetal.withValues(alpha: isDark ? 0.35 : 0.24),
                      secondaryMetal.withValues(alpha: isDark ? 0.22 : 0.35),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: primaryMetal.withValues(alpha: 0.6),
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    rankTitle,
                    style: GoogleFonts.cairo(
                      fontSize: rank == 1 ? 10.5 : 9.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? secondaryMetal : const Color(0xFF1F2937),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      g.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: rank == 1 ? 12.5 : 11,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  if (g.badgeStatus != AccountBadgeStatus.none) ...[
                    const SizedBox(width: 3),
                    VerificationBadgeIcon(
                      status: g.badgeStatus,
                      size: rank == 1 ? 14 : 12,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                decoration: BoxDecoration(
                  color: (isDark ? Colors.black : Colors.white)
                      .withValues(alpha: isDark ? 0.28 : 0.72),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: primaryMetal.withValues(alpha: 0.35),
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    metricLabel,
                    style: GoogleFonts.cairo(
                      fontSize: rank == 1 ? 10.5 : 9.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? secondaryMetal : accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '🌿 ${_arDigits(g.unlockedRealmsCount)} روضة • 🏰 ${_arDigits(g.palacesCount)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.cairo(
                  fontSize: 9.5,
                  color: isDark ? Colors.white70 : Colors.black54,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStandardPublicGardenTile(
    DhikrGardenProfile g,
    int rankNumber,
    String board,
    bool isDark,
    Color accent,
  ) {
    final String boardHighlight = switch (board) {
      'weekly' => '✨ ${_arDigits(g.weeklyPoints)} أسبوعي',
      'overall' => '🌱 ${_arDigits(g.totalPlantings)} غرساً',
      'palaces' => '🏰 ${_arDigits(g.palacesCount)} قصر',
      _ => '✨ ${_arDigits(g.totalScore)} نقطة',
    };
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
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(18),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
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
              QuranTextFormatter.toArabicDigits(rankNumber.toString()),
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
            '$boardHighlight  •  🌿 ${_arDigits(g.unlockedRealmsCount)} روضة  •  🌴 ${_arDigits(g.palmsCount)}  •  🌳 ${_arDigits(g.treesCount)}  •  🏰 ${_arDigits(g.palacesCount)}  •  🤲 ${_arDigits(g.blessingsCount)}',
            style: GoogleFonts.cairo(fontSize: 11),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
      ),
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
    final hasRiver = profile.hasRealmRiver(activeRealm);
    final onlyRiverMissing = remainingItems.isEmpty && !hasRiver;
    final allDone = remainingItems.isEmpty && hasRiver;
    final milestone = profile.nextVisualMilestone;
    final milestonePct = milestone.current >= milestone.target
        ? 100
        : (milestone.progress * 100).floor().clamp(0, 99);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                padding: EdgeInsets.zero,
                onPressed: activeRealm > 1
                    ? () => _selectRealm(activeRealm - 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(
                    () => _isRealmDetailsExpanded = !_isRealmDetailsExpanded,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: ValueListenableBuilder<int>(
                            valueListenable: GardenThemePackService
                                .instance.packVersionNotifier,
                            builder: (context, _, __) {
                              return Text(
                                '${DhikrGardenProfile.realmTitleFor(activeRealm)} (${_arDigits(activeRealm)}/${_arDigits(totalRealms)})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.cairo(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? _goldLight : accent,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: allDone
                                ? const Color(0xFF10B981).withValues(alpha: 0.18)
                                : (onlyRiverMissing
                                    ? const Color(0xFF0284C7)
                                        .withValues(alpha: 0.18)
                                    : _gold.withValues(alpha: 0.16)),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            allDone
                                ? '١٠٠٪ ✓'
                                : (onlyRiverMissing
                                    ? '💧 متبقي النهر'
                                    : '${_arDigits(realmPct)}٪'),
                            style: GoogleFonts.cairo(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: allDone
                                  ? (isDark
                                      ? const Color(0xFF6EE7B7)
                                      : const Color(0xFF047857))
                                  : (onlyRiverMissing
                                      ? (isDark
                                          ? const Color(0xFF7DD3FC)
                                          : const Color(0xFF0369A1))
                                      : (isDark ? _goldLight : accent)),
                            ),
                          ),
                        ),
                        Icon(
                          _isRealmDetailsExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: isDark ? _goldLight : accent,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                padding: EdgeInsets.zero,
                onPressed: activeRealm < totalRealms
                    ? () => _selectRealm(activeRealm + 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              if (totalRealms > 4)
                IconButton(
                  tooltip: 'الانتقال لروضة محددة',
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  padding: EdgeInsets.zero,
                  onPressed: () => _openRealmJumpDialog(totalRealms, activeRealm),
                  icon: Icon(
                    Icons.tag_rounded,
                    size: 16,
                    color: isDark ? _goldLight : accent,
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 1, 6, 3),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'الهدف القادم: ${milestone.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.cairo(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                    Text(
                      '${_arDigits(milestone.current)}/${_arDigits(milestone.target)} (${_arDigits(milestonePct)}٪)',
                      style: GoogleFonts.cairo(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? _goldLight : accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2.5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: milestone.progress,
                    minHeight: 3.5,
                    backgroundColor: _gold.withValues(alpha: 0.16),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isDark ? _goldLight : accent,
                    ),
                  ),
                ),
              ],
            ),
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
              child: allDone
                  ? Text(
                      activeRealm >= DhikrGardenProfile.maxRealms
                          ? '١٠٠٪ • مبارك! أتممت الروضات كلها (${_arDigits(DhikrGardenProfile.maxRealms)}) ✨'
                          : '١٠٠٪ • اكتملت هذه الروضة وتم فتح ${DhikrGardenProfile.realmTitleFor(activeRealm + 1)} بنجاح ✨',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDark ? const Color(0xFF6EE7B7) : accent,
                      ),
                    )
                  : onlyRiverMissing
                      ? Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0284C7)
                                .withValues(alpha: isDark ? 0.16 : 0.10),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFF38BDF8)
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                activeRealm >= DhikrGardenProfile.maxRealms
                                    ? '💧 أتممت جميع الأذكار — متبقي فتح النهر فقط!'
                                    : '💧 أتممت جميع الأذكار — متبقي فتح النهر لفتح ${DhikrGardenProfile.realmTitleFor(activeRealm + 1)}',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.cairo(
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? const Color(0xFF7DD3FC)
                                      : const Color(0xFF0369A1),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                profile.hasBaseRiver
                                    ? 'يمكنك فتح النهر بإتمام أذكار الصباح والمساء أو بإكمال ١٠٠ تسبيحة (الصلاة على النبي ﷺ) في تحدي المليون (تقدمك: ${_arDigits(profile.challengeTasbeehProgress)}/١٠٠).'
                                    : 'يمكنك فتح النهر عن طريق إتمام أذكار الصباح والمساء أو عن طريق الصلاة على النبي ﷺ في تحدي المليون.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.cairo(
                                  fontSize: 10,
                                  height: 1.45,
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.88)
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        unawaited(_openTimedDailyAthkar(vm)),
                                    icon: const Icon(
                                      Icons.wb_twilight_rounded,
                                      size: 14,
                                      color: Color(0xFF38BDF8),
                                    ),
                                    label: Text(
                                      'أذكار الصباح والمساء',
                                      style: GoogleFonts.cairo(
                                        fontSize: 10.2,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      side: BorderSide(
                                        color: const Color(0xFF38BDF8)
                                            .withValues(alpha: 0.55),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      _stopAmbientSoundIfPlaying();
                                      unawaited(
                                        AppRouteTracker.instance
                                            .pushNamedOrPopBackAsync(
                                          context: context,
                                          tag: AppRouteTracker
                                              .customTasbeehRoute,
                                          builder: (_) =>
                                              const CustomTasbeehScreen(),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.groups_rounded,
                                      size: 14,
                                      color: Color(0xFF38BDF8),
                                    ),
                                    label: Text(
                                      'الصلاة على النبي ﷺ (تحدي المليون)',
                                      style: GoogleFonts.cairo(
                                        fontSize: 10.2,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      side: BorderSide(
                                        color: const Color(0xFF38BDF8)
                                            .withValues(alpha: 0.55),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              activeRealm >= DhikrGardenProfile.maxRealms
                                  ? '${_arDigits(realmPct)}٪ لإتمام الروضة ${_arDigits(DhikrGardenProfile.maxRealms)} — المتبقي:'
                                  : '${_arDigits(realmPct)}٪ لفتح ${DhikrGardenProfile.realmTitleFor(activeRealm + 1)} — المتبقي:',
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
                              children: [
                                ...remainingItems.map((item) {
                                  final isSelected =
                                      vm.selectedDhikr == item.type;
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () {
                                      vm.selectDhikr(item.type);
                                      unawaited(
                                        DhikrGardenService.instance
                                            .syncGardenOverlaySnapshot(
                                          selectedType: item.type,
                                          realmNumber: activeRealm,
                                        ),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.06)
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
                                }),
                                if (!hasRiver)
                                  InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => _showZoneDetails(
                                      GardenElementZone.river,
                                      profile,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0284C7)
                                            .withValues(
                                                alpha: isDark ? 0.16 : 0.10),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: const Color(0xFF38BDF8)
                                              .withValues(alpha: 0.5),
                                        ),
                                      ),
                                      child: Text(
                                        '💧 ١ نهر (أذكار الصباح والمساء أو تحدي المليون)',
                                        softWrap: true,
                                        style: GoogleFonts.cairo(
                                          fontSize: 9.8,
                                          height: 1.25,
                                          fontWeight: FontWeight.w700,
                                          color: isDark
                                              ? const Color(0xFF7DD3FC)
                                              : const Color(0xFF0369A1),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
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

class _KeepAliveGardenTab extends StatefulWidget {
  final Widget child;
  const _KeepAliveGardenTab({required this.child});

  @override
  State<_KeepAliveGardenTab> createState() => _KeepAliveGardenTabState();
}

class _KeepAliveGardenTabState extends State<_KeepAliveGardenTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
