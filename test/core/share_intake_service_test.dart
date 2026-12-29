import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/services/share_intake_service.dart';

SharedFile _file(String name, {String mime = 'image/jpeg'}) => SharedFile(path: '/nonexistent/$name', mime: mime, name: name);

void main() {
  late DateTime now;
  late ShareIntakeService intake;

  setUp(() {
    now = DateTime(2026, 12, 6, 10);
    intake = ShareIntakeService(clock: () => now);
  });

  test('keeps what was shared until the chat takes it, once', () {
    intake.offer(SharedContent(text: 'https://a.com', files: [_file('a.jpg')]));
    expect(intake.hasPending, isTrue);

    final taken = intake.take()!;
    expect(taken.text, 'https://a.com');
    expect(taken.files.single.name, 'a.jpg');
    expect(intake.hasPending, isFalse);
    expect(intake.take(), isNull);
  });

  test('says something arrived', () async {
    var pings = 0;
    final sub = intake.arrived.listen((_) => pings++);
    intake.offer(const SharedContent(text: 'hi'));
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    expect(pings, 1);
  });

  test('a second share before the first is taken adds to it', () {
    intake.offer(SharedContent(text: 'one', files: [_file('a.jpg')], skipped: 1));
    intake.offer(SharedContent(text: 'two', files: [_file('b.jpg')], skipped: 2));

    final taken = intake.take()!;
    expect(taken.text, 'one\ntwo');
    expect(taken.files.map((f) => f.name), ['a.jpg', 'b.jpg']);
    expect(taken.skipped, 3);
  });

  test('an empty share is ignored', () {
    intake.offer(const SharedContent(text: '   '));
    intake.offer(const SharedContent());
    expect(intake.hasPending, isFalse);
  });

  test('a share nobody took is dropped after a while', () {
    intake.offer(const SharedContent(text: 'old'));
    now = now.add(const Duration(minutes: 16));
    expect(intake.hasPending, isFalse);
    expect(intake.take(), isNull);
  });

  test('a share still waiting after a few minutes is kept (signing in can take a while)', () {
    intake.offer(const SharedContent(text: 'wait'));
    now = now.add(const Duration(minutes: 10));
    expect(intake.take()?.text, 'wait');
  });

  group('from the phone', () {
    test('reads text, files and the skipped count', () {
      final c = SharedContent.fromMap({
        'text': ' https://a.com ',
        'skipped': 2,
        'files': [
          {'path': '/c/1.jpg', 'mime': 'image/jpeg', 'name': 'one.jpg'},
          {'path': '/c/2.m4a', 'mime': 'audio/mp4', 'name': null},
        ],
      });
      expect(c.text, 'https://a.com');
      expect(c.skipped, 2);
      expect(c.files.map((f) => (f.isImage, f.isAudio)), [(true, false), (false, true)]);
    });

    test('ignores malformed entries', () {
      final c = SharedContent.fromMap({
        'files': [
          {'mime': 'image/jpeg'},
          'nope',
          {'path': '/c/1.gif', 'mime': 'image/gif'},
        ],
      });
      expect(c.files.single.path, '/c/1.gif');
      expect(c.text, isNull);
    });
  });
}
