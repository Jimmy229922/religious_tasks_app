import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

const ScrollPhysics kAppPullToRefreshPhysics = ClampingScrollPhysics(
  parent: AlwaysScrollableScrollPhysics(),
);

class GradualHeaderController extends ChangeNotifier {
  final bool revealOnlyAtTop;
  double _visibility = 1.0;
  double measuredHeight = 100.0;
  int _lastDirection = 1;
  DateTime? _lastDraggedHiddenAt;
  void Function(double target)? _animateHook;
  VoidCallback? _stopHook;

  GradualHeaderController({this.revealOnlyAtTop = false});

  double get visibility => _visibility;

  void _attach({
    required void Function(double target) onAnimate,
    required VoidCallback onStop,
  }) {
    _animateHook = onAnimate;
    _stopHook = onStop;
  }

  void _detach() {
    _animateHook = null;
    _stopHook = null;
  }

  void _setFromAnimation(double next) {
    final clamped = next.clamp(0.0, 1.0);
    if ((_visibility - clamped).abs() < 0.0005) return;
    _visibility = clamped;
    notifyListeners();
  }

  void _setImmediate(double next) {
    _stopHook?.call();
    _setFromAnimation(next);
  }

  void show() {
    _lastDirection = 1;
    if (_animateHook != null) {
      _animateHook!(1.0);
    } else {
      _setImmediate(1.0);
    }
  }

  void handleScrollNotification(ScrollNotification notification) {
    final headerHeight = measuredHeight;
    if (notification.metrics.axis != Axis.vertical || headerHeight <= 0) {
      return;
    }

    final pixels = notification.metrics.pixels;
    final maxExtent = notification.metrics.maxScrollExtent;
    final remainingHidden = (1.0 - _visibility) * headerHeight;
    final effectiveScrollable = maxExtent + remainingHidden;
    final recentlyHidden = _lastDraggedHiddenAt != null &&
        DateTime.now().difference(_lastDraggedHiddenAt!).inMilliseconds < 320;

    if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      final delta = notification.scrollDelta ?? 0;
      if (delta > 0 && pixels > 0 && effectiveScrollable > 16) {
        _lastDirection = -1;
        _lastDraggedHiddenAt = DateTime.now();
        _setImmediate(_visibility - (delta / headerHeight));
      } else if (delta < 0) {
        if (revealOnlyAtTop && pixels > 2.0) {
          return;
        }
        _lastDirection = 1;
        _setImmediate(_visibility - (delta / headerHeight));
        if (revealOnlyAtTop && pixels <= 2.0 && !recentlyHidden) {
          show();
        }
      }
      return;
    }

    if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.overscroll < -4 &&
        _visibility < 1.0 &&
        !recentlyHidden) {
      if (!revealOnlyAtTop || pixels <= 2.0) {
        show();
      }
      return;
    }

    if (pixels <= 2 && _visibility < 1.0 && !recentlyHidden && maxExtent > 0) {
      show();
      return;
    }

    if (notification is ScrollEndNotification ||
        (notification is UserScrollNotification &&
            notification.direction == ScrollDirection.idle)) {
      if (_visibility > 0.0 && _visibility < 1.0) {
        final target = (revealOnlyAtTop && pixels > 2.0)
            ? 0.0
            : (_lastDirection < 0 ? 0.0 : 1.0);
        if (_animateHook != null) {
          _animateHook!(target);
        } else {
          _setImmediate(target);
        }
      }
    }
  }
}

class GradualCollapsibleHeader extends StatefulWidget {
  final GradualHeaderController controller;
  final Widget child;
  final double fallbackHeight;

  const GradualCollapsibleHeader({
    super.key,
    required this.controller,
    required this.child,
    this.fallbackHeight = 100.0,
  });

  @override
  State<GradualCollapsibleHeader> createState() =>
      _GradualCollapsibleHeaderState();
}

class _GradualCollapsibleHeaderState extends State<GradualCollapsibleHeader>
    with SingleTickerProviderStateMixin {
  final GlobalKey _childKey = GlobalKey();
  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    widget.controller.measuredHeight = widget.fallbackHeight;
    _animController = AnimationController(
      vsync: this,
      value: widget.controller.visibility,
      duration: const Duration(milliseconds: 200),
    )..addListener(() {
        widget.controller._setFromAnimation(_animController.value);
      });
    widget.controller._attach(
      onAnimate: _animateTo,
      onStop: () {
        if (_animController.isAnimating) {
          _animController.stop();
        }
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureHeight());
  }

  void _measureHeight() {
    if (!mounted) return;
    final box = _childKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize && box.size.height > 0) {
      widget.controller.measuredHeight = box.size.height;
    }
  }

  void _animateTo(double target) {
    final clamped = target.clamp(0.0, 1.0);
    _animController.value = widget.controller.visibility;
    if ((_animController.value - clamped).abs() < 0.01) {
      widget.controller._setFromAnimation(clamped);
      return;
    }
    _animController.animateTo(
      clamped,
      duration: const Duration(milliseconds: 190),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    widget.controller._detach();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, child) {
        final v = widget.controller.visibility;
        if (v >= 0.999) {
          return child!;
        }
        if (v <= 0.001) {
          return const SizedBox.shrink();
        }
        return ClipRect(
          child: Align(
            alignment: Alignment.bottomCenter,
            heightFactor: v,
            child: Opacity(
              opacity: v,
              child: child,
            ),
          ),
        );
      },
      child: KeyedSubtree(
        key: _childKey,
        child: widget.child,
      ),
    );
  }
}

class AppRefreshIndicator extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final Color? color;
  final ScrollNotificationPredicate notificationPredicate;

  const AppRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.color,
    this.notificationPredicate = defaultScrollNotificationPredicate,
  });

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
      child: RefreshIndicator(
        onRefresh: onRefresh,
        color: color,
        notificationPredicate: notificationPredicate,
        child: child,
      ),
    );
  }
}
