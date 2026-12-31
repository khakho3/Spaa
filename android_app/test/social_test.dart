import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/game/room.dart';
import 'package:ghanaian_spa/game/social.dart';
import 'package:ghanaian_spa/screens/friends_screen.dart';
import 'package:ghanaian_spa/screens/match_room_screen.dart';
import 'package:ghanaian_spa/screens/tournament_screen.dart';

import 'fake_server.dart';
import 'fake_session.dart';

const _six = ['You', 'Ama', 'Kofi', 'Esi', 'Yaw', 'Abena'];

void main() {
  Future<GlobalKey<NavigatorState>> open(
    WidgetTester tester,
    List<Widget> screens,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: const Scaffold(body: Text('Home')),
      ),
    );
    for (final screen in screens) {
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => screen),
      );
      await tester.pumpAndSettle();
    }
    return navigator;
  }

  group('a tournament', () {
    Tournament read(Json json) => Tournament.fromJson(json);

    test('can only start with an even number of players, from four', () {
      expect(
        read(tournamentOf(_six.sublist(0, 3))).startProblem,
        '1 more player needed',
      );
      expect(
        read(tournamentOf(_six.sublist(0, 5))).startProblem,
        'One player still needs a partner',
      );
      expect(read(tournamentOf(_six)).startProblem, isNull);
    });

    test('knows where this player stands', () {
      Standing after(List<Json> rounds, {String? table, int? champion}) => read(
        tournamentOf(
          _six,
          phase: 'PLAYING',
          rounds: rounds,
          myRoomCode: table,
          champion: champion,
        ),
      ).standing;
      Json round(Json match) => {
        'name': 'Semi-final',
        'matches': [match],
        'byeTeamId': 2,
      };
      expect(read(tournamentOf(_six)).standing, Standing.lobby);
      final playing = round(matchOf(0, 1, [3, 4]));
      expect(after([playing], table: 'TABLE'), Standing.playing);
      expect(
        after([
          round(matchOf(0, 1, [10, 4], 0)),
        ]),
        Standing.waiting,
      );
      expect(
        after([
          round(matchOf(0, 1, [4, 10], 1)),
        ]),
        Standing.out,
      );
      expect(
        after([
          round(matchOf(0, 1, [10, 4], 0)),
        ], champion: 0),
        Standing.champion,
      );
    });
  });

  testWidgets('the host picks a partner and starts', (tester) async {
    final server = FakeServer(tournament: tournamentOf(_six));
    await open(tester, [TournamentScreen(server: server)]);
    expect(find.text('6 of 16 players'), findsOneWidget);
    expect(find.text('Your partner'), findsOneWidget);

    await tester.ensureVisible(find.text('Esi'));
    await tester.tap(find.text('Esi'));
    await tester.pumpAndSettle();
    // The partner you already have cannot be chosen.
    await tester.tap(find.text('Ama'));
    await tester.tap(find.text('Start Tournament'));
    await tester.pumpAndSettle();
    expect(server.asked, ['partner Esi', 'start']);
  });

  testWidgets('the host waits for the last player to have a partner', (
    tester,
  ) async {
    final server = FakeServer(tournament: tournamentOf(_six.sublist(0, 5)));
    await open(tester, [TournamentScreen(server: server)]);
    expect(find.text('One player still needs a partner'), findsOneWidget);
    await tester.tap(find.text('Start Tournament'));
    expect(server.asked, isEmpty);
    expect(find.text('Open place'), findsOneWidget);
  });

  testWidgets('leaving asks first, unless there is nothing to lose', (
    tester,
  ) async {
    final server = FakeServer(tournament: tournamentOf(_six));
    await open(tester, [TournamentScreen(server: server)]);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Close tournament?'), findsOneWidget);
    expect(server.asked, isEmpty);

    final finished = FakeServer(
      tournament: tournamentOf(
        _six.sublist(0, 4),
        phase: 'FINISHED',
        champion: 1,
        rounds: [
          {
            'name': 'Final',
            'matches': [
              matchOf(0, 1, [4, 10], 1),
            ],
            'byeTeamId': null,
          },
        ],
      ),
    );
    await open(tester, [TournamentScreen(server: finished)]);
    expect(find.text('Kofi & Esi win the tournament'), findsOneWidget);
    await tester.tap(find.text('Back to lobby'));
    await tester.pumpAndSettle();
    expect(finished.asked, ['leave']);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a lost tournament closes its match too, but never the home '
      'screen', (tester) async {
    final server = FakeServer(
      tournament: tournamentOf(_six, phase: 'PLAYING', myRoomCode: 'ABCDE'),
      room: {
        ...waitingTeamTable(['You', 'Ama', 'Kofi', 'Esi']),
        'tournament': {'code': 'CUP42', 'roundName': 'Semi-final'},
      },
    );
    await open(tester, [
      TournamentScreen(server: server),
      MatchRoomScreen(session: server),
    ]);
    server.tournament.value = null;
    server.closed.add('Your last tournament has closed.');
    server.closed.add('Your last table has closed.');
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(TournamentScreen), findsNothing);
    expect(find.byType(MatchRoomScreen), findsNothing);
  });

  testWidgets('friends can be asked by code, accepted and removed', (
    tester,
  ) async {
    final server = FakeServer(
      friends: {
        'code': 'K7M2PQ',
        'friends': [
          {'id': 'ama', 'name': 'Ama', 'online': true},
        ],
        'incoming': [
          {'id': 'kofi', 'name': 'Kofi'},
        ],
        'outgoing': [
          {'id': 'esi', 'name': 'Esi'},
        ],
      },
    );
    await open(tester, [FriendsScreen(server: server)]);
    expect(find.text('Online'), findsOneWidget);

    // A code that is too short cannot be sent.
    await tester.enterText(find.byType(TextField), 'ab3');
    await tester.pump();
    await tester.tap(find.text('Send request'));
    await tester.enterText(find.byType(TextField), 'ab3d5f');
    await tester.pump();
    await tester.tap(find.text('Send request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Ama'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(server.asked, ['send AB3D5F', 'accept kofi', 'remove ama']);
  });

  testWidgets('only people who are not friends yet can be added', (
    tester,
  ) async {
    final server = FakeServer(
      tournament: tournamentOf(['You', 'Ama', 'Kofi', 'Esi']),
      friends: {
        'code': 'K7M2PQ',
        'friends': [
          {'id': 'Ama', 'name': 'Ama', 'online': true},
        ],
        'incoming': [
          {'id': 'Kofi', 'name': 'Kofi'},
        ],
        'outgoing': <Json>[],
      },
    );
    await open(tester, [TournamentScreen(server: server)]);
    expect(find.byType(ActionChip), findsNWidgets(2));
    await tester.ensureVisible(find.text('Accept Kofi'));
    await tester.tap(find.text('Accept Kofi'));
    await tester.pumpAndSettle();
    expect(server.asked, ['add Kofi']);
  });
}
