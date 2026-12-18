import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/islamic_card_generator_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/shared/services/growth/in_app_review_service.dart';
import 'package:religious_tasks_app/shared/widgets/spam_ban_widgets.dart';
import '../models/shared_dhikr_circle.dart';
import '../services/shared_dhikr_circle_service.dart';
import '../widgets/shared_circle_card_renderer.dart';

class SharedDhikrCirclesScreen extends StatefulWidget {
  final String? initialCircleCode;

  const SharedDhikrCirclesScreen({
    super.key,
    this.initialCircleCode,
  });

  @override
  State<SharedDhikrCirclesScreen> createState() =>
      _SharedDhikrCirclesScreenState();
}

class _SharedDhikrCirclesScreenState extends State<SharedDhikrCirclesScreen>
    with SingleTickerProviderStateMixin {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  final SharedDhikrCircleService _service = SharedDhikrCircleService.instance;
  late final AnimationController _cooldownController;

  List<SharedDhikrCircle> _savedCircles = const [];
  SharedDhikrCircle? _activeCircle;
  bool _isLoading = false;
  int _pendingTaps = 0;
  Timer? _flushTimer;
  Timer? _feedbackTimer;
  String? _tapFeedback;
  bool _isFlushing = false;
  bool _isRefreshingBan = false;
  bool _isSharing = false;
  bool _recordedCelebrationForActive = false;

  @override
  void initState() {
    super.initState();
    _service.initBanGuard();
    _cooldownController = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: _service.banNotifier.value.shortCooldownMs,
      ),
    );
    _service.banNotifier.addListener(_onBanStateChanged);
    unawaited(_service.refreshBanStatus());
    _savedCircles = _service.loadLocalCircles();
    final initial = widget.initialCircleCode?.trim();
    if (initial != null && initial.isNotEmpty) {
      unawaited(_openCircleByCode(initial));
    }
  }

  void _onBanStateChanged() {
    if (!mounted) return;
    final nextMs = _service.banNotifier.value.shortCooldownMs;
    if (_cooldownController.duration?.inMilliseconds != nextMs) {
      _cooldownController.duration = Duration(milliseconds: nextMs);
    }
    setState(() {});
  }

  Future<void> _refreshBanStatus() async {
    if (_isRefreshingBan) return;
    setState(() => _isRefreshingBan = true);
    try {
      await _service.refreshBanStatus();
    } finally {
      if (mounted) {
        setState(() => _isRefreshingBan = false);
      }
    }
  }

  void _setTapFeedback(String? message) {
    _feedbackTimer?.cancel();
    if (!mounted) return;
    setState(() => _tapFeedback = message);
    if (message != null && message.isNotEmpty) {
      _feedbackTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) {
          setState(() => _tapFeedback = null);
        }
      });
    }
  }

  @override
  void dispose() {
    _flushTimer?.cancel();
    _feedbackTimer?.cancel();
    _cooldownController.dispose();
    _service.banNotifier.removeListener(_onBanStateChanged);
    if (_activeCircle != null && _pendingTaps > 0) {
      unawaited(_flushPendingTapsSync(_activeCircle!.shareCode, _pendingTaps));
    }
    super.dispose();
  }

  Future<void> _flushPendingTapsSync(String code, int taps) async {
    var remaining = taps;
    while (remaining > 0) {
      final batch = remaining > 100 ? 100 : remaining;
      remaining -= batch;
      try {
        await _service.contribute(shareCode: code, increment: batch);
      } catch (_) {
        break;
      }
    }
  }

  Future<void> _openCircleByCode(String code) async {
    setState(() => _isLoading = true);
    try {
      final circle = await _service.fetchCircle(code);
      if (!mounted) return;
      setState(() {
        _activeCircle = circle;
        _savedCircles = _service.loadLocalCircles();
        _pendingTaps = 0;
        _recordedCelebrationForActive = circle.isTargetReached;
      });
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _refreshActiveCircle() async {
    final active = _activeCircle;
    if (active == null) return;
    await _flushPendingTaps();
    await _openCircleByCode(active.shareCode);
  }

  void _onTapDhikr() {
    final active = _activeCircle;
    if (active == null) return;

    final wasBannedBefore = _service.isCurrentlyBanned;
    final requiredMs = _service.banNotifier.value.shortCooldownMs;
    final outcome = _service.registerTap();

    if (outcome.isBanned) {
      _cooldownController.stop();
      _flushTimer?.cancel();
      HapticFeedback.heavyImpact();
      if (_pendingTaps > 0) {
        setState(() => _pendingTaps = 0);
      }
      if (!wasBannedBefore) {
        final ban = _service.banNotifier.value;
        unawaited(
          showSpamBanDialog(
            context,
            scopeName: 'حلقات الصدقة الجارية والذكر',
            buttonLabel: 'التسبيح',
            banStage: ban.spamBanStage,
            isPermanentlyBanned: ban.isPermanentlyBanned,
            banDurationMinutes: ban.effectiveBanDurationMinutes,
          ),
        );
      }
      return;
    }

    if (outcome.requiresHumanCheck) {
      unawaited(
        showHumanVerificationDialog(
          context,
          scopeLabel: 'حلقات الصدقة الجارية والذكر',
          onVerified: _service.completeHumanCheck,
        ),
      );
      return;
    }

    if (!outcome.accepted) {
      if (outcome.cooldownRemainingMs > 0 && !_cooldownController.isAnimating) {
        _cooldownController.duration =
            Duration(milliseconds: outcome.cooldownRemainingMs);
        _cooldownController.forward(from: 0.0);
      }
      if (outcome.feedbackMessage != null) {
        _setTapFeedback(outcome.feedbackMessage);
      }
      return;
    }

    if (_tapFeedback != null) {
      _setTapFeedback(null);
    }
    HapticFeedback.lightImpact();
    _cooldownController.duration = Duration(milliseconds: requiredMs);
    _cooldownController.forward(from: 0.0);

    setState(() {
      _pendingTaps++;
    });

    final totalNow = active.currentCount + _pendingTaps;
    if (totalNow >= active.targetCount && !_recordedCelebrationForActive) {
      _recordedCelebrationForActive = true;
      HapticFeedback.heavyImpact();
      InAppReviewService.instance.recordPositiveMoment();
      _showSnack('تقبّل الله! اكتمل هدف الحلقة بحمد الله 🎉');
    }

    _flushTimer?.cancel();
    if (_pendingTaps >= 12) {
      unawaited(_flushPendingTaps());
    } else {
      _flushTimer = Timer(const Duration(milliseconds: 900), () {
        unawaited(_flushPendingTaps());
      });
    }
  }

  Future<void> _flushPendingTaps() async {
    final active = _activeCircle;
    if (active == null || _pendingTaps <= 0 || _isFlushing) return;

    _isFlushing = true;
    final batch = _pendingTaps > 100 ? 100 : _pendingTaps;
    try {
      final updated = await _service.contribute(
        shareCode: active.shareCode,
        increment: batch,
      );
      if (!mounted) return;
      setState(() {
        _pendingTaps = (_pendingTaps - batch).clamp(0, 100000);
        if (_activeCircle?.shareCode == updated.shareCode) {
          _activeCircle = updated;
        }
        _savedCircles = _service.loadLocalCircles();
      });
      if (_pendingTaps > 0) {
        _isFlushing = false;
        await _flushPendingTaps();
        return;
      }
    } catch (e) {
      if (mounted &&
          (_service.isCurrentlyBanned ||
              e.toString().contains('المشاركة مؤقتاً'))) {
        setState(() => _pendingTaps = 0);
      } else {
        debugPrint('circle flush failed: $e');
      }
    } finally {
      _isFlushing = false;
    }
  }

  Future<void> _exitActiveCircle() async {
    _flushTimer?.cancel();
    await _flushPendingTaps();
    if (!mounted) return;
    setState(() {
      _activeCircle = null;
      _pendingTaps = 0;
      _savedCircles = _service.loadLocalCircles();
    });
  }

  Future<void> _shareCircle(SharedDhikrCircle circle) async {
    if (_isSharing) return;
    HapticFeedback.selectionClick();
    setState(() => _isSharing = true);
    try {
      final liveCircle = (_activeCircle?.shareCode == circle.shareCode &&
              _pendingTaps > 0)
          ? circle.copyWith(currentCount: circle.currentCount + _pendingTaps)
          : circle;
      final file = await SharedCircleCardRenderer.renderCircleCardPng(liveCircle);
      final msg = _service.buildShareMessage(liveCircle);
      if (file != null) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path)],
            text: msg,
            subject: 'شارك معنا في ${liveCircle.title}',
          ),
        );
      } else {
        await SharePlus.instance.share(
          ShareParams(
            text: msg,
            subject: 'شارك معنا في ${liveCircle.title}',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  void _shareCircleAsCard(SharedDhikrCircle circle) {
    HapticFeedback.selectionClick();
    final intention = circle.intentionText.trim().isNotEmpty
        ? '${circle.intentionText.trim()} • كود الحلقة: ${circle.shareCode}'
        : 'كود الحلقة: ${circle.shareCode}';
    showDialog<void>(
      context: context,
      builder: (_) => IslamicCardGeneratorDialog(
        title: '🤲 ${circle.title}',
        content: circle.dhikrPhrase,
        subtitle: intention,
      ),
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Colors.red.shade700 : context.primaryColor,
        content: Text(
          msg,
          style: GoogleFonts.cairo(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Future<void> _openCreateSheet() async {
    final titleCtrl = TextEditingController();
    final phraseCtrl = TextEditingController();
    final intentionCtrl = TextEditingController();
    final creatorCtrl = TextEditingController();
    int selectedTarget = 1000;
    bool isSubmitting = false;

    const presets = [
      (
        'حلقة الصلاة على النبي ﷺ',
        'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ ﷺ',
        1000,
      ),
      (
        'حلقة الاستغفار والفرج',
        'أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ',
        1000,
      ),
      (
        'حلقة الباقيات الصالحات',
        'سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ',
        3000,
      ),
    ];

    final created = await showModalBottomSheet<SharedDhikrCircle>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
        final accent = sheetCtx.primaryColor;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F1D19) : Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(26),
                    ),
                    border: Border(
                      top: BorderSide(
                        color: _gold.withValues(alpha: 0.5),
                        width: 1.4,
                      ),
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.volunteer_activism_rounded,
                              color: _gold,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'إنشاء حلقة صدقة جارية وذكر جماعي',
                                style: GoogleFonts.cairo(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: presets.map((p) {
                              return Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: ActionChip(
                                  label: Text(
                                    p.$1,
                                    style: GoogleFonts.cairo(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  onPressed: () {
                                    setSheetState(() {
                                      titleCtrl.text = p.$1;
                                      phraseCtrl.text = p.$2;
                                      selectedTarget = p.$3;
                                    });
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: titleCtrl,
                          maxLength: 80,
                          decoration: const InputDecoration(
                            labelText: 'عنوان الحلقة (مثلاً: صدقة جارية لوالدي)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: phraseCtrl,
                          maxLength: 160,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'الذكر المطلوب ترديده',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: intentionCtrl,
                          maxLength: 120,
                          decoration: const InputDecoration(
                            labelText: 'النية أو الإهداء (اختياري)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: creatorCtrl,
                          maxLength: 40,
                          decoration: const InputDecoration(
                            labelText: 'اسمك أو "فاعل خير" (اختياري)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [100, 300, 1000, 3000, 10000].map((val) {
                            final selected = selectedTarget == val;
                            return ChoiceChip(
                              label: Text(
                                QuranTextFormatter.toArabicDigits(val.toString()),
                                style: GoogleFonts.cairo(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: selected ? Colors.white : null,
                                ),
                              ),
                              selected: selected,
                              selectedColor: accent,
                              onSelected: (_) {
                                setSheetState(() => selectedTarget = val);
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    final t = titleCtrl.text.trim();
                                    final p = phraseCtrl.text.trim();
                                    if (t.length < 3 || p.length < 2) {
                                      _showSnack(
                                        'يرجى كتابة عنوان الحلقة والذكر أولاً.',
                                        isError: true,
                                      );
                                      return;
                                    }
                                    setSheetState(() => isSubmitting = true);
                                    try {
                                      final circle = await _service.createCircle(
                                        title: t,
                                        dhikrPhrase: p,
                                        intentionText: intentionCtrl.text.trim(),
                                        creatorName: creatorCtrl.text.trim(),
                                        targetCount: selectedTarget,
                                      );
                                      if (ctx.mounted) {
                                        Navigator.pop(ctx, circle);
                                      }
                                    } catch (e) {
                                      setSheetState(() => isSubmitting = false);
                                      _showSnack(e.toString(), isError: true);
                                    }
                                  },
                            icon: isSubmitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.auto_awesome_rounded),
                            label: Text(
                              isSubmitting
                                  ? 'جاري إنشاء الحلقة...'
                                  : 'إنشاء الحلقة ومشاركتها',
                              style: GoogleFonts.cairo(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (created != null && mounted) {
      setState(() {
        _activeCircle = created;
        _savedCircles = _service.loadLocalCircles();
        _pendingTaps = 0;
        _recordedCelebrationForActive = false;
      });
      unawaited(_shareCircle(created));
    }
  }

  Future<void> _openJoinByCodeDialog() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(
            'انضمام إلى حلقة ذكر 🔑',
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          content: TextField(
            controller: ctrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'أدخل كود الحلقة (مثل: ZKR4821A)',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('إلغاء', style: GoogleFonts.cairo()),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: Text('فتح الحلقة', style: GoogleFonts.cairo()),
            ),
          ],
        ),
      ),
    );
    if (code != null && code.trim().isNotEmpty) {
      await _openCircleByCode(code.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final active = _activeCircle;

    return PopScope(
      canPop: active == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && active != null) {
          unawaited(_exitActiveCircle());
        }
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: context.appScaffoldBg,
          appBar: AppBar(
            foregroundColor: Colors.white,
            systemOverlayStyle: SystemUiOverlayStyle.light,
            centerTitle: true,
            elevation: 0,
            leading: active != null
                ? IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: _exitActiveCircle,
                  )
                : null,
            title: Text(
              active != null ? active.title : 'حلقات الصدقة الجارية والذكر',
              style: GoogleFonts.arefRuqaa(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            actions: active != null
                ? [
                    IconButton(
                      onPressed: _refreshActiveCircle,
                      tooltip: 'تحديث العداد الجماعي',
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      onPressed: () => _shareCircle(active),
                      tooltip: 'مشاركة رابط الحلقة',
                      icon: const Icon(Icons.share_rounded),
                    ),
                  ]
                : null,
            flexibleSpace: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? const [
                          Color(0xFF061512),
                          Color(0xFF0A2E26),
                          Color(0xFF103F34),
                        ]
                      : [context.primaryDarkColor, context.primaryColor],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
              ),
            ),
          ),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : (active != null
                  ? _buildActiveCircleBody(active, isDark)
                  : _buildCirclesHubBody(isDark)),
        ),
      ),
    );
  }

  Widget _buildCirclesHubBody(bool isDark) {
    final accent = context.primaryColor;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? const [Color(0xFF0D2E25), Color(0xFF071A15)]
                  : [accent, context.primaryDarkColor],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _gold.withValues(alpha: 0.55)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.volunteer_activism_rounded,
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
                          'الدال على الخير كفاعله 🌿',
                          style: GoogleFonts.cairo(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'أنشئ حلقة تسبيح جماعي باسمك أو كصدقة جارية، وشارك رابطها في جروب العيلة والواتساب ليظهر الإنجاز للجميع لحظة بلحظة.',
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            height: 1.5,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: ElevatedButton.icon(
                      onPressed: _openCreateSheet,
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 19),
                      label: Text(
                        'إنشاء حلقة جديدة',
                        style: GoogleFonts.cairo(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _gold,
                        foregroundColor: const Color(0xFF1E1B0C),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: OutlinedButton.icon(
                      onPressed: _openJoinByCodeDialog,
                      icon: const Icon(Icons.vpn_key_rounded, size: 17),
                      label: Text(
                        'انضم بكود',
                        style: GoogleFonts.cairo(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'حلقاتي المحفوظة (${QuranTextFormatter.toArabicDigits(_savedCircles.length.toString())})',
          style: GoogleFonts.cairo(
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 10),
        if (_savedCircles.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: context.appCardGradient),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _gold.withValues(alpha: 0.3)),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.groups_rounded,
                  size: 42,
                  color: _gold.withValues(alpha: 0.8),
                ),
                const SizedBox(height: 10),
                Text(
                  'لا توجد حلقات محفوظة بعد.\nابدأ أول حلقة وشارك رابطها ليشارك معك أحبابك في الأجر 🤍',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 12.5,
                    height: 1.6,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ],
            ),
          )
        else
          ..._savedCircles.map((circle) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: context.appCardGradient),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _gold.withValues(alpha: 0.38)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _openCircleByCode(circle.shareCode),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              circle.title,
                              style: GoogleFonts.cairo(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _gold.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              circle.shareCode,
                              style: GoogleFonts.cairo(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isDark ? _goldLight : accent,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.share_rounded, size: 19),
                            onPressed: () => _shareCircle(circle),
                          ),
                        ],
                      ),
                      Text(
                        circle.dhikrPhrase,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.amiri(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark ? _goldLight : accent,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: circle.progressRatio,
                          minHeight: 7,
                          backgroundColor: isDark
                              ? Colors.white.withValues(alpha: 0.1)
                              : Colors.black.withValues(alpha: 0.08),
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${QuranTextFormatter.toArabicDigits(circle.currentCount.toString())} / ${QuranTextFormatter.toArabicDigits(circle.targetCount.toString())}',
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '👥 ${QuranTextFormatter.toArabicDigits(circle.participantsCount.toString())} مشارك',
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildActiveCircleBody(SharedDhikrCircle active, bool isDark) {
    final accent = context.primaryColor;
    final liveTotal = active.currentCount + _pendingTaps;
    final liveRatio =
        active.targetCount > 0 ? (liveTotal / active.targetCount).clamp(0.0, 1.0) : 0.0;
    final banState = _service.banNotifier.value;
    final isBanned = _service.isCurrentlyBanned &&
        (banState.isPermanentlyBanned || banState.spamBanUntil != null);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: context.appCardGradient),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _gold.withValues(alpha: 0.45)),
            ),
            child: Column(
              children: [
                if (active.intentionText.trim().isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '🤍 ${active.intentionText.trim()}',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? _goldLight : accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Text(
                  active.dhikrPhrase,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.amiri(
                    fontSize: 22,
                    height: 1.7,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: liveRatio,
                    minHeight: 10,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black.withValues(alpha: 0.08),
                    valueColor: const AlwaysStoppedAnimation<Color>(_gold),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'الإجمالي: ${QuranTextFormatter.toArabicDigits(liveTotal.toString())} / ${QuranTextFormatter.toArabicDigits(active.targetCount.toString())}',
                      style: GoogleFonts.cairo(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '👥 ${QuranTextFormatter.toArabicDigits(active.participantsCount.toString())} مشارك • كود: ${active.shareCode}',
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: isBanned
                    ? RepaintBoundary(
                        child: SpamBanNoticeCard(
                          scopeName: 'حلقات الصدقة الجارية والذكر',
                          banUntil: banState.spamBanUntil,
                          clockOffset: _service.serverClockOffset,
                          banMinutes: banState.effectiveBanDurationMinutes,
                          banStage: banState.spamBanStage,
                          isPermanentlyBanned: banState.isPermanentlyBanned,
                          banReason: banState.lastBanReason,
                          isRefreshing: _isRefreshingBan,
                          onRefreshStatus: _refreshBanStatus,
                          onExpired: _service.clearExpiredBan,
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: _onTapDhikr,
                            child: AnimatedBuilder(
                              animation: _cooldownController,
                              builder: (context, _) {
                                final waiting = _cooldownController.isAnimating;
                                return Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    SizedBox(
                                      width: 214,
                                      height: 214,
                                      child: CircularProgressIndicator(
                                        value: waiting
                                            ? _cooldownController.value
                                            : liveRatio,
                                        strokeWidth: 5,
                                        backgroundColor:
                                            _gold.withValues(alpha: 0.16),
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                          waiting ? accent : _gold,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      width: 196,
                                      height: 196,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          colors: isDark
                                              ? const [
                                                  Color(0xFF0F3D31),
                                                  Color(0xFF08221B),
                                                ]
                                              : [accent, context.primaryDarkColor],
                                          begin: Alignment.topRight,
                                          end: Alignment.bottomLeft,
                                        ),
                                        border: Border.all(
                                          color: _gold,
                                          width: 3,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: _gold.withValues(alpha: 0.25),
                                            blurRadius: 24,
                                            offset: const Offset(0, 8),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            QuranTextFormatter.toArabicDigits(
                                              liveTotal.toString(),
                                            ),
                                            style: GoogleFonts.cairo(
                                              fontSize: 34,
                                              fontWeight: FontWeight.bold,
                                              color: _goldLight,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            waiting
                                                ? 'تمهّل واقرأ الذكر...'
                                                : 'اضغط للتسبيح والمشاركة 📿',
                                            textAlign: TextAlign.center,
                                            style: GoogleFonts.cairo(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: waiting
                                                  ? _goldLight
                                                  : Colors.white.withValues(
                                                      alpha: 0.92,
                                                    ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          if (_tapFeedback != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              _tapFeedback!,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.cairo(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: _tapFeedback!.contains('حظر') ||
                                        _tapFeedback!.contains('تنبيه')
                                    ? const Color(0xFFF59E0B)
                                    : (isDark ? _goldLight : accent),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                flex: 6,
                child: ElevatedButton.icon(
                  onPressed: () => _shareCircle(active),
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: Text(
                    'دعوة الأحباب للحلقة 📲',
                    style: GoogleFonts.cairo(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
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
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 4,
                child: OutlinedButton.icon(
                  onPressed: () => _shareCircleAsCard(active),
                  icon: const Icon(Icons.style_rounded, size: 18),
                  label: Text(
                    'بطاقة 🎨',
                    style: GoogleFonts.cairo(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: const BorderSide(color: _gold),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
