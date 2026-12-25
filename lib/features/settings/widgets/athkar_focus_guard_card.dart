import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/shared/services/notifications/athkar_focus_guard_service.dart';

class AthkarFocusGuardCard extends StatefulWidget {
  const AthkarFocusGuardCard({super.key});

  @override
  State<AthkarFocusGuardCard> createState() => _AthkarFocusGuardCardState();
}

class _AthkarFocusGuardCardState extends State<AthkarFocusGuardCard>
    with WidgetsBindingObserver {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  AthkarFocusGuardStatus _status = const AthkarFocusGuardStatus();
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_reloadStatus());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_reloadStatus(syncNative: true));
    }
  }

  Future<void> _reloadStatus({bool syncNative = false}) async {
    final next = await AthkarFocusGuardService.instance.loadStatus();
    if (syncNative) {
      await AthkarFocusGuardService.instance.syncWithNative();
    }
    if (mounted) {
      setState(() => _status = next);
    }
  }

  Future<bool> _showProminentDisclosureDialog() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: isDark ? const Color(0xFF132220) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: _gold.withValues(alpha: 0.55), width: 1.2),
          ),
          title: Row(
            children: [
              const Icon(Icons.shield_outlined, color: _gold, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'توضيح مهم قبل التفعيل الاختياري',
                  style: GoogleFonts.cairo(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'هذه الميزة اختيارية تماماً بناءً على طلب المستخدمين، ولا يُلزم أي مستخدم بتفعيلها أو منح صلاحياتها.',
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    height: 1.55,
                    color: isDark ? _goldLight : accent,
                  ),
                ),
                const SizedBox(height: 10),
                _disclosurePoint(
                  isDark,
                  'لماذا نطلب إذن بيانات الاستخدام (Usage Access) والعرض فوق التطبيقات؟ لمعرفة ما إذا فُتح تطبيق آخر فقط خلال وقت أذكار الصباح أو المساء قبل إتمامها، ولعرض شاشة التذكير بالأذكار فوقه.',
                ),
                _disclosurePoint(
                  isDark,
                  'خصوصية كاملة 100%: الفحص يتم محلياً على جهازك فقط؛ لا نجمع ولا نخزّن ولا نرسل أي بيانات عن تطبيقاتك أو استخدامك لأي خادم أو طرف ثالث.',
                ),
                _disclosurePoint(
                  isDark,
                  'أمانك أولاً: المكالمات والطوارئ والرسائل والإعدادات ولوحة المفاتيح والشاشة الرئيسية مستثناة دائماً ولا تُحجب أبداً.',
                ),
                _disclosurePoint(
                  isDark,
                  'تحكم كامل: يوجد دائماً زر «طوارئ — تأجيل ٥ دقائق»، وتتوقف الخدمة تلقائياً بمجرد إتمام الأذكار، ويمكنك إيقافها أو إلغاء الإذن في أي وقت.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'لا، شكراً',
                style: GoogleFonts.cairo(
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white60 : Colors.grey.shade700,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                'أوافق على التفعيل الاختياري',
                style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
    return result == true;
  }

  Widget _disclosurePoint(bool isDark, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Icon(Icons.circle, size: 6, color: _gold),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.cairo(
                fontSize: 12,
                height: 1.5,
                color: isDark ? Colors.white70 : const Color(0xFF334155),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onToggle(bool value) async {
    if (_isBusy) return;
    if (!value) {
      setState(() => _isBusy = true);
      try {
        await AthkarFocusGuardService.instance.setEnabled(false);
        await _reloadStatus();
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
      return;
    }

    final agreed = await _showProminentDisclosureDialog();
    if (!agreed || !mounted) return;
    setState(() => _isBusy = true);
    try {
      await AthkarFocusGuardService.instance.setDisclosureAccepted(true);
      await AthkarFocusGuardService.instance.setEnabled(true);
      final current = await AthkarFocusGuardService.instance.loadStatus();
      if (mounted) setState(() => _status = current);
      if (!current.hasOverlayPermission) {
        await AthkarFocusGuardService.instance.requestOverlayPermission();
      }
      final updated = await AthkarFocusGuardService.instance.loadStatus();
      if (mounted) setState(() => _status = updated);
      if (!updated.hasUsageAccess && mounted) {
        await AthkarFocusGuardService.instance.openUsageAccessSettings();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || !Platform.isAndroid) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF172231) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _status.enabled
              ? _gold.withValues(alpha: isDark ? 0.50 : 0.60)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey.shade200),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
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
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.shield_moon_rounded,
                  color: isDark ? _goldLight : accent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'وضع الالتزام بالأذكار (اختياري تماماً)',
                      style: GoogleFonts.cairo(
                        fontSize: 13.8,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      _status.enabled
                          ? (_status.isFullyReady
                              ? 'مفعّل — يعمل فقط وقت الأذكار غير المكتملة'
                              : 'مفعّل — يحتاج إكمال الصلاحيات بالأسفل')
                          : 'معطّل افتراضياً — فعّله فقط إذا رغبت بذلك',
                      style: GoogleFonts.cairo(
                        fontSize: 11.2,
                        color: _status.isFullyReady
                            ? (isDark ? _goldLight : accent)
                            : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _status.enabled,
                activeTrackColor: accent,
                activeThumbColor: Colors.white,
                onChanged: _isBusy ? null : _onToggle,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'ميزة اختيارية بناءً على طلب المستخدمين: عند تفعيلها ومنح الصلاحيات يدوياً، تذكّرك بشاشة أذكار الصباح/المساء عند فتح تطبيق آخر قبل إتمامها. الفحص محلي 100% على جهازك بدون جمع أي بيانات، مع استثناء المكالمات والطوارئ والإعدادات وزر تأجيل ٥ دقائق.',
            style: GoogleFonts.cairo(
              fontSize: 11.3,
              height: 1.5,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
          if (_status.enabled) ...[
            const SizedBox(height: 12),
            _permissionRow(
              isDark: isDark,
              accent: accent,
              label: 'إذن بيانات الاستخدام (محلي على الجهاز فقط)',
              granted: _status.hasUsageAccess,
              onGrant: () =>
                  AthkarFocusGuardService.instance.openUsageAccessSettings(),
            ),
            const SizedBox(height: 8),
            _permissionRow(
              isDark: isDark,
              accent: accent,
              label: 'إذن العرض فوق التطبيقات',
              granted: _status.hasOverlayPermission,
              onGrant: () async {
                await AthkarFocusGuardService.instance
                    .requestOverlayPermission();
                await _reloadStatus(syncNative: true);
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _permissionRow({
    required bool isDark,
    required Color accent,
    required String label,
    required bool granted,
    required VoidCallback onGrant,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: granted
            ? accent.withValues(alpha: isDark ? 0.16 : 0.08)
            : Colors.amber.withValues(alpha: isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (granted ? accent : Colors.amber).withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          Icon(
            granted ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
            size: 18,
            color: granted ? (isDark ? _goldLight : accent) : Colors.amber,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.cairo(
                fontSize: 11.4,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (!granted)
            TextButton(
              onPressed: onGrant,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: Text(
                'منح الإذن',
                style: GoogleFonts.cairo(
                  fontSize: 11.4,
                  fontWeight: FontWeight.bold,
                  color: isDark ? _goldLight : accent,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
