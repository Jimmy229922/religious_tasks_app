import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/islamic_card_generator_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/garden/screens/garden_visit_screen.dart';

import '../models/community_post.dart';
import '../models/verification_badge.dart';

class CommunityPostCard extends StatelessWidget {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  final CommunityPost post;
  final bool showStatusBadge;
  final bool showMostLikedBadge;
  final bool isLiking;
  final VoidCallback onToggleLike;
  final VoidCallback? onDelete;
  final VoidCallback? onReport;

  const CommunityPostCard({
    super.key,
    required this.post,
    required this.showStatusBadge,
    this.showMostLikedBadge = false,
    required this.isLiking,
    required this.onToggleLike,
    this.onDelete,
    this.onReport,
  });

  String _formatRelativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) {
      return 'منذ ${QuranTextFormatter.toArabicDigits(diff.inMinutes.toString())} د';
    }
    if (diff.inHours < 24) {
      return 'منذ ${QuranTextFormatter.toArabicDigits(diff.inHours.toString())} س';
    }
    if (diff.inDays < 30) {
      return 'منذ ${QuranTextFormatter.toArabicDigits(diff.inDays.toString())} ي';
    }
    final d = QuranTextFormatter.toArabicDigits(dt.day.toString());
    final m = QuranTextFormatter.toArabicDigits(dt.month.toString());
    final y = QuranTextFormatter.toArabicDigits(dt.year.toString());
    return '$d/$m/$y';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? Colors.white60 : const Color(0xFF64748B);
    final trimmedAuthor = post.authorName.trim();
    final daysRemaining = post.daysRemaining;
    final initial = trimmedAuthor.isNotEmpty
        ? String.fromCharCode(trimmedAuthor.runes.first)
        : 'م';
    final displayTime = post.approvedAt ?? post.createdAt;
    final isPinned = post.isPinned;
    final award = post.authorAward;
    final bool hasAward = award != null;
    final Color frameColor = hasAward ? award.primaryColor : _gold;
    final double frameWidth = hasAward
        ? (award.rank == 1 ? 1.45 : (award.rank == 2 ? 1.35 : 1.3))
        : (isPinned ? 1.4 : 1.15);
    final List<Color> cardGradient = hasAward
        ? (isDark
            ? [
                Color.alphaBlend(
                  award.primaryColor.withValues(alpha: 0.11),
                  context.appCardGradient.first,
                ),
                Color.alphaBlend(
                  award.primaryColor.withValues(alpha: 0.03),
                  context.appCardGradient.last,
                ),
              ]
            : [
                Color.alphaBlend(
                  award.primaryColor.withValues(alpha: 0.08),
                  Colors.white,
                ),
                Colors.white,
              ])
        : context.appCardGradient;

    final cardRadius = isPinned ? 16.0 : 20.0;
    final cardContent = Container(
      margin: hasAward ? EdgeInsets.zero : EdgeInsets.only(bottom: isPinned ? 10 : 12),
      padding: isPinned
          ? const EdgeInsets.fromLTRB(13, 10, 13, 8)
          : const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: cardGradient,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(hasAward ? cardRadius - 2 : cardRadius),
        border: Border.all(
          color: hasAward
              ? frameColor.withValues(alpha: isDark ? 0.45 : 0.50)
              : (isPinned
                  ? _gold.withValues(alpha: isDark ? 0.72 : 0.85)
                  : _gold.withValues(alpha: isDark ? 0.35 : 0.48)),
          width: hasAward ? 0.85 : frameWidth,
        ),
        boxShadow: hasAward
            ? null
            : [
                BoxShadow(
                  color: (isPinned ? _gold : (isDark ? Colors.black : _gold))
                      .withValues(
                        alpha: isPinned
                            ? (isDark ? 0.16 : 0.14)
                            : (isDark ? 0.25 : 0.08),
                      ),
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
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  Container(
                    width: isPinned ? 32 : 40,
                    height: isPinned ? 32 : 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: hasAward
                            ? (isDark
                                ? [
                                    Color.alphaBlend(
                                      award.primaryColor.withValues(alpha: 0.28),
                                      const Color(0xFF0E2B22),
                                    ),
                                    const Color(0xFF081A15),
                                  ]
                                : [
                                    Color.alphaBlend(
                                      award.primaryColor.withValues(alpha: 0.22),
                                      accent,
                                    ),
                                    context.primaryDarkColor,
                                  ])
                            : (isDark
                                ? const [Color(0xFF0E2B22), Color(0xFF081A15)]
                                : [accent, context.primaryDarkColor]),
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      border: Border.all(
                        color: hasAward
                            ? award.secondaryColor
                            : _gold.withValues(alpha: 0.75),
                        width: hasAward ? 1.85 : (isPinned ? 1.1 : 1.3),
                      ),
                      boxShadow: hasAward
                          ? [
                              BoxShadow(
                                color: award.primaryColor.withValues(alpha: 0.36),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: Text(
                        initial,
                        style: GoogleFonts.cairo(
                          color: hasAward && isDark
                              ? award.secondaryColor
                              : (isDark ? _goldLight : Colors.white),
                          fontWeight: FontWeight.bold,
                          fontSize: isPinned ? 13.5 : 16,
                        ),
                      ),
                    ),
                  ),
                  if (hasAward && award.rank == 1)
                    const Positioned(
                      top: -9,
                      child: Text(
                        '👑',
                        style: TextStyle(fontSize: 13, height: 1.0),
                      ),
                    ),
                ],
              ),
              SizedBox(width: isPinned ? 8 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            post.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.cairo(
                              fontSize: isPinned ? 13 : 14,
                              fontWeight: FontWeight.bold,
                              color: hasAward && award.rank == 1 && isDark
                                  ? award.secondaryColor
                                  : textPrimary,
                            ),
                          ),
                        ),
                        if (post.authorBadge != AccountBadgeStatus.none) ...[
                          const SizedBox(width: 4),
                          VerificationBadgeIcon(
                            status: post.authorBadge,
                            size: isPinned ? 14 : 16,
                          ),
                        ],
                        if (post.isMine) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'أنت',
                              style: GoogleFonts.cairo(
                                fontSize: isPinned ? 9.5 : 10,
                                fontWeight: FontWeight.bold,
                                color: isDark ? _goldLight : accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatRelativeTime(displayTime),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: isPinned ? 10 : 11,
                        color: textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (!showStatusBadge && daysRemaining > 0) ...[
                _buildExpiryChip(isDark, textMuted, daysRemaining),
                if (onDelete != null || onReport != null)
                  const SizedBox(width: 2),
              ],
              if (onDelete != null || onReport != null)
                SizedBox(
                  width: 30,
                  height: 32,
                  child: PopupMenuButton<String>(
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 20,
                      color: textMuted,
                    ),
                    padding: EdgeInsets.zero,
                    onSelected: (value) {
                      if (value == 'delete') {
                        onDelete?.call();
                      } else if (value == 'report') {
                        onReport?.call();
                      }
                    },
                    itemBuilder: (ctx) => [
                      if (onDelete != null)
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded,
                                  size: 18, color: Colors.red.shade400),
                              const SizedBox(width: 8),
                              Text(
                                'حذف المنشور',
                                style: GoogleFonts.cairo(
                                  fontSize: 13,
                                  color: Colors.red.shade400,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (onReport != null)
                        PopupMenuItem<String>(
                          value: 'report',
                          child: Row(
                            children: [
                              const Icon(Icons.flag_outlined,
                                  size: 18, color: Colors.amber),
                              const SizedBox(width: 8),
                              Text(
                                'إبلاغ عن محتوى',
                                style: GoogleFonts.cairo(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: isPinned ? 6 : 8),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildCategoryBadge(isDark),
              if (hasAward)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        award.primaryColor
                            .withValues(alpha: isDark ? 0.28 : 0.16),
                        award.primaryColor
                            .withValues(alpha: isDark ? 0.12 : 0.08),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: award.secondaryColor
                          .withValues(alpha: isDark ? 0.78 : 0.70),
                      width: 1.0,
                    ),
                  ),
                  child: Text(
                    '${award.rankMedal} «${award.titleAr}»',
                    softWrap: true,
                    style: GoogleFonts.cairo(
                      fontSize: isPinned ? 9.5 : 10.2,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? award.secondaryColor
                          : (award.rank == 2
                              ? const Color(0xFF0369A1)
                              : const Color(0xFF78350F)),
                    ),
                  ),
                ),
              if (isPinned) _buildPinnedBadge(isDark),
              if (showMostLikedBadge) _buildMostLikedBadge(isDark),
              if (showStatusBadge) _buildStatusBadge(isDark),
            ],
          ),
          SizedBox(height: isPinned ? 7 : 12),
          Text(
            post.content,
            style: GoogleFonts.cairo(
              fontSize: isPinned ? 13 : 14.5,
              height: isPinned ? 1.55 : 1.75,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.93)
                  : const Color(0xFF1E293B),
            ),
          ),
          if (showStatusBadge &&
              (post.status == CommunityPostStatus.rejected ||
                  post.status == CommunityPostStatus.needsEdit) &&
              (post.rejectionReason ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Builder(
              builder: (_) {
                final isNeedsEdit = post.status == CommunityPostStatus.needsEdit;
                final noteColor = isNeedsEdit ? Colors.amber : Colors.red;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: noteColor.withValues(alpha: isDark ? 0.14 : 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: noteColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    isNeedsEdit
                        ? 'تعديل مطلوب من الإدارة: ${post.rejectionReason}'
                        : 'سبب الرفض: ${post.rejectionReason}',
                    style: GoogleFonts.cairo(
                      fontSize: 11.5,
                      color: isDark
                          ? (isNeedsEdit ? _goldLight : Colors.red.shade200)
                          : (isNeedsEdit
                              ? const Color(0xFF92400E)
                              : Colors.red.shade800),
                    ),
                  ),
                );
              },
            ),
          ],
          SizedBox(height: isPinned ? 8 : 12),
          Divider(
            height: 1,
            color: _gold.withValues(alpha: isDark ? 0.18 : 0.25),
          ),
          SizedBox(height: isPinned ? 6 : 8),
          Row(
            children: [
              Builder(
                builder: (_) {
                  final isDua = post.category == CommunityPostCategory.dua;
                  final activeColor = isDua
                      ? const Color(0xFF10B981)
                      : const Color(0xFFE11D48);
                  final reactionIcon = isDua
                      ? (post.isLikedByMe
                          ? Icons.volunteer_activism_rounded
                          : Icons.volunteer_activism_outlined)
                      : (post.isLikedByMe
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded);

                  return InkWell(
                    onTap: post.status == CommunityPostStatus.approved
                        ? () {
                            HapticFeedback.selectionClick();
                            onToggleLike();
                          }
                        : null,
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: isPinned
                          ? const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            )
                          : const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                      decoration: BoxDecoration(
                        color: post.isLikedByMe
                            ? activeColor.withValues(alpha: 0.14)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(isPinned ? 11 : 14),
                        border: Border.all(
                          color: post.isLikedByMe
                              ? activeColor.withValues(alpha: 0.5)
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedScale(
                            scale: post.isLikedByMe ? 1.15 : 1.0,
                            duration: const Duration(milliseconds: 180),
                            child: Icon(
                              reactionIcon,
                              size: isPinned ? 15 : 18,
                              color: post.isLikedByMe ? activeColor : textMuted,
                            ),
                          ),
                          SizedBox(width: isPinned ? 4 : 6),
                          Text(
                            QuranTextFormatter.toArabicDigits(
                              post.likesCount.toString(),
                            ),
                            style: GoogleFonts.cairo(
                              fontSize: isPinned ? 11 : 12.5,
                              fontWeight: FontWeight.bold,
                              color: post.isLikedByMe ? activeColor : textMuted,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            post.category.reactionLabel,
                            style: GoogleFonts.cairo(
                              fontSize: isPinned ? 10.5 : 11.5,
                              fontWeight: FontWeight.w600,
                              color: post.isLikedByMe ? activeColor : textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const Spacer(),
              if (post.status == CommunityPostStatus.approved &&
                  !post.isMine &&
                  post.authorId.isNotEmpty) ...[
                InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => GardenVisitScreen(
                          ownerUserId: post.authorId,
                          initialDisplayName: post.authorName,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: isPinned
                        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
                        : const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
                      borderRadius: BorderRadius.circular(isPinned ? 11 : 14),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '🌴 بستانه',
                      style: GoogleFonts.cairo(
                        fontSize: isPinned ? 10 : 11,
                        fontWeight: FontWeight.bold,
                        color: isDark ? _goldLight : accent,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              if (post.status == CommunityPostStatus.approved)
                InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    showDialog<void>(
                      context: context,
                      builder: (_) => IslamicCardGeneratorDialog(
                        title: post.category.label,
                        content: post.content,
                        subtitle: 'بقلم: ${post.authorName} • خواطر الخير',
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: isPinned
                        ? const EdgeInsets.symmetric(horizontal: 9, vertical: 4)
                        : const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: isDark ? 0.14 : 0.1),
                      borderRadius: BorderRadius.circular(isPinned ? 11 : 14),
                      border: Border.all(
                        color: _gold.withValues(alpha: isDark ? 0.45 : 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.ios_share_rounded,
                          size: isPinned ? 14 : 16,
                          color: isDark ? _goldLight : const Color(0xFF92400E),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'مشاركة كصورة',
                          style: GoogleFonts.cairo(
                            fontSize: isPinned ? 10 : 11,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? _goldLight
                                : const Color(0xFF92400E),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (showStatusBadge && post.status == CommunityPostStatus.pending)
                Text(
                  'بانتظار الموافقة',
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    color: isDark ? Colors.amber.shade200 : Colors.amber.shade800,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    if (!hasAward) return cardContent;

    return Container(
      margin: EdgeInsets.only(bottom: isPinned ? 10 : 12),
      padding: EdgeInsets.all(frameWidth),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(cardRadius),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            award.secondaryColor,
            award.primaryColor,
            award.secondaryColor.withValues(alpha: 0.72),
            award.primaryColor,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: award.primaryColor.withValues(alpha: isDark ? 0.28 : 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: _CommunityAwardCornerPainter(
          color: award.secondaryColor.withValues(alpha: 0.90),
          ornamentSize: isPinned ? 11 : 14,
        ),
        child: cardContent,
      ),
    );
  }

  Widget _buildPinnedBadge(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
      decoration: BoxDecoration(
        color: _gold.withValues(alpha: isDark ? 0.18 : 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.55 : 0.65),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.push_pin_rounded,
            size: 11,
            color: isDark ? _goldLight : const Color(0xFF92400E),
          ),
          const SizedBox(width: 3),
          Text(
            'مثبت',
            style: GoogleFonts.cairo(
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              color: isDark ? _goldLight : const Color(0xFF92400E),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBadge(bool isDark) {
    final (icon, color) = switch (post.category) {
      CommunityPostCategory.thought => (
          Icons.auto_awesome_rounded,
          const Color(0xFF0D9488),
        ),
      CommunityPostCategory.dua => (
          Icons.volunteer_activism_rounded,
          const Color(0xFF10B981),
        ),
      CommunityPostCategory.ayah => (
          Icons.menu_book_rounded,
          const Color(0xFFD97706),
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.45 : 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 11,
            color: isDark ? color.withValues(alpha: 0.95) : color,
          ),
          const SizedBox(width: 3),
          Text(
            post.category.label,
            style: GoogleFonts.cairo(
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white.withValues(alpha: 0.92) : color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMostLikedBadge(bool isDark) {
    final isDua = post.category == CommunityPostCategory.dua;
    final badgeAccent =
        isDua ? const Color(0xFF10B981) : const Color(0xFFF43F5E);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: badgeAccent.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: badgeAccent.withValues(alpha: isDark ? 0.55 : 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isDua ? Icons.volunteer_activism_rounded : Icons.favorite_rounded,
            size: 11,
            color: isDark
                ? (isDua ? const Color(0xFF6EE7B7) : const Color(0xFFFDA4AF))
                : badgeAccent,
          ),
          const SizedBox(width: 3),
          Text(
            isDua ? 'الأكثر تأميناً' : 'الأكثر إعجاباً',
            style: GoogleFonts.cairo(
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              color: isDark
                  ? (isDua ? const Color(0xFF6EE7B7) : const Color(0xFFFDA4AF))
                  : (isDua ? const Color(0xFF047857) : const Color(0xFFBE123C)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpiryChip(bool isDark, Color textMuted, int daysRemaining) {
    final daysAr =
        QuranTextFormatter.toArabicDigits(daysRemaining.toString());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: _gold.withValues(alpha: isDark ? 0.14 : 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.35 : 0.35),
        ),
      ),
      child: Text(
        'متبقي $daysAr ي',
        style: GoogleFonts.cairo(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: isDark ? _goldLight : const Color(0xFF92400E),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(bool isDark) {
    final (label, color) = switch (post.status) {
      CommunityPostStatus.approved => (
          'منشور • متبقي ${QuranTextFormatter.toArabicDigits(post.daysRemaining.toString())} ي',
          const Color(0xFF10B981),
        ),
      CommunityPostStatus.rejected => (
          'مرفوض',
          Colors.red.shade400,
        ),
      CommunityPostStatus.needsEdit => (
          'مطلوب تعديل ✏️',
          Colors.amber.shade600,
        ),
      CommunityPostStatus.pending => (
          'قيد المراجعة',
          Colors.amber.shade700,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: GoogleFonts.cairo(
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}

class _CommunityAwardCornerPainter extends CustomPainter {
  final Color color;
  final double ornamentSize;

  const _CommunityAwardCornerPainter({
    required this.color,
    required this.ornamentSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final dotPaint = Paint()..color = color;
    const inset = 5.0;
    final len = ornamentSize;

    void drawCorner(Offset origin, double dx, double dy) {
      final path = Path()
        ..moveTo(origin.dx + dx * len, origin.dy)
        ..lineTo(origin.dx + dx * 3.5, origin.dy)
        ..quadraticBezierTo(origin.dx, origin.dy, origin.dx, origin.dy + dy * 3.5)
        ..lineTo(origin.dx, origin.dy + dy * len);
      canvas.drawPath(path, paint);
      canvas.drawCircle(
        Offset(origin.dx + dx * 3.8, origin.dy + dy * 3.8),
        1.5,
        dotPaint,
      );
    }

    drawCorner(const Offset(inset, inset), 1, 1);
    drawCorner(Offset(size.width - inset, inset), -1, 1);
    drawCorner(Offset(inset, size.height - inset), 1, -1);
    drawCorner(Offset(size.width - inset, size.height - inset), -1, -1);
  }

  @override
  bool shouldRepaint(covariant _CommunityAwardCornerPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.ornamentSize != ornamentSize;
  }
}
