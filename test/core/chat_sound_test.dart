import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/services/chat_sound.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<ChatCue> sounds;
  late List<List<int>> buzzes;
  var mode = RingerMode.normal;
  var now = DateTime(2026);

  ChatSound build() => ChatSound(
        ringerMode: () async => mode,
        sound: (cue) async => sounds.add(cue),
        vibrate: (pattern) async => buzzes.add(pattern),
        now: () => now,
      );

  setUp(() {
    sounds = [];
    buzzes = [];
  });

  Future<void> all(ChatSound s) async {
    await s.playSent();
    await s.playReceived();
    await s.playTyping();
  }

  test('ringer on: sounds, no vibration', () async {
    mode = RingerMode.normal;
    await all(build());
    expect(sounds, ChatCue.values);
    expect(buzzes, isEmpty);
  });

  test('vibrate mode: a different vibration for each, no sound', () async {
    mode = RingerMode.vibrate;
    await all(build());
    expect(sounds, isEmpty);
    expect(buzzes, [for (final c in ChatCue.values) c.pattern]);
    expect({for (final p in buzzes) p.join(',')}, hasLength(3));
  });

  test('silent mode: nothing', () async {
    mode = RingerMode.silent;
    await all(build());
    expect(sounds, isEmpty);
    expect(buzzes, isEmpty);
  });

  test('typing that stops and starts gives one cue per spell', () async {
    mode = RingerMode.normal;
    final s = build();
    await s.playTyping();
    now = now.add(const Duration(seconds: 4));
    await s.playTyping();
    expect(sounds, hasLength(1));
    now = now.add(ChatSound.typingEvery);
    await s.playTyping();
    expect(sounds, hasLength(2));
  });
}
