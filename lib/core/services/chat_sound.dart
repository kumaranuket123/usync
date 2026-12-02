import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// The short "pop" played when you send a chat message. Low-latency and restarted each time, so a quick
/// run of messages each makes a sound. Never throws: a chat without sound is still a chat.
class ChatSound {
  final _player = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
  bool _ready = false;

  Future<void> playSent() async {
    try {
      if (!_ready) {
        await _player.setPlayerMode(PlayerMode.lowLatency);
        // Mixes with other audio and never takes the audio focus away from music or a playing voice note.
        await _player.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
        _ready = true;
      }
      await _player.stop();
      await _player.play(AssetSource('sounds/message_sent.wav'));
    } catch (e) {
      debugPrint('Could not play the sent sound: ${e.runtimeType}');
    }
  }

  Future<void> dispose() => _player.dispose();
}
