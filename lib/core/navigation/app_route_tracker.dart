import 'package:flutter/material.dart';

class AppRouteTracker extends NavigatorObserver {
  AppRouteTracker._();
  static final AppRouteTracker instance = AppRouteTracker._();

  static const String dhikrGardenRoute = '/dhikr_garden';
  static const String athkarMorningRoute = '/athkar_details_morning';
  static const String athkarEveningRoute = '/athkar_details_evening';
  static const String customTasbeehRoute = '/custom_tasbeeh';

  final List<Route<dynamic>> _stack = <Route<dynamic>>[];
  final Map<Route<dynamic>, String> _routeTags = <Route<dynamic>, String>{};
  bool isEmbeddedGardenTabActive = false;

  String? get currentRouteName {
    if (_stack.isNotEmpty) {
      final top = _stack.last;
      final named = _routeTags[top] ?? top.settings.name;
      if (named != null && named.isNotEmpty) return named;
    }
    return isEmbeddedGardenTabActive ? dhikrGardenRoute : '/';
  }

  static String athkarRouteFor({required bool isMorning}) =>
      isMorning ? athkarMorningRoute : athkarEveningRoute;

  void tagRoute(Route<dynamic>? route, String tag) {
    if (route is PageRoute) {
      _routeTags[route] = tag;
    }
  }

  Route<dynamic>? findLatestRoute(String tag) {
    for (var i = _stack.length - 1; i >= 0; i--) {
      final route = _stack[i];
      if ((_routeTags[route] ?? route.settings.name) == tag) {
        return route;
      }
    }
    return null;
  }

  void openNamedOrPopBack({
    required BuildContext context,
    required String tag,
    required WidgetBuilder builder,
    bool checkEmbeddedGardenRoot = false,
  }) {
    final existing = findLatestRoute(tag);
    if (existing != null) {
      Navigator.of(context).popUntil((route) => identical(route, existing));
      return;
    }
    if (checkEmbeddedGardenRoot &&
        isEmbeddedGardenTabActive &&
        _stack.isNotEmpty) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: tag),
        builder: builder,
      ),
    );
  }

  Future<void> pushNamedOrPopBackAsync({
    required BuildContext context,
    required String tag,
    required WidgetBuilder builder,
  }) async {
    final existing = findLatestRoute(tag);
    if (existing != null) {
      Navigator.of(context).popUntil((route) => identical(route, existing));
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: tag),
        builder: builder,
      ),
    );
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) {
      _stack.add(route);
      final name = route.settings.name;
      if (name != null && name.isNotEmpty) {
        _routeTags[route] = name;
      }
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _routeTags.remove(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _routeTags.remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final idx = oldRoute != null ? _stack.indexOf(oldRoute) : -1;
    if (oldRoute != null) {
      _routeTags.remove(oldRoute);
    }
    if (newRoute is PageRoute) {
      if (idx >= 0) {
        _stack[idx] = newRoute;
      } else {
        _stack.add(newRoute);
      }
      final name = newRoute.settings.name;
      if (name != null && name.isNotEmpty) {
        _routeTags[newRoute] = name;
      }
    } else if (idx >= 0) {
      _stack.removeAt(idx);
    }
  }
}
