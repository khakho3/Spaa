import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/widgets/room_close_confirmation.dart';

void main() {
  late List<bool?> answers;

  Future<void> ask(WidgetTester tester) async {
    answers = [];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                answers.add(await showRoomCloseConfirmation(context)),
            child: const Text('Leave'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
  }

  testWidgets('staying takes a tap, leaving takes a slide', (tester) async {
    await ask(tester);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(answers, isEmpty);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(answers, [false]);

    await ask(tester);
    await tester.drag(find.byType(SlideCloseChoice), const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(answers, [true]);
  });
}
