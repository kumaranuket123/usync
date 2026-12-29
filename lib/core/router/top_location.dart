import 'package:go_router/go_router.dart';

/// The path of the screen on top, or '' before the router has one.
///
/// `currentConfiguration.uri` is not that: after a `push` (how the chat is always opened) it still names the
/// page underneath.
String topLocation(GoRouter router) => router.routerDelegate.currentConfiguration.lastOrNull?.matchedLocation ?? '';
