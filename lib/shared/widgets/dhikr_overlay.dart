import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:home_widget/home_widget.dart';

class DhikrOverlay extends StatefulWidget {
  final String initialText;
  final VoidCallback? onDismissRequested;

  const DhikrOverlay({
    super.key,
    required this.initialText,
    this.onDismissRequested,
  });

  @override
  State<DhikrOverlay> createState() => _DhikrOverlayState();
}

class _DhikrOverlayState extends State<DhikrOverlay>
    with SingleTickerProviderStateMixin {
  late String _dhikr;
  Timer? _closeTimer;
  bool _dismissed = false;
  late final AnimationController _slideController;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _dhikr = widget.initialText.trim();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 160),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(1.05, 0.0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _slideController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    _slideController.forward();
    _startAutoCloseTimer();
  }

  @override
  void didUpdateWidget(covariant DhikrOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.initialText.trim();
    if (next != _dhikr && next.isNotEmpty) {
      setState(() {
        _dhikr = next;
        _dismissed = false;
      });
      _slideController.forward(from: 0.0);
      _startAutoCloseTimer();
    }
  }

  void _startAutoCloseTimer() {
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(seconds: 10), () {
      _dismissOverlay();
    });
  }

  Future<void> _dismissOverlay() async {
    if (_dismissed) return;
    _closeTimer?.cancel();
    _dismissed = true;
    try {
      if (mounted) {
        await _slideController.reverse();
      }
    } catch (_) {}
    if (mounted) {
      setState(() {});
    }
    widget.onDismissRequested?.call();
    try {
      await FlutterOverlayWindow.closeOverlay();
    } catch (_) {}
    try {
      await HomeWidget.updateWidget(
        qualifiedAndroidName:
            'com.jimmy.religiousapp.FloatingDhikrDismissReceiver',
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _slideController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed || _dhikr.isEmpty) {
      return const SizedBox.shrink();
    }
    return Material(
      color: Colors.transparent,
      child: Align(
        alignment: Alignment.topRight,
        child: SlideTransition(
          position: _slideAnimation,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _dismissOverlay,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Container(
                margin: const EdgeInsets.only(top: 6, left: 16),
                padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(22),
                    right: Radius.circular(4),
                  ),
                  border: Border.all(
                    color: const Color(0xFFD4AF37),
                    width: 2.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 12,
                      offset: const Offset(-2, 4),
                    ),
                  ],
                ),
                child: Text(
                  _dhikr,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F2922),
                    fontFamily: 'Cairo',
                    height: 1.45,
                  ),
                  textAlign: TextAlign.right,
                  textDirection: TextDirection.rtl,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
