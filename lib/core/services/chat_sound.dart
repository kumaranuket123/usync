import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';

/// The phone's ringer switch.
enum RingerMode { normal, vibrate, silent }

/// What happened in the chat. Each has its own sound, and its own vibration so it can be told apart in a
/// pocket: one buzz for sent, two longer ones for received, three tiny ticks (the three dots) for typing.
enum ChatCue {
  sent('sounds/message_sent.wav', [0, 45]),
  received('sounds/message_received.wav', [0, 90, 80, 90]),
  typing('sounds/partner_typing.wav', [0, 20, 60, 20, 60, 20]);

  const ChatCue(this.asset, this.pattern);
  final String asset;
  /// Pause, buzz, pause, buzz... in milliseconds.
  final List<int> pattern;
}

/// The chat's feedback, following the phone: a sound at the system volume when the ringer is on, a vibration
/// in vibrate mode, nothing in silent mode. Never throws: a chat without sound is still a chat.
///
/// Only Android says which mode it is in. iOS has no way to ask, so it always counts as normal there and the
/// Silent switch mutes the sound by itself (the ambient category).
class ChatSound {
  ChatSound({
    Future<RingerMode> Function()? ringerMode,
    Future<void> Function(ChatCue cue)? sound,
    Future<void> Function(List<int> pattern)? vibrate,
    DateTime Function()? now,
  })  : _ringerMode = ringerMode ?? _platformRingerMode,
        _sound = sound,
        _vibrate = vibrate ?? _platformVibrate,
        _now = now ?? DateTime.now;

  final Future<RingerMode> Function() _ringerMode;
  final Future<void> Function(ChatCue cue)? _sound;
  final Future<void> Function(List<int> pattern) _vibrate;
  final DateTime Function() _now;

  static const _channel = MethodChannel('usync/ringer');
  /// Typing stops and starts many times while someone writes: one cue per spell, not each time.
  static const typingEvery = Duration(seconds: 10);
  DateTime? _typingAt;

  /// An interface sound: it plays on the system sound stream (so at the system volume), with no audio focus
  /// taken, so music and a playing voice note carry on. iOS: the ambient category, which mixes with other
  /// audio.
  static final _context = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.assistanceSonification,
      audioFocus: AndroidAudioFocus.none,
    ),
    // Naming the mix option as well fails an assert in debug builds: ambient already mixes.
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  final _players = <ChatCue, _Player>{};

  Future<void> playSent() => _play(ChatCue.sent);
  Future<void> playReceived() => _play(ChatCue.received);

  Future<void> playTyping() {
    final now = _now();
    final last = _typingAt;
    if (last != null && now.difference(last) < typingEvery) return Future.value();
    _typingAt = now;
    return _play(ChatCue.typing);
  }

  Future<void> _play(ChatCue cue) async {
    try {
      switch (await _ringerMode()) {
        case RingerMode.silent:
          return;
        case RingerMode.vibrate:
          await _vibrate(cue.pattern);
        case RingerMode.normal:
          // The light tap under your own send, as before.
          if (cue == ChatCue.sent) await HapticFeedback.lightImpact();
          await (_sound ?? _playAsset)(cue);
      }
    } catch (e) {
      debugPrint('Could not play a chat sound: ${e.runtimeType}');
    }
  }

  static Future<RingerMode> _platformRingerMode() async {
    if (defaultTargetPlatform != TargetPlatform.android) return RingerMode.normal;
    try {
      final mode = await _channel.invokeMethod<String>('mode');
      return RingerMode.values.asNameMap()[mode] ?? RingerMode.normal;
    } catch (_) {
      return RingerMode.normal; // the system sound stream is still muted by the phone itself
    }
  }

  static Future<void> _platformVibrate(List<int> pattern) async {
    if (await Vibration.hasVibrator()) await Vibration.vibrate(pattern: pattern);
  }

  Future<void> _playAsset(ChatCue cue) => _players.putIfAbsent(cue, _Player.new).play(cue.asset);

  Future<void> dispose() async {
    for (final player in _players.values) {
      await player.dispose();
    }
  }
}

/// One player per sound, so a chime and a pop never cut each other off.
class _Player {
  final _player = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
  bool _ready = false;

  Future<void> play(String asset) async {
    if (!_ready) {
      await _player.setPlayerMode(PlayerMode.lowLatency);
      await _player.setAudioContext(ChatSound._context);
      _ready = true;
    }
    await _player.stop();
    await _player.play(AssetSource(asset));
  }

  Future<void> dispose() => _player.dispose();
}
