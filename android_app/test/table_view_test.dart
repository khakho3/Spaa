import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/game/room.dart';
import 'package:ghanaian_spa/game/table_view.dart';

Json card(int rank, String suit) => {
  'id': '${rank}_$suit',
  'rank': rank,
  'suit': suit,
};
Json play(int seat, int rank, String suit) => {
  'playerId': 'p$seat',
  'playerName': 'P$seat',
  'card': card(rank, suit),
};
Json trick(int number, Json winner, {int points = 0, String? comboName}) => {
  'trickNumber': number,
  'winnerId': winner['playerId'],
  'winnerName': winner['playerName'],
  'winningCard': winner['card'],
  'points': points,
  'comboName': comboName,
  'plays': [winner],
};
Json board(String id, List<int> seats, [Json changes = const {}]) => {
  'boardId': id,
  'playerIds': [for (final seat in seats) 'p$seat'],
  'phase': 'TRICK_PLAY',
  'currentTurnPlayerId': 'p${seats.first}',
  'trickNumber': 1,
  'currentTrick': <Json>[],
  'roundTricks': <Json>[],
  'turnEndsAt': 5,
  ...changes,
};
Room table([Json changes = const {}, int players = 4]) => Room.fromJson({
  'roomCode': 'ABCDE',
  'hostId': 'p0',
  'myPlayerId': 'p0',
  'phase': 'TRICK_PLAY',
  'gameMode': 'PRIVATE',
  'maxPlayers': players,
  'targetScore': 10,
  'roundNumber': 1,
  'trickNumber': 1,
  'turnPlayerId': 'p0',
  'players': [
    for (var seat = 0; seat < players; seat++)
      {
        'id': 'p$seat',
        'name': 'P$seat',
        'seatIndex': seat,
        'connected': true,
        'score': 0,
      },
  ],
  ...changes,
});

void main() {
  test('seats run clockwise from the viewer', () {
    List<TableSide> around(int count, String anchor) {
      final players = table({}, count).players;
      return [
        for (final player in players)
          sideOfSeat(players, playerId: player.id, anchorId: anchor),
      ];
    }

    const TableSide south = TableSide.south, west = TableSide.west;
    const TableSide north = TableSide.north, east = TableSide.east;
    expect(around(2, 'p0'), [south, north]);
    expect(around(3, 'p0'), [south, west, east]);
    expect(around(4, 'p0'), [south, west, north, east]);
    expect(around(4, 'p2'), [north, east, south, west]);
  });

  test('a card on its way is known, even to a player who just arrived', () {
    final led = {
      'currentTrick': [play(1, 9, 'CLUBS')],
    };
    final flying = TableView.of(table({...led, 'turnReadyAt': 9}));
    expect(flying.inAir, flying.plays.single);
    expect(flying.myTurn, isFalse);
    final landed = TableView.of(table(led));
    expect(landed.inAir, isNull);
    expect(landed.myTurn, isTrue);
  });

  test('it is nobody\'s turn while the 2v2 cards are still being dealt', () {
    final boards = {
      'BOARD_1': board('BOARD_1', [0, 1]),
      'BOARD_2': board('BOARD_2', [2, 3]),
    };
    TableView during(String phase) => TableView.of(
      table({'scoringMode': 'TEAM_2V2', 'phase': phase, 'boards': boards}),
    );
    expect(during('DEALING').myTurn, isFalse);
    expect(during('TRICK_PLAY').myTurn, isTrue);
  });

  test('a player whose 2v2 table is done watches the other one', () {
    final view = TableView.of(
      table({
        'scoringMode': 'TEAM_2V2',
        'boards': {
          'BOARD_1': board(
            'BOARD_1',
            [0, 1],
            {'phase': 'WAITING_FOR_OTHER_BOARD'},
          ),
          'BOARD_2': board('BOARD_2', [2, 3]),
        },
      }),
    );
    expect(view.spectating, isTrue);
    expect(view.players.map((player) => player.id), ['p2', 'p3']);
    expect(view.anchorId, 'p2');
    expect(view.turnPlayerId, 'p2');
    expect(view.myTurn, isFalse);
  });

  test('somebody can always deal the next round, even after an AI won', () {
    Room after(String mode, {bool autopilot = false}) => table({
      'gameMode': mode,
      'phase': 'ROUND_OVER',
      'roundWinnerId': 'p1',
      'players': [
        {'id': 'p0', 'name': 'P0', 'seatIndex': 0, 'connected': true},
        {
          'id': 'p1',
          'name': 'P1',
          'seatIndex': 1,
          'connected': !autopilot,
          'autopilot': autopilot,
        },
      ],
    });
    expect(canDealNextRound(after('PRIVATE')), isFalse);
    expect(canDealNextRound(after('PRIVATE', autopilot: true)), isTrue);
    expect(canDealNextRound(after('AI')), isTrue);
  });

  test('an empty chair is explained, but AI opponents are not', () {
    String? status(String mode, Json change) => seatStatus(
      table({'gameMode': mode}),
      TablePlayer.fromJson({
        'id': 'p1',
        'name': 'P1',
        'seatIndex': 1,
        ...change,
      }),
    );
    expect(status('PRIVATE', {'connected': true}), isNull);
    expect(status('PRIVATE', {'connected': false}), 'Away');
    expect(
      status('PRIVATE', {'connected': false, 'autopilot': true}),
      'AI playing',
    );
    expect(status('AI', {'connected': true, 'autopilot': true}), isNull);
  });

  test('the stakes explain that only the last trick scores', () {
    Stakes at(int number, [Json changes = const {}]) {
      final room = table({'trickNumber': number, ...changes});
      return stakesFor(room, TableView.of(room));
    }

    expect(at(1).scoring, isFalse);
    expect(at(1).detail, contains('No points yet'));
    expect(at(5).scoring, isTrue);
    final chain = at(5, {
      'trickResults': [trick(4, play(0, 7, 'HEARTS'))],
    });
    expect(chain.title, contains('chain'));
    expect(at(5, {'targetScore': 1}).title, contains('match point'));
    final team = at(5, {
      'targetScore': 1,
      'scoringMode': 'TEAM_2V2',
      'boards': {
        'BOARD_1': board('BOARD_1', [0, 1], {'trickNumber': 5}),
      },
    });
    expect(team.title, isNot(contains('match point')));
  });
}
