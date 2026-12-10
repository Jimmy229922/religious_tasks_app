import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/community/providers/community_view_model.dart';

import '../models/app_inbox_notification.dart';
import '../providers/notifications_center_view_model.dart';

Future<void> showCommunityEditRequestSheet(
  BuildContext context, {
  required AppInboxNotification notification,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CommunityEditRequestSheet(notification: notification),
  );
}

class _CommunityEditRequestSheet extends StatefulWidget {
  final AppInboxNotification notification;

  const _CommunityEditRequestSheet({required this.notification});

  @override
  State<_CommunityEditRequestSheet> createState() =>
      _CommunityEditRequestSheetState();
}

class _CommunityEditRequestSheetState extends State<_CommunityEditRequestSheet> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  static const Color _emerald = Color(0xFF10B981);

  late final TextEditingController _contentController;
  bool _isSubmitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _contentController = TextEditingController(
      text: widget.notification.postOriginalContent ?? '',
    );
  }

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _handleAcceptEdit() async {
    final cleaned = _contentController.text.trim();
    if (cleaned.length < 5 || cleaned.length > 600) {
      setState(() {
        _errorText = 'يجب أن يكون نص الخاطرة بين ٥ و ٦٠٠ حرف.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    try {
      final notifVm =
          Provider.of<NotificationsCenterViewModel>(context, listen: false);
      final communityVm =
          Provider.of<CommunityViewModel>(context, listen: false);
      await notifVm.submitCommunityEdit(
        notification: widget.notification,
        editedContent: cleaned,
      );
      await communityVm.refreshAll();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _emerald,
          content: Text(
            'تم إرسال تعديلك للمراجعة من جديد بنجاح ✓',
            style: GoogleFonts.cairo(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorText = 'تعذر إرسال التعديل الآن، تأكد من اتصالك وحاول مجدداً.';
      });
    }
  }

  Future<void> _handleCancelAndDelete() async {
    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    try {
      final notifVm =
          Provider.of<NotificationsCenterViewModel>(context, listen: false);
      final communityVm =
          Provider.of<CommunityViewModel>(context, listen: false);
      await notifVm.cancelAndDeleteCommunityPost(
        notification: widget.notification,
      );
      await communityVm.refreshAll();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF0F172A),
          content: Text(
            'تم إلغاء الخاطرة وحذفها وإرجاع نقطتك الشهرية ✓',
            style: GoogleFonts.cairo(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorText = 'تعذر إلغاء الخاطرة الآن، حاول مرة أخرى.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final editNote = (widget.notification.editNote ?? widget.notification.body).trim();
    final isPending =
        widget.notification.responseStatus == CommunityEditResponseStatus.pending;
    final count = _contentController.text.trim().length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets),
        child: Container(
          constraints: BoxConstraints(
            minHeight: screenHeight * 0.45,
            maxHeight: screenHeight * 0.78,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: context.appBgGradient,
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(
              top: BorderSide(
                color: _gold.withValues(alpha: 0.65),
                width: 1.5,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: _gold.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _gold.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Icon(
                          Icons.edit_note_rounded,
                          color: isDark ? _goldLight : const Color(0xFF92400E),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'مراجعة وتعديل خاطرتك',
                              style: GoogleFonts.cairo(
                                fontSize: 15.5,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              'يمكنك تعديل النص وإرساله للمراجعة أو إلغاء الخاطرة واسترجاع النقطة',
                              style: GoogleFonts.cairo(
                                fontSize: 11,
                                color: isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: isDark ? Colors.white60 : Colors.grey.shade600,
                        ),
                        onPressed:
                            _isSubmitting ? null : () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _gold.withValues(alpha: isDark ? 0.5 : 0.7),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'التعديل المطلوب من الإدارة:',
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color:
                                isDark ? _goldLight : const Color(0xFF92400E),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          editNote,
                          style: GoogleFonts.cairo(
                            fontSize: 13.5,
                            height: 1.55,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.95)
                                : const Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (isPending) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'نص الخاطرة (قم بالتعديل هنا):',
                          style: GoogleFonts.cairo(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF334155),
                          ),
                        ),
                        Text(
                          '${QuranTextFormatter.toArabicDigits(count.toString())} / ٦٠٠',
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            color: count > 600
                                ? Colors.redAccent
                                : (isDark
                                    ? Colors.white54
                                    : const Color(0xFF64748B)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _contentController,
                      maxLines: 5,
                      minLines: 3,
                      maxLength: 600,
                      enabled: !_isSubmitting,
                      onChanged: (_) => setState(() {}),
                      style: GoogleFonts.cairo(
                        fontSize: 13.5,
                        height: 1.6,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        filled: true,
                        fillColor: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.white,
                        hintText: 'اكتب نص الخاطرة بعد التعديل...',
                        hintStyle: GoogleFonts.cairo(fontSize: 12.5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: _gold.withValues(alpha: 0.45),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: _gold.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _errorText!,
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.redAccent,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: SizedBox(
                            height: 46,
                            child: ElevatedButton.icon(
                              onPressed: _isSubmitting ? null : _handleAcceptEdit,
                              icon: _isSubmitting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.check_circle_rounded,
                                      size: 19),
                              label: Text(
                                'موافق وإرسال التعديل',
                                style: GoogleFonts.cairo(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _emerald,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 46,
                            child: OutlinedButton.icon(
                              onPressed:
                                  _isSubmitting ? null : _handleCancelAndDelete,
                              icon: const Icon(Icons.delete_forever_rounded,
                                  size: 18),
                              label: Text(
                                'إلغاء الخاطرة',
                                style: GoogleFonts.cairo(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.redAccent,
                                side: const BorderSide(
                                  color: Colors.redAccent,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: (widget.notification.responseStatus ==
                                    CommunityEditResponseStatus.accepted
                                ? _emerald
                                : Colors.redAccent)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: widget.notification.responseStatus ==
                                  CommunityEditResponseStatus.accepted
                              ? _emerald
                              : Colors.redAccent,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            widget.notification.responseStatus ==
                                    CommunityEditResponseStatus.accepted
                                ? Icons.check_circle_rounded
                                : Icons.cancel_rounded,
                            color: widget.notification.responseStatus ==
                                    CommunityEditResponseStatus.accepted
                                ? _emerald
                                : Colors.redAccent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.notification.responseStatus ==
                                      CommunityEditResponseStatus.accepted
                                  ? 'تمت الموافقة وإرسال الخاطرة المعدّلة للمراجعة.'
                                  : 'تم إلغاء الخاطرة وحذفها وإرجاع نقطتك الشهرية.',
                              style: GoogleFonts.cairo(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
