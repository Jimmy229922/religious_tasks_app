import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/core/services/backup_service.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/features/athkar/providers/athkar_view_model.dart';
import 'package:religious_tasks_app/features/community/screens/community_posts_screen.dart';
import 'package:religious_tasks_app/features/notifications_center/providers/notifications_center_view_model.dart';
import 'package:religious_tasks_app/features/tasks/providers/tasks_view_model.dart';
import 'package:religious_tasks_app/features/tasks/screens/tasks_screen.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';

class _OnboardingSlideData {
  final String imagePath;
  final String eyebrow;
  final String title;
  final String subtitle;
  final List<String> chips;

  const _OnboardingSlideData({
    required this.imagePath,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.chips,
  });
}

class WelcomeIntroScreen extends StatefulWidget {
  final ThemeProvider themeProvider;
  final bool authOnly;

  const WelcomeIntroScreen({
    super.key,
    required this.themeProvider,
    this.authOnly = false,
  });

  @override
  State<WelcomeIntroScreen> createState() => _WelcomeIntroScreenState();
}

class _WelcomeIntroScreenState extends State<WelcomeIntroScreen> {
  static const String welcomeCompletedKey = 'welcome_intro_completed_v1';
  static const Color _bgTop = Color(0xFF0A2922);
  static const Color _bgBottom = Color(0xFF061512);
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  static const List<_OnboardingSlideData> _slides = [
    _OnboardingSlideData(
      imagePath: 'assets/images/onboarding/onboarding_1.webp',
      eyebrow: 'عباداتك في وقتها',
      title: 'مواقيت الصلاة والقرآن',
      subtitle:
          'أذان دقيق وتنبيهات في وقتها، مع مصحف مريح وختمة متكاملة ترافقك كل يوم.',
      chips: ['🕌 أذان دقيق', '📖 ختمة القرآن', '🧭 اتجاه القبلة'],
    ),
    _OnboardingSlideData(
      imagePath: 'assets/images/onboarding/onboarding_2.webp',
      eyebrow: 'اغرس لنفسك في الجنة',
      title: 'بستان الذكر وتحدي المليون',
      subtitle:
          'اغرس نخيلك وقصورك بالذكر اليومي في بستانك الخاص وشارك في تحدي المليون.',
      chips: ['🌴 روضات متجددة', '🏰 قصور الإخلاص', '🌸 تحدي المليون'],
    ),
    _OnboardingSlideData(
      imagePath: 'assets/images/onboarding/onboarding_3.webp',
      eyebrow: 'ذِكرٌ لا ينقطع',
      title: 'أذكارك وخواطر الخير',
      subtitle:
          'الأيقونة العائمة وحصن المسلم، ومجتمع دافئ لنشر الخير وحلقات الصدقة الجارية.',
      chips: ['✨ أيقونة عائمة', '🤍 خواطر الخير', '🤲 صدقة جارية'],
    ),
  ];

  final PageController _pageController = PageController();

  int _currentPage = 0;
  bool _isGoogleBusy = false;
  bool _isContinuing = false;
  String? _authError;

  bool get _isOnAuthPage => widget.authOnly || _currentPage == _slides.length;
  bool get _isBusy => _isGoogleBusy || _isContinuing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      const MethodChannel('religious_tasks_app/native_adhan')
          .invokeMethod<void>('hideNativeSplash')
          .catchError((_) {});
      if (!widget.authOnly) {
        _precacheSlides();
      } else {
        precacheImage(
          const ResizeImage(
            AssetImage('assets/icon/app_icon_dark.webp'),
            width: 300,
            height: 300,
          ),
          context,
        );
      }
    });
  }

  void _precacheSlides() {
    if (!mounted) return;
    for (final slide in _slides) {
      precacheImage(
        ResizeImage(AssetImage(slide.imagePath), width: 720),
        context,
      );
    }
    precacheImage(
      const ResizeImage(
        AssetImage('assets/icon/app_icon_dark.webp'),
        width: 300,
        height: 300,
      ),
      context,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int target) {
    final clamped = target.clamp(0, _slides.length);
    if (!_pageController.hasClients) return;
    HapticFeedback.selectionClick();
    _pageController.animateToPage(
      clamped,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isBusy) return;
    setState(() {
      _isGoogleBusy = true;
      _authError = null;
    });
    try {
      final email = await BackupService.selectGoogleAccount(
        autoRestoreLatest: true,
      );
      if (!mounted) return;
      if (email != null && email.isNotEmpty) {
        await _reloadStateAfterSignIn();
        if (!mounted) return;
        await ensureCommunityDisplayNameIfMissing(context, forceRefresh: true);
        if (!mounted) return;
        await _completeIntroAndProceed(signedIn: true);
      } else {
        setState(() {
          _authError =
              'لم يكتمل تسجيل الدخول بحساب Google. يمكنك المحاولة مجدداً.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _authError =
            'تعذر الاتصال بحساب Google حالياً. تحقق من الشبكة وحاول مجدداً.';
      });
    } finally {
      if (mounted) {
        setState(() => _isGoogleBusy = false);
      }
    }
  }

  Future<void> _reloadStateAfterSignIn() async {
    try {
      await widget.themeProvider.reloadPreferences();
    } catch (_) {}
    if (!mounted) return;
    try {
      await Future.wait([
        Provider.of<TasksViewModel>(context, listen: false).refreshAll(),
        Provider.of<AthkarViewModel>(context, listen: false).loadDailyData(),
      ]);
    } catch (_) {}
    unawaited(AppNotificationService().syncRecurringSchedules());
    if (!mounted) return;
    try {
      unawaited(
        Provider.of<NotificationsCenterViewModel>(context, listen: false)
            .refreshNotifications(force: true),
      );
    } catch (_) {}
  }

  Future<void> _completeIntroAndProceed({bool signedIn = false}) async {
    if (_isContinuing) return;
    setState(() => _isContinuing = true);
    try {
      final prefs = await (StorageService.isInitialized
          ? Future<SharedPreferences>.value(StorageService.instance.prefs)
          : SharedPreferences.getInstance());
      await prefs.setBool(welcomeCompletedKey, true);
      await prefs.setBool('onboarding_completed', true);
      if (!mounted) return;

      if (widget.authOnly && signedIn && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
        return;
      }

      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              TasksScreen(themeProvider: widget.themeProvider),
          transitionsBuilder:
              (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 300),
        ),
        (route) => false,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isContinuing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final isCompactHeight = screenSize.height < 700;
    final isTablet = screenSize.width >= 600;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: _bgBottom,
          extendBodyBehindAppBar: true,
          body: Stack(
            children: [
              Positioned.fill(
                child: widget.authOnly
                    ? _buildAuthBackground()
                    : PageView.builder(
                        controller: _pageController,
                        dragStartBehavior: DragStartBehavior.down,
                        physics: const BouncingScrollPhysics(),
                        itemCount: _slides.length + 1,
                        onPageChanged: (idx) {
                          HapticFeedback.selectionClick();
                          setState(() => _currentPage = idx);
                        },
                        itemBuilder: (context, index) {
                          if (index < _slides.length) {
                            return _buildFullScreenSlide(
                              _slides[index],
                              screenSize: screenSize,
                              isCompactHeight: isCompactHeight,
                              isTablet: isTablet,
                            );
                          }
                          return Stack(
                            children: [
                              Positioned.fill(child: _buildAuthBackground()),
                              SafeArea(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 48),
                                  child: _buildAuthPage(isTablet: isTablet),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              if (widget.authOnly)
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: _buildAuthPage(isTablet: isTablet),
                  ),
                ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: _buildTopBar(),
                ),
              ),
              if (!_isOnAuthPage)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: _buildIntroBottomBar(
                      isCompactHeight: isCompactHeight,
                      isTablet: isTablet,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAuthBackground() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_bgTop, _bgBottom],
        ),
      ),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _OnboardingLatticePainter(
            color: _gold.withValues(alpha: 0.055),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final showBackFromSlides = !widget.authOnly && _currentPage > 0;
    final showPopBack = widget.authOnly && Navigator.of(context).canPop();
    return SizedBox(
      height: 54,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            if (showBackFromSlides || showPopBack)
              _buildGlassNavPill(
                onTap: _isBusy
                    ? null
                    : () {
                        if (showPopBack) {
                          Navigator.of(context).pop(false);
                        } else {
                          _goToPage(_currentPage - 1);
                        }
                      },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.arrow_back_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'رجوع',
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              )
            else
              const SizedBox(width: 68),
            const Spacer(),
            Text(
              kAppName,
              style: GoogleFonts.arefRuqaa(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: _goldLight,
                shadows: const [
                  Shadow(
                    color: Colors.black87,
                    offset: Offset(0, 2),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
            const Spacer(),
            if (!_isOnAuthPage)
              _buildGlassNavPill(
                onTap: () => _goToPage(_slides.length),
                child: Text(
                  'تخطي',
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: _goldLight,
                  ),
                ),
              )
            else
              const SizedBox(width: 68),
          ],
        ),
      ),
    );
  }

  Widget _buildGlassNavPill({
    required Widget child,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: _bgBottom.withValues(alpha: 0.56),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: _gold.withValues(alpha: 0.42),
              width: 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildFullScreenSlide(
    _OnboardingSlideData slide, {
    required Size screenSize,
    required bool isCompactHeight,
    required bool isTablet,
  }) {
    final safePadding = MediaQuery.paddingOf(context);
    final bottomReserve = (isCompactHeight ? 114.0 : 128.0) + safePadding.bottom;
    final topReserve = safePadding.top + 56.0;
    final titleSize = isTablet
        ? 38.0
        : (screenSize.width * 0.088).clamp(27.0, 35.0);
    final subtitleSize = isCompactHeight ? 13.0 : (isTablet ? 15.5 : 14.0);
    final chipFontSize = isCompactHeight ? 10.5 : 11.2;

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: Image.asset(
            slide.imagePath,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            cacheWidth: 720,
            gaplessPlayback: true,
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x7A04120E),
                Color(0x0004120E),
                Color(0x00061512),
                Color(0xCC061512),
                Color(0xF2061512),
                Color(0xFF061512),
              ],
              stops: [0.0, 0.17, 0.44, 0.66, 0.82, 1.0],
            ),
          ),
        ),
        if (isTablet)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0x99061512),
                  Color(0x00061512),
                  Color(0x00061512),
                  Color(0x99061512),
                ],
                stops: [0.0, 0.22, 0.78, 1.0],
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            isTablet ? 36 : 22,
            topReserve,
            isTablet ? 36 : 22,
            bottomReserve,
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isTablet ? 520 : double.infinity,
              ),
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _goldLight.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Text(
                        slide.eyebrow,
                        style: GoogleFonts.cairo(
                          fontSize: isCompactHeight ? 10.5 : 11.5,
                          fontWeight: FontWeight.bold,
                          color: _goldLight,
                        ),
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 8 : 12),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        slide.title,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: GoogleFonts.arefRuqaa(
                          fontSize: titleSize,
                          fontWeight: FontWeight.bold,
                          color: _goldLight,
                          height: 1.2,
                          shadows: const [
                            Shadow(
                              color: Colors.black87,
                              offset: Offset(0, 3),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 6 : 9),
                    Text(
                      slide.subtitle,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: subtitleSize,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.9),
                        height: 1.6,
                      ),
                    ),
                    SizedBox(height: isCompactHeight ? 12 : 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 7,
                      runSpacing: 7,
                      children: slide.chips.map((chip) {
                        return Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isCompactHeight ? 10 : 12,
                            vertical: isCompactHeight ? 4.5 : 5.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0A241D)
                                .withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: _gold.withValues(alpha: 0.62),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            chip,
                            style: GoogleFonts.cairo(
                              fontSize: chipFontSize,
                              fontWeight: FontWeight.bold,
                              color: _goldLight,
                            ),
                          ),
                        );
                      }).toList(growable: false),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIntroBottomBar({
    required bool isCompactHeight,
    required bool isTablet,
  }) {
    final isLastSlide = _currentPage == _slides.length - 1;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isTablet ? 480 : double.infinity,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            isCompactHeight ? 6 : 10,
            22,
            isCompactHeight ? 14 : 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_slides.length, (index) {
                  final active = index == _currentPage;
                  return GestureDetector(
                    onTap: () => _goToPage(index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: active ? 28 : 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: active
                            ? _gold
                            : Colors.white.withValues(alpha: 0.34),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: active
                            ? [
                                BoxShadow(
                                  color: _gold.withValues(alpha: 0.5),
                                  blurRadius: 8,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  );
                }),
              ),
              SizedBox(height: isCompactHeight ? 12 : 16),
              SizedBox(
                width: double.infinity,
                height: isCompactHeight ? 48 : 52,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_goldLight, _gold],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: _gold.withValues(alpha: 0.34),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: const Color(0xFF041D16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    onPressed: () => _goToPage(_currentPage + 1),
                    icon: Icon(
                      isLastSlide
                          ? Icons.login_rounded
                          : Icons.arrow_forward_rounded,
                      size: 20,
                    ),
                    label: Text(
                      isLastSlide ? 'ابدأ رحلتك الآن' : 'التالي',
                      style: GoogleFonts.cairo(
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAuthPage({required bool isTablet}) {
    final canPop = widget.authOnly && Navigator.of(context).canPop();
    return LayoutBuilder(
      builder: (context, constraints) {
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isTablet ? 460 : double.infinity,
            ),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 40).clamp(0.0, 2000.0),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 108,
                        height: 108,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF0A241D),
                          border: Border.all(color: _gold, width: 2.2),
                          boxShadow: [
                            BoxShadow(
                              color: _gold.withValues(alpha: 0.28),
                              blurRadius: 24,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/icon/app_icon_dark.webp',
                            fit: BoxFit.cover,
                            cacheWidth: 300,
                            cacheHeight: 300,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'أهلاً بك في $kAppName',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: GoogleFonts.arefRuqaa(
                          fontSize: 31,
                          fontWeight: FontWeight.bold,
                          color: _goldLight,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'سجّل دخولك بحساب Google لحفظ بستانك وتحدي المليون ومزامنة عباداتك تلقائياً على أي جهاز',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: 13.5,
                        color: Colors.white70,
                        height: 1.65,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A241D).withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _gold.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        children: [
                          _buildBenefitRow(
                            Icons.cloud_done_rounded,
                            'نسخ احتياطي تلقائي واستعادة سريعة لعباداتك',
                          ),
                          const SizedBox(height: 8),
                          _buildBenefitRow(
                            Icons.park_rounded,
                            'تفعيل بستان الذكر، تحدي المليون، وخواطر الخير',
                          ),
                          const SizedBox(height: 8),
                          _buildBenefitRow(
                            Icons.verified_user_rounded,
                            'دخول آمن بضغطة واحدة بدون حفظ كلمات مرور',
                          ),
                        ],
                      ),
                    ),
                    if (_authError != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFFF87171).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color:
                                const Color(0xFFF87171).withValues(alpha: 0.55),
                          ),
                        ),
                        child: Text(
                          _authError!,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFF87171),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    SizedBox(
                      height: 56,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_goldLight, _gold],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: _gold.withValues(alpha: 0.34),
                              blurRadius: 16,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: const Color(0xFF041D16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          onPressed: _isBusy ? null : _handleGoogleSignIn,
                          child: _isGoogleBusy
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Color(0xFF041D16),
                                  ),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 28,
                                      alignment: Alignment.center,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white,
                                      ),
                                      child: Text(
                                        'G',
                                        style: GoogleFonts.cairo(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: const Color(0xFF0F3D3E),
                                          height: 1.0,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'تسجيل الدخول بحساب Google',
                                          maxLines: 1,
                                          style: GoogleFonts.cairo(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                    if (!canPop) ...[
                      const SizedBox(height: 14),
                      Center(
                        child: TextButton(
                          onPressed: _isBusy
                              ? null
                              : () => _completeIntroAndProceed(signedIn: false),
                          child: Text(
                            'الدخول كضيف الآن (يمكنك الربط لاحقاً)',
                            style: GoogleFonts.cairo(
                              fontSize: 13,
                              color: Colors.white70,
                              decoration: TextDecoration.underline,
                              decorationColor: Colors.white38,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBenefitRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 18, color: _goldLight),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.cairo(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.88),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _OnboardingLatticePainter extends CustomPainter {
  final Color color;
  static Size? _cachedSize;
  static Path? _cachedPath;

  const _OnboardingLatticePainter({required this.color});

  static Path _getPath(Size size) {
    if (_cachedSize == size && _cachedPath != null) {
      return _cachedPath!;
    }
    final path = Path();
    const step = 36.0;
    for (double x = 0; x <= size.width + step; x += step) {
      for (double y = 0; y <= size.height + step; y += step) {
        path
          ..moveTo(x, y - 10)
          ..lineTo(x + 10, y)
          ..lineTo(x, y + 10)
          ..lineTo(x - 10, y)
          ..close();
      }
    }
    _cachedSize = size;
    _cachedPath = path;
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(_getPath(size), paint);
  }

  @override
  bool shouldRepaint(covariant _OnboardingLatticePainter oldDelegate) =>
      oldDelegate.color != color;
}
