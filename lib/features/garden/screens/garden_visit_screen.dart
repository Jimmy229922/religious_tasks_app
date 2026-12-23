import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/community/models/verification_badge.dart';
import '../models/dhikr_garden.dart';
import '../models/garden_contest.dart';
import '../services/dhikr_garden_service.dart';
import '../services/garden_contest_service.dart';
import '../services/garden_theme_pack_service.dart';
import '../widgets/garden_scene_canvas.dart';

class GardenVisitScreen extends StatefulWidget {
  final String ownerUserId;
  final String initialDisplayName;

  const GardenVisitScreen({
    super.key,
    required this.ownerUserId,
    required this.initialDisplayName,
  });

  @override
  State<GardenVisitScreen> createState() => _GardenVisitScreenState();
}

class _GardenVisitScreenState extends State<GardenVisitScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  DhikrGardenProfile? _garden;
  List<LegendaryAward> _awards = const [];
  bool _isLoading = true;
  bool _isSendingBlessing = false;
  String? _error;
  int _selectedRealm = 1;
  late final PageController _realmPageController = PageController(initialPage: 0);

  @override
  void initState() {
    super.initState();
    _loadGarden();
  }

  @override
  void dispose() {
    _realmPageController.dispose();
    super.dispose();
  }

  void _selectRealm(int realmNumber, int totalRealms) {
    final target = realmNumber.clamp(1, totalRealms);
    if (_selectedRealm != target) {
      HapticFeedback.selectionClick();
      setState(() => _selectedRealm = target);
    }
    final targetPage = target - 1;
    if (_realmPageController.hasClients &&
        _realmPageController.page?.round() != targetPage) {
      unawaited(
        _realmPageController.animateToPage(
          targetPage,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  Future<void> _loadGarden() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        DhikrGardenService.instance.visitGarden(widget.ownerUserId),
        GardenContestService.instance.fetchOwnerAwards(widget.ownerUserId),
      ]);
      final loaded = results[0] as DhikrGardenProfile;
      final awards = results[1] as List<LegendaryAward>;
      if (!mounted) return;
      setState(() {
        _garden = loaded;
        _awards = awards;
        _selectedRealm = _selectedRealm.clamp(1, loaded.unlockedRealmsCount);
        _isLoading = false;
      });
      unawaited(
        GardenThemePackService.instance.ensureRealmDownloaded(_selectedRealm),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_realmPageController.hasClients) return;
        final targetPage =
            (_selectedRealm - 1).clamp(0, DhikrGardenProfile.maxRealms - 1);
        if (_realmPageController.page?.round() != targetPage) {
          _realmPageController.jumpToPage(targetPage);
        }
      });
    } on GardenException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل البستان الآن.';
        _isLoading = false;
      });
    }
  }

  Future<void> _openBlessingSheet() async {
    final garden = _garden;
    if (garden == null || _isSendingBlessing) return;

    final selectedKey = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0E201A) : Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              border: Border(
                top: BorderSide(color: _gold.withValues(alpha: 0.5), width: 1.4),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '💧 اختر سُقيا دعاء بظهر الغيب',
                  style: GoogleFonts.cairo(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                ...GardenDuaPreset.presets.map((preset) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, preset.key),
                      style: OutlinedButton.styleFrom(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.all(12),
                        side: BorderSide(color: _gold.withValues(alpha: 0.4)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            preset.title,
                            style: GoogleFonts.cairo(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            preset.text,
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ],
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

    if (selectedKey == null || !mounted) return;
    setState(() => _isSendingBlessing = true);
    try {
      final updated = await DhikrGardenService.instance.blessGarden(
        ownerUserId: widget.ownerUserId,
        duaKey: selectedKey,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _garden = updated;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: context.primaryColor,
          content: Text(
            'وصلت سُقيا دعائك لبستان أخيك 🤍💧',
            style: GoogleFonts.cairo(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    } on GardenException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
          content: Text(
            e.message,
            style: GoogleFonts.cairo(color: Colors.white),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSendingBlessing = false);
      }
    }
  }

  Widget _buildVipChampionBanner(LegendaryAward topAward, bool isDark) {
    final isOwnGarden =
        GardenContestService.instance.currentUserId == widget.ownerUserId;
    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: topAward.gradientColors,
          ),
          border: Border.all(
            color: topAward.secondaryColor.withValues(alpha: 0.8),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: topAward.primaryColor.withValues(alpha: 0.30),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  topAward.rankMedal,
                  style: const TextStyle(fontSize: 28),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'بطل مسابقات بستان الذكر 👑',
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white70,
                        ),
                      ),
                      Text(
                        '«${topAward.titleAr}»',
                        style: GoogleFonts.cairo(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_awards.length > 1) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _awards.map((award) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: isOwnGarden
                        ? () async {
                            final ok = await GardenContestService.instance
                                .setFeaturedAward(award.id);
                            if (ok && mounted) {
                              setState(() {
                                _awards = _awards
                                    .map((a) => LegendaryAward(
                                          id: a.id,
                                          titleAr: a.titleAr,
                                          rank: a.rank,
                                          frameStyle: a.frameStyle,
                                          contestTitle: a.contestTitle,
                                          badgeDaysAwarded: a.badgeDaysAwarded,
                                          isFeatured: a.id == award.id,
                                          awardedAt: a.awardedAt,
                                        ))
                                    .toList(growable: false)
                                  ..sort((a, b) =>
                                      (b.isFeatured ? 1 : 0) -
                                      (a.isFeatured ? 1 : 0));
                              });
                            }
                          }
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: award.isFeatured
                            ? Colors.white.withValues(alpha: 0.28)
                            : Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: award.isFeatured
                              ? Colors.white
                              : Colors.white30,
                        ),
                      ),
                      child: Text(
                        '${award.rankMedal} ${award.titleAr}',
                        style: GoogleFonts.cairo(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (isOwnGarden)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'اضغط على أي لقب لإظهاره كاللقب البارز بجانب اسمك في خواطر الخير.',
                    style: GoogleFonts.cairo(
                      fontSize: 9.5,
                      color: Colors.white70,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final garden = _garden;
    final topAward = _awards.isNotEmpty ? _awards.first : null;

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
            'بستان ${garden?.displayName ?? widget.initialDisplayName}',
            style: GoogleFonts.arefRuqaa(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          flexibleSpace: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: topAward != null
                    ? topAward.gradientColors
                    : (isDark
                        ? const [Color(0xFF061512), Color(0xFF0A2E26)]
                        : [context.primaryDarkColor, accent]),
              ),
            ),
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : (_error != null || garden == null)
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 46,
                            color: _gold.withValues(alpha: 0.8),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _error ?? 'تعذر عرض البستان.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cairo(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 26),
                    children: [
                      if (topAward != null) ...[
                        _buildVipChampionBanner(topAward, isDark),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    garden.displayName,
                                    style: GoogleFonts.cairo(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (garden.badgeStatus != AccountBadgeStatus.none) ...[
                                  const SizedBox(width: 5),
                                  VerificationBadgeIcon(
                                    status: garden.badgeStatus,
                                    size: 18,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _gold.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              garden.realmRankTitle,
                              style: GoogleFonts.cairo(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: isDark ? _goldLight : accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (garden.intentionBanner.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _gold.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _gold.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            '🤍 ${garden.intentionBanner}',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cairo(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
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
                              color: _gold.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: _gold.withValues(alpha: 0.42),
                              ),
                            ),
                            child: Text(
                              '${garden.realmRankTitle} • ${garden.isWateredToday ? "مسقي اليوم 💧" : "بانتظار السُقيا"}',
                              style: GoogleFonts.cairo(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isDark ? _goldLight : accent,
                              ),
                            ),
                          ),
                          if (garden.hasActiveKahfLight)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.18),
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
                                  color: isDark
                                      ? _goldLight
                                      : const Color(0xFF92400E),
                                ),
                              ),
                            ),
                          if (garden.recentBlessings.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF06B6D4)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFF67E8F9)
                                      .withValues(alpha: 0.55),
                                ),
                              ),
                              child: Text(
                                '💧 غيث ${QuranTextFormatter.toArabicDigits(garden.recentBlessings.length.toString())}',
                                style: GoogleFonts.cairo(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? const Color(0xFFA5F3FC)
                                      : const Color(0xFF0E7490),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 230,
                        child: PageView.builder(
                          controller: _realmPageController,
                          allowImplicitScrolling: true,
                          itemCount: garden.unlockedRealmsCount,
                          physics: garden.unlockedRealmsCount > 1
                              ? const BouncingScrollPhysics()
                              : const NeverScrollableScrollPhysics(),
                          onPageChanged: (pageIndex) {
                            final nextRealm = pageIndex + 1;
                            if (_selectedRealm != nextRealm) {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedRealm = nextRealm);
                              unawaited(
                                GardenThemePackService.instance
                                    .ensureRealmDownloaded(nextRealm),
                              );
                            }
                          },
                          itemBuilder: (context, index) {
                            final realmNumber = index + 1;
                            return RepaintBoundary(
                              key: ValueKey<String>(
                                'visit_realm_page_$realmNumber',
                              ),
                              child: GardenSceneCanvas(
                                profile: garden,
                                height: 230,
                                realmNumber: realmNumber,
                              ),
                            );
                          },
                        ),
                      ),
                      if (garden.unlockedRealmsCount > 1) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            gradient:
                                LinearGradient(colors: context.appCardGradient),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _gold.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                constraints: const BoxConstraints(
                                  minWidth: 30,
                                  minHeight: 30,
                                ),
                                padding: EdgeInsets.zero,
                                onPressed: _selectedRealm > 1
                                    ? () => _selectRealm(
                                          _selectedRealm - 1,
                                          garden.unlockedRealmsCount,
                                        )
                                    : null,
                                icon: const Icon(Icons.chevron_right_rounded),
                              ),
                              Expanded(
                                child: ValueListenableBuilder<int>(
                                  valueListenable: GardenThemePackService
                                      .instance.packVersionNotifier,
                                  builder: (context, _, __) {
                                    return Text(
                                      '${DhikrGardenProfile.realmTitleFor(_selectedRealm)} (${QuranTextFormatter.toArabicDigits(_selectedRealm.toString())} / ${QuranTextFormatter.toArabicDigits(garden.unlockedRealmsCount.toString())})',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.cairo(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? _goldLight : accent,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              IconButton(
                                constraints: const BoxConstraints(
                                  minWidth: 30,
                                  minHeight: 30,
                                ),
                                padding: EdgeInsets.zero,
                                onPressed:
                                    _selectedRealm < garden.unlockedRealmsCount
                                        ? () => _selectRealm(
                                              _selectedRealm + 1,
                                              garden.unlockedRealmsCount,
                                            )
                                        : null,
                                icon: const Icon(Icons.chevron_left_rounded),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        onPressed: garden.alreadyBlessedToday || _isSendingBlessing
                            ? null
                            : _openBlessingSheet,
                        icon: Icon(
                          garden.alreadyBlessedToday
                              ? Icons.check_circle_rounded
                              : Icons.water_drop_rounded,
                        ),
                        label: Text(
                          garden.alreadyBlessedToday
                              ? 'أرسلت سُقيا الدعاء اليوم 🤍'
                              : 'إرسال سُقيا دعاء بظهر الغيب 💧🤲',
                          style: GoogleFonts.cairo(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _gold,
                          foregroundColor: const Color(0xFF1E1B0C),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 1.28,
                        children: [
                          _statTile('🌴 النخيل', garden.palmsCount, isDark),
                          _statTile('🌳 الأشجار', garden.treesCount, isDark),
                          _statTile('🌸 الورود', garden.salawatRosesCount, isDark),
                          _statTile('💎 الكنوز', garden.treasuresCount, isDark),
                          _statTile('🏰 القصور', garden.palacesCount, isDark),
                          _statTile('🤲 المباركات', garden.blessingsCount, isDark),
                        ],
                      ),
                      if (garden.recentBlessings.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Text(
                          'دعوات الزائرين',
                          style: GoogleFonts.cairo(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...garden.recentBlessings.map((b) {
                          final preset = GardenDuaPreset.byKey(b.duaKey);
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              gradient:
                                  LinearGradient(colors: context.appCardGradient),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _gold.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${b.senderName} • ${preset.title}',
                                  style: GoogleFonts.cairo(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  preset.text,
                                  style: GoogleFonts.cairo(
                                    fontSize: 11,
                                    color: isDark ? Colors.white70 : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
      ),
    );
  }

  Widget _statTile(String label, int val, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _gold.withValues(alpha: 0.32)),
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
        ],
      ),
    );
  }
}
