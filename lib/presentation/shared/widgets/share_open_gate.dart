import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/route_names.dart';
import '../../../core/router/top_location.dart';
import '../../../core/services/share_intake_service.dart';

/// Opens the chat when another app shares something to Usync (the chat then stages it above the message
/// box). It lives in the main screens, which exist only once the person is signed in, so a share that arrives
/// while the app is still starting or signing in simply waits. It shows nothing.
class ShareOpenGate extends StatefulWidget {
  const ShareOpenGate({super.key, required this.child});
  final Widget child;

  @override
  State<ShareOpenGate> createState() => _ShareOpenGateState();
}

class _ShareOpenGateState extends State<ShareOpenGate> {
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    if (!GetIt.I.isRegistered<ShareIntakeService>()) return;
    final intake = GetIt.I<ShareIntakeService>();
    _sub = intake.arrived.listen((_) => _open(intake));
    WidgetsBinding.instance.addPostFrameCallback((_) => _open(intake)); // shared before these screens existed
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _open(ShareIntakeService intake) {
    if (!mounted || !intake.hasPending) return;
    final router = GoRouter.of(context);
    // Already in the chat: it takes what arrived by itself.
    if (topLocation(router) == RouteNames.chat) return;
    router.push(RouteNames.chat);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
