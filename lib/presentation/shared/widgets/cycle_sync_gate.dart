import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';

import '../../../core/services/cycle_sync.dart';
import '../../../domain/cycle_snapshot.dart';
import '../../features/settings/bloc/theme_bloc.dart';

/// Keeps the cycle picture alive while the main screens are open: starts [CycleSync], hands the phase to
/// the theme (the tint) and restarts it when the app returns to the foreground. It shows nothing.
class CycleSyncGate extends StatefulWidget {
  const CycleSyncGate({super.key, required this.child});
  final Widget child;

  @override
  State<CycleSyncGate> createState() => _CycleSyncGateState();
}

class _CycleSyncGateState extends State<CycleSyncGate> with WidgetsBindingObserver {
  late final ThemeBloc _theme;
  CycleSync? _sync;
  StreamSubscription<CycleSnapshot>? _sub;
  DateTime _lastStart = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _theme = context.read<ThemeBloc>();
    if (!GetIt.I.isRegistered<CycleSync>()) return;
    WidgetsBinding.instance.addObserver(this);
    final sync = _sync = GetIt.I<CycleSync>();
    _sub = sync.snapshots.listen(_toTheme);
    _start();
  }

  void _toTheme(CycleSnapshot s) {
    if (_theme.isClosed) return;
    _theme.add(ThemeCycleChanged(phase: s.phase, isSupporter: s.role == CycleRole.supporter));
  }

  void _start() {
    _lastStart = DateTime.now();
    _sync?.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && DateTime.now().difference(_lastStart) > const Duration(minutes: 10)) _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    // Leaving the main screens (sign-out): no phase, so no tint is left behind.
    _sync?.stop();
    if (!_theme.isClosed) _theme.add(ThemeCycleChanged(phase: null, isSupporter: false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
