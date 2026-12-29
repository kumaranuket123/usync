import 'package:rxdart/rxdart.dart';

import 'cycle_snapshot.dart';
import 'repositories/i_couple_repository.dart';
import 'repositories/i_cycle_repository.dart';

/// The live [CycleSnapshot] for [userId] in [coupleId]: it updates when the partner changes who tracks
/// and when a log arrives. Shared by the Cycle screen and the background sync, so both always agree.
Stream<CycleSnapshot> watchCycleSnapshot({
  required ICoupleRepository couples,
  required ICycleRepository cycle,
  required String coupleId,
  required String userId,
  DateTime Function()? now,
}) {
  final clock = now ?? DateTime.now;

  /// Who tracks, and whether they let their partner log for them.
  Stream<({String? trackerId, bool partnerCanLog})> setup() async* {
    // The saved copy first, so there is something to show at once (and offline).
    try {
      final c = await couples.getCouple(coupleId);
      yield (trackerId: c.cycleTrackerId, partnerCanLog: c.cyclePartnerCanLog);
    } catch (_) {}
    yield* couples
        .watchCouple(coupleId)
        .map((c) => (trackerId: c.cycleTrackerId, partnerCanLog: c.cyclePartnerCanLog));
  }

  return Rx.combineLatest2<({String? trackerId, bool partnerCanLog}), List<dynamic>, CycleSnapshot>(
    setup().distinct(),
    cycle.watchLogs(coupleId),
    (setup, logs) => CycleSnapshot.build(
      userId:        userId,
      trackerId:     setup.trackerId,
      partnerCanLog: setup.partnerCanLog,
      logs:          logs.cast(),
      now:           clock(),
    ),
  );
}
