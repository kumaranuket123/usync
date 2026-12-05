import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:usync/presentation/shared/widgets/linked_text.dart';

void main() {
  Future<void> show(WidgetTester tester, String text) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: LinkedText(text, style: const TextStyle(fontSize: 14)))),
      );

  List<TextSpan> spans(WidgetTester tester) {
    final rich = tester.widget<RichText>(find.descendant(of: find.byType(LinkedText), matching: find.byType(RichText)));
    // Text.rich wraps what it is given in one more span that carries the ambient style.
    final given = (rich.text as TextSpan).children!.single as TextSpan;
    return given.children!.cast<TextSpan>();
  }

  testWidgets('a link is underlined and tappable, the rest is plain', (tester) async {
    await show(tester, 'look https://a.com/x ok');
    final parts = spans(tester);
    expect(parts.map((s) => s.text), ['look ', 'https://a.com/x', ' ok']);
    expect(parts[0].recognizer, isNull);
    expect(parts[1].recognizer, isNotNull);
    expect(parts[1].style?.decoration, TextDecoration.underline);
    expect(parts[2].recognizer, isNull);
  });

  testWidgets('text with no link stays plain', (tester) async {
    await show(tester, 'just words');
    expect(find.text('just words'), findsOneWidget);
  });
}
