import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/services/cycle_reminders.dart';
import 'package:usync/core/services/reminder_service.dart';
import 'package:usync/domain/cycle_snapshot.dart';
import 'package:usync/domain/entities/cycle.dart';

CycleLog start(String id, String user, DateTime d) =>
    CycleLog(id: id, userId: user, type: CycleLogType.periodStart, date: d);

void main() {
  final logs = [start('a', 'her', DateTime(2026, 1, 1)), start('x', 'him', DateTime(2026, 1, 20))];

  test('nobody tracks: empty', () {
    final s = CycleSnapshot.build(userId: 'her', trackerId: null, logs: logs, now: DateTime(2026, 1, 5));
    expect(s.role, CycleRole.none);
    expect(s.phase, isNull);
  });

  test('roles, and who may log', () {
    final her = CycleSnapshot.build(userId: 'her', trackerId: 'her', logs: logs, now: DateTime(2026, 1, 3));
    final him = CycleSnapshot.build(userId: 'him', trackerId: 'her', logs: logs, now: DateTime(2026, 1, 3));
    final himAllowed = CycleSnapshot.build(userId: 'him', trackerId: 'her', logs: logs, now: DateTime(2026, 1, 3), partnerCanLog: true);
    expect(her.role, CycleRole.tracker);
    expect(her.canLog, isTrue);
    expect(him.role, CycleRole.supporter);
    expect(him.canLog, isFalse, reason: 'until the tracker allows it');
    expect(himAllowed.canLog, isTrue);
    expect(CycleSnapshot.build(userId: 'him', trackerId: null, logs: logs, now: DateTime(2026, 1, 3), partnerCanLog: true).canLog, isFalse);
  });

  test('entries by either partner count: the partner can log for the tracker', () {
    final him = CycleSnapshot.build(userId: 'him', trackerId: 'her', logs: logs, now: DateTime(2026, 1, 21), partnerCanLog: true);
    expect(him.logs.length, 2);
    // His entry on 20 Jan is the latest start, so the cycle runs from there.
    expect(him.summary!.lastStart, DateTime(2026, 1, 20));
    expect(him.phase, CyclePhase.menstrual);
  });

  group('reminders', () {
    final herLogs = [start('a', 'her', DateTime(2026, 1, 1))];
    final now = DateTime(2026, 1, 20, 12); // 28-day cycle from Jan 1: next start Jan 29

    test('tracker: a heads-up, then "did it start?" for three days', () {
      final s = CycleSnapshot.build(userId: 'her', trackerId: 'her', logs: herLogs, now: now);
      final plan = CycleReminders.plan(s, now);
      expect(plan.map((r) => r.when), [
        DateTime(2026, 1, 27, 9),
        DateTime(2026, 1, 30, 9),
        DateTime(2026, 1, 31, 9),
        DateTime(2026, 2, 1, 9),
      ]);
      expect(plan.first.id, ReminderService.cycleIdBase);
    });

    test('supporter: gentle week, heads-up; the day-2 nudge only if still ahead', () {
      final s = CycleSnapshot.build(userId: 'him', trackerId: 'her', logs: herLogs, now: now);
      final plan = CycleReminders.plan(s, now);
      expect(plan.map((r) => r.when), [DateTime(2026, 1, 26, 9), DateTime(2026, 1, 27, 9)]);

      final early = DateTime(2026, 1, 1, 12);
      final s2 = CycleSnapshot.build(userId: 'him', trackerId: 'her', logs: herLogs, now: early);
      expect(CycleReminders.plan(s2, early).first.when, DateTime(2026, 1, 2, 9));
    });

    test('nothing to plan without a tracker or logs', () {
      final none = CycleSnapshot.build(userId: 'her', trackerId: null, logs: herLogs, now: now);
      expect(CycleReminders.plan(none, now), isEmpty);
      final blank = CycleSnapshot.build(userId: 'her', trackerId: 'her', logs: const [], now: now);
      expect(CycleReminders.plan(blank, now), isEmpty);
    });
  });
}
