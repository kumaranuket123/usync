/// What a cycle log entry records.
enum CycleLogType {
  periodStart,
  periodEnd,
  symptom,
  note;

  static CycleLogType fromString(String s) =>
      CycleLogType.values.firstWhere((t) => t.name == s, orElse: () => CycleLogType.note);
}

/// One entry the tracker logged. [date] is a calendar day (no time of day).
class CycleLog {
  const CycleLog({
    required this.id,
    required this.userId,
    required this.type,
    required this.date,
    this.flow,
    this.symptoms = const [],
    this.note,
  });

  final String       id;
  final String       userId;
  final CycleLogType type;
  final DateTime     date;
  /// 1 (light) to 3 (heavy), only for period days.
  final int?         flow;
  final List<String> symptoms;
  final String?      note;
}

enum CyclePhase {
  menstrual('Period', '🩸'),
  follicular('Fresh start', '🌱'),
  ovulation('Peak energy', '✨'),
  luteal('Winding down', '🌙');

  const CyclePhase(this.label, this.emoji);
  final String label;
  final String emoji;
}

/// What the logs add up to. Plain numbers, so it is easy to test.
class CycleSummary {
  const CycleSummary({
    required this.cycleLength,
    required this.periodLength,
    required this.lastStart,
    required this.nextStart,
    required this.isEstimate,
  });

  final int      cycleLength;
  final int      periodLength;
  final DateTime? lastStart;
  final DateTime? nextStart;
  /// True until there are at least two logged cycles (defaults are used).
  final bool     isEstimate;
}
