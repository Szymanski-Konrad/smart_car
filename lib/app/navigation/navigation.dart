import 'package:flutter/material.dart';

class Navigation {
  Navigation._(this.key);

  final GlobalKey<NavigatorState> key;

  static final Navigation _instance = Navigation._(GlobalKey<NavigatorState>());

  static Navigation get instance {
    return _instance;
  }

  Future<dynamic> push(String route, {Object? arguments}) {
    return _currentState.pushNamed(route, arguments: arguments);
  }

  Future<dynamic> pushReplacement(String route, {Object? arguments}) {
    return _currentState.pushReplacementNamed(route, arguments: arguments);
  }

  void popUntil() {
    return _currentState.popUntil((route) => route.isFirst);
  }

  Future<dynamic> pushAndRemoveUntil(
    String route,
    RoutePredicate predicate, {
    Object? arguments,
  }) {
    return _currentState.pushNamedAndRemoveUntil(
      route,
      predicate,
      arguments: arguments,
    );
  }

  void pop<T extends Object?>([T? result]) {
    _currentState.pop(result);
  }

  NavigatorState get _currentState {
    final currentState = key.currentState;
    if (currentState == null) {
      // Navigator not yet attached.
      throw StateError(
        'Navigation called before the Navigator was attached. '
        'Ensure Navigation.instance.key is set on MaterialApp.navigatorKey '
        'before navigating.',
      );
    }
    return currentState;
  }

  bool canPop() {
    return _currentState.canPop();
  }
}
