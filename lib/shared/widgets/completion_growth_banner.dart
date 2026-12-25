import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/islamic_card_generator_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/community/models/verification_badge.dart';
import 'package:religious_tasks_app/features/community/services/referral_verification_service.dart';

class CompletionGrowthActions extends StatefulWidget {
  final String achievementTitle;
  final String achievementContent;
  final String achievementSubtitle;
  final bool showShareCardButton;

  const CompletionGrowthActions({
    super.key,
    required this.achievementTitle,
    required this.achievementContent,
    required this.achievementSubtitle,
    this.showShareCardButton = true,
  });

  @override
  State<CompletionGrowthActions> createState() =>
      _CompletionGrowthActionsState();
}

class _CompletionGrowthActionsState extends State<CompletionGrowthActions> {
  static const String _dismissedMsKey = 'growth_referral_nudge_dismissed_ms';
  static const int _dismissCooldownMs = 7 * 24 * 60 * 60 * 1000;
  static const Color _gold = Color(0xFFD4AF37);
  static const String _fallbackStoreUrl =
      'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp';

  bool _isDismissed = false;

  @override
  void initState() {
    super.initState();
    _checkDismissedState();
    _warmReferralProfile();
  }

  void _checkDismissedState() {
    if (!StorageService.isInitialized) return;
    final lastMs = StorageService.instance.prefs.getInt(_dismissedMsKey) ?? 0;
    if (lastMs > 0 &&
        (DateTime.now().millisecondsSinceEpoch - lastMs) < _dismissCooldownMs) {
      _isDismissed = true;
    }
  }

  void _warmReferralProfile() {
    final service = ReferralVerificationService.instance;
    if (service.hasAuthenticatedSession &&
        service.profileNotifier.value == null) {
      unawaited(service.fetchMyProfile());
    }
  }

  Future<void> _dismissNudge() async {
    HapticFeedback.selectionClick();
    setState(() => _isDismissed = true);
    if (StorageService.isInitialized) {
      await StorageService.instance.prefs.setInt(
        _dismissedMsKey,
        DateTime.now().millisecondsSinceEpoch,
      );
    }
  }

  void _openAchievementCard() {
    HapticFeedback.selectionClick();
    showDialog<void>(
      context: context,
      builder: (_) => IslamicCardGeneratorDialog(
        title: widget.achievementTitle,
        content: widget.achievementContent,
        subtitle: widget.achievementSubtitle,
      ),
    );
  }

  Future<void> _shareInvite(ReferralProfileStatus? profile) async {
    HapticFeedback.selectionClick();
    final code = profile?.referralCode.trim() ?? '';
    final url = ReferralVerificationService.buildInviteStoreUrl(
      baseUrl: (profile?.playStoreUrl ?? '').trim().isNotEmpty
          ? profile!.playStoreUrl.trim()
          : _fallbackStoreUrl,
      referralCode: code,
    );
    final msg = code.isNotEmpty
        ? 'انضمّ معي في تطبيق «رفيق المسلم» للطاعات والقرآن والأذكار بدون إعلانات 🌙✨\n\n'
            'حمّل التطبيق من رابط دعوتي — الدعوة هتتسجّل تلقائياً بعد ربط حساب Gmail:\n$url\n\n'
            'لو التطبيق متثبّت عندك قبل كده، اكتب كود دعوتي يدوياً: 🔑 $code'
        : 'تطبيق «رفيق المسلم» يجمع لك القرآن والأذكار ومواقيت الصلاة والسنن بدون إعلانات 🌿✨\n\n'
            'حمّله الآن وشاركه كصدقة جارية:\n$url';
    await SharePlus.instance.share(
      ShareParams(text: msg, subject: 'دعوة لتطبيق رفيق المسلم 🌙'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;

    return ValueListenableBuilder<ReferralProfileStatus?>(
      valueListenable: ReferralVerificationService.instance.profileNotifier,
      builder: (context, profile, _) {
        final isAlreadyVerified =
            profile?.badgeStatus == AccountBadgeStatus.blue ||
            profile?.badgeStatus == AccountBadgeStatus.gold;
        final showNudge = !_isDismissed && !isAlreadyVerified;

        if (!widget.showShareCardButton && !showNudge) {
          return const SizedBox.shrink();
        }

        final neededAr = QuranTextFormatter.toArabicDigits(
          (profile?.referralsNeeded ?? 5).toString(),
        );

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showShareCardButton)
              OutlinedButton.icon(
                onPressed: _openAchievementCard,
                icon: const Icon(Icons.style_rounded, size: 18, color: _gold),
                label: Text(
                  'شارك بطاقة إنجازك 🎨',
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? const Color(0xFFFDE68A) : accent,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  side: BorderSide(color: _gold.withValues(alpha: 0.65)),
                  backgroundColor: _gold.withValues(alpha: isDark ? 0.1 : 0.08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
            if (showNudge) ...[
              if (widget.showShareCardButton) const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.35 : 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: profile != null
                              ? const Color(0xFF1D9BF0)
                              : _gold,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            profile != null
                                ? 'انشر الخير بكودك (${profile.referralCode}) — متبقي $neededAr دعوات للتوثيق الأزرق في خواطر الخير'
                                : 'الدال على الخير كفاعله — شارك التطبيق مع أحبابك كصدقة جارية',
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: _dismissNudge,
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 34,
                      child: ElevatedButton.icon(
                        onPressed: () => _shareInvite(profile),
                        icon: const Icon(Icons.share_rounded, size: 15),
                        label: Text(
                          'مشاركة رابط التطبيق الآن',
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
