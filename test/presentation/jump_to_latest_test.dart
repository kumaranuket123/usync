import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usync/domain/entities/chat_message.dart';
import 'package:usync/presentation/features/chat/screens/jump_to_latest.dart';

ChatMessage msg(int i, {String from = 'partner'}) => ChatMessage(
      id: 'm$i', coupleId: 'c', senderId: from, kind: ChatKind.text, createdAt: DateTime(2026, 1, 1, 0, i), text: '$i');

void main() {
  late ScrollController scroll;

  Widget chat(List<ChatMessage> messages) => MaterialApp(
        home: Stack(children: [
          ListView(controller: scroll, reverse: true, children: [for (var i = 0; i < 100; i++) const SizedBox(height: 80)]),
          Positioned(right: 12, bottom: 12, child: JumpToLatest(scroll: scroll, messages: messages, userId: 'me')),
        ]),
      );

  setUp(() => scroll = ScrollController());
  final arrow = find.byIcon(Icons.keyboard_arrow_down);

  testWidgets('shows only when scrolled up, counts the partner\'s new messages, and goes down on tap', (tester) async {
    await tester.pumpWidget(chat([msg(5)]));
    expect(arrow, findsNothing);

    scroll.jumpTo(3000);
    await tester.pump();
    expect(arrow, findsOneWidget);

    // Two new ones, and an older page that must not count.
    await tester.pumpWidget(chat([msg(1), msg(5), msg(6), msg(7)]));
    await tester.pump();
    expect(find.text('2'), findsOneWidget);

    await tester.tap(arrow);
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
    expect(arrow, findsNothing);

    // The count starts again from nothing.
    scroll.jumpTo(3000);
    await tester.pump();
    expect(find.text('2'), findsNothing);
  });

  testWidgets('your own send goes back to the newest message', (tester) async {
    await tester.pumpWidget(chat([msg(5)]));
    scroll.jumpTo(3000);
    await tester.pump();

    await tester.pumpWidget(chat([msg(5), msg(6, from: 'me')]));
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
  });

  testWidgets('your own send goes down even when this phone\'s clock is behind', (tester) async {
    await tester.pumpWidget(chat([msg(1), msg(9)]));
    scroll.jumpTo(3000);
    await tester.pump();

    final mine = ChatMessage(
        id: 'x', coupleId: 'c', senderId: 'me', kind: ChatKind.text, createdAt: DateTime(2026, 1, 1, 0, 7), text: 'x', pending: true);
    await tester.pumpWidget(chat([msg(1), mine, msg(9)]));
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
  });
}
