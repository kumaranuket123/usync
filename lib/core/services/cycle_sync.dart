import 'dart:async';

import '../../domain/cycle_snapshot.dart';
import '../../domain/repositories/i_auth_repository.dart';
import '../../domain/repositories/i_couple_repository.dart';
import '../../domain/repositories/i_cycle_repository.dart';
import '../../domain/watch_cycle_snapshot.dart';
import 'cycle_reminders.dart';
import 'reminder_service.dart';

/// Keeps the cycle picture current while the app is open: it follows the live snapshot, schedules this
/// phone's cycle reminders from it, and tells listeners (the theme tint) the phase. Everything is worked
/// out here on the phone from the opened logs, the server never sees a phase.
class CycleSync {
  CycleSync({
    required this.auth,
    required this.couples,
    required this.cycle,
    required this.reminders,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final IAuthRepository   auth;
  final ICoupleRepository couples;
  final ICycleRepository  cycle;
  final ReminderService   reminders;
  final DateTime Function() _now;

  final _out = StreamController<CycleSnapshot>.broadcast();
  StreamSubscription<CycleSnapshot>? _sub;
  CycleSnapshot _latest = CycleSnapshot.empty;
  /// Bumped by every start/stop, so a start that was overtaken (or a sign-out in between) does nothing.
  int _generation = 0;

  Stream<CycleSnapshot> get snapshots => _out.stream;
  CycleSnapshot get latest => _latest;

  /// (Re)starts following the signed-in user's couple. Safe to call again, for example when the app
  /// comes back to the foreground: it also moves the phase on when a new day has started.
  Future<void> start() async {
    final gen = ++_generation;
    final old = _sub;
    _sub = null;
    await old?.cancel();
    try {
      final user = await auth.getCurrentUser();
      if (gen != _generation) return; // overtaken by a newer start, or by a sign-out
      final coupleId = user?.coupleId;
      if (user == null || coupleId == null) return await _publish(CycleSnapshot.empty, gen);
      _sub = watchCycleSnapshot(
        couples:  couples,
        cycle:    cycle,
        coupleId: coupleId,
        userId:   user.id,
        now:      _now,
      ).listen((s) => _publish(s, gen), onError: (Object _) {});
    } catch (_) {
      // Best effort: what is already scheduled stays as it is.
    }
  }

  /// Sign-out: stop following, and forget the phase.
  Future<void> stop() async {
    _generation++;
    final old = _sub;
    _sub = null;
    await old?.cancel();
    _latest = CycleSnapshot.empty;
    if (!_out.isClosed) _out.add(_latest);
  }

  Future<void> _publish(CycleSnapshot s, int gen) async {
    if (gen != _generation) return;
    _latest = s;
    if (!_out.isClosed) _out.add(s);
    try {
      await reminders.scheduleCycle(CycleReminders.plan(s, _now()));
      // (a sign-out during the scheduling is handled by the cancelAll that sign-out runs afterwards)
    } catch (_) {
      // Best effort.
    }
  }
}
