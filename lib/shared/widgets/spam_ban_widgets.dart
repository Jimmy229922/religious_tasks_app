import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';

Future<void> showRequireGoogleAccountDialog(
  BuildContext context, {
  required String description,
  required VoidCallback onLinkNow,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            const Icon(Icons.account_circle_rounded, color: Color(0xFFD4AF37)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'يلزم ربط حساب Google',
                style: GoogleFonts.cairo(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          description,
          style: GoogleFonts.cairo(fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('لاحقاً', style: GoogleFonts.cairo()),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              onLinkNow();
            },
            icon: const Icon(Icons.link_rounded, size: 18),
            label: Text(
              'ربط حساب Gmail الآن',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> showHumanVerificationDialog(
  BuildContext context, {
  required String scopeLabel,
  required VoidCallback onVerified,
}) async {
  final icons = [
    ('🌴', 'النخلة'),
    ('💎', 'الكنز'),
    ('🏰', 'القصر'),
  ]..shuffle(math.Random());
  final target = icons.first;

  final passed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          'تأكيد الذكر بوعي 🤍',
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'لضمان خلو $scopeLabel من النقر الآلي، اختر رمز «${target.$2}» للمتابعة:',
              style: GoogleFonts.cairo(fontSize: 13),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: icons.map((item) {
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.pop(ctx, item.$1 == target.$1),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFFD4AF37).withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(item.$1, style: const TextStyle(fontSize: 28)),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    ),
  );
  if (passed == true) {
    onVerified();
  }
}

Future<void> showSpamBanDialog(
  BuildContext context, {
  required String scopeName,
  required String buttonLabel,
  required int banStage,
  required bool isPermanentlyBanned,
  required int banDurationMinutes,
}) async {
  final isPerm = isPermanentlyBanned || banStage >= 4;
  String toAr(int n) => QuranTextFormatter.toArabicDigits(n.toString());

  late final String titleText;
  late final String durationExplain;
  late final String nextEscalationNotice;

  if (isPerm) {
    titleText = 'تم حظرك بشكل دائم من $scopeName';
    durationExplain =
        'بسبب تكرار الضغط السريع المخالف بعد حظر الـ ٥ دقائق ثم الساعة ثم اليوم الكامل، تم تحويل الحظر إلى حظر دائم ولا يُعاد تفعيل الذكر تلقائياً.';
    nextEscalationNotice =
        'لرفع الحظر الدائم، يُرجى التمهّل والتواصل مع الإدارة لمراجعة حسابك وفك الحظر يدوياً.';
  } else if (banStage == 3 || banDurationMinutes >= 1440) {
    titleText = 'لقد تم حظرك لمدة يوم كامل (٢٤ ساعة)';
    durationExplain =
        'هذا هو الحظر الثالث في نفس اليوم؛ سيُعاد تفعيل الذكر تلقائياً بعد مرور ٢٤ ساعة.';
    nextEscalationNotice =
        '⚠️ تحذير شديد الأهمية: إذا كررت الضغط السريع بعد انتهاء حظر اليوم، سيكون الحظر القادم حظراً دائماً لا يُفك إلا من الإدارة.';
  } else if (banStage == 2 || banDurationMinutes >= 60) {
    titleText = 'لقد تم حظرك لمدة ساعة كاملة';
    durationExplain =
        'بسبب تكرار نفس المخالفة في نفس اليوم بعد حظر الـ ٥ دقائق، تم رفع مدة الحظر إلى ساعة كاملة.';
    nextEscalationNotice =
        '⚠️ تنبيه هام: إذا كررت الضغط السريع بعد انتهاء هذه الساعة في نفس اليوم، سيكون الحظر القادم لمدة يوم كامل (٢٤ ساعة).';
  } else {
    titleText = 'لقد تم حظرك مؤقتاً لمدة ${toAr(banDurationMinutes)} دقائق';
    durationExplain =
        'سيُعاد تفعيل الذكر تلقائياً بعد انتهاء مدة ${toAr(banDurationMinutes)} دقائق.';
    nextEscalationNotice =
        'تنبيه: تكرار الضغط السريع في نفس اليوم سيرفع مدة الحظر إلى ساعة كاملة.';
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Icon(
              isPerm ? Icons.lock_person_rounded : Icons.block_rounded,
              color: const Color(0xFFEF4444),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                titleText,
                style: GoogleFonts.cairo(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: const Color(0xFFEF4444),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'لقد قمت بالضغط السريع المتكرر على زر «$buttonLabel» قبل إتمام قراءة الذكر.\n\n'
          'النقر السريع دون قراءة الذكر باللسان واستحضار القلب أمر غير صحيح ولا يوافق أدب الذكر، فالغرض هو التسبيح الواعي لنيل الأجر كاملاً.\n\n'
          '$durationExplain\n\n$nextEscalationNotice',
          style: GoogleFonts.cairo(fontSize: 13, height: 1.65),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              isPerm ? 'حسناً، فهمت' : 'فهمت، سأتمهّل عند العودة',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    ),
  );
}

class SpamBanNoticeCard extends StatefulWidget {
  final String scopeName;
  final DateTime? banUntil;
  final Duration clockOffset;
  final int banMinutes;
  final int banStage;
  final bool isPermanentlyBanned;
  final String banReason;
  final bool isRefreshing;
  final VoidCallback onRefreshStatus;
  final VoidCallback onExpired;

  const SpamBanNoticeCard({
    super.key,
    required this.scopeName,
    required this.banUntil,
    required this.clockOffset,
    required this.banMinutes,
    required this.banStage,
    required this.isPermanentlyBanned,
    required this.banReason,
    required this.isRefreshing,
    required this.onRefreshStatus,
    required this.onExpired,
  });

  @override
  State<SpamBanNoticeCard> createState() => _SpamBanNoticeCardState();
}

class _SpamBanNoticeCardState extends State<SpamBanNoticeCard> {
  Timer? _timer;
  Duration _remaining = Duration.zero;
  bool _expiredNotified = false;

  @override
  void initState() {
    super.initState();
    _restartTimerIfNeeded();
  }

  @override
  void didUpdateWidget(covariant SpamBanNoticeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.banUntil != widget.banUntil ||
        oldWidget.clockOffset != widget.clockOffset ||
        oldWidget.isPermanentlyBanned != widget.isPermanentlyBanned) {
      _expiredNotified = false;
      _restartTimerIfNeeded();
    }
  }

  void _restartTimerIfNeeded() {
    _timer?.cancel();
    _timer = null;
    if (widget.isPermanentlyBanned || widget.banUntil == null) {
      _remaining = Duration.zero;
      return;
    }
    _syncRemaining();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _syncRemaining());
  }

  void _syncRemaining() {
    if (widget.isPermanentlyBanned || widget.banUntil == null) return;
    final effectiveNow = DateTime.now().add(widget.clockOffset);
    final diff = widget.banUntil!.difference(effectiveNow);
    if (!diff.isNegative && diff.inSeconds > 0) {
      if (mounted) {
        setState(() => _remaining = diff);
      }
    } else {
      if (mounted) {
        setState(() => _remaining = Duration.zero);
      }
      if (!_expiredNotified) {
        _expiredNotified = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onExpired();
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatCountdown(int totalSecs) {
    final hrs = totalSecs ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    final secs = totalSecs % 60;
    final minsStr =
        QuranTextFormatter.toArabicDigits(mins.toString().padLeft(2, '0'));
    final secsStr =
        QuranTextFormatter.toArabicDigits(secs.toString().padLeft(2, '0'));
    if (hrs > 0) {
      final hrsStr =
          QuranTextFormatter.toArabicDigits(hrs.toString().padLeft(2, '0'));
      return '$hrsStr:$minsStr:$secsStr';
    }
    return '$minsStr:$secsStr';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPerm = widget.isPermanentlyBanned || widget.banStage >= 4;
    final totalSecs = _remaining.inSeconds.clamp(0, 864000);
    final countdownStr = _formatCountdown(totalSecs);
    final reasonText = widget.banReason.trim().isNotEmpty
        ? widget.banReason.trim()
        : 'الضغط السريع المتكرر على زر التسبيح دون قراءة الذكر أو تدبّره';

    late final String titleText;
    late final String nextWarningText;
    if (isPerm) {
      titleText = 'تم حظرك بشكل دائم من ${widget.scopeName}';
      nextWarningText =
          'تم تطبيق الحظر الدائم لتكرار المخالفة بعد حظر اليوم الكامل، ولا يُفك الحظر إلا يدوياً من الإدارة.';
    } else if (widget.banStage == 3 || widget.banMinutes >= 1440) {
      titleText = 'لقد تم حظرك لمدة يوم كامل (٢٤ ساعة)';
      nextWarningText =
          'تحذير: أي تكرار للمخالفة بعد انتهاء حظر اليوم سيُحوّل الحظر إلى حظر دائم لا يُفك إلا من الإدارة.';
    } else if (widget.banStage == 2 || widget.banMinutes >= 60) {
      titleText = 'لقد تم حظرك لمدة ساعة كاملة';
      nextWarningText =
          'تنبيه هام: إذا تكرر النقر السريع في نفس اليوم بعد الساعة، فسيكون الحظر التالي لمدة يوم كامل.';
    } else {
      final banMinsAr =
          QuranTextFormatter.toArabicDigits(widget.banMinutes.toString());
      titleText = 'لقد تم حظرك مؤقتاً لمدة $banMinsAr دقائق';
      nextWarningText =
          'تنبيه: تكرار نفس المخالفة في نفس اليوم سيرفع الحظر إلى ساعة كاملة.';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.55),
          width: 1.4,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isPerm ? Icons.lock_person_rounded : Icons.block_rounded,
                color: const Color(0xFFEF4444),
                size: 20,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  titleText,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFFB91C1C),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'السبب: $reasonText.\n'
            'النقر السريع دون قراءة الذكر لا يصح؛ الذكر عبادة باللسان والقلب لنيل الأجر كاملاً.',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 11.5,
              height: 1.55,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            nextWarningText,
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              height: 1.45,
              color: isDark
                  ? const Color(0xFFFCD34D)
                  : const Color(0xFFB45309),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF1F1215)
                  : Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFEF4444).withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              isPerm
                  ? 'حظر دائم — بانتظار المراجعة وفك الحظر من الإدارة'
                  : 'سيُعاد تفعيل الذكر تلقائياً بعد: $countdownStr',
              textAlign: TextAlign.center,
              style: GoogleFonts.cairo(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: isDark
                    ? const Color(0xFFFECACA)
                    : const Color(0xFFDC2626),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: widget.isRefreshing ? null : widget.onRefreshStatus,
            icon: widget.isRefreshing
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 16),
            label: Text(
              'التحقق من حالة الحظر',
              style: GoogleFonts.cairo(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
