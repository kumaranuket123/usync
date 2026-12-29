import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:usync/domain/cycle_snapshot.dart';
import 'package:usync/domain/entities/couple.dart';
import 'package:usync/domain/entities/cycle.dart';
import 'package:usync/domain/repositories/i_couple_repository.dart';
import 'package:usync/domain/repositories/i_cycle_repository.dart';
import 'package:usync/presentation/features/cycle/bloc/cycle_bloc.dart';

class _FakeCycle implements ICycleRepository {
  final logsController = StreamController<List<CycleLog>>.broadcast();
  final added = <({CycleLogType type, DateTime date, List<String> symptoms, String? trackerId})>[];
  final deleted = <String>[];
  bool online = true;

  @override
  Future<bool> addLog(String coupleId, String userId, CycleLogType type, DateTime date,
      {String? trackerId, int? flow, List<String> symptoms = const [], String? note}) async {
    added.add((type: type, date: date, symptoms: symptoms, trackerId: trackerId));
    return online;
  }

  @override
  Future<void> deleteLog(String logId) async => deleted.add(logId);

  @override
  Stream<List<CycleLog>> watchLogs(String coupleId) => logsController.stream;
}

class _FakeCouples implements ICoupleRepository {
  String? tracker;
  bool partnerCanLog = false;
  final controller = StreamController<Couple>.broadcast();
  final trackerCalls = <String?>[];
  final partnerLoggingCalls = <bool>[];

  Couple _couple() => Couple(
        id: 'c', userAId: 'me', userBId: 'you', pairedAt: DateTime(2026),
        cycleTrackerId: tracker, cyclePartnerCanLog: partnerCanLog,
      );

  @override
  Future<void> setCyclePartnerLogging(String coupleId, bool on) async {
    partnerLoggingCalls.add(on);
    partnerCanLog = on;
    controller.add(_couple());
  }

  @override
  Future<Couple> getCouple(String coupleId) async => _couple();

  @override
  Stream<Couple> watchCouple(String coupleId) => controller.stream;

  @override
  Future<void> setCycleTracker(String coupleId, String? userId) async {
    trackerCalls.add(userId);
    tracker = userId;
    controller.add(_couple());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CycleLog start(String id, String user, DateTime d) => CycleLog(id: id, userId: user, type: CycleLogType.periodStart, date: d);

void main() {
  late _FakeCycle cycle;
  late _FakeCouples couples;
  late CycleBloc bloc;
  final now = DateTime(2026, 3, 10, 12);

  setUp(() {
    cycle = _FakeCycle();
    couples = _FakeCouples();
    bloc = CycleBloc(cycleRepository: cycle, coupleRepository: couples, now: () => now);
  });

  tearDown(() async {
    await bloc.close();
    await cycle.logsController.close();
    await couples.controller.close();
  });

  Future<CycleReady> open({String? tracker, bool partnerCanLog = false, List<CycleLog> logs = const []}) async {
    couples.tracker = tracker;
    couples.partnerCanLog = partnerCanLog;
    bloc.add(const CycleOpened(coupleId: 'c', userId: 'me'));
    // The first couple read comes from getCouple; logs come from the stream.
    await Future<void>.delayed(Duration.zero);
    cycle.logsController.add(logs);
    return await bloc.stream.firstWhere((s) => s is CycleReady) as CycleReady;
  }

  test('nobody tracks: setup, and "I\'ll track" makes the user the tracker', () async {
    final ready = await open();
    expect(ready.snapshot.role, CycleRole.none);

    bloc.add(const CycleTrackingSet(on: true));
    final next = await bloc.stream.firstWhere((s) => s is CycleReady && s.snapshot.role == CycleRole.tracker);
    expect((next as CycleReady).snapshot.role, CycleRole.tracker);
    expect(couples.trackerCalls, ['me']);
  });

  test('the partner tracks and has not allowed logging: this user is the supporter and cannot log', () async {
    final ready = await open(tracker: 'you', logs: [start('a', 'you', DateTime(2026, 3, 8))]);
    expect(ready.snapshot.role, CycleRole.supporter);
    expect(ready.snapshot.phase, CyclePhase.menstrual);

    bloc.add(CycleLogAdded(CycleLogType.periodStart, DateTime(2026, 3, 9)));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(cycle.added, isEmpty);
  });

  test('the tracker logs a start for today; a future day and a duplicate are refused', () async {
    await open(tracker: 'me', logs: [start('a', 'me', DateTime(2026, 2, 8))]);

    bloc.add(CycleLogAdded(CycleLogType.periodStart, DateTime(2026, 3, 11)));
    var s = await bloc.stream.firstWhere((s) => s is CycleReady && s.notice != null) as CycleReady;
    expect(s.notice, contains('today or an earlier'));
    bloc.add(const CycleNoticeShown());

    bloc.add(CycleLogAdded(CycleLogType.periodStart, DateTime(2026, 2, 8)));
    s = await bloc.stream.firstWhere((s) => s is CycleReady && s.notice != null) as CycleReady;
    expect(s.notice, contains('already logged'));
    bloc.add(const CycleNoticeShown());

    bloc.add(CycleLogAdded(CycleLogType.periodStart, DateTime(2026, 3, 10, 18)));
    await bloc.stream.firstWhere((s) => s is CycleReady && !s.busy && cycle.added.isNotEmpty);
    expect(cycle.added.single.type, CycleLogType.periodStart);
    expect(cycle.added.single.date, DateTime(2026, 3, 10), reason: 'a calendar day, no time of day');
  });

  test('offline: told it will be saved, not an error', () async {
    cycle.online = false;
    await open(tracker: 'me');
    bloc.add(CycleLogAdded(CycleLogType.periodStart, DateTime(2026, 3, 10)));
    final s = await bloc.stream.firstWhere((s) => s is CycleReady && s.notice != null) as CycleReady;
    expect(s.notice, contains('offline'));
  });

  test('only the tracker can remove an entry', () async {
    await open(tracker: 'you', logs: [start('a', 'you', DateTime(2026, 3, 1))]);
    bloc.add(const CycleLogDeleted('a'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(cycle.deleted, isEmpty);
  });

  test('the partner allowed it: the supporter logs for them, and the tracker\'s id goes with the entry', () async {
    final ready = await open(tracker: 'you', partnerCanLog: true, logs: [start('a', 'you', DateTime(2026, 2, 8))]);
    expect(ready.snapshot.canLog, isTrue);

    bloc.add(CycleLogAdded(CycleLogType.periodStart, DateTime(2026, 3, 9)));
    await bloc.stream.firstWhere((s) => s is CycleReady && !s.busy && cycle.added.isNotEmpty);
    expect(cycle.added.single.trackerId, 'you');
  });

  test('the supporter removes only their own entries; the tracker removes any', () async {
    final logs = [start('theirs', 'you', DateTime(2026, 3, 1)), start('mine', 'me', DateTime(2026, 3, 5))];
    await open(tracker: 'you', partnerCanLog: true, logs: logs);
    bloc.add(const CycleLogDeleted('theirs'));
    bloc.add(const CycleLogDeleted('mine'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(cycle.deleted, ['mine']);

    cycle.deleted.clear();
    final asTracker = CycleBloc(cycleRepository: cycle, coupleRepository: couples, now: () => now);
    addTearDown(asTracker.close);
    couples.tracker = 'me';
    asTracker.add(const CycleOpened(coupleId: 'c', userId: 'me'));
    await Future<void>.delayed(Duration.zero);
    cycle.logsController.add(logs);
    await asTracker.stream.firstWhere((s) => s is CycleReady && s.snapshot.role == CycleRole.tracker);
    asTracker.add(const CycleLogDeleted('theirs'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(cycle.deleted, ['theirs']);
  });

  test('only the tracker can switch partner logging', () async {
    await open(tracker: 'you');
    bloc.add(const CyclePartnerLoggingSet(on: true));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(couples.partnerLoggingCalls, isEmpty);

    final asTracker = CycleBloc(cycleRepository: cycle, coupleRepository: couples, now: () => now);
    addTearDown(asTracker.close);
    couples.tracker = 'me';
    asTracker.add(const CycleOpened(coupleId: 'c', userId: 'me'));
    await Future<void>.delayed(Duration.zero);
    cycle.logsController.add(const []);
    await asTracker.stream.firstWhere((s) => s is CycleReady && s.snapshot.role == CycleRole.tracker);
    asTracker.add(const CyclePartnerLoggingSet(on: true));
    final s = await asTracker.stream.firstWhere((s) => s is CycleReady && s.snapshot.partnerCanLog) as CycleReady;
    expect(couples.partnerLoggingCalls, [true]);
    expect(s.snapshot.canLog, isTrue);
  });
}
