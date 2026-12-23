import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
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

  bool _loading = true;
  bool _loadingMyAwards = false;
  bool _joining = false;
  bool _settingFeatured = false;
  int _selectedSegment = 0;
  GardenContestOverview? _overview;
  List<LegendaryAward> _myAwards = const [];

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

    final results = await Future.wait<dynamic>([overviewFuture, awardsFuture]);
    if (!mounted) return;
    setState(() {
      _overview = results[0] as GardenContestOverview?;
      _myAwards = results[1] as List<LegendaryAward>;
      _loading = false;
      _loadingMyAwards = false;
    });
  }

  Future<void> _refreshMyAwardsOnly() async {
    final uid = GardenContestService.instance.currentUserId;
    if (uid == null || uid.isEmpty) return;
    setState(() => _loadingMyAwards = true);
    final awards = await GardenContestService.instance.fetchOwnerAwards(uid);
    if (!mounted) return;
    setState(() {
      _myAwards = awards;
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
    return [
      _buildHeroCard(contest, overview?.myEntry, isDark, accent),
      if (board.isNotEmpty) ...[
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
                        ? 'تم استبعاد هذا الحساب من المسابقة.'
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

  Widget _buildPodiumCard(
    List<GardenContestLeaderRow> board,
    GardenContest contest,
    bool isDark,
    Color accent,
  ) {
    final first = board.isNotEmpty ? board[0] : null;
    final second = board.length > 1 ? board[1] : null;
    final third = board.length > 2 ? board[2] : null;

    Widget slot(
      GardenContestLeaderRow? row,
      String medal,
      Color color,
      double barHeight,
      bool isCenter,
    ) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: row == null
              ? null
              : () => _openGardenVisit(row.userId, row.displayName),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(medal, style: TextStyle(fontSize: isCenter ? 26 : 21)),
              const SizedBox(height: 3),
              Text(
                row?.displayName ?? '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GoogleFonts.cairo(
                  fontSize: isCenter ? 12 : 11,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              Text(
                row == null ? '' : '+${_ar(row.netScore)}',
                style: GoogleFonts.cairo(
                  fontSize: isCenter ? 13 : 11.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                height: barHeight,
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      color.withValues(alpha: isDark ? 0.42 : 0.32),
                      color.withValues(alpha: isDark ? 0.14 : 0.10),
                    ],
                  ),
                  border: Border.all(
                    color: color.withValues(alpha: 0.72),
                    width: isCenter ? 1.4 : 1.0,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  row == null ? '—' : _ar(row.rank),
                  style: GoogleFonts.cairo(
                    fontSize: isCenter ? 20 : 16,
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : color,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E221D) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold.withValues(alpha: 0.34)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            contest.isRewarded ? '👑 منصة تتويج الأبطال' : '🥇 منصة الصدارة الآن',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: isDark ? _goldLight : accent,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 158,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                slot(second, '🥈', _diamond, 56, false),
                slot(first, '🥇', _gold, 78, true),
                slot(third, '🥉', _bronze, 44, false),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrizesCard(GardenContest contest, bool isDark) {
    Widget prizeRow(String medal, String title, int days, Color accentColor) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: isDark ? 0.13 : 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accentColor.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            Text(medal, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'لقب فريد: «$title»',
                    softWrap: true,
                    style: GoogleFonts.cairo(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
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
          prizeRow('🥇', contest.reward1Title, contest.reward1BadgeDays, _gold),
          prizeRow(
            '🥈',
            contest.reward2Title,
            contest.reward2BadgeDays,
            _diamond,
          ),
          prizeRow(
            '🥉',
            contest.reward3Title,
            contest.reward3BadgeDays,
            _bronze,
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
              mainAxisSize: MainAxisSize.min,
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
                Text(
                  isLive
                      ? 'مباشر • تتحدث النقاط تلقائياً بدون ريفرش'
                      : 'تحديث تلقائي مستمر...',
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
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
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
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _openGardenVisit(row.userId, row.displayName),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: row.isMe
                          ? accent.withValues(alpha: isDark ? 0.26 : 0.12)
                          : (row.rank <= 3
                              ? _gold.withValues(alpha: isDark ? 0.11 : 0.07)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : Colors.black.withValues(alpha: 0.03))),
                      borderRadius: BorderRadius.circular(12),
                      border: row.isMe
                          ? Border.all(color: _gold.withValues(alpha: 0.7))
                          : null,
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
                        Text(
                          '+${_ar(row.netScore)}',
                          style: GoogleFonts.cairo(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: isDark ? _goldLight : accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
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
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0E221D) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _gold.withValues(alpha: 0.30)),
          ),
          child: Column(
            children: [
              const Text('👑', style: TextStyle(fontSize: 40)),
              const SizedBox(height: 8),
              Text(
                'قاعة الشرف تنتظر أول الأبطال!',
                style: GoogleFonts.cairo(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: isDark ? _goldLight : const Color(0xFF064E3B),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'بمجرد انتهاء أول مسابقة وتتويج الفائزين، ستظهر هنا كل المسابقات وأسماء أبطالها وألقابهم الدائمة.',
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

    final grouped = <String, List<GardenContestWinnerRow>>{};
    for (final w in winners) {
      grouped.putIfAbsent(w.contestId, () => <GardenContestWinnerRow>[]).add(w);
    }

    return grouped.entries.map((entry) {
      final list = List<GardenContestWinnerRow>.from(entry.value)
        ..sort((a, b) => a.rank.compareTo(b.rank));
      final contestTitle =
          list.first.contestTitle.trim().isNotEmpty
              ? list.first.contestTitle
              : 'مسابقة بستان الذكر';

      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF10201A) : const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _gold.withValues(alpha: 0.42)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('🏆', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    contestTitle,
                    style: GoogleFonts.cairo(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: isDark ? _goldLight : const Color(0xFF78350F),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...list.map((w) {
              final accentColor = switch (w.rank) {
                1 => _gold,
                2 => _diamond,
                _ => _bronze,
              };
              final medal = switch (w.rank) {
                1 => '🥇',
                2 => '🥈',
                _ => '🥉',
              };
              return Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _openGardenVisit(w.userId, w.displayName),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: isDark ? 0.14 : 0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.48),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(medal, style: const TextStyle(fontSize: 20)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                w.displayName,
                                style: GoogleFonts.cairo(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '«${w.titleAr}»',
                                softWrap: true,
                                style: GoogleFonts.cairo(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.white70
                                      : const Color(0xFF78350F),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '+${_ar(w.netScore)}',
                              style: GoogleFonts.cairo(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: accentColor,
                              ),
                            ),
                            if (w.badgeDays > 0)
                              Text(
                                '${_ar(w.badgeDays)}ي توثيق',
                                style: GoogleFonts.cairo(
                                  fontSize: 9.5,
                                  color:
                                      isDark ? Colors.white60 : Colors.black54,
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
      );
    }).toList();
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

    if (_myAwards.isEmpty) {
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
                'شارك في المسابقة الحالية ونافس على أحد المراكز الثلاثة الأولى لتحصل على لقب فريد لا يتكرر وشارة توثيق وصفحة بستان VIP.',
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
    ];
  }
}

class _ContestCountdownPill extends StatefulWidget {
  final String prefix;
  final DateTime target;

  const _ContestCountdownPill({
    required this.prefix,
    required this.target,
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFDE68A).withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.timer_outlined,
            size: 16,
            color: Color(0xFFFDE68A),
          ),
          const SizedBox(width: 6),
          Text(
            '${widget.prefix}: $formatted',
            style: GoogleFonts.cairo(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: const Color(0xFFFDE68A),
            ),
          ),
        ],
      ),
    );
  }
}
