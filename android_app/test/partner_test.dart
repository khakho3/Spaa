import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/game/room.dart';
import 'package:ghanaian_spa/match/lobby.dart';

import 'fake_session.dart';

void main() {
  Future<FakeSession> open(WidgetTester tester, Json table) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = FakeSession(table);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TableLobby(
            room: session.room.value!,
            session: session,
            isConnected: true,
            isBusy: false,
            act: (move) => move(),
            onLeave: () {},
          ),
        ),
      ),
    );
    return session;
  }

  testWidgets('in 2v2 a tap on another player makes them your partner', (
    tester,
  ) async {
    final session = await open(
      tester,
      waitingTeamTable(['You', 'Ama', 'Kofi', 'Esi']),
    );
    expect(find.text('Team A · Your partner'), findsOneWidget);
    expect(find.text('Team B · Tap to pair'), findsNWidgets(2));

    await tester.tap(find.text('Esi'));
    expect(session.moves, ['partner Esi']);

    // Neither you nor the partner you already have can be chosen.
    await tester.tap(find.text('Kofi'));
    await tester.tap(find.text('You'));
    expect(session.moves, ['partner Esi']);
  });

  testWidgets('partners share a row, and open seats can still be taken', (
    tester,
  ) async {
    final session = await open(
      tester,
      waitingTeamTable(['You', 'Ama', null, null]),
    );
    final openSeats = find.text('Open seat');
    expect(
      tester.getCenter(openSeats.first).dy,
      tester.getCenter(find.text('You')).dy,
    );
    await tester.tap(openSeats.last);
    expect(session.moves, ['seat 3']);
  });

  testWidgets('without teams there is no partner to choose', (tester) async {
    final session = await open(tester, {
      ...waitingTeamTable(['You', 'Ama', 'Kofi', 'Esi']),
      'scoringMode': 'INDIVIDUAL',
    });
    await tester.tap(find.text('Ama'));
    expect(session.moves, isEmpty);
    expect(find.textContaining('partner'), findsNothing);
  });
}
