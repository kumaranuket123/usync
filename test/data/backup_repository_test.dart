import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usync/data/datasources/local/chat_local_source.dart';
import 'package:usync/data/datasources/local/prefs_source.dart';
import 'package:usync/data/datasources/remote/drive_backup_source.dart';
import 'package:usync/data/repositories/backup_repository.dart';
import 'package:usync/domain/repositories/i_backup_repository.dart';

import '../support/test_cipher.dart';

class _Drive implements BackupStore {
  final files = <String, ({String name, Uint8List bytes, Map<String, String> props})>{};
  var uploads = <String>[];
  /// Runs during the next listing (something happening while Drive is slow).
  Future<void> Function()? onList;
  /// Names whose download fails.
  final broken = <String>{};
  var _next = 0;

  @override
  Future<bool> authorize({required bool interactive}) async => true;
  @override
  Future<List<BackupFile>> list() async {
    final hook = onList;
    onList = null;
    await hook?.call();
    return [
        for (final e in files.entries)
          BackupFile(id: e.key, name: e.value.name, size: e.value.bytes.length, modifiedAt: DateTime.utc(2026), properties: e.value.props),
      ];
  }
  @override
  Future<void> upload(String name, Uint8List bytes, {String? id, Map<String, String> properties = const {}}) async {
    uploads.add(name);
    files[id ?? '${_next++}'] = (name: name, bytes: bytes, props: properties);
  }
  @override
  Future<Uint8List> download(String id) async {
    if (broken.any(files[id]!.name.contains)) throw const BackupException('gone');
    return files[id]!.bytes;
  }
  @override
  Future<void> delete(String id) async => files.remove(id);
}

Map<String, dynamic> _m(String id, int at, {int ttl = 0, bool pending = false, bool media = false}) =>
    {'id': id, 'cid': 'c', 'at': at, 'mine': false, 't': 'secret $id', 'ttl': ttl, 'p': pending, 'm': media};

void main() {
  late Directory dir;
  late _Drive drive;
  late PrefsSource prefs;
  var n = 0;

  Future<({ChatLocalSource local, BackupRepository repo})> phone() async {
    final i = n++;
    final local = ChatLocalSource(
      messages: await Hive.openLazyBox<dynamic>('m$i'),
      index: await Hive.openBox<dynamic>('i$i'),
      media: await Hive.openLazyBox<dynamic>('b$i'),
    );
    await local.claim('u:c');
    final repo = BackupRepository(
      store: drive, local: local, cipher: await readyCipher(userId: 'u', coupleIds: ['c'], coupleKey: List.filled(32, 7)), prefs: prefs, onMobileData: () async => false,
    );
    return (local: local, repo: repo);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('backup');
    Hive.init(dir.path);
    SharedPreferences.setMockInitialValues({});
    prefs = PrefsSource(prefs: await SharedPreferences.getInstance());
    drive = _Drive();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('a new phone gets the messages and media back, without vanishing or unsent ones', () async {
    final old = await phone();
    await old.local.put(_m('a', 1));
    await old.local.put(_m('photo', 2, media: true), media: Uint8List.fromList([1, 2, 3]));
    await old.local.put(_m('vanish', 3, ttl: 60));
    await old.local.put(_m('unsent', 4, pending: true));
    await old.local.put({..._m('reply', 5), 'r': {'id': 'vanish', 'x': 'secret vanish'}});
    final info = await old.repo.backUp(userId: 'u', coupleId: 'c');
    expect(info.messages, 3);
    // Nothing readable leaves the phone.
    for (final f in drive.files.values) {
      expect(String.fromCharCodes(f.bytes), isNot(contains('secret')));
    }

    final fresh = await phone();
    expect((await fresh.repo.restore(userId: 'u', coupleId: 'c')).added, 3);
    expect((await fresh.local.page(limit: 10)).map((m) => m['id']), ['a', 'photo', 'reply']);
    expect((await fresh.local.get('reply'))!.containsKey('r'), isFalse);
    expect(await fresh.local.mediaBytes('photo'), [1, 2, 3]);
    expect(fresh.local.unreadCount, 0);
    expect((await fresh.repo.restore(userId: 'u', coupleId: 'c')).added, 0);
  });

  test('media is uploaded once, and removed when its message is gone', () async {
    final p = await phone();
    await p.local.put(_m('photo', 1, media: true), media: Uint8List.fromList([9]));
    await p.local.put(_m('text', 2));
    await p.repo.backUp(userId: 'u', coupleId: 'c');
    drive.uploads = [];
    await p.repo.backUp(userId: 'u', coupleId: 'c');
    expect(drive.uploads, ['chat-u.enc']);
    await p.local.delete(['photo']);
    await p.repo.backUp(userId: 'u', coupleId: 'c');
    expect(drive.files.values.map((f) => f.name), ['chat-u.enc']);
  });

  test('a phone that has not restored cannot overwrite the backup without saying so', () async {
    final old = await phone();
    await old.local.put(_m('a', 1));
    await old.repo.backUp(userId: 'u', coupleId: 'c');
    await prefs.clearBackupDone(); // a reinstall

    final fresh = await phone();
    await expectLater(fresh.repo.backUp(userId: 'u', coupleId: 'c'), throwsA(isA<BackupWouldReplace>()));
    await fresh.local.put(_m('new', 2));
    await prefs.setBackupFrequency('daily');
    drive.uploads = [];
    await fresh.repo.runIfDue(userId: 'u', coupleId: 'c');
    expect(drive.uploads, isEmpty);
    expect((await fresh.repo.backUp(userId: 'u', coupleId: 'c', replace: true)).messages, 1);
  });

  test('the automatic backup runs when due and never for an empty chat', () async {
    final p = await phone();
    await prefs.setBackupFrequency('weekly');
    await p.repo.runIfDue(userId: 'u', coupleId: 'c');
    expect(drive.files, isEmpty);
    await p.local.put(_m('a', 1));
    await p.repo.runIfDue(userId: 'u', coupleId: 'c');
    expect(drive.files, hasLength(1));
    drive.uploads = [];
    await p.repo.runIfDue(userId: 'u', coupleId: 'c');
    expect(drive.uploads, isEmpty);
  });

  Future<({ChatLocalSource local, BackupRepository repo})> backedUp(int count) async {
    final p = await phone();
    for (var i = 1; i <= count; i++) {
      await p.local.put(_m('m$i', i, media: i == 1), media: i == 1 ? Uint8List.fromList([i]) : null);
    }
    await p.repo.backUp(userId: 'u', coupleId: 'c');
    drive.uploads = [];
    return p;
  }

  Set<String> names() => {for (final f in drive.files.values) f.name};

  test('signing out or clearing the chat while a backup runs leaves the backup alone', () async {
    for (final happens in <Future<void> Function(ChatLocalSource)>[(l) => l.reset(), (l) => l.clear()]) {
      drive = _Drive();
      final p = await backedUp(3);
      final before = names();
      drive.onList = () async {
        await happens(p.local);
        await prefs.clearBackupDone();
      };
      await expectLater(p.repo.backUp(userId: 'u', coupleId: 'c'), throwsA(isA<BackupException>()));
      expect(drive.uploads, isEmpty);
      expect(names(), before);
      expect(prefs.backupOwner, isNull);
    }
  });

  test('a much smaller chat does not replace the backup without saying so', () async {
    final p = await backedUp(10);
    final before = names();
    await p.local.clear();
    await p.local.put(_m('new', 99));
    await expectLater(p.repo.backUp(userId: 'u', coupleId: 'c'), throwsA(isA<BackupWouldReplace>()));
    await prefs.setBackupFrequency('daily');
    await prefs.setBackupDone('u:c', DateTime(2020));
    await p.repo.runIfDue(userId: 'u', coupleId: 'c');
    expect(names(), before);
    expect(drive.uploads, isEmpty);
    expect(p.repo.settings.paused, isTrue);
    await p.repo.backUp(userId: 'u', coupleId: 'c', replace: true);
    expect(names(), {'chat-u.enc'});
    expect(p.repo.settings.paused, isFalse);
  });

  test('signing out during a restore writes nothing back and does not count as restored', () async {
    await backedUp(3);
    await prefs.clearBackupDone();
    final fresh = await phone();
    drive.onList = fresh.local.reset;
    await expectLater(fresh.repo.restore(userId: 'u', coupleId: 'c'), throwsA(isA<BackupException>()));
    expect(fresh.local.count, 0);
    expect(prefs.backupOwner, isNull);
  });

  test('a file that cannot be fetched does not stop the restore, and is fetched the next time', () async {
    await backedUp(3);
    final fresh = await phone();
    drive.broken.add('-m1.enc');
    final first = await fresh.repo.restore(userId: 'u', coupleId: 'c');
    expect((first.added, first.mediaFailed), (3, 1));
    drive.broken.clear();
    final second = await fresh.repo.restore(userId: 'u', coupleId: 'c');
    expect((second.added, second.mediaFailed), (0, 0));
    expect(await fresh.local.mediaBytes('m1'), [1]);
  });

  test('account deletion stops a running backup and removes the files', () async {
    final p = await backedUp(3);
    Future<void>? deleting;
    drive.onList = () async {
      deleting = p.repo.deleteSilently('u'); // not awaited here: it waits for the backup to let go
    };
    await expectLater(p.repo.backUp(userId: 'u', coupleId: 'c'), throwsA(isA<BackupException>()));
    await deleting;
    expect(drive.uploads, isEmpty);
    expect(drive.files, isEmpty);
  });

  test('two automatic runs at once back up once', () async {
    final p = await phone();
    await p.local.put(_m('a', 1));
    await prefs.setBackupFrequency('daily');
    await Future.wait([p.repo.runIfDue(userId: 'u', coupleId: 'c'), p.repo.runIfDue(userId: 'u', coupleId: 'c')]);
    expect(drive.uploads, ['chat-u.enc']);
  });
}
