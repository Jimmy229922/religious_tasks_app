import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' as intl;

import 'package:religious_tasks_app/core/navigation/app_route_tracker.dart';
import 'package:religious_tasks_app/core/services/backup_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/shared/widgets/app_refresh_indicator.dart';
import '../models/support_ticket.dart';
import '../services/support_service.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  final SupportService _service = SupportService.instance;
  final TextEditingController _subjectCtrl = TextEditingController();
  final TextEditingController _messageCtrl = TextEditingController();

  SupportCategory _selectedCategory = SupportCategory.suggestion;
  SupportDeviceInfo? _deviceInfo;
  List<SupportTicket> _tickets = const [];
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isLinking = false;
  String? _errorText;

  SupportTicket? get _pendingTicket {
    for (final t in _tickets) {
      if (t.isPending) return t;
    }
    return null;
  }

  List<SupportTicket> get _historyTickets =>
      _tickets.where((t) => !t.isPending).toList(growable: false);

  @override
  void initState() {
    super.initState();
    BackupService.linkedGoogleEmailNotifier.addListener(_onGoogleChanged);
    unawaited(_init());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppRouteTracker.instance.tagRoute(
      ModalRoute.of(context),
      AppRouteTracker.supportRoute,
    );
  }

  Future<void> _init() async {
    final info = await _service.loadDeviceInfo();
    if (!mounted) return;
    setState(() => _deviceInfo = info);
    await _loadTickets();
    if (_service.hasAuthenticatedSession) {
      _service.subscribeMyTickets(() {
        if (mounted) unawaited(_loadTickets(silent: true));
      });
    }
  }

  void _onGoogleChanged() {
    if (!mounted) return;
    unawaited(_loadTickets());
    if (_service.hasAuthenticatedSession) {
      _service.subscribeMyTickets(() {
        if (mounted) unawaited(_loadTickets(silent: true));
      });
    } else {
      _service.unsubscribe();
    }
  }

  Future<void> _loadTickets({bool silent = false}) async {
    if (!_service.hasAuthenticatedSession) {
      if (!mounted) return;
      setState(() {
        _tickets = const [];
        _isLoading = false;
        _errorText = null;
      });
      return;
    }
    if (!silent && mounted) {
      setState(() {
        _isLoading = true;
        _errorText = null;
      });
    }
    try {
      final list = await _service.fetchMyTickets();
      if (!mounted) return;
      setState(() {
        _tickets = list;
        _isLoading = false;
        _errorText = null;
      });
    } on SupportException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorText = e.message;
      });
    }
  }

  Future<void> _linkGoogle() async {
    if (_isLinking) return;
    setState(() => _isLinking = true);
    try {
      final email = await BackupService.selectGoogleAccount();
      if (email != null && mounted) {
        await _loadTickets();
        _service.subscribeMyTickets(() {
          if (mounted) unawaited(_loadTickets(silent: true));
        });
      }
    } finally {
      if (mounted) setState(() => _isLinking = false);
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting || _pendingTicket != null) return;
    FocusScope.of(context).unfocus();
    final subject = _subjectCtrl.text.trim();
    final message = _messageCtrl.text.trim();

    if (subject.length < 3) {
      _showSnack('يرجى كتابة عنوان مختصر (٣ أحرف على الأقل).', isError: true);
      return;
    }
    if (message.length < 10) {
      _showSnack('يرجى كتابة تفاصيل الرسالة (١٠ أحرف على الأقل).', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final created = await _service.submitTicket(
        category: _selectedCategory,
        subject: subject,
        message: message,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      _subjectCtrl.clear();
      _messageCtrl.clear();
      setState(() {
        _tickets = [created, ..._tickets.where((t) => t.id != created.id)];
      });
      _showSnack(
        'تم إرسال رسالتك بنجاح! سيصلك إشعار فور رد الإدارة 🤍',
      );
    } on SupportException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
      if (e.code == 'OPEN_TICKET_EXISTS') {
        unawaited(_loadTickets(silent: true));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isError ? const Color(0xFF991B1B) : const Color(0xFF0A3D2E),
        content: Text(
          message,
          style: GoogleFonts.cairo(
            color: isError ? Colors.white : _goldLight,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '';
    return intl.DateFormat('yyyy/MM/dd • hh:mm a', 'en').format(dt);
  }

  @override
  void dispose() {
    BackupService.linkedGoogleEmailNotifier.removeListener(_onGoogleChanged);
    _service.unsubscribe();
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final pending = _pendingTicket;
    final history = _historyTickets;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: context.appScaffoldBg,
        appBar: AppBar(
          elevation: 0,
          foregroundColor: Colors.white,
          flexibleSpace: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF061512), Color(0xFF0A2E26)]
                    : [context.primaryDarkColor, accent],
              ),
            ),
          ),
          title: Text(
            'مركز الدعم والاقتراحات',
            style: GoogleFonts.arefRuqaa(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          centerTitle: true,
        ),
        body: SafeArea(
          top: false,
          child: AppRefreshIndicator(
            onRefresh: () => _loadTickets(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                _buildHeroCard(isDark, accent),
                const SizedBox(height: 16),
                if (!_service.hasAuthenticatedSession)
                  _buildSignInRequiredCard(isDark, accent)
                else if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  if (_errorText != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF991B1B).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: Color(0xFFEF4444),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorText!,
                              style: GoogleFonts.cairo(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (pending != null)
                    _buildPendingTicketCard(pending, isDark, accent)
                  else
                    _buildNewTicketForm(isDark, accent),
                  if (history.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 18,
                          color: isDark ? _goldLight : accent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'رسائلي السابقة (${QuranTextFormatter.toArabicDigits(history.length.toString())})',
                          style: GoogleFonts.cairo(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isDark ? _goldLight : accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...history.map(
                      (ticket) => _buildHistoryCard(ticket, isDark, accent),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroCard(bool isDark, Color accent) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0E2926), Color(0xFF132234)]
              : [accent, context.primaryDarkColor],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.5 : 0.7),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _gold.withValues(alpha: 0.2),
              border: Border.all(color: _gold, width: 1.3),
            ),
            child: const Icon(
              Icons.support_agent_rounded,
              color: _goldLight,
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'نسمعك دائماً بسرية تامة',
                  style: GoogleFonts.cairo(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: _goldLight,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'رسائلك لا يراها إلا فريق الدعم، وتصلك الإجابة هنا وبإشعار فور الرد.',
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: 0.88),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignInRequiredCard(bool isDark, Color accent) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _gold.withValues(alpha: 0.45)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.verified_user_rounded,
            size: 42,
            color: isDark ? _goldLight : accent,
          ),
          const SizedBox(height: 10),
          Text(
            'اربط حساب Google (Gmail) أولاً',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'لضمان خصوصية رسائلك ووصول رد الإدارة إليك مباشرةً بإشعار حتى لو بدّلت جهازك، يلزم ربط حساب Google قبل إرسال رسالة الدعم.',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 12.5,
              height: 1.55,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: _isLinking ? null : _linkGoogle,
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _isLinking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.login_rounded, size: 20),
              label: Text(
                _isLinking ? 'جاري الربط...' : 'ربط حساب Google الآن',
                style: GoogleFonts.cairo(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingTicketCard(
    SupportTicket ticket,
    bool isDark,
    Color accent,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _gold.withValues(alpha: 0.7), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: _gold.withValues(alpha: 0.7)),
                ),
                child: Text(
                  '⏳ بانتظار رد الإدارة',
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isDark ? _goldLight : const Color(0xFF92400E),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '#${ticket.shortId}',
                style: GoogleFonts.cairo(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${ticket.category.emoji} ${ticket.category.labelAr}',
            style: GoogleFonts.cairo(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: _gold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            ticket.subject,
            style: GoogleFonts.cairo(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (isDark ? Colors.white : Colors.black)
                  .withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              ticket.message,
              style: GoogleFonts.cairo(fontSize: 12.5, height: 1.55),
            ),
          ),
          if (ticket.createdAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'أُرسلت في: ${_formatDate(ticket.createdAt)}',
              style: GoogleFonts.cairo(
                fontSize: 10.5,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _gold.withValues(alpha: 0.35)),
            ),
            child: Text(
              'يُسمح برسالة دعم مفتوحة واحدة لكل مستخدم. ستُفتح لك الاستمارة لإرسال رسالة جديدة فور رد فريق الدعم.',
              style: GoogleFonts.cairo(
                fontSize: 11.5,
                height: 1.45,
                fontWeight: FontWeight.w600,
                color: isDark ? _goldLight : const Color(0xFF78350F),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewTicketForm(bool isDark, Color accent) {
    final deviceLabel = _deviceInfo == null
        ? ''
        : [
            if (_deviceInfo!.deviceModel.isNotEmpty) _deviceInfo!.deviceModel,
            if (_deviceInfo!.appVersion.isNotEmpty)
              'v${_deviceInfo!.appVersion}',
          ].join(' • ');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _gold.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'إرسال رسالة جديدة',
            style: GoogleFonts.cairo(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: isDark ? _goldLight : accent,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'نوع الرسالة',
            style: GoogleFonts.cairo(
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: SupportCategory.values.map((cat) {
              final selected = _selectedCategory == cat;
              return ChoiceChip(
                selected: selected,
                selectedColor: accent,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04),
                side: BorderSide(
                  color: selected ? _gold : _gold.withValues(alpha: 0.3),
                ),
                label: Text(
                  '${cat.emoji} ${cat.labelAr}',
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: selected
                        ? Colors.white
                        : (isDark ? Colors.white : Colors.black87),
                  ),
                ),
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedCategory = cat);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _subjectCtrl,
            maxLength: 120,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'عنوان مختصر',
              hintText: 'مثلاً: اقتراح لتحسين صفحة الأذكار',
              labelStyle: GoogleFonts.cairo(fontSize: 12.5),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _messageCtrl,
            maxLength: 1500,
            minLines: 4,
            maxLines: 7,
            decoration: InputDecoration(
              labelText: 'تفاصيل الرسالة',
              hintText: 'اشرح اقتراحك أو المشكلة التي واجهتك بوضوح...',
              alignLabelWithHint: true,
              labelStyle: GoogleFonts.cairo(fontSize: 12.5),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          if (deviceLabel.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _gold.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _gold.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.smartphone_rounded,
                    size: 15,
                    color: _gold,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'سيُرفق تلقائياً: $deviceLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: 10.5,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                side: const BorderSide(color: _gold, width: 1),
              ),
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 19),
              label: Text(
                _isSubmitting ? 'جاري الإرسال...' : 'إرسال رسالة الدعم',
                style: GoogleFonts.cairo(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard(SupportTicket ticket, bool isDark, Color accent) {
    final replied = ticket.status == SupportTicketStatus.replied;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: replied
              ? const Color(0xFF10B981).withValues(alpha: 0.45)
              : _gold.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: replied
                      ? const Color(0xFF10B981).withValues(alpha: 0.16)
                      : Colors.grey.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  replied ? '✅ تم الرد' : '🔒 مغلقة',
                  style: GoogleFonts.cairo(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: replied
                        ? (isDark
                            ? const Color(0xFF6EE7B7)
                            : const Color(0xFF047857))
                        : (isDark ? Colors.white70 : Colors.black54),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${ticket.category.emoji} ${ticket.category.labelAr}',
                style: GoogleFonts.cairo(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: _gold,
                ),
              ),
              const Spacer(),
              Text(
                '#${ticket.shortId}',
                style: GoogleFonts.cairo(
                  fontSize: 10,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            ticket.subject,
            style: GoogleFonts.cairo(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            ticket.message,
            style: GoogleFonts.cairo(
              fontSize: 12,
              height: 1.5,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          if (ticket.hasReply) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981)
                    .withValues(alpha: isDark ? 0.14 : 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF10B981).withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '💬 رد فريق الدعم:',
                    style: GoogleFonts.cairo(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: isDark
                          ? const Color(0xFF6EE7B7)
                          : const Color(0xFF047857),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ticket.adminReply!,
                    style: GoogleFonts.cairo(fontSize: 12.5, height: 1.55),
                  ),
                  if (ticket.repliedAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _formatDate(ticket.repliedAt),
                      style: GoogleFonts.cairo(
                        fontSize: 10,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (ticket.createdAt != null) ...[
            const SizedBox(height: 6),
            Text(
              'بتاريخ: ${_formatDate(ticket.createdAt)}',
              style: GoogleFonts.cairo(
                fontSize: 10,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
