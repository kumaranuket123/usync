import 'entities/cycle.dart';

/// Pure cycle maths: logs in, summary and phase out. No I/O, so it is unit-tested.
class CycleCalculator {
  const CycleCalculator._();

  static const defaultCycleLength  = 28;
  static const defaultPeriodLength = 5;
  /// Cycle gaps outside this range are ignored (a missed log, not a real cycle).
  static const minCycleLength = 18;
  static const maxCycleLength = 50;
  /// A period start is always followed by an end within this many days.
  static const maxPeriodLength = 10;

  static DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The summary for [logs], any order. Averages the last six cycles.
  static CycleSummary summarize(List<CycleLog> logs) {
    final starts = {
      for (final l in logs)
        if (l.type == CycleLogType.periodStart) day(l.date),
    }.toList()
      ..sort();

    final gaps = <int>[];
    for (var i = 1; i < starts.length; i++) {
      final g = starts[i].difference(starts[i - 1]).inDays;
      if (g >= minCycleLength && g <= maxCycleLength) gaps.add(g);
    }
    final recent = gaps.length > 6 ? gaps.sublist(gaps.length - 6) : gaps;
    final cycle = recent.isEmpty ? defaultCycleLength : (recent.reduce((a, b) => a + b) / recent.length).round();

    final lengths = <int>[];
    for (final start in starts) {
      final ends = [
        for (final l in logs)
          if (l.type == CycleLogType.periodEnd && !day(l.date).isBefore(start) &&
              day(l.date).difference(start).inDays < maxPeriodLength)
            day(l.date),
      ]..sort();
      if (ends.isNotEmpty) lengths.add(ends.first.difference(start).inDays + 1);
    }
    final recentLen = lengths.length > 6 ? lengths.sublist(lengths.length - 6) : lengths;
    final period = recentLen.isEmpty
        ? defaultPeriodLength
        : (recentLen.reduce((a, b) => a + b) / recentLen.length).round();

    final last = starts.isEmpty ? null : starts.last;
    return CycleSummary(
      cycleLength:  cycle,
      periodLength: period,
      lastStart:    last,
      nextStart:    last?.add(Duration(days: cycle)),
      isEstimate:   gaps.isEmpty,
    );
  }

  /// The phase on [date], or null before anything has been logged.
  static CyclePhase? phaseOn(CycleSummary s, DateTime date) {
    final last = s.lastStart;
    if (last == null) return null;
    final d = day(date);
    if (d.isBefore(last)) return null;
    final dayOfCycle = d.difference(last).inDays % s.cycleLength; // 0-based
    if (dayOfCycle < s.periodLength) return CyclePhase.menstrual;
    final ovulationDay = s.cycleLength - 14; // ovulation is about 14 days before the next period
    if (dayOfCycle < ovulationDay - 2) return CyclePhase.follicular;
    if (dayOfCycle <= ovulationDay + 1) return CyclePhase.ovulation;
    return CyclePhase.luteal;
  }

  /// Days until the next predicted start (negative when it is late), or null with no data.
  static int? daysUntilNext(CycleSummary s, DateTime today) {
    final next = s.nextStart;
    if (next == null) return null;
    // Roll forward over whole cycles only when more than one cycle has passed.
    return next.difference(day(today)).inDays;
  }

  /// True when the predicted start has passed and nothing was logged since.
  static bool isOverdue(CycleSummary s, DateTime today) => (daysUntilNext(s, today) ?? 0) < 0;

  /// The calendar days the logs say she was on her period: from each start to its logged end, or for the
  /// average period length when no end was logged.
  static Set<DateTime> loggedPeriodDays(List<CycleLog> logs, CycleSummary summary) {
    final starts = {
      for (final l in logs)
        if (l.type == CycleLogType.periodStart) day(l.date),
    };
    final ends = [
      for (final l in logs)
        if (l.type == CycleLogType.periodEnd) day(l.date),
    ]..sort();
    final days = <DateTime>{};
    for (final start in starts) {
      DateTime? end;
      for (final e in ends) {
        if (!e.isBefore(start) && e.difference(start).inDays < maxPeriodLength) {
          end = e;
          break;
        }
      }
      final last = end ?? start.add(Duration(days: summary.periodLength - 1));
      for (var d = start; !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1)) {
        days.add(d);
      }
    }
    return days;
  }

  /// The days the next period is expected on (empty with no data).
  static Set<DateTime> predictedPeriodDays(CycleSummary s) {
    final next = s.nextStart;
    if (next == null) return const {};
    return {
      for (var i = 0; i < s.periodLength; i++) DateTime(next.year, next.month, next.day + i),
    };
  }
}
