import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../../../domain/repositories/i_backup_repository.dart';

class BackupFile {
  const BackupFile({required this.id, required this.name, required this.size, required this.modifiedAt, this.properties = const {}});
  final String id;
  final String name;
  final int size;
  final DateTime modifiedAt;
  final Map<String, String> properties;
}

/// Where backup files are kept (Google Drive; a fake in tests).
abstract interface class BackupStore {
  /// Makes sure the app may use the store. With [interactive] the person may be asked; without it this
  /// only answers whether access was already given.
  Future<bool> authorize({required bool interactive});
  Future<List<BackupFile>> list();
  /// Creates a file, or replaces the one with [id].
  Future<void> upload(String name, Uint8List bytes, {String? id, Map<String, String> properties = const {}});
  Future<Uint8List> download(String id);
  Future<void> delete(String id);
}

/// The hidden app-data folder of the user's own Google Drive: only Usync can see the files in it, and the
/// `drive.appdata` permission gives no access to anything else in their Drive.
class DriveBackupSource implements BackupStore {
  DriveBackupSource({required this.ensureInit, http.Client? client}) : _http = client ?? http.Client();

  /// Initialises Google Sign-In (shared with sign-in).
  final Future<void> Function() ensureInit;
  final http.Client _http;

  static const scopes = ['https://www.googleapis.com/auth/drive.appdata'];
  static const _files  = 'https://www.googleapis.com/drive/v3/files';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3/files';
  static const _short  = Duration(seconds: 30);
  static const _long   = Duration(minutes: 3);

  String? _token;

  @override
  Future<bool> authorize({required bool interactive}) async {
    await ensureInit();
    final auth = GoogleSignIn.instance.authorizationClient;
    try {
      var granted = await auth.authorizationForScopes(scopes);
      if (granted == null && interactive) granted = await auth.authorizeScopes(scopes);
      _token = granted?.accessToken;
      return _token != null;
    } on GoogleSignInException catch (e) {
      if (!interactive) return false;
      throw BackupException(e.code == GoogleSignInExceptionCode.canceled
          ? 'Google Drive permission was not given.'
          : 'Could not connect to Google Drive.');
    }
  }

  /// Sends a request with the access token; an expired token is renewed once.
  Future<http.Response> _send(http.Request Function() build, {Duration timeout = _short}) async {
    Future<http.Response> once() async {
      final request = build()..headers['authorization'] = 'Bearer $_token';
      return http.Response.fromStream(await _http.send(request).timeout(timeout)).timeout(timeout);
    }

    if (_token == null && !await authorize(interactive: false)) throw const BackupException('Google Drive is not connected.');
    var response = await once();
    if (response.statusCode == 401) {
      await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(accessToken: _token!);
      if (!await authorize(interactive: false)) throw const BackupException('Google Drive is not connected.');
      response = await once();
    }
    if (response.statusCode >= 300) {
      final body = response.body;
      debugPrint('Google Drive ${response.statusCode}: $body');
      if (body.contains('storageQuotaExceeded')) throw const BackupException('Your Google Drive is full.');
      if (body.contains('accessNotConfigured') || body.contains('SERVICE_DISABLED')) {
        throw const BackupException('Chat backup is not set up yet: the Google Drive API is switched off for this app.');
      }
      if (body.contains('insufficientPermissions') || body.contains('insufficientScopes') || body.contains('ACCESS_TOKEN_SCOPE_INSUFFICIENT')) {
        // Forget the token, so the next try asks for Drive access again.
        await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(accessToken: _token!);
        _token = null;
        throw const BackupException('Usync was not allowed to use Google Drive. Try again and allow it.');
      }
      throw BackupException('Google Drive refused the request (${response.statusCode}).');
    }
    return response;
  }

  @override
  Future<List<BackupFile>> list() async {
    final found = <BackupFile>[];
    String? page;
    do {
      final uri = Uri.parse(_files).replace(queryParameters: {
        'spaces': 'appDataFolder',
        'pageSize': '1000',
        'fields': 'nextPageToken,files(id,name,size,modifiedTime,appProperties)',
        if (page != null) 'pageToken': page,
      });
      final body = jsonDecode((await _send(() => http.Request('GET', uri))).body) as Map<String, dynamic>;
      for (final f in (body['files'] as List? ?? const []).cast<Map<String, dynamic>>()) {
        found.add(BackupFile(
          id: f['id'] as String,
          name: f['name'] as String,
          size: int.tryParse('${f['size']}') ?? 0,
          modifiedAt: DateTime.parse(f['modifiedTime'] as String),
          properties: Map<String, String>.from(f['appProperties'] as Map? ?? const {}),
        ));
      }
      page = body['nextPageToken'] as String?;
    } while (page != null);
    return found;
  }

  @override
  Future<void> upload(String name, Uint8List bytes, {String? id, Map<String, String> properties = const {}}) async {
    // Resumable upload: first the description, which answers with the address the content goes to.
    final start = await _send(() => http.Request(id == null ? 'POST' : 'PATCH', Uri.parse('$_upload${id == null ? '' : '/$id'}?uploadType=resumable'))
      ..headers['content-type'] = 'application/json; charset=UTF-8'
      ..body = jsonEncode({
        if (id == null) 'name': name,
        if (id == null) 'parents': ['appDataFolder'],
        'appProperties': properties,
      }));
    final location = start.headers['location'];
    if (location == null) throw const BackupException('Google Drive did not accept the upload.');
    await _send(() => http.Request('PUT', Uri.parse(location))..bodyBytes = bytes, timeout: _long);
  }

  @override
  Future<Uint8List> download(String id) async =>
      (await _send(() => http.Request('GET', Uri.parse('$_files/$id?alt=media')), timeout: _long)).bodyBytes;

  @override
  Future<void> delete(String id) async {
    await _send(() => http.Request('DELETE', Uri.parse('$_files/$id')));
  }
}
