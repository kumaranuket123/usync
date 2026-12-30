import 'package:flutter_test/flutter_test.dart';
import 'package:usync/core/utils/chat_content.dart';

void main() {
  test('takes one whole emoji, and nothing that is not one', () {
    for (final e in ['🔥', '👨‍👩‍👧', '🇮🇳', '👍🏽', '❤️', '1️⃣']) {
      expect(firstEmoji('$e x'), e);
    }
    for (final t in ['', 'a', '1', '?', 'hi 🔥']) {
      expect(firstEmoji(t), isNull, reason: t);
    }
  });

  test('the latest used come first, without repeats', () {
    expect(reactionRow(['🔥', '👍'], ['❤️', '😘', '😂', '😮', '😢', '👍']), ['🔥', '👍', '❤️', '😘', '😂', '😮']);
    expect(reactionRow([], ['a', 'b']), ['a', 'b']);
  });
}
