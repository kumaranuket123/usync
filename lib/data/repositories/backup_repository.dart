import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/crypto/content_cipher.dart';
import '../../core/crypto/crypto_service.dart';
import '../../domain/repositories/i_backup_repository.dart';
import '../datasources/local/chat_local_source.dart';
import '../datasources/local/prefs_source.dart';
import '../datasources/remote/drive_backup_source.dart';

/// Drive holds one sealed file with all the messages (`chat-<user>.enc`) and one per photo / voice note
/// (`media-<user>-<key id>-<message id>.enc`), so a later backup only uploads what is new.
class BackupRepository implements IBackupRepository {
  BackupRepository({
    required this.store,
    required this.local,
    required this.cipher,
    required this.prefs,
    required this.onMobileData,
  });

  final BackupStore            store;
  final ChatLocalSource        local;
  final ContentCipher          cipher;
  final PrefsSource            prefs;
  final Future<bool> Function() onMobileData;

  static const _table   = 'chat_backup';
  static const _version = 1;

  static String _manifestName(String userId) => 'chat-$userId.enc';
  static String _mediaPrefix(String userId) => 'media-$userId-';

  /// Bumped by account deletion: a backup asked for before it must not write any more.
  int _epoch = 0;

  /// Stops a backup or restore whose chat is no longer the one on this phone (sign-out, disconnect,
  /// another account, account deletion). Called after every wait, before anything is written.
  void _checkStill(String owner, int epoch) {
    if (local.owner != owner || epoch != _epoch) throw const BackupException('Stopped: the chat on this phone changed.');
  }

  /// One operation at a time.
  Future<void> _tail = Future.value();
  Future<T> _locked<T>(Future<T> Function() body) {
    final run = _tail.then((_) => body());
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  @override
  BackupSettings get settings => BackupSettings(
        frequency: BackupFrequency.values.asNameMap()[prefs.backupFrequency] ?? BackupFrequency.off,
        includeMedia: prefs.backupIncludeMedia,
        mobileData: prefs.backupMobileData,
        lastBackupAt: prefs.backupAt,
        paused: prefs.backupPaused,
      );

  @override
  Future<void> setFrequency(BackupFrequency frequency) async {
    // Turning automatic backup on is the moment to ask for Drive access: a later automatic run cannot.
    if (frequency != BackupFrequency.off) await _connect();
    await prefs.setBackupFrequency(frequency.name);
  }

  @override
  Future<void> setIncludeMedia(bool include) => prefs.setBackupIncludeMedia(include);

  @override
  Future<void> setMobileData(bool allowed) => prefs.setBackupMobileData(allowed);

  Future<void> _connect() async {
    if (!await store.authorize(interactive: true)) throw const BackupException('Google Drive permission was not given.');
  }

  /// Network and key errors become a sentence for the person.
  Future<T> _friendly<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on BackupException {
      rethrow;
    } on EncryptionNotReady catch (e) {
      throw BackupException(e.message);
    } on CryptoException {
      throw const BackupException('This backup cannot be opened with the keys on this phone.');
    } catch (e) {
      debugPrint('Chat backup failed: ${e.runtimeType}');
      throw const BackupException('Could not reach Google Drive. Check your connection and try again.');
    }
  }

  static BackupFile? _named(List<BackupFile> files, String name) {
    for (final f in files) {
      if (f.name == name) return f;
    }
    return null;
  }

  static BackupInfo _info(BackupFile manifest, List<BackupFile> files, String userId) => BackupInfo(
        createdAt: manifest.modifiedAt,
        messages: int.tryParse(manifest.properties['messages'] ?? '') ?? 0,
        bytes: manifest.size + files.where((f) => f.name.startsWith(_mediaPrefix(userId))).fold(0, (sum, f) => sum + f.size),
        includesMedia: manifest.properties['media'] == 'true',
      );

  @override
  Future<BackupInfo?> find({required String userId}) => _locked(() => _friendly(() async {
        await _connect();
        final files = await store.list();
        final manifest = _named(files, _manifestName(userId));
        return manifest == null ? null : _info(manifest, files, userId);
      }));

  @override
  Future<BackupInfo> backUp({required String userId, required String coupleId, bool replace = false, BackupProgress? onProgress}) {
    final epoch = _epoch;
    return _locked(() => _friendly(() async {
          await _connect();
          return _backUp(userId, coupleId, replace, epoch, onProgress);
        }));
  }

  Future<BackupInfo> _backUp(String userId, String coupleId, bool replace, int epoch, BackupProgress? onProgress) async {
    final owner = '$userId:$coupleId';
    if (local.owner != owner || epoch != _epoch) throw const BackupException('The chat on this phone is not ready yet. Open the chat and try again.');

    final includeMedia = prefs.backupIncludeMedia;
    final files = await store.list();
    final manifest = _named(files, _manifestName(userId));
    if (manifest != null && !replace && prefs.backupOwner != owner) throw BackupWouldReplace(_info(manifest, files, userId));

    final page = await local.page(limit: local.count);
    _checkStill(owner, epoch);
    // A vanishing message must really vanish, and one not sent yet would be stuck "sending" after a restore.
    final kept = [
      for (final m in page)
        if ((m['ttl'] ?? 0) == 0 && m['exp'] == null && m['p'] != true && m['cid'] == coupleId) m,
    ];
    // A reply quotes its original: the quote only goes along when the original does.
    final ids = {for (final m in kept) m['id']};
    final messages = [
      for (final m in kept)
        if (m['r'] case final Map quote when !ids.contains(quote['id'])) {...m}..remove('r') else m,
    ];

    // An empty chat (cleared, or lost) never replaces a backup.
    if (messages.isEmpty) throw const BackupException('There are no messages to back up.');
    if (manifest != null && !replace) {
      final old = _info(manifest, files, userId);
      if (messages.length * 2 < old.messages) throw BackupWouldReplace(old, shrinks: true);
    }

    // Media sealed with an older couple key has another name, so it is uploaded again and the old one removed.
    final prefix = '${_mediaPrefix(userId)}${await cipher.keyId(coupleId)}-';
    final wanted = <String>{};
    final withMedia = [if (includeMedia) ...messages.where((m) => m['m'] == true)];
    var done = 0;
    for (final m in withMedia) {
      onProgress?.call(done++, withMedia.length);
      final id = m['id'] as String;
      final name = '$prefix$id.enc';
      if (_named(files, name) != null) {
        wanted.add(name);
        continue;
      }
      final bytes = await local.mediaBytes(id);
      if (bytes == null) continue;
      final sealedMedia = await cipher.sealBytes(bytes, coupleId: coupleId, table: _table, rowId: id, field: 'media');
      _checkStill(owner, epoch);
      await store.upload(name, sealedMedia);
      wanted.add(name);
    }

    // The message list goes last: until it is in place the previous backup stays whole.
    final body = utf8.encode(jsonEncode({'v': _version, 'cid': coupleId, 'messages': messages}));
    final sealed = await cipher.sealBytes(body, coupleId: coupleId, table: _table, rowId: userId);
    _checkStill(owner, epoch);
    await store.upload(_manifestName(userId), sealed, id: manifest?.id, properties: {'messages': '${messages.length}', 'media': '$includeMedia'});

    for (final f in files) {
      if (f.name.startsWith(_mediaPrefix(userId)) && !wanted.contains(f.name)) {
        _checkStill(owner, epoch);
        await store.delete(f.id);
      }
    }
    _checkStill(owner, epoch);
    await prefs.setBackupDone(owner, DateTime.now());

    final after = await store.list();
    return _info(_named(after, _manifestName(userId))!, after, userId);
  }

  @override
  Future<RestoreResult> restore({required String userId, required String coupleId, BackupProgress? onProgress}) {
    final epoch = _epoch;
    return _locked(() => _friendly(() async {
          await _connect();
          return _restore(userId, coupleId, epoch, onProgress);
        }));
  }

  Future<RestoreResult> _restore(String userId, String coupleId, int epoch, BackupProgress? onProgress) async {
    final owner = '$userId:$coupleId';
    if (local.owner != owner) throw const BackupException('The chat on this phone is not ready yet. Open the chat and try again.');

    final files = await store.list();
    final manifest = _named(files, _manifestName(userId));
    if (manifest == null) throw const BackupException('There is no backup in this Google Drive.');

    final bytes = await cipher.openBytes(await store.download(manifest.id), coupleId: coupleId, table: _table, rowId: userId);
    final body = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    if (body['v'] != _version) throw const BackupException('This backup was made by a newer version of Usync. Update the app first.');
    if (body['cid'] != coupleId) throw const BackupException('This backup belongs to another connection.');
    _checkStill(owner, epoch);

    final prefix = '${_mediaPrefix(userId)}${await cipher.keyId(coupleId)}-';
    final messages = (body['messages'] as List).cast<Map<String, dynamic>>();
    var added = 0, done = 0, failed = 0;
    try {
      for (final m in messages) {
        onProgress?.call(done++, messages.length);
        final id = m['id'] as String;
        final here = local.has(id);
        // Deleted on this phone since.
        if (!here && local.knows(id)) continue;
        // Already here, unless an earlier restore could not fetch its photo or voice note.
        if (here && (m['m'] != true || await local.mediaBytes(id) != null)) continue;

        final file = m['m'] == true ? _named(files, '$prefix$id.enc') : null;
        Uint8List? media;
        if (file != null) {
          // One bad file must not stop the rest: the message comes back without it.
          try {
            media = await cipher.openBytes(await store.download(file.id), coupleId: coupleId, table: _table, rowId: id, field: 'media');
          } catch (e) {
            debugPrint('Could not restore a file: ${e.runtimeType}');
            failed++;
          }
        }
        // Signed out or disconnected meanwhile: nothing may be written back.
        _checkStill(owner, epoch);
        if (here) {
          final current = await local.get(id);
          if (current != null && media != null) await local.put(current, media: media, notify: false);
        } else {
          // Old messages never come back as unread.
          await local.put({...m, if (m['mine'] != true) 'seen': m['seen'] ?? m['at']}, media: media, notify: false);
          added++;
        }
      }
    } finally {
      local.notifyChanged();
    }
    _checkStill(owner, epoch);
    await prefs.setBackupDone(owner, manifest.modifiedAt);
    return RestoreResult(added: added, mediaFailed: failed);
  }

  @override
  Future<void> delete({required String userId}) => _locked(() => _friendly(() async {
        await _connect();
        await _delete(userId);
      }));

  Future<void> _delete(String userId) async {
    for (final f in await store.list()) {
      if (f.name == _manifestName(userId) || f.name.startsWith(_mediaPrefix(userId))) await store.delete(f.id);
    }
    await prefs.clearBackupDone();
    await prefs.setBackupFrequency(BackupFrequency.off.name);
  }

  /// Account deletion: removes the backup if Drive is already connected, without asking anything.
  Future<void> deleteSilently(String userId) async {
    _epoch++; // a backup running or waiting now stops instead of uploading again
    if (await store.authorize(interactive: false)) await _locked(() => _delete(userId));
  }

  @override
  Future<void> runIfDue({required String userId, required String coupleId}) async {
    final epoch = _epoch;
    // Checked inside the lock: a call that waited behind a backup finds it no longer due.
    await _locked(() async {
      try {
        final every = settings.frequency.every;
        if (every == null) return;
        final last = prefs.backupAt;
        if (last != null && DateTime.now().difference(last) < every) return;
        // An empty phone never overwrites a backup.
        if (local.owner != '$userId:$coupleId' || local.count == 0) return;
        if (!prefs.backupMobileData && await onMobileData()) return;
        if (!await store.authorize(interactive: false)) return;
        await _backUp(userId, coupleId, false, epoch, null);
      } on BackupWouldReplace {
        await prefs.setBackupPaused();
      } catch (e) {
        debugPrint('Automatic chat backup skipped: ${e.runtimeType}');
      }
    });
  }
}
