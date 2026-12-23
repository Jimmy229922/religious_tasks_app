import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/islamic_card_generator_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/community/models/verification_badge.dart';
import 'package:religious_tasks_app/features/settings/screens/settings_screen.dart';
import 'package:religious_tasks_app/shared/widgets/app_refresh_indicator.dart';

import '../models/garden_contest.dart';
import '../services/garden_contest_service.dart';
import 'garden_visit_screen.dart';

class GardenContestScreen extends StatefulWidget {
  final bool embedded;

  const GardenContestScreen({
    super.key,
    this.embedded = false,
  });

  @override
  State<GardenContestScreen> createState() => _GardenContestScreenState();
}

class _GardenContestScreenState extends State<GardenContestScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  static const Color _diamond = Color(0xFF38BDF8);
  static const Color _bronze = Color(0xFFCD7F32);

  static const String _celebratedAwardsKey = 'contest_celebrated_awards_v1';
  bool _loading = true;
  bool _loadingMyAwards = false;
  bool _joining = false;
  bool _settingFeatured = false;
  bool _celebrationShown = false;
  int _selectedSegment = 0;
  GardenContestOverview? _overview;
  List<LegendaryAward> _myAwards = const [];
  List<ContestCertificate> _myCertificates = const [];

  @override
  void initState() {
    super.initState();
    _overview = GardenContestService.instance.overviewNotifier.value;
    _loading = _overview == null;
    GardenContestService.instance.overviewNotifier
        .addListener(_onOverviewChanged);
    GardenContestService.instance.attachLiveListener();
    unawaited(_refreshAll());
  }

  @override
  void dispose() {
    GardenContestService.instance.overviewNotifier
        .removeListener(_onOverviewChanged);
    GardenContestService.instance.detachLiveListener();
    super.dispose();
  }

  void _onOverviewChanged() {
    if (!mounted) return;
    final next = GardenContestService.instance.overviewNotifier.value;
    if (next == null) return;
    setState(() {
      _overview = next;
      _loading = false;
    });
  }

  Future<void> _refreshAll() async {
    final overviewFuture = GardenContestService.instance.fetchOverview();
    final uid = GardenContestService.instance.currentUserId;
    final awardsFuture = (uid != null && uid.isNotEmpty)
        ? GardenContestService.instance.fetchOwnerAwards(uid)
        : Future<List<LegendaryAward>>.value(const []);
    final certsFuture = (uid != null && uid.isNotEmpty)
        ? GardenContestService.instance.fetchMyCertificates()
        : Future<List<ContestCertificate>>.value(const []);

    final results = await Future.wait<dynamic>(
      [overviewFuture, awardsFuture, certsFuture],
    );
    if (!mounted) return;
    setState(() {
      _overview = results[0] as GardenContestOverview?;
      _myAwards = results[1] as List<LegendaryAward>;
      _myCertificates = results[2] as List<ContestCertificate>;
      _loading = false;
      _loadingMyAwards = false;
    });
    if (_myAwards.isNotEmpty) {
      unawaited(_maybeCelebrateNewAward(_myAwards.first));
    }
  }

  Future<void> _maybeCelebrateNewAward(LegendaryAward latestAward) async {
    if (_celebrationShown || latestAward.id.isEmpty || !mounted) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = (prefs.getStringList(_celebratedAwardsKey) ?? const []).toSet();
      if (seen.contains(latestAward.id)) return;
      seen.add(latestAward.id);
      await prefs.setStringList(_celebratedAwardsKey, seen.toList());
      if (!mounted) return;
      _celebrationShown = true;
      await _showWinnerCelebrationDialog(latestAward);
    } catch (_) {}
  }

  Future<void> _showWinnerCelebrationDialog(LegendaryAward award) async {
    final uid = GardenContestService.instance.currentUserId ?? '';
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final metal = award.primaryColor;
        final shine = award.secondaryColor;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 22),
            child: Container(
              padding: const EdgeInsets.all(2.4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [shine, metal, shine],
                ),
                boxShadow: [
                  BoxShadow(
                    color: metal.withValues(alpha: 0.45),
                    blurRadius: 24,
                  ),
                ],
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? const [Color(0xFF171206), Color(0xFF0A1D18)]
                        : const [Color(0xFFFFFBEB), Colors.white],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('👑', style: TextStyle(fontSize: 34)),
                    const SizedBox(height: 4),
                    Text(
                      '${award.rankMedal} مبارك التتويج!',
                      style: GoogleFonts.cairo(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: isDark ? shine : const Color(0xFF78350F),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '«${award.titleAr}»',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.arefRuqaa(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                        color: metal,
                      ),
                    ),
                    if (award.contestTitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        award.contestTitle,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                    if (award.badgeDaysAwarded > 0) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: metal.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: metal.withValues(alpha: 0.55)),
                        ),
                        child: Text(
                          '${_ar(award.badgeDaysAwarded)} يوم توثيق + بستان VIP دائم',
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? shine : const Color(0xFF78350F),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _shareAwardCard(award);
                            },
                            icon: const Icon(Icons.share_rounded, size: 17),
                            label: Text(
                              'شارك فرحتك',
                              style: GoogleFonts.cairo(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: isDark ? shine : metal,
                              side: BorderSide(color: metal),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              if (uid.isNotEmpty) {
                                _openGardenVisit(uid, 'بستاني');
                              }
                            },
                            icon: const Icon(Icons.visibility_rounded, size: 17),
                            label: Text(
                              'بستاني VIP',
                              style: GoogleFonts.cairo(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: metal,
                              foregroundColor: award.frameStyle == 'diamond'
                                  ? Colors.white
                                  : const Color(0xFF1F1602),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _shareRankCard(GardenContest contest, GardenContestEntry entry) {
    final rankText = entry.rank != null ? 'المركز ${_ar(entry.rank!)}' : 'متسابق';
    showDialog<void>(
      context: context,
      builder: (_) => IslamicCardGeneratorDialog(
        title: '🏆 ${contest.title}',
        content:
            'حقّقت $rankText بصافي نقاط +${_ar(entry.netScore)} في مسابقة بستان الذكر داخل تطبيق رفيق المسلم ✨\n\nشاركنا الذكر والسباق في الخير!',
        subtitle: 'مسابقات بستان الذكر • ${contest.metricLabelAr}',
      ),
    );
  }

  void _shareCertificateCard(ContestCertificate cert) {
    showDialog<void>(
      context: context,
      builder: (_) => IslamicCardGeneratorDialog(
        title: '📜 شهادة إتمام تحدي البستان',
        content:
            'بفضل الله أتممت تحدي «${cert.contestTitle}» في المركز ${_ar(cert.rank)} بصافي نقاط +${_ar(cert.netScore)} وحصلت على شهادة «${cert.badgeTitleAr}» 🌿✨',
        subtitle: 'تطبيق رفيق المسلم • مسابقات بستان الذكر',
      ),
    );
  }

  void _shareAwardCard(LegendaryAward award) {
    showDialog<void>(
      context: context,
      builder: (_) => IslamicCardGeneratorDialog(
        title: '${award.rankMedal} تتويج بطل بستان الذكر',
        content:
            'بفضل الله وتوفيقه، نلت لقب:\n«${award.titleAr}»\n${award.rankLabelAr} في ${award.contestTitle.isNotEmpty ? award.contestTitle : 'مسابقة بستان الذكر'} 👑✨',
        subtitle: 'تطبيق رفيق المسلم • الألقاب الأسطورية',
      ),
    );
  }

  Future<void> _showContestRulesSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final rules = <(String, String)>[
          (
            '🎯',
            'يُحتسب صافي الذكر الجديد فقط بعد لحظة انطلاق المسابقة — نقاطك القديمة قبل المسابقة لا تدخل في السباق.',
          ),
          (
            '🏅',
            'للتأهل للفوز بالمراكز الثلاثة الأولى، يجب تحقيق الحد الأدنى المطلوب للنقاط قبل انتهاء الوقت.',
          ),
          (
            '🚫',
            'قاعدة الحظر الصارمة: أي حساب يتعرض لحظر أثناء المسابقة — حتى لو كان حظراً مؤقتاً لمدة 5 دقائق فقط — يُستبعد تلقائياً من هذه المسابقة ولا يعود إليها.',
          ),
          (
            '👑',
            'الفائزون يحصلون على لقب أسطوري دائم لا يتكرر + شارة توثيق + إطار بستان VIP ملكي في صفحة البستان وخواطر الخير.',
          ),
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
                Text(
                  '📜 قواعد وشروط مسابقات بستان الذكر',
                  style: GoogleFonts.cairo(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? _goldLight : const Color(0xFF064E3B),
                  ),
                ),
                const SizedBox(height: 12),
                ...rules.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.$1, style: const TextStyle(fontSize: 17)),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            r.$2,
                            style: GoogleFonts.cairo(
                              fontSize: 12.5,
                              height: 1.55,
                              fontWeight: r.$1 == '🚫'
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: r.$1 == '🚫'
                                  ? (isDark
                                      ? const Color(0xFFFCA5A5)
                                      : const Color(0xFF991B1B))
                                  : (isDark ? Colors.white70 : Colors.black87),
                            ),
                          ),
                        ),
                      ],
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

  Future<void> _showVipPreviewSheet() async {
    int selectedTier = 0;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final tiers = <(String, String, Color, Color, List<Color>)>[
            (
              '🥇 الأول',
              'إطار ذهبي ملكي',
              _gold,
              _goldLight,
              const [Color(0xFF171206), Color(0xFF2B2009)],
            ),
            (
              '🥈 الثاني',
              'إطار ماسي متلألئ',
              _diamond,
              const Color(0xFFE0F2FE),
              const [Color(0xFF061B2B), Color(0xFF0A2E47)],
            ),
            (
              '🥉 الثالث',
              'إطار برونزي فاخر',
              _bronze,
              const Color(0xFFF5C18A),
              const [Color(0xFF1F0E05), Color(0xFF3A1A08)],
            ),
          ];
          final t = tiers[selectedTier];
          return Directionality(
            textDirection: TextDirection.rtl,
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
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
                  Text(
                    '👑 معاينة شكل بستان البطل VIP',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.cairo(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: isDark ? _goldLight : const Color(0xFF064E3B),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: List.generate(tiers.length, (i) {
                      final active = selectedTier == i;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: ChoiceChip(
                            label: Text(
                              tiers[i].$1,
                              style: GoogleFonts.cairo(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: active ? Colors.white : null,
                              ),
                            ),
                            selected: active,
                            selectedColor: tiers[i].$3,
                            showCheckmark: false,
                            onSelected: (_) =>
                                setSheetState(() => selectedTier = i),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(2.8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [t.$4, t.$3, t.$4],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: t.$3.withValues(alpha: 0.42),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(19),
                        gradient: LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: t.$5,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '👑 ${t.$1} • بستان البطل VIP',
                            style: GoogleFonts.cairo(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: t.$4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            '🌿🌴🏰💧✨',
                            style: TextStyle(fontSize: 28),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            t.$2,
                            style: GoogleFonts.arefRuqaa(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: t.$4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'يظهر حول مشهد بستانك بالكامل + زخارف زوايا + بطاقة فاخرة في خواطر الخير',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _refreshMyAwardsOnly() async {
    final uid = GardenContestService.instance.currentUserId;
    if (uid == null || uid.isEmpty) return;
    setState(() => _loadingMyAwards = true);
    final results = await Future.wait<dynamic>([
      GardenContestService.instance.fetchOwnerAwards(uid),
      GardenContestService.instance.fetchMyCertificates(),
    ]);
    if (!mounted) return;
    setState(() {
      _myAwards = results[0] as List<LegendaryAward>;
      _myCertificates = results[1] as List<ContestCertificate>;
      _loadingMyAwards = false;
    });
  }

  String _ar(int n) => QuranTextFormatter.toArabicDigits(n.toString());

  Future<void> _openGoogleLinkDialog() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(
            'تسجيل الدخول مطلوب',
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
          ),
          content: Text(
            'للمشاركة في مسابقات بستان الذكر وضمان حفظ جائزتك ولقبك الأسطوري، يرجى ربط حساب Google أولاً.',
            style: GoogleFonts.cairo(fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('لاحقاً', style: GoogleFonts.cairo()),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('ربط الحساب', style: GoogleFonts.cairo()),
            ),
          ],
        ),
      ),
    );
    if (go == true && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const SettingsScreen(initialTabIndex: 3),
        ),
      );
      if (mounted) unawaited(_refreshAll());
    }
  }

  Future<void> _handleJoin(GardenContest contest) async {
    if (!GardenContestService.instance.isSignedIn) {
      await _openGoogleLinkDialog();
      return;
    }

    setState(() => _joining = true);
    try {
      await GardenContestService.instance.joinContest(contest.id);
      if (!mounted) return;
      setState(() {
        _overview = GardenContestService.instance.overviewNotifier.value;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم تسجيلك في «${contest.title}» بنجاح 🎉',
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
          ),
          backgroundColor: const Color(0xFF065F46),
        ),
      );
    } on GardenContestException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message, style: GoogleFonts.cairo()),
          backgroundColor: const Color(0xFF991B1B),
        ),
      );
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _handleSelectFeatured(LegendaryAward award) async {
    if (_settingFeatured || award.isFeatured) return;
    setState(() => _settingFeatured = true);
    final ok = await GardenContestService.instance.setFeaturedAward(award.id);
    if (!mounted) return;
    if (ok) {
      HapticFeedback.selectionClick();
      setState(() {
        _myAwards = _myAwards
            .map(
              (a) => LegendaryAward(
                id: a.id,
                titleAr: a.titleAr,
                rank: a.rank,
                frameStyle: a.frameStyle,
                contestTitle: a.contestTitle,
                badgeDaysAwarded: a.badgeDaysAwarded,
                isFeatured: a.id == award.id,
                awardedAt: a.awardedAt,
              ),
            )
            .toList(growable: false)
          ..sort((a, b) => (b.isFeatured ? 1 : 0) - (a.isFeatured ? 1 : 0));
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم اعتماد «${award.titleAr}» كاللقب البارز في خواطر الخير ✨',
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
          ),
          backgroundColor: const Color(0xFF065F46),
        ),
      );
    }
    setState(() => _settingFeatured = false);
  }

  void _openGardenVisit(String userId, String displayName) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GardenVisitScreen(
          ownerUserId: userId,
          initialDisplayName: displayName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final overview = _overview;
    final contest = overview?.contest;
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : AppRefreshIndicator(
            onRefresh: _refreshAll,
            child: ListView(
              physics: kAppPullToRefreshPhysics,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
              children: [
                _buildSegmentBar(isDark, accent, contest),
                const SizedBox(height: 12),
                if (_selectedSegment == 0)
                  ..._buildCurrentContestSection(overview, isDark, accent)
                else if (_selectedSegment == 1)
                  ..._buildHallOfFameSection(
                    overview?.hallOfFame ?? const [],
                    isDark,
                    accent,
                  )
                else
                  ..._buildMyAwardsSection(isDark, accent),
              ],
            ),
          );

    if (widget.embedded) {
      return body;
    }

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
            'مسابقات بستان الذكر',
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
                    ? const [Color(0xFF061512), Color(0xFF0B3B2E)]
                    : [context.primaryDarkColor, accent],
              ),
            ),
          ),
        ),
        body: body,
      ),
    );
  }

  Widget _buildSegmentBar(bool isDark, Color accent, GardenContest? contest) {
    final segments = <(int, String)>[
      (0, contest != null && contest.isActive ? '🔥 الحالية' : '🏆 المسابقة'),
      (1, '👑 قاعة الشرف'),
      (2, '🏅 ألقابي'),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0C201B)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.30 : 0.25),
        ),
      ),
      child: Row(
        children: segments.map((seg) {
          final selected = _selectedSegment == seg.$1;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                if (_selectedSegment == seg.$1) return;
                HapticFeedback.selectionClick();
                setState(() => _selectedSegment = seg.$1);
                if (seg.$1 == 2 && _myAwards.isEmpty) {
                  unawaited(_refreshMyAwardsOnly());
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: selected
                      ? (isDark ? _gold.withValues(alpha: 0.22) : accent)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: selected
                      ? Border.all(
                          color: isDark
                              ? _goldLight.withValues(alpha: 0.65)
                              : accent,
                        )
                      : null,
                ),
                child: Text(
                  seg.$2,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected
                        ? (isDark ? _goldLight : Colors.white)
                        : (isDark ? Colors.white70 : Colors.black54),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  List<Widget> _buildCurrentContestSection(
    GardenContestOverview? overview,
    bool isDark,
    Color accent,
  ) {
    final contest = overview?.contest;
    if (contest == null) {
      return [
        _buildNoActiveContestCard(
          isDark,
          hasPastWinners: (overview?.hallOfFame ?? const []).isNotEmpty,
        ),
      ];
    }

    final board = overview?.leaderboard ?? const [];
    final hasAnyPoints =
        contest.isRewarded || board.any((row) => row.netScore > 0);
    return [
      _buildHeroCard(contest, overview?.myEntry, board, isDark, accent),
      if (board.isNotEmpty && hasAnyPoints) ...[
        const SizedBox(height: 14),
        _buildPodiumCard(board, contest, isDark, accent),
      ],
      const SizedBox(height: 14),
      _buildLeaderboardCard(board, contest, isDark, accent),
      const SizedBox(height: 14),
      _buildPrizesCard(contest, isDark),
    ];
  }

  Widget _buildNoActiveContestCard(
    bool isDark, {
    required bool hasPastWinners,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F2620) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          const Text('🏆', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 8),
          Text(
            'لا توجد مسابقة جارية الآن',
            style: GoogleFonts.cairo(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? _goldLight : const Color(0xFF064E3B),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'تابع الإشعارات القادمة للانضمام لأول مسابقة في بستان الذكر والفوز بشارة التوثيق والألقاب الأسطورية الفريدة.',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 12.5,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          if (hasPastWinners) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => setState(() => _selectedSegment = 1),
              icon: const Icon(Icons.workspace_premium_rounded, size: 18),
              label: Text(
                'استعراض قاعة شرف الأبطال',
                style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: isDark ? _goldLight : const Color(0xFF064E3B),
                side: BorderSide(color: _gold.withValues(alpha: 0.7)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeroCard(
    GardenContest contest,
    GardenContestEntry? myEntry,
    List<GardenContestLeaderRow> board,
    bool isDark,
    Color accent,
  ) {
    final canJoin =
        myEntry == null && (contest.isRegistration || contest.isActive);
    final countdownTarget =
        contest.isRegistration ? contest.startsAt : contest.endsAt;
    final countdownPrefix =
        contest.isRegistration ? 'تبدأ خلال' : 'متبقي على النهاية';
    final int progressCurrent = myEntry?.netScore ?? 0;
    final double minRatio = contest.minScoreToWin <= 0
        ? 1.0
        : (progressCurrent / contest.minScoreToWin).clamp(0.0, 1.0);
    String? overtakeHint;
    if (myEntry != null && !myEntry.isDisqualified && contest.isActive) {
      final myRank = myEntry.rank;
      if (myRank == 1 && board.isNotEmpty) {
        overtakeHint = 'أنت في الصدارة الآن 👑 حافظ على القمة!';
      } else if (myRank != null && myRank > 1) {
        GardenContestLeaderRow? above;
        for (final row in board) {
          if (row.rank == myRank - 1) {
            above = row;
            break;
          }
        }
        if (above != null) {
          final needed = (above.netScore - myEntry.netScore + 1).clamp(1, 1 << 30);
          overtakeHint =
              'باقي لك +${_ar(needed)} نقطة لتتجاوز المركز ${_ar(above.rank)} (${above.displayName})';
        }
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: isDark
              ? const [Color(0xFF0A2E26), Color(0xFF1A2A1D), Color(0xFF2B210B)]
              : const [Color(0xFF064E3B), Color(0xFF0F766E)],
        ),
        border: Border.all(color: _gold.withValues(alpha: 0.65), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: _gold.withValues(alpha: 0.16),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _goldLight.withValues(alpha: 0.6)),
                ),
                child: Text(
                  contest.statusLabelAr,
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: _goldLight,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${_ar(contest.participantsCount)} متسابق',
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _showContestRulesSheet,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.14),
                    border: Border.all(
                      color: _goldLight.withValues(alpha: 0.55),
                    ),
                  ),
                  child: const Icon(
                    Icons.help_outline_rounded,
                    size: 16,
                    color: _goldLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            contest.title,
            style: GoogleFonts.cairo(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          if (contest.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              contest.description,
              style: GoogleFonts.cairo(fontSize: 12.5, color: Colors.white70),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _infoPill('المقياس: ${contest.metricLabelAr}'),
              _infoPill('الحد الأدنى للفوز: ${_ar(contest.minScoreToWin)}'),
            ],
          ),
          if (contest.isRegistration || contest.isActive) ...[
            const SizedBox(height: 12),
            RepaintBoundary(
              child: _ContestCountdownPill(
                prefix: countdownPrefix,
                target: countdownTarget,
                isActive: contest.isActive,
                startedAt: contest.startsAt,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (myEntry != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: myEntry.isDisqualified
                    ? Colors.red.withValues(alpha: 0.25)
                    : Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: myEntry.isDisqualified
                      ? Colors.redAccent
                      : _goldLight.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    myEntry.isDisqualified
                        ? 'تم استبعاد هذا الحساب من المسابقة (بسبب حظر أو مخالفة قواعد المسابقة).'
                        : (contest.isRegistration
                            ? 'أنت مسجّل في المسابقة ✅ • سيبدأ احتساب صافي الذكر فور انطلاقها.'
                            : (contest.isRewarded
                                ? 'انتهت المسابقة وتُوّج الأبطال • ترتيبك النهائي: ${myEntry.rank != null ? _ar(myEntry.rank!) : "-"} (+${_ar(myEntry.netScore)})'
                                : 'ترتيبك الحالي: ${myEntry.rank != null ? _ar(myEntry.rank!) : "-"} • صافي نقاطك: +${_ar(myEntry.netScore)}')),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.cairo(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  if (overtakeHint != null) ...[
                    const SizedBox(height: 5),
                    Text(
                      overtakeHint,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _goldLight,
                      ),
                    ),
                  ],
                  if (!myEntry.isDisqualified &&
                      contest.isActive &&
                      contest.minScoreToWin > 0) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: minRatio,
                        minHeight: 6,
                        backgroundColor: Colors.black.withValues(alpha: 0.25),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          myEntry.meetsMin
                              ? const Color(0xFF34D399)
                              : _goldLight,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      myEntry.meetsMin
                          ? 'حققت الحد الأدنى للتأهل للفوز ✓'
                          : 'متبقي ${_ar((contest.minScoreToWin - progressCurrent).clamp(0, contest.minScoreToWin))} للوصول للحد الأدنى للتأهل',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: 10.5,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                  if (!myEntry.isDisqualified &&
                      (contest.isActive || contest.isRewarded)) ...[
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => _shareRankCard(contest, myEntry),
                        style: TextButton.styleFrom(
                          foregroundColor: _goldLight,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.share_rounded, size: 15),
                        label: Text(
                          'شارك مركزك كبطاقة',
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            )
          else if (canJoin)
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: _joining ? null : () => _handleJoin(contest),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: const Color(0xFF1F1602),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _joining
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.emoji_events_rounded),
                label: Text(
                  'سجّل في المسابقة الآن',
                  style: GoogleFonts.cairo(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _infoPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: GoogleFonts.cairo(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: _goldLight,
        ),
      ),
    );
  }

  String _initialFor(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return 'ذ';
    return clean.characters.first;
  }

  Widget _buildPodiumCard(
    List<GardenContestLeaderRow> board,
    GardenContest contest,
    bool isDark,
    Color accent,
  ) {
    GardenContestLeaderRow? findRank(int targetRank) {
      for (final row in board) {
        if (row.rank == targetRank) return row;
      }
      return null;
    }

    final first = findRank(1) ?? (board.isNotEmpty ? board[0] : null);
    final second = findRank(2) ?? (board.length > 1 ? board[1] : null);
    final third = findRank(3) ?? (board.length > 2 ? board[2] : null);

    Widget slot(
      GardenContestLeaderRow? row,
      String medal,
      Color color,
      double barHeight,
      bool isCenter,
    ) {
      final isMe = row?.isMe ?? false;
      final qualified = row?.meetsMin ?? false;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: row == null
              ? null
              : () => _openGardenVisit(row.userId, row.displayName),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (isCenter)
                  const Text('👑', style: TextStyle(fontSize: 20, height: 1.05))
                else
                  const SizedBox(height: 18),
                const SizedBox(height: 3),
                Container(
                  width: isCenter ? 46 : 38,
                  height: isCenter ? 46 : 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        color.withValues(alpha: isDark ? 0.36 : 0.24),
                        color.withValues(alpha: isDark ? 0.14 : 0.10),
                      ],
                    ),
                    border: Border.all(
                      color: color.withValues(alpha: isCenter ? 0.95 : 0.72),
                      width: isCenter ? 2.2 : 1.6,
                    ),
                    boxShadow: isCenter
                        ? [
                            BoxShadow(
                              color: color.withValues(alpha: 0.32),
                              blurRadius: 12,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    row == null ? '—' : _initialFor(row.displayName),
                    style: GoogleFonts.cairo(
                      fontSize: isCenter ? 18 : 15,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                      color: isDark ? Colors.white : color,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        row?.displayName ?? '—',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.cairo(
                          fontSize: isCenter ? 12 : 10.8,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                          color: isMe
                              ? (isDark ? _goldLight : accent)
                              : (isDark ? Colors.white : Colors.black87),
                        ),
                      ),
                    ),
                    if (row != null &&
                        row.badgeStatus != AccountBadgeStatus.none) ...[
                      const SizedBox(width: 2),
                      VerificationBadgeIcon(
                        status: row.badgeStatus,
                        size: 13,
                      ),
                    ],
                  ],
                ),
                if (row != null) ...[
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '+${_ar(row.netScore)}',
                      maxLines: 1,
                      style: GoogleFonts.cairo(
                        fontSize: isCenter ? 13 : 11.5,
                        fontWeight: FontWeight.w900,
                        height: 1.2,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: (qualified
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF59E0B))
                          .withValues(alpha: isDark ? 0.22 : 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isMe
                          ? 'أنت'
                          : (qualified ? 'مؤهل ✓' : 'يتنافس'),
                      maxLines: 1,
                      style: GoogleFonts.cairo(
                        fontSize: 9.2,
                        fontWeight: FontWeight.bold,
                        height: 1.2,
                        color: qualified
                            ? (isDark
                                ? const Color(0xFF6EE7B7)
                                : const Color(0xFF047857))
                            : (isDark
                                ? const Color(0xFFFDE68A)
                                : const Color(0xFFB45309)),
                      ),
                    ),
                  ),
                ] else
                  const SizedBox(height: 34),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(14),
                  ),
                  child: Container(
                    height: barHeight,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          color.withValues(alpha: isDark ? 0.45 : 0.34),
                          color.withValues(alpha: isDark ? 0.12 : 0.08),
                        ],
                      ),
                      border: Border(
                        top: BorderSide(
                          color: color.withValues(alpha: 0.90),
                          width: isCenter ? 2.0 : 1.4,
                        ),
                        left: BorderSide(color: color.withValues(alpha: 0.55)),
                        right: BorderSide(color: color.withValues(alpha: 0.55)),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          medal,
                          style: TextStyle(fontSize: isCenter ? 22 : 18),
                        ),
                        Text(
                          row == null ? '—' : _ar(row.rank),
                          style: GoogleFonts.cairo(
                            fontSize: isCenter ? 16 : 13.5,
                            fontWeight: FontWeight.w900,
                            height: 1.05,
                            color: isDark ? Colors.white : color,
                          ),
                        ),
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

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [Color(0xFF102A22), Color(0xFF0A1D18)]
              : const [Color(0xFFFFFBEB), Colors.white],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.52 : 0.45),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: _gold.withValues(alpha: isDark ? 0.10 : 0.12),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            contest.isRewarded ? '👑 منصة تتويج الأبطال' : '🥇 منصة الصدارة الآن',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: isDark ? _goldLight : const Color(0xFF78350F),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              slot(second, '🥈', _diamond, 64, false),
              slot(first, '🥇', _gold, 86, true),
              slot(third, '🥉', _bronze, 52, false),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPrizesCard(GardenContest contest, bool isDark) {
    Widget prizeRow(
      String medal,
      String rankLabel,
      String title,
      int days,
      Color accentColor,
    ) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: isDark ? 0.13 : 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accentColor.withValues(alpha: 0.48)),
        ),
        child: Row(
          children: [
            Text(medal, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$rankLabel • «$title»',
                    softWrap: true,
                    style: GoogleFonts.cairo(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  Text(
                    '${_ar(days)} يوم علامة زرقاء + إطار وواجهة بستان VIP دائمة',
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E221D) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🎁 جوائز المراكز الثلاثة الأولى',
            style: GoogleFonts.cairo(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: isDark ? _goldLight : const Color(0xFF064E3B),
            ),
          ),
          prizeRow(
            '🥇',
            'المركز الأول',
            contest.reward1Title,
            contest.reward1BadgeDays,
            _gold,
          ),
          prizeRow(
            '🥈',
            'المركز الثاني',
            contest.reward2Title,
            contest.reward2BadgeDays,
            _diamond,
          ),
          prizeRow(
            '🥉',
            'المركز الثالث',
            contest.reward3Title,
            contest.reward3BadgeDays,
            _bronze,
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _showVipPreviewSheet,
              icon: const Icon(Icons.visibility_rounded, size: 17),
              label: Text(
                'معاينة شكل بستان البطل VIP',
                style: GoogleFonts.cairo(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: isDark ? _goldLight : const Color(0xFF064E3B),
                side: BorderSide(color: _gold.withValues(alpha: 0.65)),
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

  Widget _buildLeaderboardCard(
    List<GardenContestLeaderRow> board,
    GardenContest contest,
    bool isDark,
    Color accent,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E221D) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '📊 الترتيب المباشر (صافي الذكر أثناء المسابقة)',
            style: GoogleFonts.cairo(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: isDark ? _goldLight : accent,
            ),
          ),
          const SizedBox(height: 4),
          ValueListenableBuilder<bool>(
            valueListenable:
                GardenContestService.instance.liveConnectedNotifier,
            builder: (context, isLive, _) => Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isLive
                        ? const Color(0xFF10B981)
                        : const Color(0xFF94A3B8),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    isLive
                        ? 'مباشر • تتحدث النقاط تلقائياً بدون ريفرش'
                        : 'تحديث تلقائي مستمر...',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.cairo(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isLive
                          ? (isDark
                              ? const Color(0xFF6EE7B7)
                              : const Color(0xFF047857))
                          : (isDark ? Colors.white54 : Colors.black45),
                    ),
                  ),
                ),
                if (board.length > 6)
                  Text(
                    '${_ar(board.length)} • مرّر',
                    style: GoogleFonts.cairo(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isDark ? _goldLight : accent,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (board.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  'كن أول من يسجل اسمه في هذه المسابقة!',
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: Scrollbar(
                thumbVisibility: board.length > 6,
                radius: const Radius.circular(8),
                child: ListView.separated(
                  primary: false,
                  shrinkWrap: board.length <= 6,
                  padding: board.length > 6
                      ? const EdgeInsets.only(left: 4)
                      : EdgeInsets.zero,
                  physics: board.length > 6
                      ? const BouncingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  itemCount: board.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final row = board[index];
                final medal = switch (row.rank) {
                  1 => '🥇',
                  2 => '🥈',
                  3 => '🥉',
                  _ => _ar(row.rank),
                };
                final rowAccent = switch (row.rank) {
                  1 => _gold,
                  2 => _diamond,
                  3 => _bronze,
                  _ => accent,
                };
                final maxScore = board.first.netScore;
                final double ratio =
                    maxScore > 0 ? (row.netScore / maxScore).clamp(0.0, 1.0) : 0.0;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _openGardenVisit(row.userId, row.displayName),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: row.isMe
                                  ? accent.withValues(alpha: isDark ? 0.22 : 0.10)
                                  : (row.rank <= 3
                                      ? rowAccent.withValues(
                                          alpha: isDark ? 0.09 : 0.06,
                                        )
                                      : (isDark
                                          ? Colors.white.withValues(alpha: 0.04)
                                          : Colors.black.withValues(alpha: 0.03))),
                            ),
                          ),
                        ),
                        if (ratio > 0)
                          Positioned.fill(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: FractionallySizedBox(
                                widthFactor: ratio,
                                child: Container(
                                  color: rowAccent.withValues(
                                    alpha: isDark
                                        ? (row.rank <= 3 ? 0.17 : 0.11)
                                        : (row.rank <= 3 ? 0.14 : 0.08),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: row.isMe
                                ? BorderRadius.circular(12)
                                : null,
                            border: row.isMe
                                ? Border.all(
                                    color: _gold.withValues(alpha: 0.78),
                                    width: 1.3,
                                  )
                                : (row.rank <= 3
                                    ? Border(
                                        right: BorderSide(
                                          color: rowAccent.withValues(alpha: 0.85),
                                          width: 3,
                                        ),
                                      )
                                    : null),
                          ),
                          child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              medal,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.cairo(
                                fontSize: row.rank <= 3 ? 17 : 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        row.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.cairo(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    if (row.badgeStatus !=
                                        AccountBadgeStatus.none) ...[
                                      const SizedBox(width: 4),
                                      VerificationBadgeIcon(
                                        status: row.badgeStatus,
                                        size: 14,
                                      ),
                                    ],
                                  ],
                                ),
                                if (row.featuredAward != null)
                                  Text(
                                    '${row.featuredAward!.rankMedal} ${row.featuredAward!.titleAr}',
                                    softWrap: true,
                                    style: GoogleFonts.cairo(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: row.featuredAward!.primaryColor,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '+${_ar(row.netScore)}',
                                style: GoogleFonts.cairo(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: row.rank <= 3
                                      ? rowAccent
                                      : (isDark ? _goldLight : accent),
                                ),
                              ),
                              if (contest.isActive && contest.minScoreToWin > 0)
                                Text(
                                  row.meetsMin ? 'مؤهل ✓' : 'يتنافس',
                                  style: GoogleFonts.cairo(
                                    fontSize: 9.2,
                                    fontWeight: FontWeight.bold,
                                    color: row.meetsMin
                                        ? (isDark
                                            ? const Color(0xFF6EE7B7)
                                            : const Color(0xFF047857))
                                        : (isDark
                                            ? Colors.white54
                                            : Colors.black45),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                      ],
                    ),
                  ),
                );
              },
            ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildHallOfFameSection(
    List<GardenContestWinnerRow> winners,
    bool isDark,
    Color accent,
  ) {
    if (winners.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.all(2.0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [_goldLight, _gold, _goldLight],
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? const [Color(0xFF171206), Color(0xFF0A1D18)]
                    : const [Color(0xFFFFFBEB), Colors.white],
              ),
            ),
            child: Column(
              children: [
                const Text('👑', style: TextStyle(fontSize: 44)),
                const SizedBox(height: 8),
                Text(
                  'قاعة الشرف تنتظر أول الأبطال!',
                  style: GoogleFonts.arefRuqaa(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: isDark ? _goldLight : const Color(0xFF78350F),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'بمجرد انتهاء أول مسابقة وتتويج الفائزين، ستظهر هنا كل المسابقات وأسماء أبطالها وألقابهم الدائمة.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    final grouped = <String, List<GardenContestWinnerRow>>{};
    for (final w in winners) {
      grouped.putIfAbsent(w.contestId, () => <GardenContestWinnerRow>[]).add(w);
    }

    final headerBanner = Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(2.0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [_goldLight, _gold, _goldLight.withValues(alpha: 0.7), _gold],
        ),
        boxShadow: [
          BoxShadow(
            color: _gold.withValues(alpha: isDark ? 0.28 : 0.18),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: isDark
                ? const [Color(0xFF1A1407), Color(0xFF0A241D)]
                : const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _goldLight.withValues(alpha: 0.35),
                    _gold.withValues(alpha: 0.12),
                  ],
                ),
                border: Border.all(color: _goldLight, width: 1.5),
              ),
              alignment: Alignment.center,
              child: const Text('👑', style: TextStyle(fontSize: 24)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'قاعة شرف أبطال البستان',
                    style: GoogleFonts.arefRuqaa(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      color: isDark ? _goldLight : const Color(0xFF78350F),
                    ),
                  ),
                  Text(
                    '${_ar(grouped.length)} مسابقة متوّجة • ${_ar(winners.length)} بطلاً مخلّداً بألقابهم الدائمة',
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : const Color(0xFF92400E),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final cards = grouped.entries.map((entry) {
      final list = List<GardenContestWinnerRow>.from(entry.value)
        ..sort((a, b) => a.rank.compareTo(b.rank));
      final contestTitle = list.first.contestTitle.trim().isNotEmpty
          ? list.first.contestTitle
          : 'مسابقة بستان الذكر';

      return Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(1.8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              _goldLight.withValues(alpha: 0.85),
              _gold.withValues(alpha: 0.72),
              _goldLight.withValues(alpha: 0.45),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: _gold.withValues(alpha: isDark ? 0.16 : 0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? const [Color(0xFF14211B), Color(0xFF0A1411)]
                  : const [Color(0xFFFFFBEB), Colors.white],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Text('🏆', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      contestTitle,
                      style: GoogleFonts.cairo(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: isDark ? _goldLight : const Color(0xFF78350F),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: isDark ? 0.20 : 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _gold.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      '${_ar(list.length)} أبطال',
                      style: GoogleFonts.cairo(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isDark ? _goldLight : const Color(0xFF78350F),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      _gold.withValues(alpha: 0.5),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              ...list.map((w) {
                final isFirst = w.rank == 1;
                final accentColor = switch (w.rank) {
                  1 => _gold,
                  2 => _diamond,
                  _ => _bronze,
                };
                final shineColor = switch (w.rank) {
                  1 => _goldLight,
                  2 => const Color(0xFFE0F2FE),
                  _ => const Color(0xFFF5C18A),
                };
                final medal = switch (w.rank) {
                  1 => '🥇',
                  2 => '🥈',
                  _ => '🥉',
                };
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _openGardenVisit(w.userId, w.displayName),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: isFirst ? 11 : 9,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: isFirst
                              ? (isDark
                                  ? [
                                      accentColor.withValues(alpha: 0.24),
                                      const Color(0xFF171206),
                                    ]
                                  : [
                                      accentColor.withValues(alpha: 0.18),
                                      const Color(0xFFFFFBEB),
                                    ])
                              : [
                                  accentColor.withValues(
                                    alpha: isDark ? 0.15 : 0.10,
                                  ),
                                  Colors.transparent,
                                ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isFirst
                              ? shineColor.withValues(alpha: 0.78)
                              : accentColor.withValues(alpha: 0.52),
                          width: isFirst ? 1.4 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.topCenter,
                            children: [
                              Container(
                                width: isFirst ? 42 : 36,
                                height: isFirst ? 42 : 36,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      shineColor.withValues(alpha: 0.34),
                                      accentColor.withValues(alpha: 0.14),
                                    ],
                                  ),
                                  border: Border.all(
                                    color: shineColor,
                                    width: isFirst ? 1.7 : 1.2,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  _initialFor(w.displayName),
                                  style: GoogleFonts.cairo(
                                    fontSize: isFirst ? 16 : 14,
                                    fontWeight: FontWeight.w900,
                                    color: isDark ? shineColor : accentColor,
                                  ),
                                ),
                              ),
                              if (isFirst)
                                const Positioned(
                                  top: -8,
                                  child: Text(
                                    '👑',
                                    style: TextStyle(fontSize: 12, height: 1.0),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      medal,
                                      style: TextStyle(
                                        fontSize: isFirst ? 15 : 13,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        w.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.cairo(
                                          fontSize: isFirst ? 13.5 : 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: isFirst && isDark
                                              ? shineColor
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '«${w.titleAr}»',
                                  softWrap: true,
                                  style: GoogleFonts.arefRuqaa(
                                    fontSize: isFirst ? 16 : 14,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? shineColor : accentColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '+${_ar(w.netScore)}',
                                style: GoogleFonts.cairo(
                                  fontSize: isFirst ? 14.5 : 13,
                                  fontWeight: FontWeight.w900,
                                  color: accentColor,
                                ),
                              ),
                              if (w.badgeDays > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accentColor.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${_ar(w.badgeDays)} يوم توثيق',
                                    style: GoogleFonts.cairo(
                                      fontSize: 9.2,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? shineColor
                                          : const Color(0xFF78350F),
                                    ),
                                  ),
                                ),
                            ],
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
    }).toList();

    return [headerBanner, ...cards];
  }

  List<Widget> _buildMyAwardsSection(bool isDark, Color accent) {
    final uid = GardenContestService.instance.currentUserId;
    if (uid == null || uid.isEmpty || !GardenContestService.instance.isSignedIn) {
      return [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0E221D) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _gold.withValues(alpha: 0.32)),
          ),
          child: Column(
            children: [
              const Text('🔐', style: TextStyle(fontSize: 38)),
              const SizedBox(height: 8),
              Text(
                'اربط حساب Google لعرض ألقابك',
                style: GoogleFonts.cairo(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'سجّل دخولك بحساب Google للمشاركة في المسابقات والاحتفاظ بكل ألقابك الأسطورية الدائمة.',
                textAlign: TextAlign.center,
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _openGoogleLinkDialog,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: const Color(0xFF1F1602),
                ),
                icon: const Icon(Icons.login_rounded, size: 18),
                label: Text(
                  'ربط الحساب الآن',
                  style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ];
    }

    if (_loadingMyAwards) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    if (_myAwards.isEmpty && _myCertificates.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0E221D) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _gold.withValues(alpha: 0.30)),
          ),
          child: Column(
            children: [
              const Text('🏅', style: TextStyle(fontSize: 40)),
              const SizedBox(height: 8),
              Text(
                'لم تحصد ألقاباً أسطورية بعد',
                style: GoogleFonts.cairo(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: isDark ? _goldLight : const Color(0xFF064E3B),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'شارك في المسابقة الحالية وحقق الحد الأدنى لتنال شهادة مشاركة مميزة، أو نافس على أول 3 مراكز لتربح لقباً أسطورياً وبستان VIP.',
                textAlign: TextAlign.center,
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],
          ),
        ),
      ];
    }

    final certSection = _myCertificates.isEmpty
        ? const <Widget>[]
        : <Widget>[
            if (_myAwards.isNotEmpty) const SizedBox(height: 16),
            Text(
              '📜 شهادات إتمام التحدي والمشاركة (${_ar(_myCertificates.length)})',
              style: GoogleFonts.cairo(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: isDark ? _goldLight : accent,
              ),
            ),
            const SizedBox(height: 8),
            ..._myCertificates.map(
              (cert) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: isDark
                        ? const [Color(0xFF0D2820), Color(0xFF091915)]
                        : const [Color(0xFFECFDF5), Colors.white],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.48),
                  ),
                ),
                child: Row(
                  children: [
                    const Text('📜', style: TextStyle(fontSize: 24)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cert.badgeTitleAr,
                            style: GoogleFonts.cairo(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? const Color(0xFF6EE7B7)
                                  : const Color(0xFF065F46),
                            ),
                          ),
                          Text(
                            '${cert.contestTitle} • المركز ${_ar(cert.rank)} (+${_ar(cert.netScore)})',
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'مشاركة الشهادة',
                      onPressed: () => _shareCertificateCard(cert),
                      icon: Icon(
                        Icons.share_rounded,
                        size: 19,
                        color: isDark
                            ? const Color(0xFF6EE7B7)
                            : const Color(0xFF047857),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ];

    if (_myAwards.isEmpty) {
      return certSection;
    }

    return [
      Text(
        'اضغط على أي لقب لتحديده كاللقب البارز الذي يظهر بعد «خاطرة طيبة» في خواطر الخير:',
        style: GoogleFonts.cairo(
          fontSize: 11.5,
          color: isDark ? Colors.white70 : Colors.black54,
        ),
      ),
      const SizedBox(height: 10),
      ..._myAwards.map(
        (award) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _handleSelectFeatured(award),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: award.primaryColor
                    .withValues(alpha: isDark ? 0.14 : 0.09),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: award.primaryColor
                      .withValues(alpha: award.isFeatured ? 0.95 : 0.45),
                  width: award.isFeatured ? 1.6 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Text(award.rankMedal, style: const TextStyle(fontSize: 26)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '«${award.titleAr}»',
                          softWrap: true,
                          style: GoogleFonts.cairo(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (award.contestTitle.isNotEmpty)
                          Text(
                            award.contestTitle,
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        if (award.badgeDaysAwarded > 0)
                          Text(
                            'المكافأة: ${_ar(award.badgeDaysAwarded)} يوم توثيق + واجهة VIP',
                            style: GoogleFonts.cairo(
                              fontSize: 10.5,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'مشاركة الإنجاز',
                    onPressed: () => _shareAwardCard(award),
                    icon: Icon(
                      Icons.share_rounded,
                      size: 19,
                      color: award.primaryColor,
                    ),
                  ),
                  if (award.isFeatured)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: award.primaryColor.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'البارز ✓',
                        style: GoogleFonts.cairo(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: () => _openGardenVisit(uid, 'بستاني'),
        icon: const Icon(Icons.visibility_outlined, size: 18),
        label: Text(
          'معاينة صفحة بستاني VIP',
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? _goldLight : accent,
          side: BorderSide(color: _gold.withValues(alpha: 0.65)),
        ),
      ),
      ...certSection,
    ];
  }
}

class _ContestCountdownPill extends StatefulWidget {
  final String prefix;
  final DateTime target;
  final bool isActive;
  final DateTime? startedAt;

  const _ContestCountdownPill({
    required this.prefix,
    required this.target,
    this.isActive = false,
    this.startedAt,
  });

  @override
  State<_ContestCountdownPill> createState() => _ContestCountdownPillState();
}

class _ContestCountdownPillState extends State<_ContestCountdownPill> {
  Timer? _timer;
  late Duration _remaining;

  @override
  void initState() {
    super.initState();
    _remaining = _compute();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _remaining = _compute());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Duration _compute() {
    final diff = widget.target.toUtc().difference(DateTime.now().toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }

  @override
  Widget build(BuildContext context) {
    final days = _remaining.inDays;
    final hours = _remaining.inHours % 24;
    final mins = _remaining.inMinutes % 60;
    const ar = QuranTextFormatter.toArabicDigits;
    final formatted = days > 0
        ? '${ar(days.toString())} يوم • ${ar(hours.toString())} س • ${ar(mins.toString())} د'
        : '${ar(hours.toString())} س • ${ar(mins.toString())} د';
    final isUrgent =
        widget.isActive && _remaining > Duration.zero && _remaining.inHours < 6;
    final accentColor =
        isUrgent ? const Color(0xFFFCA5A5) : const Color(0xFFFDE68A);
    double? elapsedRatio;
    if (widget.isActive && widget.startedAt != null) {
      final totalMs = widget.target
          .toUtc()
          .difference(widget.startedAt!.toUtc())
          .inMilliseconds;
      final elapsedMs = DateTime.now()
          .toUtc()
          .difference(widget.startedAt!.toUtc())
          .inMilliseconds;
      if (totalMs > 0) {
        elapsedRatio = (elapsedMs / totalMs).clamp(0.0, 1.0);
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isUrgent
            ? const Color(0xFF7F1D1D).withValues(alpha: 0.42)
            : Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accentColor.withValues(alpha: isUrgent ? 0.78 : 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isUrgent ? Icons.local_fire_department_rounded : Icons.timer_outlined,
                size: 16,
                color: accentColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isUrgent
                      ? 'اللحظات الأخيرة! $formatted'
                      : '${widget.prefix}: $formatted',
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          if (elapsedRatio != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: elapsedRatio,
                minHeight: 4,
                backgroundColor: Colors.black.withValues(alpha: 0.25),
                valueColor: AlwaysStoppedAnimation<Color>(accentColor),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
