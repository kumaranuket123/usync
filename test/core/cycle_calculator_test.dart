import 'package:flutter_test/flutter_test.dart';
import 'package:usync/domain/cycle_calculator.dart';
import 'package:usync/domain/entities/cycle.dart';

CycleLog start(String id, DateTime d) =>
    CycleLog(id: id, userId: 'u', type: CycleLogType.periodStart, date: d);
CycleLog end(String id, DateTime d) =>
    CycleLog(id: id, userId: 'u', type: CycleLogType.periodEnd, date: d);

void main() {
  test('with no logs: defaults, no phase', () {
    final s = CycleCalculator.summarize(const []);
    expect(s.cycleLength, 28);
    expect(s.periodLength, 5);
    expect(s.lastStart, isNull);
    expect(s.isEstimate, isTrue);
    expect(CycleCalculator.phaseOn(s, DateTime(2026, 1, 1)), isNull);
  });

  test('one start: estimate, next start is 28 days later', () {
    final s = CycleCalculator.summarize([start('a', DateTime(2026, 1, 1))]);
    expect(s.isEstimate, isTrue);
    expect(s.nextStart, DateTime(2026, 1, 29));
  });

  test('averages the gaps between starts and the period length', () {
    final s = CycleCalculator.summarize([
      start('a', DateTime(2026, 1, 1)),  end('a2', DateTime(2026, 1, 4)),
      start('b', DateTime(2026, 1, 31)), end('b2', DateTime(2026, 2, 3)),
      start('c', DateTime(2026, 3, 3)),
    ]);
    expect(s.cycleLength, 31); // gaps 30 and 31 -> 30.5 -> 31
    expect(s.periodLength, 4);
    expect(s.isEstimate, isFalse);
    expect(s.lastStart, DateTime(2026, 3, 3));
  });

  test('a gap that is not a real cycle is ignored', () {
    final s = CycleCalculator.summarize([
      start('a', DateTime(2026, 1, 1)),
      start('b', DateTime(2026, 1, 8)), // 7 days: a stray log
    ]);
    expect(s.cycleLength, 28);
    expect(s.isEstimate, isTrue);
  });

  test('phases across a 28-day cycle', () {
    final s = CycleCalculator.summarize([start('a', DateTime(2026, 1, 1))]);
    CyclePhase? on(int offset) => CycleCalculator.phaseOn(s, DateTime(2026, 1, 1 + offset));
    expect(on(0), CyclePhase.menstrual);
    expect(on(4), CyclePhase.menstrual);
    expect(on(5), CyclePhase.follicular);
    expect(on(11), CyclePhase.follicular);
    expect(on(12), CyclePhase.ovulation);
    expect(on(15), CyclePhase.ovulation);
    expect(on(16), CyclePhase.luteal);
    expect(on(27), CyclePhase.luteal);
    expect(on(28), CyclePhase.menstrual); // the next cycle, predicted
  });

  test('overdue once the predicted start has passed', () {
    final s = CycleCalculator.summarize([start('a', DateTime(2026, 1, 1))]);
    expect(CycleCalculator.daysUntilNext(s, DateTime(2026, 1, 27)), 2);
    expect(CycleCalculator.isOverdue(s, DateTime(2026, 1, 29)), isFalse);
    expect(CycleCalculator.isOverdue(s, DateTime(2026, 1, 31)), isTrue);
  });

  test('logged period days use the logged end, else the average length', () {
    final logs = [
      start('a', DateTime(2026, 1, 1)), end('a2', DateTime(2026, 1, 3)),
      start('b', DateTime(2026, 1, 29)),
    ];
    final s = CycleCalculator.summarize(logs);
    final days = CycleCalculator.loggedPeriodDays(logs, s);
    expect(days.contains(DateTime(2026, 1, 3)), isTrue);
    expect(days.contains(DateTime(2026, 1, 4)), isFalse);
    expect(days.contains(DateTime(2026, 1, 29)), isTrue); // no end logged
    expect(days.contains(DateTime(2026, 1, 31)), isTrue); // 3 days: the average of the one logged period
    expect(days.contains(DateTime(2026, 2, 1)), isFalse);
  });

  test('predicted period days start at the next start', () {
    final s = CycleCalculator.summarize([start('a', DateTime(2026, 1, 1))]);
    final days = CycleCalculator.predictedPeriodDays(s);
    expect(days.length, 5);
    expect(days.contains(DateTime(2026, 1, 29)), isTrue);
  });
}
