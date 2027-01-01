import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

enum RaceCue { beep, go, pickup, steal, crash, horn, win, lose }

/// The delivery race's sounds: short effects and the scooter's engine on a loop. All are
/// synthesized WAV files. Never throws: a game without sound is still a game.
class RaceSound {
  /// No audio focus is taken, so the effects do not cut off the engine (or the user's music).
  static final _context = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
    // Ambient mixes with other audio by itself; naming the option as well fails an assert in debug builds.
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  final _players = <RaceCue, AudioPlayer>{};
  AudioPlayer? _engine;
  /// Null while the engine is off; otherwise whether it is revving.
  bool? _revving;
  /// Engine changes run one after another, so a stop cannot be overtaken by a start.
  Future<void> _engineQueue = Future.value();
  bool muted = false;
  bool _disposed = false;

  Future<AudioPlayer> _create(ReleaseMode mode) async {
    final player = AudioPlayer();
    await player.setPlayerMode(PlayerMode.lowLatency);
    await player.setAudioContext(_context);
    await player.setReleaseMode(mode);
    return player;
  }

  Future<void> play(RaceCue cue) async {
    if (muted || _disposed) return;
    try {
      var player = _players[cue];
      if (player == null) {
        final created = await _create(ReleaseMode.stop);
        // The screen was left, or the same sound was asked for again, while this one was being made.
        if (_disposed || _players.containsKey(cue)) {
          await created.dispose();
          if (_disposed) return;
        }
        player = _players.putIfAbsent(cue, () => created);
      }
      await player.stop();
      await player.play(AssetSource('sounds/race_${cue.name}.wav'));
    } catch (e) {
      debugPrint('Could not play a race sound: ${e.runtimeType}');
    }
  }

  /// Keeps the engine in step with the ride: off, idling or revving. Cheap to call every frame.
  void engine({required bool on, bool revving = false}) {
    final wanted = on && !muted && !_disposed ? revving : null;
    if (wanted == _revving) return;
    _revving = wanted;
    _engineQueue = _engineQueue.then((_) async {
      if (_disposed) return;
      try {
        if (wanted == null) {
          await _engine?.stop();
          return;
        }
        var player = _engine;
        if (player == null) {
          player = _engine = await _create(ReleaseMode.loop);
          await player.setSource(AssetSource('sounds/race_engine.wav'));
        }
        await player.setVolume(wanted ? 0.35 : 0.18);
        await player.resume();
        await player.setPlaybackRate(wanted ? 1.45 : 1.0);
      } catch (e) {
        debugPrint('Could not run the engine sound: ${e.runtimeType}');
      }
    });
  }

  Future<void> dispose() async {
    _disposed = true;
    await _engineQueue;
    await _engine?.dispose();
    for (final p in _players.values.toList()) {
      await p.dispose();
    }
  }
}
