import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/crypto/content_cipher.dart';
import 'package:usync/data/repositories/cycle_repository.dart';
import 'package:usync/domain/entities/cycle.dart';
import 'package:usync/domain/entities/notification_item.dart';

import '../support/test_cipher.dart';
import 'repository_harness.dart';

void main() {
  late FakeBackend backend;
  late LocalStorage local;
  late RecordingNotifications notifications;
  late CycleRepository repo;
  late ContentCipher cipher;

  setUp(() async {
    backend = FakeBackend();
    local = LocalStorage();
    await local.setUp();
    notifications = RecordingNotifications();
    cipher = await readyCipher();
    repo = CycleRepository(
      client: backend.client,
      notifications: notifications,
      outbox: local.outbox,
      sessionCache: local.sessionCache,
      cipher: cipher,
    );
  });

  tearDown(() async {
    await local.tearDown();
    await backend.dispose();
  });

  test('a period start is sent only as ciphertext, and tells the partner with a fixed sentence', () async {
    backend.respond((_) => FakeBackend.ok([]));

    final sent = await repo.addLog('c1', 'u1', CycleLogType.periodStart, DateTime(2026, 3, 4), flow: 2);

    expect(sent, isTrue);
    final insert = backend.requests.single;
    expect(insert.method, 'POST');
    expect(insert.path, endsWith('/cycle_logs'));
    final row = insert.json as Map;
    expect(row.keys.toSet(), {'id', 'couple_id', 'user_id', 'logged_at', 'enc'});
    expect(row['enc'], startsWith('u1:'));
    expect(bodyText(insert.json), isNot(contains('periodStart')));
    expect(bodyText(insert.json), isNot(contains('2026-03-04')), reason: 'the date is health data too');

    final opened = await cipher.openJson(row['enc'] as String, coupleId: 'c1', table: 'cycle_logs', rowId: row['id'] as String);
    expect(opened['type'], 'periodStart');
    expect(opened['date'], '2026-03-04');
    expect(opened['flow'], 2);

    final note = notifications.sent.single;
    expect(note.type, NotifType.cycle);
    expect(note.body, 'Alex shared an update 🌸', reason: 'the push says nothing about what it is');
    expect(note.detail, contains('period started'));
  });

  test('symptoms are sealed and do not notify the partner', () async {
    backend.respond((_) => FakeBackend.ok([]));

    await repo.addLog('c1', 'u1', CycleLogType.symptom, DateTime(2026, 3, 4), symptoms: ['Cramps']);

    final request = backend.requests.single;
    expect(bodyText(request.json), isNot(contains('Cramps')));
    expect(notifications.sent, isEmpty);
  });

  test('a ciphertext made for one entry does not open as another', () async {
    backend.respond((_) => FakeBackend.ok([]));
    await repo.addLog('c1', 'u1', CycleLogType.periodStart, DateTime(2026, 3, 4));
    final row = backend.requests.single.json as Map;
    await expectLater(
      cipher.openJson(row['enc'] as String, coupleId: 'c1', table: 'cycle_logs', rowId: 'another-entry'),
      throwsA(anything),
    );
  });

  test('without the couple key nothing is sent or queued', () async {
    repo = CycleRepository(
      client: backend.client,
      notifications: notifications,
      outbox: local.outbox,
      sessionCache: local.sessionCache,
      cipher: notReadyCipher(),
    );
    backend.respond((_) => FakeBackend.ok([]));

    await expectLater(repo.addLog('c1', 'u1', CycleLogType.periodStart, DateTime(2026, 3, 4)), throwsA(isA<EncryptionNotReady>()));

    expect(backend.requests, isEmpty);
    expect(local.outbox.pending, 0);
    expect(notifications.sent, isEmpty);
  });

  test('an entry that already reached the server counts as delivered and does not notify twice', () async {
    backend.respond((_) => FakeBackend.error('23505', 'duplicate key value'));

    final sent = await repo.addLog('c1', 'u1', CycleLogType.periodStart, DateTime(2026, 3, 4));

    expect(sent, isTrue);
    expect(notifications.sent, isEmpty);
  });

  test('deleting an entry removes that row only', () async {
    backend.respond((_) => FakeBackend.ok([]));

    await repo.deleteLog('log-1');

    final request = backend.requests.single;
    expect(request.method, 'DELETE');
    expect(request.query['id'], 'eq.log-1');
  });

  group('logging for the tracker', () {
    test('a partner\'s period start tells the tracker, with a sealed detail', () async {
      backend.respond((_) => FakeBackend.ok([]));

      await repo.addLog('c1', 'u2', CycleLogType.periodStart, DateTime(2026, 3, 4), trackerId: 'u1');

      final row = backend.requests.single.json as Map;
      expect(row['user_id'], 'u2', reason: 'the author is the person who wrote it');
      final note = notifications.sent.single;
      expect(note.type, NotifType.cycle);
      expect(note.fromUserId, 'u2');
      expect(note.body, 'Alex shared an update 🌸');
      expect(note.detail, 'Alex logged a period start for you 💗');
    });

    test('a partner\'s period end tells the tracker too', () async {
      backend.respond((_) => FakeBackend.ok([]));

      await repo.addLog('c1', 'u2', CycleLogType.periodEnd, DateTime(2026, 3, 8), trackerId: 'u1');

      expect(notifications.sent.single.detail, 'Alex logged a period end for you 💗');
    });

    test('a partner\'s symptom notifies nobody', () async {
      backend.respond((_) => FakeBackend.ok([]));

      await repo.addLog('c1', 'u2', CycleLogType.symptom, DateTime(2026, 3, 4), trackerId: 'u1', symptoms: ['Low mood']);

      expect(notifications.sent, isEmpty);
    });

    test('the tracker\'s own end still notifies nobody, and their start still tells the partner', () async {
      backend.respond((_) => FakeBackend.ok([]));

      await repo.addLog('c1', 'u1', CycleLogType.periodEnd, DateTime(2026, 3, 8), trackerId: 'u1');
      expect(notifications.sent, isEmpty);

      await repo.addLog('c1', 'u1', CycleLogType.periodStart, DateTime(2026, 3, 4), trackerId: 'u1');
      expect(notifications.sent.single.detail, contains('period started'));
    });
  });
}
