import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:share_plus/share_plus.dart';

import '../models/verification_badge.dart';
import '../services/referral_verification_service.dart';

class VerificationReferralCard extends StatefulWidget {
  final bool isLinked;
  final bool isBusy;
  final VoidCallback onLinkGoogle;

  const VerificationReferralCard({
    super.key,
    required this.isLinked,
    required this.isBusy,
    required this.onLinkGoogle,
  });

  @override
  State<VerificationReferralCard> createState() =>
      _VerificationReferralCardState();
}

class _VerificationReferralCardState extends State<VerificationReferralCard> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  static const Color _blueVerified = Color(0xFF1D9BF0);

  final TextEditingController _codeController = TextEditingController();
  bool _isLoadingProfile = false;
  bool _isRedeeming = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    final pendingCode =
        ReferralVerificationService.instance.pendingInstallReferralCode;
    if (pendingCode != null) {
      _codeController.text = pendingCode;
    }
    if (widget.isLinked) {
      unawaited(_refreshProfile());
    }
  }

  @override
  void didUpdateWidget(covariant VerificationReferralCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isLinked && !oldWidget.isLinked) {
      unawaited(_refreshProfile());
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _refreshProfile() async {
    if (!widget.isLinked || _isLoadingProfile) return;
    setState(() {
      _isLoadingProfile = true;
      _loadError = null;
    });
    try {
      await ReferralVerificationService.instance
          .fetchMyProfile(throwOnError: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingProfile = false;
        });
      }
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    HapticFeedback.selectionClick();
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'تم نسخ رمز الدعوة ($code) ✓',
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Future<void> _shareInvite(ReferralProfileStatus profile) async {
    HapticFeedback.selectionClick();
    final inviteUrl = ReferralVerificationService.buildInviteStoreUrl(
      baseUrl: profile.playStoreUrl,
      referralCode: profile.referralCode,
    );
    final msg = 'انضمّ معي في تطبيق «رفيق المسلم» للطاعات والقرآن والأذكار بدون إعلانات 🌙✨\n\n'
        'حمّل التطبيق من رابط دعوتي — الدعوة هتتسجّل تلقائياً بعد ربط حساب Gmail:\n$inviteUrl\n\n'
        'لو التطبيق متثبّت عندك قبل كده، اكتب كود دعوتي يدوياً: 🔑 ${profile.referralCode}';
    await SharePlus.instance.share(
      ShareParams(
        text: msg,
        subject: 'دعوة لتطبيق رفيق المسلم 🌙',
      ),
    );
  }

  Future<void> _submitFriendCode() async {
    final raw = _codeController.text.trim();
    if (raw.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'يرجى إدخال رمز دعوة صحيح من صديقك.',
            style: GoogleFonts.cairo(),
          ),
        ),
      );
      return;
    }

    setState(() => _isRedeeming = true);
    FocusScope.of(context).unfocus();
    try {
      await ReferralVerificationService.instance.redeemReferralCode(raw);
      _codeController.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: context.primaryColor,
          content: Text(
            'تم تسجيل دعوة صديقك واحتسابها له بنجاح 🤍✓',
            style: GoogleFonts.cairo(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
          content: Text(
            e.toString(),
            style: GoogleFonts.cairo(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isRedeeming = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final emeraldDark = context.primaryDarkColor;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F1D19) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.5 : 0.65),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : accent)
                .withValues(alpha: isDark ? 0.28 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: ValueListenableBuilder<ReferralProfileStatus?>(
          valueListenable:
              ReferralVerificationService.instance.profileNotifier,
          builder: (context, profile, _) {
            if (!widget.isLinked) {
              return _buildUnlinkedBody(isDark, accent, emeraldDark);
            }
            if (_isLoadingProfile && profile == null) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: CircularProgressIndicator(color: _gold),
                ),
              );
            }
            if (profile == null) {
              return _buildErrorBody(isDark, accent);
            }
            return _buildLinkedBody(context, profile, isDark, accent, emeraldDark);
          },
        ),
      ),
    );
  }

  Widget _buildUnlinkedBody(bool isDark, Color accent, Color emeraldDark) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _blueVerified.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _blueVerified.withValues(alpha: 0.45),
                  ),
                ),
                child: const Icon(
                  Icons.verified_rounded,
                  color: _blueVerified,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'التوثيق الرسمي ونظام الدعوات',
                      style: GoogleFonts.cairo(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      'العلامة الزرقاء تظهر للجميع في خواطر الخير',
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        color: isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'اربط حساب Google للحصول على رمز دعوتك الخاص وتوثيق حسابك بالعلامة الزرقاء عند دعوة ٥ أصدقاء.',
            style: GoogleFonts.cairo(
              fontSize: 12,
              height: 1.5,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: widget.isBusy ? null : widget.onLinkGoogle,
            icon: const Icon(Icons.login_rounded, size: 18),
            label: Text(
              'ربط حساب Gmail والبدء الآن',
              style: GoogleFonts.cairo(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBody(bool isDark, Color accent) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(
            _loadError ?? 'تعذر تحميل بيانات التوثيق والدعوات.',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 12.5,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _refreshProfile,
            icon: Icon(Icons.refresh_rounded, size: 17, color: accent),
            label: Text(
              'إعادة المحاولة',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLinkedBody(
    BuildContext context,
    ReferralProfileStatus profile,
    bool isDark,
    Color accent,
    Color emeraldDark,
  ) {
    final status = profile.badgeStatus;
    final countAr =
        QuranTextFormatter.toArabicDigits(profile.referralsCount.toString());
    final cycleAr = QuranTextFormatter.toArabicDigits(
      profile.referralsIntoCycle.toString(),
    );
    final targetAr = QuranTextFormatter.toArabicDigits(
      profile.referralsPerBadge.toString(),
    );
    final neededAr = QuranTextFormatter.toArabicDigits(
      profile.referralsNeeded.toString(),
    );
    final daysRemAr = QuranTextFormatter.toArabicDigits(
      profile.daysRemaining.toString(),
    );
    final durationAr = QuranTextFormatter.toArabicDigits(
      profile.badgeDurationDays.toString(),
    );

    final statusTitle = switch (status) {
      AccountBadgeStatus.gold => 'حسابك موثّق بالعلامة الذهبية',
      AccountBadgeStatus.blue => 'حسابك موثّق بالعلامة الزرقاء',
      AccountBadgeStatus.gray => 'توثيق سابق (العلامة الرصاصي)',
      AccountBadgeStatus.none => 'التوثيق الرسمي لحسابك',
    };

    final statusSubtitle = switch (status) {
      AccountBadgeStatus.gold => () {
          final gExp = profile.goldExpiresAt;
          if (gExp == null || !gExp.isAfter(DateTime.now())) {
            return 'العلامة الذهبية الدائمة مفعّلة لحسابك وتظهر للجميع';
          }
          final diff = gExp.difference(DateTime.now());
          if (diff.inHours < 24) {
            final hrs = diff.inHours < 1 ? 1 : (diff.inMinutes / 60).ceil();
            final hrsAr = QuranTextFormatter.toArabicDigits(hrs.toString());
            return 'العلامة الذهبية ظاهرة للجميع • متبقي $hrsAr ساعة';
          }
          return 'العلامة الذهبية ظاهرة للجميع • متبقي $daysRemAr يوماً';
        }(),
      AccountBadgeStatus.blue => profile.badgeExpiresAt != null &&
              profile.daysRemaining > 0
          ? 'العلامة الزرقاء ظاهرة للجميع • متبقي $daysRemAr يوماً على التجديد'
          : 'توثيق فعّال ودائم من إدارة التطبيق',
      AccountBadgeStatus.gray =>
        'انتهت مدة الشهر وتحوّلت للون الرصاصي؛ ادعُ $neededAr أصدقاء جدد لتعود زرقاء $durationAr يوماً.',
      AccountBadgeStatus.none =>
        'ادعُ $neededAr أصدقاء ليسجلوا برمزك واحصل على العلامة الزرقاء لمدة $durationAr يوماً.',
    };

    final headerColors = switch (status) {
      AccountBadgeStatus.gold => isDark
          ? const [Color(0xFF3A2807), Color(0xFF1E1403)]
          : const [Color(0xFFB45309), Color(0xFF78350F)],
      AccountBadgeStatus.blue => isDark
          ? const [Color(0xFF0C2A3E), Color(0xFF081B29)]
          : const [Color(0xFF0369A1), Color(0xFF0C4A6E)],
      AccountBadgeStatus.gray => isDark
          ? const [Color(0xFF1E293B), Color(0xFF0F172A)]
          : const [Color(0xFF475569), Color(0xFF334155)],
      AccountBadgeStatus.none => isDark
          ? const [Color(0xFF0B2920), Color(0xFF061712)]
          : [accent, emeraldDark],
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: headerColors,
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _gold.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Icon(
                      Icons.verified_rounded,
                      color: switch (status) {
                        AccountBadgeStatus.gold => const Color(0xFFFBBF24),
                        AccountBadgeStatus.blue => const Color(0xFF60A5FA),
                        AccountBadgeStatus.gray => const Color(0xFFCBD5E1),
                        AccountBadgeStatus.none => _goldLight,
                      },
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                statusTitle,
                                style: GoogleFonts.cairo(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (status != AccountBadgeStatus.none) ...[
                              const SizedBox(width: 6),
                              VerificationBadgeIcon(
                                status: status,
                                size: 18,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusSubtitle,
                          style: GoogleFonts.cairo(
                            fontSize: 11.2,
                            height: 1.4,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _isLoadingProfile ? null : _refreshProfile,
                    tooltip: 'تحديث الحالة',
                    icon: _isLoadingProfile
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _goldLight,
                            ),
                          )
                        : const Icon(
                            Icons.refresh_rounded,
                            color: _goldLight,
                            size: 20,
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'التقدّم للدورة الحالية: $cycleAr / $targetAr دعوات',
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _goldLight,
                    ),
                  ),
                  Text(
                    'الإجمالي: $countAr',
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: profile.progressRatio,
                  minHeight: 7,
                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    status == AccountBadgeStatus.gold
                        ? const Color(0xFFFBBF24)
                        : (status == AccountBadgeStatus.blue
                            ? const Color(0xFF60A5FA)
                            : _gold),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'رمز الدعوة الخاص بك:',
                style: GoogleFonts.cairo(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? _goldLight : emeraldDark,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : accent.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _gold.withValues(alpha: isDark ? 0.45 : 0.65),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.vpn_key_rounded,
                      size: 18,
                      color: isDark ? _goldLight : accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SelectableText(
                        profile.referralCode,
                        style: GoogleFonts.ibmPlexMono(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _copyCode(profile.referralCode),
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: Text(
                        'نسخ',
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: () => _shareInvite(profile),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: Text(
                  'مشاركة الدعوة مع الأصدقاء',
                  style: GoogleFonts.cairo(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Divider(color: _gold.withValues(alpha: 0.25), height: 1),
              const SizedBox(height: 14),
              if (profile.hasRedeemedReferral)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.16 : 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: isDark ? _goldLight : accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'تم تسجيل رمز دعوة صديقك بنجاح (${profile.referredByCode ?? ''}) ✓',
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : emeraldDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                Text(
                  'هل دعاك صديق؟ أدخل رمز دعوته هنا:',
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _codeController,
                        textCapitalization: TextCapitalization.characters,
                        textDirection: TextDirection.ltr,
                        style: GoogleFonts.ibmPlexMono(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: InputDecoration(
                          hintText: 'RM-XXXXXX',
                          hintStyle: GoogleFonts.ibmPlexMono(
                            fontSize: 13,
                            color: isDark ? Colors.white38 : Colors.grey.shade400,
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _isRedeeming ? null : _submitFriendCode,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _blueVerified,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isRedeeming
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'تفعيل',
                              style: GoogleFonts.cairo(
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                              ),
                            ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
