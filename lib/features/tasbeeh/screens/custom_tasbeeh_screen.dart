import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:religious_tasks_app/core/navigation/app_route_tracker.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/community/screens/community_posts_screen.dart';
import 'package:religious_tasks_app/features/garden/screens/dhikr_garden_screen.dart';
import 'package:religious_tasks_app/shared/widgets/spam_ban_widgets.dart';
import '../providers/tasbeeh_view_model.dart';
import '../widgets/custom/tasbeeh_counter.dart';

class CustomTasbeehScreen extends StatefulWidget {
  const CustomTasbeehScreen({super.key});

  @override
  State<CustomTasbeehScreen> createState() => _CustomTasbeehScreenState();
}

class _CustomTasbeehScreenState extends State<CustomTasbeehScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  Future<void> _promptGoogleLink(TasbeehViewModel vm) async {
    if (vm.isLinkingAccount) return;
    final email = await vm.linkGoogleAccount();
    if (email != null && mounted) {
      await ensureCommunityDisplayNameIfMissing(
        context,
        forceRefresh: true,
      );
    }
  }

  bool _handleTasbeehTap(TasbeehViewModel vm) {
    final wasBannedBefore = vm.isChallengeBanned;
    final outcome = vm.increment();
    if (outcome.requiresGoogleLink) {
      unawaited(
        showRequireGoogleAccountDialog(
          context,
          description:
              'يلزم ربط حساب Google (Gmail) أولاً لتتمكن من التسبيح والمشاركة في تحدي المليون وحفظ تقدمك 🤍',
          onLinkNow: () => unawaited(_promptGoogleLink(vm)),
        ),
      );
      return false;
    }
    if (outcome.isBanned) {
      HapticFeedback.heavyImpact();
      if (!wasBannedBefore) {
        final ban = vm.challengeBan;
        unawaited(
          showSpamBanDialog(
            context,
            scopeName: 'تحدي المليون بالسبحة',
            buttonLabel: 'التسبيح',
            banStage: ban.spamBanStage,
            isPermanentlyBanned: ban.isPermanentlyBanned,
            banDurationMinutes: ban.effectiveBanDurationMinutes,
          ),
        );
      }
      return false;
    }
    if (outcome.requiresHumanCheck) {
      unawaited(
        showHumanVerificationDialog(
          context,
          scopeLabel: 'السبحة وتحدي المليون',
          onVerified: vm.completeHumanCheck,
        ),
      );
      return false;
    }
    if (!outcome.accepted &&
        outcome.feedbackMessage != null &&
        outcome.feedbackMessage!.contains('تنبيه:')) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFFB45309),
            duration: const Duration(seconds: 3),
            content: Text(
              outcome.feedbackMessage!,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        );
    }
    return outcome.accepted;
  }

  String _formatArabicCount(int value) {
    final s = value.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final posFromEnd = s.length - i;
      buffer.write(s[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write('٬');
      }
    }
    return QuranTextFormatter.toArabicDigits(buffer.toString());
  }

  String _formatMilestoneChip(int milestone) {
    if (milestone >= 1000000) {
      return '${QuranTextFormatter.toArabicDigits((milestone ~/ 1000000).toString())} مليون';
    }
    if (milestone >= 1000) {
      return '${QuranTextFormatter.toArabicDigits((milestone ~/ 1000).toString())} ألف';
    }
    return QuranTextFormatter.toArabicDigits(milestone.toString());
  }

  @override
  Widget build(BuildContext context) {
    AppRouteTracker.instance.tagRoute(
      ModalRoute.of(context),
      AppRouteTracker.customTasbeehRoute,
    );
    final vm = Provider.of<TasbeehViewModel>(context);
    if (vm.recentlyUnlockedRivers > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final count = vm.consumeRecentlyUnlockedRivers();
        if (count > 0) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: const Color(0xFF0E7490),
              content: Text(
                count == 1
                    ? 'ما شاء الله! أتممت ١٠٠ تسبيحة في تحدي المليون وفُتح لك نهر جديد في بستانك 💧✨'
                    : 'ما شاء الله! فُتح لك ${QuranTextFormatter.toArabicDigits(count.toString())} أنهار جديدة في بستانك 💧✨',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          );
        }
      });
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emerald = context.primaryColor;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor:
            isDark ? const Color(0xFF051412) : context.appScaffoldBg,
        appBar: AppBar(
          title: const Text(
            'السبحة الإلكترونية',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: textPrimary,
          actions: [
            if (vm.counter > 0)
              IconButton(
                tooltip: 'تصفير الجلسة',
                onPressed: vm.reset,
                icon: const Icon(Icons.refresh_rounded, size: 22),
              ),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? const [
                          Color(0xFF051814),
                          Color(0xFF071F1B),
                          Color(0xFF040F13),
                        ]
                      : context.appBgGradient,
                ),
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(
                painter: _TasbeehBackgroundPatternPainter(
                  goldColor: _gold,
                  emeraldColor: emerald,
                  isDark: isDark,
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 28)
                            .clamp(0.0, double.infinity),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildGlobalChallengeCard(vm, isDark, emerald),
                          Padding(
                            padding: const EdgeInsets.only(top: 12, bottom: 4),
                            child: _buildSalawatPlaque(isDark, emerald),
                          ),
                          Center(
                            child: vm.isChallengeBanned &&
                                    (vm.challengeBan.isPermanentlyBanned ||
                                        vm.challengeBan.spamBanUntil != null)
                                ? RepaintBoundary(
                                    child: SpamBanNoticeCard(
                                      scopeName: 'تحدي المليون بالسبحة',
                                      banUntil: vm.challengeBan.spamBanUntil,
                                      clockOffset: vm.serverClockOffset,
                                      banMinutes: vm.challengeBan
                                          .effectiveBanDurationMinutes,
                                      banStage: vm.challengeBan.spamBanStage,
                                      isPermanentlyBanned:
                                          vm.challengeBan.isPermanentlyBanned,
                                      banReason: vm.challengeBan.lastBanReason,
                                      isRefreshing: vm.isRefreshingBan,
                                      onRefreshStatus: vm.refreshBanStatus,
                                      onExpired: vm.clearExpiredBan,
                                    ),
                                  )
                                : TasbeehCounter(
                                    count: vm.counter,
                                    onIncrement: () => _handleTasbeehTap(vm),
                                    cooldownRemainingMsProvider: () =>
                                        vm.lastCooldownRemainingMs,
                                    isCompleted: vm.isChallengeCompleted,
                                    requiresAuth:
                                        vm.globalContributionRequiresAccount,
                                    cycleSize: 33,
                                    cooldownDuration: vm.currentCooldown,
                                  ),
                          ),
                          const SizedBox(height: 8),
                          Center(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  AppRouteTracker.instance.openNamedOrPopBack(
                                context: context,
                                tag: AppRouteTracker.dhikrGardenRoute,
                                builder: (_) => const DhikrGardenScreen(),
                                checkEmbeddedGardenRoot: true,
                              ),
                              icon: const Icon(
                                Icons.park_rounded,
                                size: 17,
                                color: _gold,
                              ),
                              label: Text(
                                'شاهد أنهارك في بستان الذكر 💧',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? _goldLight : emerald,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: _gold.withValues(alpha: 0.55),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGlobalChallengeCard(
    TasbeehViewModel vm,
    bool isDark,
    Color emerald,
  ) {
    final percentStr = QuranTextFormatter.toArabicDigits(
      (vm.globalProgress * 100).toStringAsFixed(1),
    );
    final globalCountAr = _formatArabicCount(vm.globalCount);
    final personalCountAr = _formatArabicCount(vm.totalCounter);
    final nextGoalAr = _formatArabicCount(vm.currentMilestone);

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0C221E).withValues(alpha: 0.88)
            : Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.42 : 0.55),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: isDark ? 0.18 : 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.groups_rounded,
                  color: _gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'تحدي المليون صلاة على النبي ﷺ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      vm.participantsCount > 0
                          ? 'يشارك في التحدي: ${_formatArabicCount(vm.participantsCount)} مسلماً'
                          : 'العداد العالمي المشترك بين جميع المستخدمين',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: emerald.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: emerald.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (vm.hasPendingGlobalSync &&
                        !vm.globalContributionRequiresAccount &&
                        !vm.globalSyncFailed) ...[
                      SizedBox(
                        width: 11,
                        height: 11,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.7,
                          color: isDark ? _goldLight : emerald,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      '$percentStr٪',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: isDark ? _goldLight : emerald,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: vm.globalProgress,
              backgroundColor:
                  isDark ? Colors.white10 : emerald.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(
                vm.isChallengeCompleted ? const Color(0xFF16A34A) : _gold,
              ),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: _buildStatMiniTile(
                  isDark: isDark,
                  label: 'وصلنا إلى',
                  value: globalCountAr,
                  valueColor: isDark ? Colors.tealAccent : emerald,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildStatMiniTile(
                  isDark: isDark,
                  label: 'مساهمتك الكلية',
                  value: personalCountAr,
                  valueColor: isDark ? _goldLight : const Color(0xFF92400E),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildStatMiniTile(
                  isDark: isDark,
                  label: 'المحطة القادمة',
                  value: nextGoalAr,
                  valueColor: isDark ? Colors.white : const Color(0xFF334155),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildGardenRiverProgressBanner(vm, isDark),
          if (vm.globalContributionRequiresAccount || vm.globalSyncFailed) ...[
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: isDark ? 0.15 : 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: vm.globalContributionRequiresAccount
                  ? Row(
                      children: [
                        Expanded(
                          child: Text(
                            'يلزم ربط حساب Google (Gmail) أولاً للبدء في التسبيح والمشاركة في تحدي المليون.',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.orange.shade200
                                  : Colors.orange.shade800,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: vm.isLinkingAccount
                              ? null
                              : () => unawaited(_promptGoogleLink(vm)),
                          child: const Text(
                            'ربط الآن',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Text(
                      'تعذر الإرسال الآن — ستُعاد المزامنة تلقائياً.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.orange.shade200
                            : Colors.orange.shade800,
                      ),
                    ),
            ),
          ],
          if (vm.achievedMilestones.isNotEmpty) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: vm.achievedMilestones.reversed.map((milestone) {
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: isDark ? 0.16 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _gold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.stars_rounded, color: _gold, size: 13),
                      const SizedBox(width: 4),
                      Text(
                        _formatMilestoneChip(milestone),
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10.5,
                          color: isDark ? _goldLight : const Color(0xFF92400E),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(growable: false),
            ),
          ],
          if (vm.isChallengeCompleted) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.45),
                ),
              ),
              child: const Text(
                'ما شاء الله! تم تحقيق الهدف المليون! جزاكم الله خيراً ✓',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  color: Color(0xFF16A34A),
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGardenRiverProgressBanner(
    TasbeehViewModel vm,
    bool isDark,
  ) {
    final unlocked = vm.canEarnGardenRiver;
    final banned = vm.isGardenBanned;
    final progress = vm.challengeRiverProgress;
    final remaining = vm.challengeRiverRemaining;
    final accentWater = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: accentWater.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accentWater.withValues(alpha: isDark ? 0.35 : 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            banned
                ? '⛔ عداد أنهار البستان متوقف مؤقتاً أثناء فترة الحظر.'
                : !unlocked
                    ? '💧 لفتح أول نهر ببستانك: أتمم أذكار الصباح أو المساء، وبعدها كل ١٠٠ تسبيحة هنا تفتح نهراً جديداً للروضات التالية'
                    : progress >= 100
                        ? '💧 ما شاء الله! اكتملت ١٠٠ تسبيحة — جاري فتح نهر جديد في بستانك...'
                        : '💧 نهر الروضات (${QuranTextFormatter.toArabicDigits(progress.toString())} / ١٠٠ تسبيحة • متبقي ${QuranTextFormatter.toArabicDigits(remaining.toString())})',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.lightBlue.shade100 : const Color(0xFF0369A1),
            ),
          ),
          if (unlocked && !banned) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (progress / 100).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: isDark
                    ? Colors.white10
                    : accentWater.withValues(alpha: 0.14),
                valueColor: AlwaysStoppedAnimation<Color>(accentWater),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatMiniTile({
    required bool isDark,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.grey.shade200,
        ),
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
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSalawatPlaque(bool isDark, Color emerald) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 17, 18, 13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: isDark
              ? [
                  const Color(0xFF0E2C24).withValues(alpha: 0.85),
                  const Color(0xFF0A201B).withValues(alpha: 0.85),
                ]
              : [
                  Colors.white.withValues(alpha: 0.94),
                  const Color(0xFFECFDF5).withValues(alpha: 0.94),
                ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.5 : 0.65),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? _gold : emerald).withValues(alpha: 0.1),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.auto_awesome_rounded,
            size: 16,
            color: _gold.withValues(alpha: 0.85),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  height: 1.35,
                  color: isDark ? _goldLight : emerald,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Icon(
            Icons.auto_awesome_rounded,
            size: 16,
            color: _gold.withValues(alpha: 0.85),
          ),
        ],
      ),
    );
  }
}

class _TasbeehBackgroundPatternPainter extends CustomPainter {
  final Color goldColor;
  final Color emeraldColor;
  final bool isDark;

  const _TasbeehBackgroundPatternPainter({
    required this.goldColor,
    required this.emeraldColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final baseColor = isDark ? goldColor : emeraldColor;
    final latticePaint = Paint()
      ..color = baseColor.withValues(alpha: isDark ? 0.08 : 0.065)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;

    final starPaint = Paint()
      ..color = goldColor.withValues(alpha: isDark ? 0.1 : 0.09)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    const double cell = 64.0;
    final int cols = (size.width / cell).ceil() + 1;
    final int rows = (size.height / cell).ceil() + 1;

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final cx = c * cell;
        final cy = r * cell;
        const rOuter = 18.0;
        const rInner = 7.5;

        final diamondPath = Path()
          ..moveTo(cx, cy - cell / 2)
          ..lineTo(cx + cell / 2, cy)
          ..lineTo(cx, cy + cell / 2)
          ..lineTo(cx - cell / 2, cy)
          ..close();
        canvas.drawPath(diamondPath, latticePaint);

        final starPath = Path();
        for (int i = 0; i < 16; i++) {
          final radius = i.isEven ? rOuter : rInner;
          final angle = (math.pi * i) / 8;
          final x = cx + radius * math.cos(angle);
          final y = cy + radius * math.sin(angle);
          if (i == 0) {
            starPath.moveTo(x, y);
          } else {
            starPath.lineTo(x, y);
          }
        }
        starPath.close();
        canvas.drawPath(starPath, starPaint);
      }
    }

    if (size.width > 40 && size.height > 40) {
      final framePaint = Paint()
        ..color = goldColor.withValues(alpha: isDark ? 0.24 : 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;

      final outerRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(10, 10, size.width - 20, size.height - 20),
        const Radius.circular(18),
      );
      final innerRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(15, 15, size.width - 30, size.height - 30),
        const Radius.circular(14),
      );
      canvas.drawRRect(outerRect, framePaint);
      canvas.drawRRect(
        innerRect,
        framePaint..color = goldColor.withValues(alpha: isDark ? 0.14 : 0.18),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TasbeehBackgroundPatternPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.goldColor != goldColor ||
        oldDelegate.emeraldColor != emeraldColor;
  }
}
