import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/services/athkar_tracking_service.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/athkar/data/athkar_data.dart';
import 'package:religious_tasks_app/features/athkar/models/dhikr_item.dart';
import 'package:religious_tasks_app/features/athkar/services/athkar_audio_service.dart';
import 'package:religious_tasks_app/features/garden/services/dhikr_garden_service.dart';

class FullAthkarAudioScreen extends StatefulWidget {
  final bool isMorning;

  const FullAthkarAudioScreen({
    super.key,
    required this.isMorning,
  });

  @override
  State<FullAthkarAudioScreen> createState() => _FullAthkarAudioScreenState();
}

class _FullAthkarAudioScreenState extends State<FullAthkarAudioScreen>
    with SingleTickerProviderStateMixin {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  static const Color _emerald = Color(0xFF0F766E);
  static const Color _emeraldBright = Color(0xFF10B981);
  static const MethodChannel _nativeAdhanChannel =
      MethodChannel('religious_tasks_app/native_adhan');

  final AthkarAudioService _audioService = AthkarAudioService.instance;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  late final List<DhikrItem> _items;
  late final String _categoryKey;
  late final String _categoryTitle;

  bool _playbackTriggered = false;
  bool _finishedAll = false;
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.95, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _categoryKey = widget.isMorning ? 'morning' : 'evening';
    _categoryTitle = widget.isMorning ? 'أذكار الصباح' : 'أذكار المساء';
    _items = _loadItemsWithTodayProgress();

    _audioService.stateNotifier.addListener(_onAudioStateChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startAudioAutomatically();
    });
  }

  List<DhikrItem> _loadItemsWithTodayProgress() {
    final items = widget.isMorning ? buildMorningAthkar() : buildEveningAthkar();
    if (!StorageService.isInitialized) return items;

    try {
      final prefs = StorageService.instance.prefs;
      final todayKey = AthkarTrackingService.formatDay(DateTime.now());
      final dateKey =
          widget.isMorning ? 'athkar_morning_date' : 'athkar_evening_date';
      final progressKey = widget.isMorning
          ? 'athkar_morning_progress'
          : 'athkar_evening_progress';

      if (prefs.getString(dateKey) != todayKey) {
        return items;
      }

      final raw = prefs.getString(progressKey);
      if (raw == null || raw.isEmpty) return items;
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (int i = 0; i < items.length && i < decoded.length; i++) {
          final v = decoded[i];
          if (v is int && v > 0) {
            items[i].current = v.clamp(0, items[i].count);
          }
        }
      }
    } catch (_) {}
    return items;
  }

  Future<void> _startAudioAutomatically() async {
    if (!mounted || _isClosing) return;
    _playbackTriggered = true;
    await _audioService.playContinuous(
      categoryKey: _categoryKey,
      categoryTitle: _categoryTitle,
      items: _items,
    );
  }

  void _onAudioStateChanged() {
    if (!mounted || _isClosing) return;
    final state = _audioService.stateNotifier.value;
    if (_playbackTriggered &&
        state.status == AthkarPlaybackStatus.idle &&
        state.completedNaturally &&
        !_finishedAll) {
      unawaited(AthkarTrackingService.syncStreakWithStorage(_categoryKey));
      unawaited(AthkarTrackingService.markCompleted(isMorning: widget.isMorning));
      DhikrGardenService.instance.recordMorningEveningCompleted(
        isMorning: widget.isMorning,
      );
      setState(() {
        _finishedAll = true;
      });
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _audioService.stateNotifier.removeListener(_onAudioStateChanged);
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _stopAndClose() async {
    if (_isClosing) return;
    _isClosing = true;
    HapticFeedback.mediumImpact();
    try {
      await _audioService.stop();
    } catch (_) {}
    try {
      await _nativeAdhanChannel.invokeMethod<void>(
        'setLockScreenPresentation',
        {'enabled': false},
      );
    } catch (_) {}
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final audioState = _audioService.stateNotifier.value;
    final int maxIndex = _items.isEmpty ? 0 : _items.length - 1;
    final int activeIndex = (audioState.allIndex ?? 0).clamp(0, maxIndex);
    final currentItem = _items.isNotEmpty ? _items[activeIndex] : null;

    final bgColors = widget.isMorning
        ? const [
            Color(0xFF041713),
            Color(0xFF0A2E25),
            Color(0xFF071F19),
            Color(0xFF030D0B),
          ]
        : const [
            Color(0xFF050E1E),
            Color(0xFF0C1F3E),
            Color(0xFF08142B),
            Color(0xFF030711),
          ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _stopAndClose();
        }
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: bgColors.first,
          body: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: bgColors,
                    stops: const [0.0, 0.35, 0.72, 1.0],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              const RepaintBoundary(
                child: CustomPaint(
                  painter: _AthkarScreenPatternPainter(goldColor: _gold),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                  child: Column(
                    children: [
                      _buildTopBar(),
                      const SizedBox(height: 10),
                      _buildHeaderMedallion(audioState),
                      const SizedBox(height: 14),
                      _buildProgressIndicator(activeIndex),
                      const SizedBox(height: 12),
                      Expanded(
                        child: _finishedAll
                            ? _buildCompletedCard()
                            : _buildDhikrCard(currentItem, audioState),
                      ),
                      const SizedBox(height: 14),
                      if (!_finishedAll) ...[
                        _buildPlaybackControls(audioState),
                        const SizedBox(height: 12),
                      ],
                      _buildCloseButton(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _gold.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.isMorning
                    ? Icons.wb_sunny_rounded
                    : Icons.nights_stay_rounded,
                color: _goldLight,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                'رفيق المسلم • الأذكار الصوتية',
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _goldLight,
                ),
              ),
            ],
          ),
        ),
        Material(
          color: Colors.white.withValues(alpha: 0.1),
          shape: const CircleBorder(),
          child: InkWell(
            onTap: _stopAndClose,
            customBorder: const CircleBorder(),
            child: const Padding(
              padding: EdgeInsets.all(10),
              child: Icon(Icons.close_rounded, color: Colors.white, size: 22),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderMedallion(AthkarPlaybackState state) {
    final isPlaying = state.status == AthkarPlaybackStatus.playing;
    return Column(
      children: [
        AnimatedBuilder(
          animation: _pulseAnimation,
          builder: (context, child) => Transform.scale(
            scale: isPlaying ? _pulseAnimation.value : 1.0,
            child: child,
          ),
          child: Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: widget.isMorning
                    ? [
                        _goldLight.withValues(alpha: 0.32),
                        _gold.withValues(alpha: 0.14),
                        Colors.transparent,
                      ]
                    : [
                        const Color(0xFF3B82F6).withValues(alpha: 0.3),
                        _gold.withValues(alpha: 0.14),
                        Colors.transparent,
                      ],
              ),
              border: Border.all(
                color: _gold.withValues(alpha: isPlaying ? 0.9 : 0.45),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: isPlaying ? 0.3 : 0.12),
                  blurRadius: 22,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Icon(
              widget.isMorning
                  ? Icons.wb_sunny_rounded
                  : Icons.nights_stay_rounded,
              color: _goldLight,
              size: 38,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          widget.isMorning
              ? 'حَانَ وَقْتُ أَذْكَارِ الصَّبَاحِ'
              : 'حَانَ وَقْتُ أَذْكَارِ الْمَسَاءِ',
          textAlign: TextAlign.center,
          style: GoogleFonts.amiri(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: _goldLight,
            height: 1.2,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressIndicator(int activeIndex) {
    final total = math.max(1, _items.length);
    final currentPos = (_finishedAll ? total : activeIndex + 1).clamp(1, total);
    final ratio = currentPos / total;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'الذكر ${QuranTextFormatter.toArabicDigits(currentPos.toString())} من ${QuranTextFormatter.toArabicDigits(total.toString())}',
              style: GoogleFonts.cairo(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
            Text(
              '${QuranTextFormatter.toArabicDigits((ratio * 100).round().toString())}٪',
              style: GoogleFonts.cairo(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: _goldLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: Colors.white.withValues(alpha: 0.12),
            valueColor: const AlwaysStoppedAnimation<Color>(_gold),
          ),
        ),
      ],
    );
  }

  Widget _buildDhikrCard(DhikrItem? item, AthkarPlaybackState state) {
    if (item == null) {
      return const SizedBox.shrink();
    }

    final statusLabel = switch (state.status) {
      AthkarPlaybackStatus.loading => 'جاري تحضير الصوت...',
      AthkarPlaybackStatus.playing => 'جاري التلاوة بصوت هادئ',
      AthkarPlaybackStatus.paused => 'متوقف مؤقتاً',
      AthkarPlaybackStatus.error => 'تعذر الاتصال بالصوت — يمكنك القراءة الآن',
      AthkarPlaybackStatus.idle => 'جاهز للتشغيل',
    };

    final statusColor = state.status == AthkarPlaybackStatus.error
        ? Colors.orangeAccent
        : _emeraldBright;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _gold.withValues(alpha: 0.4),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.status == AthkarPlaybackStatus.loading)
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: statusColor,
                        ),
                      )
                    else
                      Icon(
                        state.status == AthkarPlaybackStatus.playing
                            ? Icons.graphic_eq_rounded
                            : state.status == AthkarPlaybackStatus.error
                                ? Icons.wifi_off_rounded
                                : Icons.pause_circle_outline_rounded,
                        size: 14,
                        color: statusColor,
                      ),
                    const SizedBox(width: 6),
                    Text(
                      statusLabel,
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _gold.withValues(alpha: 0.45)),
                ),
                child: Text(
                  'التكرار ${QuranTextFormatter.toArabicDigits(state.currentRepeat.toString())} من ${QuranTextFormatter.toArabicDigits(state.totalRepeats.toString())}',
                  style: GoogleFonts.cairo(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: _goldLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    item.text,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.amiri(
                      fontSize: 22,
                      height: 1.85,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  if (item.reward.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _gold.withValues(alpha: 0.25)),
                      ),
                      child: Text(
                        item.reward,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.cairo(
                          fontSize: 12.5,
                          height: 1.55,
                          color: _goldLight.withValues(alpha: 0.92),
                        ),
                      ),
                    ),
                  ],
                  if (item.source.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      item.source,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (state.status == AthkarPlaybackStatus.error) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _audioService.retry(),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                'إعادة محاولة تشغيل الصوت',
                style: GoogleFonts.cairo(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _goldLight,
                side: BorderSide(color: _gold.withValues(alpha: 0.6)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompletedCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _gold.withValues(alpha: 0.55), width: 1.4),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _emeraldBright.withValues(alpha: 0.16),
              shape: BoxShape.circle,
              border: Border.all(color: _emeraldBright.withValues(alpha: 0.5)),
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: _emeraldBright,
              size: 46,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'تقبّل الله طاعتك 🤍',
            style: GoogleFonts.cairo(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: _goldLight,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'أتممت $_categoryTitle بحمد الله، حفظك الله بحفظه وبارك في يومك.',
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.85),
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaybackControls(AthkarPlaybackState state) {
    final isPlayingOrLoading = state.status == AthkarPlaybackStatus.playing ||
        state.status == AthkarPlaybackStatus.loading;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildCircleControl(
          icon: Icons.skip_next_rounded,
          enabled: _audioService.hasPreviousDhikr,
          tooltip: 'الذكر السابق',
          onTap: () => _audioService.previousDhikr(),
        ),
        const SizedBox(width: 20),
        GestureDetector(
          onTap: () => _audioService.togglePlayPause(),
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [_goldLight, _gold],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: 0.4),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(
              isPlayingOrLoading
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              color: const Color(0xFF04130F),
              size: 34,
            ),
          ),
        ),
        const SizedBox(width: 20),
        _buildCircleControl(
          icon: Icons.skip_previous_rounded,
          enabled: _audioService.hasNextDhikr,
          tooltip: 'الذكر التالي',
          onTap: () => _audioService.nextDhikr(),
        ),
      ],
    );
  }

  Widget _buildCircleControl({
    required IconData icon,
    required bool enabled,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: enabled ? 0.12 : 0.04),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: enabled ? onTap : null,
          customBorder: const CircleBorder(),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Icon(
              icon,
              color: enabled
                  ? _goldLight
                  : Colors.white.withValues(alpha: 0.25),
              size: 26,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCloseButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _stopAndClose,
        icon: Icon(
          _finishedAll ? Icons.check_rounded : Icons.stop_circle_rounded,
          size: 22,
        ),
        label: Text(
          _finishedAll ? 'إغلاق الشاشة' : 'إيقاف الصوت وإغلاق',
          style: GoogleFonts.cairo(
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: _finishedAll ? _emeraldBright : _emerald,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
        ),
      ),
    );
  }
}

class _AthkarScreenPatternPainter extends CustomPainter {
  final Color goldColor;

  const _AthkarScreenPatternPainter({required this.goldColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = goldColor.withValues(alpha: 0.045)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final center = Offset(size.width / 2, size.height * 0.24);
    for (int i = 1; i <= 4; i++) {
      canvas.drawCircle(center, 70.0 * i, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
