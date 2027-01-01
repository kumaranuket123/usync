import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:usync/core/constants/route_names.dart';
import 'package:usync/domain/entities/user.dart';
import 'package:usync/domain/repositories/i_auth_repository.dart';
import 'package:usync/presentation/features/auth/bloc/auth_bloc.dart';
import 'package:usync/presentation/features/auth/screens/login_screen.dart';

class _MockAuth extends Mock implements IAuthRepository {}

void main() {
  late _MockAuth auth;
  final button = find.text('Continue with Google');

  AppUser user({String? coupleId}) => AppUser(
        id: 'u1',
        username: 'Sam',
        email: 'sam@example.com',
        avatarEmoji: '💜',
        createdAt: DateTime(2026),
        coupleId: coupleId,
      );

  setUp(() {
    auth = _MockAuth();
    when(() => auth.signedOut).thenAnswer((_) => const Stream.empty());
  });

  Future<void> pumpLogin(WidgetTester tester) async {
    final bloc = AuthBloc(authRepository: auth);
    addTearDown(bloc.close);
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
        GoRoute(path: RouteNames.home, builder: (_, __) => const Text('home page')),
        GoRoute(path: RouteNames.pairInvite, builder: (_, __) => const Text('pair page')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(BlocProvider.value(value: bloc, child: MaterialApp.router(routerConfig: router)));
    await tester.pump(const Duration(milliseconds: 300));
  }

  // The screen animates forever, so pumpAndSettle would time out.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  // Unmount so the screen's animation timers finish before the test ends.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('shows a spinner and ignores taps while signing in', (tester) async {
    final pending = Completer<AppUser>();
    when(() => auth.signInWithGoogle()).thenAnswer((_) => pending.future);
    await pumpLogin(tester);

    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    expect(button, findsNothing);
    final spinner = find.byType(CircularProgressIndicator);
    expect(spinner, findsOneWidget);
    await tester.tap(spinner);
    await tester.pump();
    verify(() => auth.signInWithGoogle()).called(1);
    await unmount(tester);
    // Finish the sign-in, or closing the bloc waits for it forever.
    pending.complete(user());
    await tester.pump();
  });

  for (final (coupleId, page) in [(null, 'pair page'), ('c1', 'home page')]) {
    testWidgets('success opens the $page', (tester) async {
      when(() => auth.signInWithGoogle()).thenAnswer((_) async => user(coupleId: coupleId));
      await pumpLogin(tester);

      await tester.tap(button);
      await settle(tester);

      expect(find.text(page), findsOneWidget);
      await unmount(tester);
    });
  }

  testWidgets('failure shows a message and the button works again', (tester) async {
    when(() => auth.signInWithGoogle()).thenAnswer((_) async => throw Exception('boom'));
    await pumpLogin(tester);

    await tester.tap(button);
    await settle(tester);

    expect(find.byType(SnackBar), findsOneWidget);
    expect(button, findsOneWidget);
    await tester.tap(button);
    await settle(tester);
    verify(() => auth.signInWithGoogle()).called(2);
    await unmount(tester);
  });
}
