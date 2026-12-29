import 'cycle_calculator.dart';
import 'entities/cycle.dart';

/// What this phone's user is in the cycle feature.
enum CycleRole {
  /// Nobody tracks yet.
  none,
  /// This user logs their own cycle.
  tracker,
  /// The partner logs; this user sees the phase and supportive nudges.
  supporter,
}

/// Everything the screens, the theme tint and the reminders need, worked out once from the couple's
/// tracker setting and the opened logs. Pure, so it is unit-tested.
class CycleSnapshot {
  const CycleSnapshot._({
    required this.role,
    required this.trackerId,
    required this.logs,
    required this.summary,
    required this.phase,
    required this.daysUntilNext,
    required this.partnerCanLog,
  });

  static const empty = CycleSnapshot._(
    role: CycleRole.none, trackerId: null, logs: [], summary: null, phase: null, daysUntilNext: null,
    partnerCanLog: false,
  );

  final CycleRole     role;
  final String?       trackerId;
  /// Every entry of the couple's cycle, newest first. Each carries its author, so the screen can say who
  /// added it. They are all the tracker's cycle however they were written: the server only accepts an
  /// entry from the tracker, or from their partner while the tracker allows it.
  final List<CycleLog> logs;
  final CycleSummary? summary;
  /// Today's phase; null until the first period start is logged.
  final CyclePhase?   phase;
  /// Days to the predicted next start (negative when late).
  final int?          daysUntilNext;

  /// The tracker allows their partner to add entries (see [canLog]).
  final bool          partnerCanLog;

  /// Whether this user may add and remove entries: the tracker always, the partner only when allowed.
  bool get canLog => role == CycleRole.tracker || (role == CycleRole.supporter && partnerCanLog);

  bool get hasData => summary?.lastStart != null;
  bool get isOverdue => (daysUntilNext ?? 0) < 0;

  /// [logs] may be in any order. The server clears the entries whenever the tracker changes, so all that
  /// remain belong to the current arrangement.
  factory CycleSnapshot.build({
    required String userId,
    required String? trackerId,
    required List<CycleLog> logs,
    required DateTime now,
    bool partnerCanLog = false,
  }) {
    if (trackerId == null) return empty;
    final role = trackerId == userId ? CycleRole.tracker : CycleRole.supporter;
    final mine = [...logs]..sort((a, b) => b.date.compareTo(a.date));
    final summary = CycleCalculator.summarize(mine);
    return CycleSnapshot._(
      role:          role,
      trackerId:     trackerId,
      logs:          mine,
      summary:       summary,
      phase:         CycleCalculator.phaseOn(summary, now),
      daysUntilNext: CycleCalculator.daysUntilNext(summary, now),
      partnerCanLog: partnerCanLog,
    );
  }
}
