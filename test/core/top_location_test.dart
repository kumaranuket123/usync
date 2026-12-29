import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:usync/core/constants/route_names.dart';
import 'package:usync/core/router/top_location.dart';
import 'package:usync/core/services/push_banner_policy.dart';

void main() {
  testWidgets('a chat pushed over Home counts as the chat being open', (tester) async {
    // Laid out like the app: Home inside the shell, the chat pushed above it on the root navigator.
    final rootKey = GlobalKey<NavigatorState>();
    final router = GoRouter(
      navigatorKey: rootKey,
      initialLocation: RouteNames.home,
      routes: [
        ShellRoute(
          builder: (_, __, child) => child,
          routes: [GoRoute(path: RouteNames.home, builder: (_, __) => const Text('home'))],
        ),
        GoRoute(path: RouteNames.chat, parentNavigatorKey: rootKey, builder: (_, __) => const Text('chat')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(topLocation(router), RouteNames.home);

    router.push(RouteNames.chat);
    await tester.pumpAndSettle();
    expect(topLocation(router), RouteNames.chat);
    expect(pushShowsBanner(type: 'chat', currentPath: topLocation(router)), isFalse);

    router.pop();
    await tester.pumpAndSettle();
    expect(topLocation(router), RouteNames.home);
    expect(pushShowsBanner(type: 'chat', currentPath: topLocation(router)), isTrue);
  });
}
