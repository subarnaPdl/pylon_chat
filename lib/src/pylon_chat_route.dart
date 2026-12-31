import 'package:flutter/widgets.dart';

/// Default dim behind the chat.
const pylonChatBarrierColor = Color(0x80000000);

/// Route that fades the chat in over the current screen, dimmed with
/// [barrierColor].
class PylonChatRoute<T> extends PageRoute<T> {
  /// Creates a [PylonChatRoute].
  PylonChatRoute({
    required this.builder,
    this.barrierColor = pylonChatBarrierColor,
    super.settings,
  }) : super(fullscreenDialog: true);

  /// Builds the screen hosting the chat view.
  final WidgetBuilder builder;

  /// Dim behind the chat.
  @override
  final Color barrierColor;

  @override
  bool get opaque => false;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 200);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(opacity: animation, child: child);
}

/// [PylonChatRoute] as a [Page], for go_router and other page-based
/// navigators.
class PylonChatPage<T> extends Page<T> {
  /// Creates a [PylonChatPage].
  const PylonChatPage({
    required this.child,
    this.barrierColor = pylonChatBarrierColor,
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
  });

  /// The screen hosting the chat view.
  final Widget child;

  /// Dim behind the chat.
  final Color barrierColor;

  @override
  Route<T> createRoute(BuildContext context) {
    late final PylonChatRoute<T> route;
    return route = PylonChatRoute<T>(
      barrierColor: barrierColor,
      settings: this,
      builder: (_) => (route.settings as PylonChatPage<T>).child,
    );
  }
}
