import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/effects/card_art.dart';

void main() {
  testWidgets('suit signs are drawn, never left to the phone as emoji', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const style = TextStyle(fontSize: 12.5, color: Colors.white);
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SuitText('Play 10♥ or 9♠.', lead: 'Your turn  ', style: style),
        ),
      ),
    );

    final signs = tester.widgetList<SuitSign>(find.byType(SuitSign)).toList();
    expect([for (final sign in signs) sign.suit.symbol], ['♥', '♠']);
    expect(signs.every((sign) => sign.color == Colors.white), isTrue);
    final letters = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((text) => text.text.toPlainText())
        .join();
    expect(letters, isNot(matches('[♠♥♣♦]')));
    // A screen reader still hears the whole line.
    expect(find.bySemanticsLabel('Your turn  Play 10♥ or 9♠.'), findsOneWidget);
    semantics.dispose();
  });
}
