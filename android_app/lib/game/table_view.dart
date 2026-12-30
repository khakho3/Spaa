import 'cards.dart';
import 'room.dart';

/// Where a player sits, seen from the bottom of the table.
enum TableSide { south, west, north, east }

/// Why someone else's seat is not being played by them right now, if it is not.
String? seatStatus(Room room, TablePlayer player) {
  if (player.id == room.myPlayerId) return null;
  if (player.autopilot && !room.isAiMatch) return 'AI playing';
  return player.connected ? null : 'Away';
}

/// The round's winner deals the next one. An AI cannot press the button, so
/// anyone may do it for one.
bool canDealNextRound(Room room) =>
    room.isAiMatch ||
    room.roundWinnerId == room.myPlayerId ||
    (room.playerWith(room.roundWinnerId)?.autopilot ?? false);

/// Two-, three-, and four-player tables and both 2v2 boards, all described the
/// same way.
class TableView {
  const TableView._({
    required this.board,
    required this.players,
    required this.anchorId,
    required this.trickNumber,
    required this.plays,
    required this.inAir,
    required this.earlier,
    required this.settled,
    required this.turnPlayerId,
    required this.turnEndsAt,
    required this.myTurn,
    required this.spectating,
  });

  factory TableView.of(Room room) {
    final mine = room.boards
        .where((board) => board.playerIds.contains(room.myPlayerId))
        .firstOrNull;
    final other = room.boards.where((board) => board != mine).firstOrNull;
    final spectating =
        mine != null && mine.isDone && other != null && !other.isDone;
    final board = spectating ? other : mine;

    final resolving = board == null
        ? room.phase == RoomPhase.trickResolving
        : board.phase == 'TRICK_RESOLVING';
    // The 2v2 tables are set up, and call themselves in play, before the deal has
    // finished.
    final playing =
        room.phase == RoomPhase.trickPlay &&
        (board == null || board.phase == 'TRICK_PLAY');
    final tricks = board?.roundTricks ?? room.trickResults;
    final settled = resolving ? tricks.lastOrNull : null;
    final readyAt = board == null ? room.turnReadyAt : board.turnReadyAt;
    final turnPlayerId = playing && readyAt == null
        ? board?.currentTurnPlayerId ?? room.turnPlayerId
        : null;
    final players = board == null
        ? room.players
        : [
            for (final player in room.players)
              if (board.playerIds.contains(player.id)) player,
          ];
    final plays = settled?.plays ?? board?.currentTrick ?? room.currentTrick;
    return TableView._(
      board: board,
      players: players,
      anchorId: players.any((player) => player.id == room.myPlayerId)
          ? room.myPlayerId
          : players.firstOrNull?.id ?? room.myPlayerId,
      trickNumber: board?.trickNumber ?? room.trickNumber,
      plays: plays,
      inAir: readyAt == null ? null : plays.lastOrNull,
      earlier: settled == null ? tricks : tricks.sublist(0, tricks.length - 1),
      settled: settled,
      turnPlayerId: turnPlayerId,
      turnEndsAt: turnPlayerId == null
          ? null
          : board == null
          ? room.turnEndsAt
          : board.turnEndsAt,
      myTurn: turnPlayerId == room.myPlayerId,
      spectating: spectating,
    );
  }

  /// The 2v2 board on show, or null at a single table.
  final TeamBoard? board;
  final List<TablePlayer> players;

  /// The player drawn at the bottom of the table.
  final String anchorId;
  final int trickNumber;

  /// Cards of the trick being played, or of the finished trick still on show.
  final List<Play> plays;

  /// The latest of those cards while it is still on its way to the table.
  final Play? inAir;

  /// Tricks completed before that one.
  final List<Trick> earlier;

  /// The finished trick on show, if any.
  final Trick? settled;

  /// Whose move it is; null while a card is in the air or a trick is on show.
  final String? turnPlayerId;
  final int? turnEndsAt;
  final bool myTurn;

  /// True while the player's own 2v2 board is done and they watch the other one.
  final bool spectating;

  TableSide sideOf(String playerId) =>
      sideOfSeat(players, playerId: playerId, anchorId: anchorId);
}

/// Seats run clockwise from the bottom of the table.
TableSide sideOfSeat(
  List<TablePlayer> players, {
  required String playerId,
  required String anchorId,
}) {
  final seat = players.indexWhere((player) => player.id == playerId);
  final anchor = players.indexWhere((player) => player.id == anchorId);
  if (seat < 0 || anchor < 0) return TableSide.north;
  final relative = (seat - anchor) % players.length;
  return switch (players.length) {
    2 => const [TableSide.south, TableSide.north][relative],
    3 => const [TableSide.south, TableSide.west, TableSide.east][relative],
    _ => TableSide.values[relative],
  };
}

typedef Stakes = ({String title, String detail, bool scoring});

/// Says what the current trick is worth, because only the last one scores.
Stakes stakesFor(Room room, TableView view) {
  if (view.trickNumber < tricksPerRound - 1) {
    return (
      title: 'Trick ${view.trickNumber} · set-up',
      detail: 'No points yet. Save a low card for the last trick.',
      scoring: false,
    );
  }
  if (view.trickNumber == tricksPerRound - 1) {
    return (
      title: 'Trick 4 · win the lead',
      detail: 'The winner leads the last trick. A 6 or 7 here starts a chain.',
      scoring: false,
    );
  }
  final trickFour = view.earlier
      .where((trick) => trick.trickNumber == tricksPerRound - 1)
      .firstOrNull;
  final chainRank = trickFour?.bestCard?.rank ?? 14;
  if (trickFour != null && chainRank <= 7) {
    final holder = trickFour.winnerId == room.myPlayerId
        ? 'You are'
        : '${trickFour.winnerName} is';
    return (
      title: 'Last trick · chain on',
      detail:
          '$holder on a chain: win with a 6 or 7 for ${chainRank == 6 ? 3 : 2} extra.',
      scoring: true,
    );
  }
  final matchPoint = [
    // In 2v2 the other table's points count too, so no single win can promise the
    // match.
    if (!room.isTeamGame)
      for (final player in view.players)
        if (room.targetScore - player.score <= 1)
          player.id == room.myPlayerId ? 'you' : player.name,
  ];
  if (matchPoint.isNotEmpty) {
    return (
      title: 'Last trick · match point',
      detail: 'Any win here takes the match for ${matchPoint.join(' or ')}.',
      scoring: true,
    );
  }
  return (
    title: 'Last trick · this one scores',
    detail: '6 = 3 points · 7 = 2 · 8 to A = 1',
    scoring: true,
  );
}

/// One line telling the player what they may play, and why.
String handHint(TableView view, List<SpaCard> hand) {
  if (view.plays.isEmpty) return 'You lead. Play any card.';
  final led = view.plays.first.card.suit;
  final suit = '${led.symbol} ${led.localName}';
  return hand.any((card) => card.suit == led)
      ? 'Follow suit: $suit'
      : 'No $suit left. Play anything, but it cannot win.';
}

typedef TrickHeadline = ({String title, int points, bool dry});

/// The headline for a finished trick.
TrickHeadline trickHeadline(Trick trick, String myPlayerId) {
  final winner = trick.winnerId == myPlayerId
      ? 'You win'
      : '${trick.winnerName} wins';
  if (trick.trickNumber < tricksPerRound) {
    return (title: '$winner trick ${trick.trickNumber}', points: 0, dry: false);
  }
  final rank = trick.bestCard?.rank ?? 14;
  final style =
      trick.comboName ??
      switch (rank) {
        6 => 'Dry 6',
        7 => 'Dry 7',
        _ => null,
      };
  return (
    title: style == null ? '$winner the round' : '$style! $winner',
    points: trick.points,
    dry: rank <= 7,
  );
}

String teamName(int? team) => 'Team ${team == 1 ? 'B' : 'A'}';
