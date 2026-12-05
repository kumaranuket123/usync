import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One file another app shared: already in the app's private cache (photos shrunk, GIFs untouched).
class SharedFile {
  const SharedFile({required this.path, required this.mime, this.name});
  final String  path;
  final String  mime;
  final String? name;

  bool get isAudio => mime.startsWith('audio/');
  bool get isImage => mime.startsWith('image/');

  /// The file's bytes, after which the cached copy is deleted. Null if it cannot be read.
  Future<Uint8List?> takeBytes() async {
    final file = File(path);
    try {
      final bytes = await file.readAsBytes();
      return bytes;
    } catch (_) {
      return null;
    } finally {
      file.delete().ignore();
    }
  }

  Future<void> discard() async => File(path).delete().ignore();
}

/// What another app shared to Usync: text (a link counts), photos, GIFs and audio.
class SharedContent {
  const SharedContent({this.text, this.files = const [], this.skipped = 0});
  final String?          text;
  final List<SharedFile> files;
  /// Items that could not be taken (too big, unreadable, or past the limit of ten).
  final int              skipped;

  bool get isEmpty => (text == null || text!.trim().isEmpty) && files.isEmpty && skipped == 0;

  factory SharedContent.fromMap(Map<Object?, Object?> map) {
    final raw = map['files'];
    return SharedContent(
      text: (map['text'] as String?)?.trim(),
      skipped: (map['skipped'] as int?) ?? 0,
      files: [
        if (raw is List)
          for (final f in raw)
            if (f is Map && f['path'] is String && f['mime'] is String)
              SharedFile(path: f['path'] as String, mime: f['mime'] as String, name: f['name'] as String?),
      ],
    );
  }
}

/// Receives "Share to Usync" from other apps (Android; iOS needs a Share Extension and is not done yet).
///
/// What arrives is kept here until the chat takes it, so it survives the app still starting up or the person
/// still signing in. [arrived] only says "something is waiting": the chat that is open, or the main screens
/// that open it, then call [take].
class ShareIntakeService {
  ShareIntakeService({Duration keepFor = const Duration(minutes: 15), DateTime Function()? clock})
      : _keepFor = keepFor,
        _clock = clock ?? DateTime.now;

  static const _channel = MethodChannel('usync/share');

  final Duration _keepFor;
  final DateTime Function() _clock;
  final _arrived = StreamController<void>.broadcast();

  SharedContent? _pending;
  DateTime _pendingAt = DateTime.fromMillisecondsSinceEpoch(0);

  Stream<void> get arrived => _arrived.stream;
  bool get hasPending => _fresh() != null;

  /// Starts listening, and picks up what launched the app. Safe to call where there is no share support.
  Future<void> init() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared' && call.arguments is Map) offer(SharedContent.fromMap(call.arguments as Map));
    });
    try {
      final initial = await _channel.invokeMethod<Map<Object?, Object?>>('initial');
      if (initial != null) offer(SharedContent.fromMap(initial));
    } on MissingPluginException {
      // Not Android (or a test): nothing can be shared in.
    } on PlatformException catch (e) {
      debugPrint('Share intake unavailable: ${e.code}');
    }
  }

  /// Keeps [content] for the chat. A second share before the first was taken is added to it.
  void offer(SharedContent content) {
    if (content.isEmpty) return;
    final before = _fresh();
    if (before == null) {
      _pending = content;
    } else {
      final a = before.text ?? '', b = content.text ?? '';
      _pending = SharedContent(
        text: [a, b].where((t) => t.isNotEmpty).join('\n'),
        files: [...before.files, ...content.files],
        skipped: before.skipped + content.skipped,
      );
    }
    _pendingAt = _clock();
    if (!_arrived.isClosed) _arrived.add(null);
  }

  /// What is waiting, once: it is gone afterwards. Null when nothing is, or it has been waiting too long.
  SharedContent? take() {
    final content = _fresh();
    _pending = null;
    return content;
  }

  SharedContent? _fresh() {
    final content = _pending;
    if (content == null) return null;
    if (_clock().difference(_pendingAt) > _keepFor) {
      for (final f in content.files) {
        f.discard();
      }
      _pending = null;
      return null;
    }
    return content;
  }
}
