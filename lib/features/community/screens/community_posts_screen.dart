import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/shared/widgets/app_refresh_indicator.dart';

import '../models/community_post.dart';
import '../models/verification_badge.dart';
import '../providers/community_view_model.dart';
import '../services/community_service.dart';
import '../services/referral_verification_service.dart';
import '../widgets/community_post_card.dart';

class CommunityPostsScreen extends StatefulWidget {
  final bool embedded;

  const CommunityPostsScreen({
    super.key,
    this.embedded = false,
  });

  @override
  State<CommunityPostsScreen> createState() => _CommunityPostsScreenState();
}

bool _isCommunityDisplayNamePromptOpen = false;

Future<void> ensureCommunityDisplayNameIfMissing(
  BuildContext context, {
  bool forceRefresh = false,
}) async {
  if (!context.mounted || _isCommunityDisplayNamePromptOpen) return;
  late final CommunityViewModel vm;
  try {
    vm = Provider.of<CommunityViewModel>(context, listen: false);
  } catch (_) {
    return;
  }
  if (!vm.isAuthenticated) return;
  if (forceRefresh || vm.quota == null) {
    await vm.loadMySpace();
    if (!context.mounted) return;
  }
  final quota = vm.quota;
  if (quota == null || quota.hasDisplayName) return;

  _isCommunityDisplayNamePromptOpen = true;
  try {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EditDisplayNameDialog(
        vm: vm,
        initialName: vm.displayName ?? '',
        mandatory: true,
      ),
    );
    if (saved == true && context.mounted) {
      _showCommunitySnack(
        context,
        'تم حفظ اسمك الظاهر في خواطر الخير بنجاح ✓',
      );
    }
  } finally {
    _isCommunityDisplayNamePromptOpen = false;
  }
}

class _CommunityPostsScreenState extends State<CommunityPostsScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  final ScrollController _feedScrollController = ScrollController();

  int _selectedSegment = 0;
  bool _isManualRefreshing = false;

  @override
  void dispose() {
    _feedScrollController.removeListener(_onFeedScroll);
    _feedScrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _feedScrollController.addListener(_onFeedScroll);
    if (!widget.embedded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          Provider.of<CommunityViewModel>(context, listen: false)
              .markFeedAsSeen();
        } catch (_) {}
      });
    }
  }

  void _onFeedScroll() {
    if (_selectedSegment != 0 || !_feedScrollController.hasClients) return;
    final pos = _feedScrollController.position;
    final prefetchDistance = pos.viewportDimension * 2.5 < 1400
        ? 1400.0
        : pos.viewportDimension * 2.5;
    if (pos.pixels >= pos.maxScrollExtent - prefetchDistance) {
      try {
        final vm = Provider.of<CommunityViewModel>(context, listen: false);
        if (vm.hasMoreFeed && !vm.isLoadingMoreFeed && !vm.isLoadingFeed) {
          vm.loadMoreFeed();
        }
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final vm = Provider.of<CommunityViewModel>(context);
    final posts = _selectedSegment == 0 ? vm.filteredFeedPosts : vm.myPosts;
    final mostLikedId = _selectedSegment == 0 ? vm.mostLikedPostId : null;
    final isLoading =
        _selectedSegment == 0 ? vm.isLoadingFeed : vm.isLoadingMyPosts;

    final body = AppRefreshIndicator(
      onRefresh: () => vm.refreshAll(reshuffle: true),
      child: CustomScrollView(
        controller: _feedScrollController,
        physics: kAppPullToRefreshPhysics,
        slivers: [
          _SafeSliverFloatingHeader(
            snapMode: FloatingHeaderSnapMode.overlay,
            animationStyle: const AnimationStyle(
              duration: Duration(milliseconds: 220),
              reverseDuration: Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeOutCubic,
            ),
            child: RepaintBoundary(
              child: ColoredBox(
                color: context.appScaffoldBg,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildCompactTopCard(context, vm, isDark, accent),
                      const SizedBox(height: 8),
                      _buildSegmentSwitcher(isDark, accent, vm),
                      if (_selectedSegment == 0) ...[
                        const SizedBox(height: 8),
                        _buildCategoryFilterBar(isDark, accent, vm),
                        _buildLikesChallengeBanner(isDark, accent, vm),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
                if (isLoading && posts.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  )
                else if (vm.errorMessage != null &&
                    _selectedSegment == 0 &&
                    posts.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyState(
                      icon: Icons.wifi_off_rounded,
                      title: vm.errorMessage!,
                      subtitle: 'تحقق من اتصال الإنترنت ثم اسحب للتحديث.',
                      isDark: isDark,
                      actionLabel: 'إعادة المحاولة',
                      onAction: vm.loadFeed,
                    ),
                  )
                else if (_selectedSegment == 1 && !vm.isAuthenticated)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyState(
                      icon: Icons.person_outline_rounded,
                      title: 'اربط حساب Google لعرض منشوراتك',
                      subtitle:
                          'بعد ربط حسابك من الإعدادات ستظهر هنا منشوراتك وحالة مراجعتها.',
                      isDark: isDark,
                      actionLabel: vm.isLinkingAccount
                          ? 'جاري الربط...'
                          : 'ربط حساب Google الآن',
                      onAction: vm.isLinkingAccount
                          ? null
                          : () => _handleLinkGoogle(vm),
                    ),
                  )
                else if (posts.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyState(
                      icon: Icons.volunteer_activism_outlined,
                      title: _selectedSegment == 0
                          ? 'لا توجد منشورات حالياً'
                          : 'لم ترسل أي منشور بعد',
                      subtitle: _selectedSegment == 0
                          ? 'كن أول من يشارك خاطرة طيبة أو ذكراً نافعاً لإخوتك.'
                          : 'اضغط على زر «كتابة خاطرة» بالأسفل لمشاركة كلمة طيبة.',
                      isDark: isDark,
                      actionLabel: 'كتابة خاطرة',
                      onAction: () => _openComposeFlow(vm),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          if (index >= posts.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Center(
                                child: vm.isLoadingMoreFeed
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            'جاري تحميل المزيد من الخواطر...',
                                            style: GoogleFonts.cairo(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? Colors.white70
                                                  : Colors.black54,
                                            ),
                                          ),
                                        ],
                                      )
                                    : OutlinedButton.icon(
                                        onPressed: vm.loadMoreFeed,
                                        icon: const Icon(
                                          Icons.expand_more_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          'تحميل المزيد من الخواطر',
                                          style: GoogleFonts.cairo(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              isDark ? _goldLight : accent,
                                          side: BorderSide(
                                            color:
                                                _gold.withValues(alpha: 0.55),
                                          ),
                                        ),
                                      ),
                              ),
                            );
                          }
                          final post = posts[index];
                          return RepaintBoundary(
                            key: ValueKey<String>(post.id),
                            child: CommunityPostCard(
                              post: post,
                              showStatusBadge: _selectedSegment == 1,
                              showMostLikedBadge:
                                  mostLikedId != null && post.id == mostLikedId,
                              isLiking: vm.isLiking(post.id),
                              onToggleLike: () => _handleToggleLike(vm, post),
                              onDelete: post.isMine
                                  ? () => _confirmDeletePost(vm, post)
                                  : null,
                              onReport: !post.isMine
                                  ? () => _showReportDialog(vm, post)
                                  : null,
                            ),
                          );
                        },
                        childCount: posts.length +
                            (_selectedSegment == 0 &&
                                    (vm.hasMoreFeed || vm.isLoadingMoreFeed)
                                ? 1
                                : 0),
                      ),
                    ),
                  ),
        ],
      ),
    );

    final scaffold = Scaffold(
      backgroundColor:
          widget.embedded ? Colors.transparent : context.appScaffoldBg,
      appBar: widget.embedded
          ? null
          : AppBar(
              title: Text(
                'خواطر الخير',
                style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openComposeFlow(vm),
        backgroundColor: accent,
        foregroundColor: Colors.white,
        elevation: 4,
        icon: const Icon(Icons.edit_rounded, size: 20),
        label: Text(
          'كتابة خاطرة',
          style: GoogleFonts.cairo(
            fontWeight: FontWeight.bold,
            fontSize: 13.5,
          ),
        ),
      ),
      body: widget.embedded
          ? body
          : Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: context.appBgGradient,
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: SafeArea(child: body),
            ),
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: scaffold,
    );
  }

  Widget _buildCompactTopCard(
    BuildContext context,
    CommunityViewModel vm,
    bool isDark,
    Color accent,
  ) {
    final quota = vm.quota;
    final remaining = quota?.remainingPosts ?? 5;
    final maxPosts = quota?.maxPosts ?? 5;
    final remainingAr = QuranTextFormatter.toArabicDigits(remaining.toString());
    final maxAr = QuranTextFormatter.toArabicDigits(maxPosts.toString());
    final hasName = (vm.displayName ?? '').trim().isNotEmpty;
    final nameLabel = hasName ? vm.displayName!.trim() : 'اختر اسمك الظاهر للناس';

    final isRefreshing =
        _isManualRefreshing || vm.isLoadingFeed || vm.isLoadingMyPosts;

    return Container(
      padding: const EdgeInsets.fromLTRB(13, 10, 12, 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0A241D), Color(0xFF061511)]
              : [accent, context.primaryDarkColor],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.5 : 0.7),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : accent).withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7.5),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(color: _gold.withValues(alpha: 0.7)),
                ),
                child: const Icon(
                  Icons.volunteer_activism_rounded,
                  color: _goldLight,
                  size: 18,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'خواطر الخير',
                  style: GoogleFonts.cairo(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                    color: Colors.white,
                  ),
                ),
              ),
              if (vm.isAuthenticated) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: remaining > 0
                        ? _gold.withValues(alpha: 0.2)
                        : Colors.orange.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (remaining > 0 ? _goldLight : Colors.orangeAccent)
                          .withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    'متبقي $remainingAr/$maxAr',
                    style: GoogleFonts.cairo(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: remaining > 0 ? _goldLight : Colors.orange.shade100,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: isRefreshing ? null : () => _handleManualRefresh(vm),
                  borderRadius: BorderRadius.circular(11),
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: _gold.withValues(alpha: 0.35),
                      ),
                    ),
                    child: isRefreshing
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _goldLight,
                            ),
                          )
                        : const Icon(
                            Icons.refresh_rounded,
                            color: _goldLight,
                            size: 19,
                          ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'شارك ذكراً أو نصيحة طيبة • تُنشر ٣٠ يوماً بعد المراجعة',
            style: GoogleFonts.cairo(
              fontSize: 11,
              height: 1.35,
              color: Colors.white.withValues(alpha: 0.86),
            ),
          ),
          const SizedBox(height: 8),
          if (vm.isAuthenticated)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _showEditDisplayNameDialog(vm),
                borderRadius: BorderRadius.circular(11),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: _gold.withValues(alpha: 0.32),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.badge_outlined,
                        size: 15,
                        color: _goldLight,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                nameLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.cairo(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: hasName
                                      ? Colors.white
                                      : _goldLight.withValues(alpha: 0.9),
                                ),
                              ),
                            ),
                            if (hasName)
                              ValueListenableBuilder<ReferralProfileStatus?>(
                                valueListenable: ReferralVerificationService
                                    .instance.profileNotifier,
                                builder: (context, profile, _) {
                                  if (profile == null ||
                                      profile.badgeStatus ==
                                          AccountBadgeStatus.none) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 5),
                                    child: VerificationBadgeIcon(
                                      status: profile.badgeStatus,
                                      size: 15,
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 10.5,
                              color: Colors.white.withValues(alpha: 0.78),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'بريدك مخفي',
                              style: GoogleFonts.cairo(
                                fontSize: 9.5,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.edit_rounded,
                        size: 14,
                        color: _goldLight,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: _gold.withValues(alpha: 0.32),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 15,
                    color: _goldLight,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'اربط حساب Google للنشر والإعجاب (بريدك مخفي)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Material(
                    color: _goldLight,
                    borderRadius: BorderRadius.circular(9),
                    child: InkWell(
                      onTap: vm.isLinkingAccount
                          ? null
                          : () => _handleLinkGoogle(vm),
                      borderRadius: BorderRadius.circular(9),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: vm.isLinkingAccount
                            ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF062118),
                                ),
                              )
                            : Text(
                                'ربط الآن',
                                style: GoogleFonts.cairo(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF062118),
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSegmentSwitcher(
    bool isDark,
    Color accent,
    CommunityViewModel vm,
  ) {
    final segments = <(IconData, String, String)>[
      (
        Icons.auto_awesome_rounded,
        'المنشورات',
        QuranTextFormatter.toArabicDigits(vm.feedPosts.length.toString()),
      ),
      (
        Icons.person_outline_rounded,
        'منشوراتي',
        QuranTextFormatter.toArabicDigits(vm.myPosts.length.toString()),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFE2E8F0).withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.2 : 0.28),
        ),
      ),
      child: Row(
        children: List.generate(segments.length, (idx) {
          final selected = _selectedSegment == idx;
          final item = segments[idx];
          return Expanded(
            child: GestureDetector(
              onTap: () {
                if (_selectedSegment == idx) return;
                HapticFeedback.selectionClick();
                setState(() => _selectedSegment = idx);
                if (_feedScrollController.hasClients &&
                    _feedScrollController.offset > 0) {
                  _feedScrollController.jumpTo(0);
                }
                if (idx == 1 && vm.isAuthenticated) {
                  vm.loadMySpace();
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: selected
                      ? (isDark ? const Color(0xFF0E2B22) : Colors.white)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: selected
                        ? _gold.withValues(alpha: 0.55)
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.$1,
                      size: 15,
                      color: selected
                          ? (isDark ? _goldLight : accent)
                          : (isDark ? Colors.white60 : const Color(0xFF64748B)),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      item.$2,
                      style: GoogleFonts.cairo(
                        fontSize: 12.5,
                        fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                        color: selected
                            ? (isDark ? _goldLight : accent)
                            : (isDark ? Colors.white60 : const Color(0xFF475569)),
                      ),
                    ),
                    if (idx == 1) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6.5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? (isDark
                                  ? _gold.withValues(alpha: 0.2)
                                  : accent.withValues(alpha: 0.12))
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.black.withValues(alpha: 0.06)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          item.$3,
                          style: GoogleFonts.cairo(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: selected
                                ? (isDark ? _goldLight : accent)
                                : (isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCategoryFilterBar(
    bool isDark,
    Color accent,
    CommunityViewModel vm,
  ) {
    final selectedCategory = vm.selectedCategory;
    final options = <(CommunityPostCategory?, String, IconData)>[
      (null, 'الكل', Icons.apps_rounded),
      (
        CommunityPostCategory.thought,
        CommunityPostCategory.thought.label,
        Icons.auto_awesome_rounded,
      ),
      (
        CommunityPostCategory.dua,
        CommunityPostCategory.dua.label,
        Icons.volunteer_activism_rounded,
      ),
      (
        CommunityPostCategory.ayah,
        CommunityPostCategory.ayah.label,
        Icons.menu_book_rounded,
      ),
    ];

    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final item = options[index];
          final category = item.$1;
          final isSelected = selectedCategory == category;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              if (_feedScrollController.hasClients &&
                  _feedScrollController.offset > 0) {
                _feedScrollController.jumpTo(0);
              }
              vm.setSelectedCategory(category);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? (isDark ? const Color(0xFF0E2B22) : accent)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.white.withValues(alpha: 0.85)),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isSelected
                      ? _gold.withValues(alpha: 0.75)
                      : (isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : const Color(0xFFCBD5E1)),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.$3,
                    size: 13.5,
                    color: isSelected
                        ? (isDark ? _goldLight : Colors.white)
                        : (isDark ? Colors.white60 : const Color(0xFF64748B)),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    item.$2,
                    style: GoogleFonts.cairo(
                      fontSize: 11.5,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      color: isSelected
                          ? (isDark ? _goldLight : Colors.white)
                          : (isDark
                              ? Colors.white70
                              : const Color(0xFF334155)),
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

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDark,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 52,
            color: _gold.withValues(alpha: 0.75),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 12.5,
              height: 1.55,
              color: isDark ? Colors.white60 : const Color(0xFF64748B),
            ),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: context.primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
              ),
              child: Text(
                actionLabel,
                style: GoogleFonts.cairo(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _handleManualRefresh(CommunityViewModel vm) async {
    if (_isManualRefreshing || vm.isLoadingFeed || vm.isLoadingMyPosts) return;
    HapticFeedback.lightImpact();
    setState(() => _isManualRefreshing = true);
    try {
      await vm.refreshAll();
      if (!mounted) return;
      if (vm.errorMessage != null) {
        _showSnack(vm.errorMessage!, isError: true);
      } else {
        _showSnack('تم تحديث الخواطر ✓');
      }
    } finally {
      if (mounted) {
        setState(() => _isManualRefreshing = false);
      }
    }
  }

  Future<void> _handleLinkGoogle(CommunityViewModel vm) async {
    final email = await vm.linkGoogleAccount();
    if (!mounted) return;
    if (email == null) {
      _showSnack(
        'تعذر ربط حساب Google الآن. تأكد من الاتصال وحاول مرة أخرى.',
        isError: true,
      );
      return;
    }
    _showSnack('تم ربط الحساب بنجاح ($email) ✓');
    await ensureCommunityDisplayNameIfMissing(context, forceRefresh: true);
  }

  Future<void> _handleToggleLike(
    CommunityViewModel vm,
    CommunityPost post,
  ) async {
    if (!vm.isAuthenticated) {
      await _promptAuthForAction(
        vm,
        actionTitle: post.category == CommunityPostCategory.dua
            ? 'التأمين على الدعاء'
            : 'الإعجاب بالمنشورات',
      );
      return;
    }
    try {
      final granted = await vm.toggleLike(post);
      if (granted && mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    color: Color(0xFF1D9BF0),
                    size: 28,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'مبارك التوثيق الأزرق ٧ أيام! 🎉',
                      style: GoogleFonts.cairo(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
              content: Text(
                'أتممت ١٠ تفاعلات (آمين / أعجبني) على خواطر إخوتك! تم تفعيل علامة التوثيق الزرقاء لحسابك لمدة ٧ أيام هديةً لك وتظهر الآن بجانب اسمك.',
                style: GoogleFonts.cairo(fontSize: 13.5, height: 1.65),
              ),
              actions: [
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(
                    'الحمد لله 🤍',
                    style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    } on CommunityException catch (e) {
      if (mounted) _showSnack(e.message, isError: true);
    } catch (_) {
      if (mounted) _showSnack('تعذر تحديث الإعجاب الآن.', isError: true);
    }
  }

  Future<void> _promptAuthForAction(
    CommunityViewModel vm, {
    required String actionTitle,
  }) async {
    await _showCommunityAuthDialog(
      context,
      vm,
      actionTitle: actionTitle,
    );
  }

  Widget _buildLikesChallengeBanner(
    bool isDark,
    Color accent,
    CommunityViewModel vm,
  ) {
    return ValueListenableBuilder<ReferralProfileStatus?>(
      valueListenable: ReferralVerificationService.instance.profileNotifier,
      builder: (context, profile, _) {
        if (vm.isAuthenticated &&
            (profile == null ||
                profile.likesChallengeClaimed ||
                profile.badgeStatus == AccountBadgeStatus.gold)) {
          return const SizedBox.shrink();
        }

        final done = profile?.likesChallengeCount ?? 0;
        final target = profile?.likesChallengeTarget ?? 10;
        final remaining = profile?.likesChallengeRemaining ?? 10;
        final ratio = profile?.likesChallengeRatio ?? 0.0;
        final doneAr = QuranTextFormatter.toArabicDigits(done.toString());
        final targetAr = QuranTextFormatter.toArabicDigits(target.toString());
        final remainingAr =
            QuranTextFormatter.toArabicDigits(remaining.toString());

        return Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0E2922)
                : const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _gold.withValues(alpha: isDark ? 0.5 : 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    size: 18,
                    color: Color(0xFF1D9BF0),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      vm.isAuthenticated
                          ? 'تحدي التفاعل: اضغط «آمين» أو «أعجبني» على ١٠ خواطر لنيل التوثيق الأزرق ٧ أيام 🎁'
                          : 'تفاعل بـ ١٠ (آمين / أعجبني) واحصل على التوثيق الأزرق ٧ أيام مجاناً 🎁',
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        height: 1.4,
                        color: isDark ? _goldLight : const Color(0xFF064E3B),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              if (!vm.isAuthenticated)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed:
                        vm.isLinkingAccount ? null : () => _handleLinkGoogle(vm),
                    icon: const Icon(Icons.login_rounded, size: 15),
                    label: Text(
                      'ربط Google للبدء الآن',
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                )
              else ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.black.withValues(alpha: 0.08),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF1D9BF0),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'أنجزت $doneAr من $targetAr',
                      style: GoogleFonts.cairo(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white70 : const Color(0xFF047857),
                      ),
                    ),
                    Text(
                      'متبقي $remainingAr تفاعلات',
                      style: GoogleFonts.cairo(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? _goldLight : const Color(0xFF92400E),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _openComposeFlow(CommunityViewModel vm) async {
    final submitted = await showCommunityComposeFlow(
      context,
      initialCategory: vm.selectedCategory ?? CommunityPostCategory.thought,
    );
    if (submitted && mounted) {
      setState(() => _selectedSegment = 1);
    }
  }

  Future<void> _showEditDisplayNameDialog(CommunityViewModel vm) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditDisplayNameDialog(
        vm: vm,
        initialName: vm.displayName ?? '',
      ),
    );

    if (saved == true && mounted) {
      _showSnack('تم تحديث الاسم الظاهر بنجاح ✓');
    }
  }

  Future<void> _confirmDeletePost(
    CommunityViewModel vm,
    CommunityPost post,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(
            'حذف المنشور',
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
          ),
          content: Text(
            'هل تريد حذف هذا المنشور نهائياً؟\n\nملاحظة: المنشور المحذوف لا يعود إلى رصيدك الشهري من المنشورات.',
            style: GoogleFonts.cairo(fontSize: 13.5, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('تراجع', style: GoogleFonts.cairo()),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: Text(
                'حذف',
                style: GoogleFonts.cairo(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await vm.deleteMyPost(post.id);
      if (mounted) _showSnack('تم حذف المنشور بنجاح.');
    } on CommunityException catch (e) {
      if (mounted) _showSnack(e.message, isError: true);
    }
  }

  Future<void> _showReportDialog(
    CommunityViewModel vm,
    CommunityPost post,
  ) async {
    if (!vm.isAuthenticated) {
      await _promptAuthForAction(vm, actionTitle: 'الإبلاغ عن منشور');
      return;
    }

    const reasons = [
      'محتوى غير مناسب',
      'إساءة أو مخالفة للآداب',
      'نص غير موثوق أو مكرر',
    ];
    String selected = reasons.first;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text(
              'إبلاغ عن منشور',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: reasons.map((r) {
                final isSelected = selected == r;
                return InkWell(
                  onTap: () => setDialogState(() => selected = r),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isSelected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 20,
                          color: isSelected
                              ? context.primaryColor
                              : Colors.grey,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            r,
                            style: GoogleFonts.cairo(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('إلغاء', style: GoogleFonts.cairo()),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.primaryColor,
                  foregroundColor: Colors.white,
                ),
                child: Text(
                  'إرسال البلاغ',
                  style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await vm.reportPost(post.id, selected);
      if (mounted) _showSnack('تم إرسال البلاغ للمراجعة، جزاك الله خيراً.');
    } on CommunityException catch (e) {
      if (mounted) _showSnack(e.message, isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    _showCommunitySnack(context, msg, isError: isError);
  }
}

class _ComposePostSheet extends StatefulWidget {
  final CommunityViewModel vm;
  final String initialDisplayName;
  final bool needsName;
  final int remainingPosts;
  final int maxPosts;
  final String? initialContent;
  final CommunityPostCategory initialCategory;

  const _ComposePostSheet({
    required this.vm,
    required this.initialDisplayName,
    required this.needsName,
    required this.remainingPosts,
    required this.maxPosts,
    this.initialContent,
    this.initialCategory = CommunityPostCategory.thought,
  });

  @override
  State<_ComposePostSheet> createState() => _ComposePostSheetState();
}

Future<void> _showCommunityAuthDialog(
  BuildContext context,
  CommunityViewModel vm, {
  required String actionTitle,
}) async {
  const gold = Color(0xFFD4AF37);
  final isDark = Theme.of(context).brightness == Brightness.dark;
  await showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: isDark ? const Color(0xFF131D2B) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: gold.withValues(alpha: 0.45)),
        ),
        title: Text(
          'مطلوب ربط حساب Google',
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Text(
          'لـ $actionTitle وضمان مصداقية التفاعل، يرجى ربط حساب Google الخاص بك.\n\nتنبيه: بريدك الإلكتروني لا يظهر أبداً للمستخدمين الآخرين.',
          style: GoogleFonts.cairo(fontSize: 13, height: 1.55),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('إلغاء', style: GoogleFonts.cairo()),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              final email = await vm.linkGoogleAccount();
              if (!context.mounted) return;
              if (email == null) {
                _showCommunitySnack(
                  context,
                  'تعذر ربط حساب Google الآن. تأكد من الاتصال وحاول مرة أخرى.',
                  isError: true,
                );
              } else {
                _showCommunitySnack(
                  context,
                  'تم ربط الحساب بنجاح ($email) ✓',
                );
                await ensureCommunityDisplayNameIfMissing(
                  context,
                  forceRefresh: true,
                );
              }
            },
            icon: const Icon(Icons.login_rounded, size: 18),
            label: Text(
              'ربط الحساب الآن',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.primaryColor,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    ),
  );
}

void _showCommunitySnack(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: GoogleFonts.cairo(
          fontSize: 13,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: isError ? Colors.red.shade700 : context.primaryColor,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Future<bool> showCommunityComposeFlow(
  BuildContext context, {
  String? initialContent,
  CommunityPostCategory initialCategory = CommunityPostCategory.thought,
}) async {
  final vm = Provider.of<CommunityViewModel>(context, listen: false);
  if (!vm.isAuthenticated) {
    await _showCommunityAuthDialog(
      context,
      vm,
      actionTitle: 'كتابة منشور جديد',
    );
    return false;
  }

  await vm.loadMySpace();
  if (!context.mounted) return false;

  final quota = vm.quota;
  if (quota != null && !quota.canPost) {
    final maxAr = QuranTextFormatter.toArabicDigits(quota.maxPosts.toString());
    _showCommunitySnack(
      context,
      'وصلت للحد الأقصى ($maxAr منشورات خلال ٣٠ يوماً). يمكنك النشر مجدداً بعد انتهاء المدة.',
      isError: true,
    );
    return false;
  }

  final created = await showModalBottomSheet<CommunityPost>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ComposePostSheet(
      vm: vm,
      initialDisplayName: quota?.displayName ?? '',
      needsName: !(quota?.hasDisplayName ?? false),
      remainingPosts: quota?.remainingPosts ?? 5,
      maxPosts: quota?.maxPosts ?? 5,
      initialContent: initialContent,
      initialCategory: initialCategory,
    ),
  );

  if (created != null && context.mounted) {
    _showCommunitySnack(
      context,
      'تم إرسال منشورك للمراجعة، وسيظهر للجميع فور الموافقة عليه 🌿',
    );
    return true;
  }
  return false;
}

class _ComposePostSheetState extends State<_ComposePostSheet> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  late final TextEditingController _nameController;
  late final TextEditingController _contentController;
  late CommunityPostCategory _selectedCategory;
  String? _localError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialDisplayName);
    _contentController = TextEditingController(
      text: widget.initialContent ?? '',
    );
    _selectedCategory = widget.initialCategory;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (widget.needsName && name.length < 2) {
      setState(() {
        _localError = 'يرجى كتابة اسم ظاهر من حرفين على الأقل.';
      });
      return;
    }
    final text = _contentController.text.trim();
    if (text.length < 5) {
      setState(() {
        _localError = 'اكتب نصاً لا يقل عن ٥ أحرف.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _localError = null;
    });

    try {
      final post = await widget.vm.submitPost(
        content: text,
        category: _selectedCategory,
        newDisplayName: widget.needsName ? name : null,
      );
      if (mounted) {
        Navigator.pop(context, post);
      }
    } on CommunityException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _localError = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _localError = 'تعذر إرسال المنشور، حاول مرة أخرى.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final count = _contentController.text.trim().length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0E1B17) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(
              color: _gold.withValues(alpha: 0.6),
              width: 1.5,
            ),
          ),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.edit_note_rounded, color: _gold, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'مشاركة خاطرة خير',
                      style: GoogleFonts.cairo(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'متبقي ${QuranTextFormatter.toArabicDigits(widget.remainingPosts.toString())} من ${QuranTextFormatter.toArabicDigits(widget.maxPosts.toString())}',
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDark ? _goldLight : accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: CommunityPostCategory.values.map((category) {
                  final selected = _selectedCategory == category;
                  final icon = switch (category) {
                    CommunityPostCategory.thought => Icons.auto_awesome_rounded,
                    CommunityPostCategory.dua =>
                      Icons.volunteer_activism_rounded,
                    CommunityPostCategory.ayah => Icons.menu_book_rounded,
                  };
                  return ChoiceChip(
                    selected: selected,
                    onSelected: _submitting
                        ? null
                        : (_) => setState(() => _selectedCategory = category),
                    avatar: Icon(
                      icon,
                      size: 16,
                      color: selected
                          ? (isDark ? _goldLight : Colors.white)
                          : (isDark
                              ? Colors.white70
                              : const Color(0xFF475569)),
                    ),
                    label: Text(
                      category.label,
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.w600,
                        color: selected
                            ? (isDark ? _goldLight : Colors.white)
                            : (isDark
                                ? Colors.white70
                                : const Color(0xFF334155)),
                      ),
                    ),
                    selectedColor:
                        isDark ? const Color(0xFF0E2B22) : accent,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : const Color(0xFFF1F5F9),
                    side: BorderSide(
                      color: selected
                          ? _gold.withValues(alpha: 0.8)
                          : Colors.transparent,
                    ),
                    showCheckmark: false,
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              if (widget.needsName) ...[
                Text(
                  'اختر الاسم الذي سيظهر للمستخدمين (لأول مرة):',
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? _goldLight : const Color(0xFF0F3D3E),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _nameController,
                  maxLength: 35,
                  style: GoogleFonts.cairo(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'مثال: أحمد جمال أو عبد الله',
                    helperText: 'لن يظهر بريدك الإلكتروني لأي مستخدم آخر',
                    helperStyle: GoogleFonts.cairo(fontSize: 11),
                    counterText: '',
                    filled: true,
                    fillColor: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ] else ...[
                Text(
                  'سيظهر منشورك باسم: ${widget.initialDisplayName}',
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: _contentController,
                maxLines: 5,
                minLines: 4,
                maxLength: 600,
                onChanged: (_) => setState(() => _localError = null),
                style: GoogleFonts.cairo(fontSize: 14.5, height: 1.6),
                decoration: InputDecoration(
                  hintText: _selectedCategory.hintText,
                  filled: true,
                  fillColor: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '• يُرسل المنشور للمراجعة أولاً ويظهر ٣٠ يوماً بعد الموافقة.\n• المنشور المرفوض لا يُخصم من حد الـ ٥ منشورات الشهرية.',
                style: GoogleFonts.cairo(
                  fontSize: 11,
                  height: 1.5,
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
              if (_localError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _localError!,
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    color: Colors.red.shade400,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _submitting || count < 5 ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _submitting ? 'جاري الإرسال...' : 'إرسال للمراجعة',
                  style: GoogleFonts.cairo(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditDisplayNameDialog extends StatefulWidget {
  final CommunityViewModel vm;
  final String initialName;
  final bool mandatory;

  const _EditDisplayNameDialog({
    required this.vm,
    required this.initialName,
    this.mandatory = false,
  });

  @override
  State<_EditDisplayNameDialog> createState() => _EditDisplayNameDialogState();
}

class _EditDisplayNameDialogState extends State<_EditDisplayNameDialog> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final val = _controller.text.trim();
    if (val.length < 2) {
      setState(() => _error = 'الاسم لا يقل عن حرفين');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.vm.saveDisplayName(val);
      if (mounted) {
        Navigator.pop(context, true);
      }
    } on CommunityException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'تعذر حفظ الاسم الآن، حاول مرة أخرى.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialog = Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: isDark ? const Color(0xFF131D2B) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Text(
          widget.mandatory
              ? 'اختر اسمك الظاهر في خواطر الخير'
              : 'تعديل الاسم الظاهر للآخرين',
          style: GoogleFonts.cairo(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.mandatory) ...[
                Text(
                  'لإكمال ربط حسابك، اكتب الاسم الذي تحب ظهوره للمستخدمين عند المشاركة أو التفاعل في خواطر الخير:',
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    height: 1.5,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _controller,
                autofocus: widget.mandatory,
                maxLength: 35,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (!_saving) _save();
                },
                style: GoogleFonts.cairo(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'اكتب الاسم الذي تحب ظهوره',
                  helperText: 'إيميلك يظل مخفياً عن الجميع دائماً',
                  helperStyle: GoogleFonts.cairo(fontSize: 11),
                  errorText: _error,
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (!widget.mandatory)
            TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context, false),
              child: Text('إلغاء', style: GoogleFonts.cairo()),
            ),
          ElevatedButton(
            onPressed: _saving ? null : _save,
            style: ElevatedButton.styleFrom(
              backgroundColor: context.primaryColor,
              foregroundColor: Colors.white,
            ),
            child: Text(
              _saving
                  ? 'جاري الحفظ...'
                  : (widget.mandatory ? 'حفظ والمتابعة' : 'حفظ'),
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (widget.mandatory) {
      return PopScope(
        canPop: false,
        child: dialog,
      );
    }
    return dialog;
  }
}

class _SafeSliverFloatingHeader extends StatefulWidget {
  const _SafeSliverFloatingHeader({
    this.animationStyle,
    this.snapMode,
    required this.child,
  });

  final AnimationStyle? animationStyle;
  final FloatingHeaderSnapMode? snapMode;
  final Widget child;

  @override
  State<_SafeSliverFloatingHeader> createState() =>
      _SafeSliverFloatingHeaderState();
}

class _SafeSliverFloatingHeaderState extends State<_SafeSliverFloatingHeader>
    with TickerProviderStateMixin {
  @override
  Widget build(BuildContext context) {
    return _SafeSliverFloatingHeaderRenderWidget(
      vsync: this,
      animationStyle: widget.animationStyle,
      snapMode: widget.snapMode,
      child: _SafeSnapTrigger(widget.child),
    );
  }
}

class _SafeSnapTrigger extends StatefulWidget {
  const _SafeSnapTrigger(this.child);

  final Widget child;

  @override
  State<_SafeSnapTrigger> createState() => _SafeSnapTriggerState();
}

class _SafeSnapTriggerState extends State<_SafeSnapTrigger> {
  ScrollPosition? position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (position != null) {
      position!.isScrollingNotifier.removeListener(isScrollingListener);
    }
    position = Scrollable.maybeOf(context)?.position;
    if (position != null) {
      position!.isScrollingNotifier.addListener(isScrollingListener);
    }
  }

  @override
  void dispose() {
    if (position != null) {
      position!.isScrollingNotifier.removeListener(isScrollingListener);
    }
    super.dispose();
  }

  void isScrollingListener() {
    final pos = position;
    if (pos == null) return;
    final renderer =
        context.findAncestorRenderObjectOfType<_RenderSafeSliverFloatingHeader>();
    renderer?.isScrollingUpdate(pos);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SafeSliverFloatingHeaderRenderWidget
    extends SingleChildRenderObjectWidget {
  const _SafeSliverFloatingHeaderRenderWidget({
    this.vsync,
    this.animationStyle,
    this.snapMode,
    super.child,
  });

  final TickerProvider? vsync;
  final AnimationStyle? animationStyle;
  final FloatingHeaderSnapMode? snapMode;

  @override
  _RenderSafeSliverFloatingHeader createRenderObject(BuildContext context) {
    return _RenderSafeSliverFloatingHeader(
      vsync: vsync,
      animationStyle: animationStyle,
      snapMode: snapMode,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSafeSliverFloatingHeader renderObject,
  ) {
    renderObject
      ..vsync = vsync
      ..animationStyle = animationStyle
      ..snapMode = snapMode;
  }
}

class _RenderSafeSliverFloatingHeader extends RenderSliverSingleBoxAdapter {
  _RenderSafeSliverFloatingHeader({
    TickerProvider? vsync,
    this.animationStyle,
    this.snapMode,
  }) : _vsync = vsync;

  late Animation<double> snapAnimation;
  AnimationController? snapController;
  double? lastScrollOffset;
  double effectiveScrollOffset = 0.0;

  TickerProvider? get vsync => _vsync;
  TickerProvider? _vsync;
  set vsync(TickerProvider? value) {
    if (value == _vsync) return;
    _vsync = value;
    if (value == null) {
      snapController?.dispose();
      snapController = null;
    } else {
      snapController?.resync(value);
    }
  }

  AnimationStyle? animationStyle;
  FloatingHeaderSnapMode? snapMode;

  void isScrollingUpdate(ScrollPosition position) {
    if (lastScrollOffset == null || _vsync == null) return;
    if (position.isScrollingNotifier.value) {
      snapController?.stop();
    } else {
      final direction = position.userScrollDirection;
      final headerIsPartiallyVisible = switch (direction) {
        ScrollDirection.forward when effectiveScrollOffset <= 0 => false,
        ScrollDirection.reverse when effectiveScrollOffset >= childExtent =>
          false,
        _ => true,
      };
      if (headerIsPartiallyVisible) {
        snapController ??= AnimationController(vsync: _vsync!)
          ..addListener(() {
            if (effectiveScrollOffset != snapAnimation.value) {
              effectiveScrollOffset = snapAnimation.value;
              markNeedsLayout();
            }
          });
        snapController!.duration = switch (direction) {
          ScrollDirection.forward =>
            animationStyle?.duration ?? const Duration(milliseconds: 300),
          _ => animationStyle?.reverseDuration ??
              const Duration(milliseconds: 300),
        };
        snapAnimation = snapController!.drive(
          Tween<double>(
            begin: effectiveScrollOffset,
            end: switch (direction) {
              ScrollDirection.forward => 0,
              _ => childExtent,
            },
          ).chain(
            CurveTween(
              curve: switch (direction) {
                ScrollDirection.forward =>
                  animationStyle?.curve ?? Curves.easeInOut,
                _ => animationStyle?.reverseCurve ?? Curves.easeInOut,
              },
            ),
          ),
        );
        snapController!.forward(from: 0.0);
      }
    }
  }

  double _cachedChildExtent = 0.0;

  double get childExtent => _cachedChildExtent;

  void _updateCachedChildExtent() {
    final box = child;
    if (box == null || !box.hasSize) {
      _cachedChildExtent = 0.0;
      return;
    }
    _cachedChildExtent = switch (constraints.axis) {
      Axis.vertical => box.size.height,
      Axis.horizontal => box.size.width,
    };
  }

  @override
  void detach() {
    snapController?.dispose();
    snapController = null;
    super.detach();
  }

  bool get floatingHeaderNeedsToBeUpdated {
    return lastScrollOffset != null &&
        (constraints.scrollOffset < lastScrollOffset! ||
            effectiveScrollOffset < childExtent);
  }

  @override
  void performLayout() {
    if (!floatingHeaderNeedsToBeUpdated) {
      effectiveScrollOffset = constraints.scrollOffset;
    } else {
      double delta = lastScrollOffset! - constraints.scrollOffset;
      if (constraints.userScrollDirection == ScrollDirection.forward) {
        if (effectiveScrollOffset > childExtent) {
          effectiveScrollOffset = childExtent;
        }
      } else {
        delta = clampDouble(delta, -double.infinity, 0);
      }
      effectiveScrollOffset = clampDouble(
        effectiveScrollOffset - delta,
        0.0,
        constraints.scrollOffset,
      );
    }

    child?.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    _updateCachedChildExtent();
    final paintExtent = childExtent - effectiveScrollOffset;
    final layoutExtent = switch (snapMode ?? FloatingHeaderSnapMode.overlay) {
      FloatingHeaderSnapMode.overlay => childExtent - constraints.scrollOffset,
      FloatingHeaderSnapMode.scroll => paintExtent,
    };
    geometry = SliverGeometry(
      paintOrigin: math.min(constraints.overlap, 0.0),
      scrollExtent: childExtent,
      paintExtent:
          clampDouble(paintExtent, 0.0, constraints.remainingPaintExtent),
      layoutExtent:
          clampDouble(layoutExtent, 0.0, constraints.remainingPaintExtent),
      maxPaintExtent: childExtent,
      hasVisualOverflow: true,
    );

    lastScrollOffset = constraints.scrollOffset;
  }

  @override
  double childMainAxisPosition(covariant RenderObject child) {
    return geometry == null ? 0 : math.min(0, geometry!.paintExtent - childExtent);
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    applyPaintTransformForBoxChild(child as RenderBox, transform);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child != null && geometry!.visible) {
      offset += switch (applyGrowthDirectionToAxisDirection(
        constraints.axisDirection,
        constraints.growthDirection,
      )) {
        AxisDirection.up => Offset(
            0.0,
            geometry!.paintExtent - childMainAxisPosition(child!) - childExtent,
          ),
        AxisDirection.left => Offset(
            geometry!.paintExtent - childMainAxisPosition(child!) - childExtent,
            0.0,
          ),
        AxisDirection.right => Offset(childMainAxisPosition(child!), 0.0),
        AxisDirection.down => Offset(0.0, childMainAxisPosition(child!)),
      };
      context.paintChild(child!, offset);
    }
  }
}
