import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// The short sounds in the chat, like WhatsApp: a "pop" when you send and a soft two-note chime when a
/// message from your partner arrives while the chat is open. Low-latency and restarted each time, so a
/// quick run of messages each makes a sound. Never throws: a chat without sound is still a chat.
class ChatSound {
  /// An interface sound, so it follows the phone's silent and vibrate modes (the default "media" audio
  /// ignores them). Android: the system sound stream, with no audio focus taken, so music and a playing
  /// voice note carry on. iOS: the ambient category, which the Silent switch mutes and which mixes with
  /// other audio.
  static final _quietWhenSilenced = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.assistanceSonification,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.ambient,
      options: const {AVAudioSessionOptions.mixWithOthers},
    ),
  );

  final _sent     = _Cue('sounds/message_sent.wav');
  final _received = _Cue('sounds/message_received.wav');

  Future<void> playSent()     => _sent.play();
  Future<void> playReceived() => _received.play();

  Future<void> dispose() async {
    await _sent.dispose();
    await _received.dispose();
  }
}

/// One sound with its own player, so a chime and a pop never cut each other off.
class _Cue {
  _Cue(this.asset);
  final String asset;
  final _player = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
  bool _ready = false;

  Future<void> play() async {
    try {
      if (!_ready) {
        await _player.setPlayerMode(PlayerMode.lowLatency);
        await _player.setAudioContext(ChatSound._quietWhenSilenced);
        _ready = true;
      }
      await _player.stop();
      await _player.play(AssetSource(asset));
    } catch (e) {
      debugPrint('Could not play a chat sound: ${e.runtimeType}');
    }
  }

  Future<void> dispose() => _player.dispose();
}
