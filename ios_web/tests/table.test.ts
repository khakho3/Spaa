import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  canDealNextRound,
  ACE_RULES,
  aceSettings,
  deckSize,
  handHint,
  leadingPlay,
  legalCards,
  seatDirection,
  seatStatus,
  stakesFor,
  tableView,
  trickHeadline,
} from '../src/game/table.ts';
import type { Board, Card, Play, Player, Room, Trick } from '../src/game/types.ts';

const card = (rank: number, suit: string): Card => ({ id: `${rank}_${suit}`, rank, suit });
const play = (playerId: string, rank: number, suit: string): Play => ({
  playerId, playerName: playerId.toUpperCase(), card: card(rank, suit),
});
const players = (count: number): Player[] => Array.from({ length: count }, (_, seat) => ({
  id: `p${seat}`, name: `P${seat}`, seatIndex: seat, teamId: null, cardCount: 5, hand: null, connected: true, score: 0,
}));
const trick = (trickNumber: number, winner: Play, points = 0, comboName: string | null = null): Trick => ({
  trickNumber, winnerId: winner.playerId, winnerName: winner.playerName, winningCard: winner.card, points, comboName, plays: [winner],
});
const room = (overrides: Partial<Room>): Room => ({
  roomCode: 'ABCDE', hostId: 'p0', myPlayerId: 'p0', phase: 'TRICK_PLAY', gameMode: 'AI', scoringMode: 'INDIVIDUAL',
  maxPlayers: 4, targetScore: 10, roundNumber: 1, roundWinnerId: null, matchWinnerId: null, matchWinnerTeam: null,
  suddenDeath: false, teamScores: [0, 0], roundTeamPoints: [0, 0], dealIndex: 0, dealTotal: 0, dealFinalizing: false,
  dealSequenceNumber: 0, lastDealtPlayerId: null, lastDealtBatchSize: 0, players: players(4), boards: null,
  currentTrick: [], trickResults: [], trickNumber: 1, turnPlayerId: 'p0', turnReadyAt: null, shufflerId: null,
  cutterId: null, cutCount: null, ...overrides,
});
const board = (boardId: string, playerIds: string[], overrides: Partial<Board> = {}): Board => ({
  boardId, playerIds, phase: 'TRICK_PLAY', currentTurnPlayerId: playerIds[0]!, trickNumber: 1, currentTrick: [],
  roundTricks: [], roundResult: null, turnReadyAt: null, turnEndsAt: 5, ...overrides,
});

test('seats run clockwise from the viewer', () => {
  const around = (count: number, anchor: string) => players(count).map(({ id }) => seatDirection(players(count), id, anchor));
  assert.deepEqual(around(2, 'p0'), ['south', 'north']);
  assert.deepEqual(around(3, 'p0'), ['south', 'west', 'east']);
  assert.deepEqual(around(4, 'p0'), ['south', 'west', 'north', 'east']);
  assert.deepEqual(around(4, 'p2'), ['north', 'east', 'south', 'west']);
});

test('a card on its way is known, even to a player who has only just arrived', () => {
  const lead = play('p1', 9, 'CLUBS');
  const led = { currentTrick: [lead], turnPlayerId: 'p0' };
  assert.equal(tableView(room({ ...led, turnReadyAt: 9 })).inAir, lead);
  assert.equal(tableView(room(led)).inAir, null);
  assert.equal(tableView(room({ turnReadyAt: null })).inAir, null);
});

test('it is nobody\'s turn while the 2v2 cards are still being dealt', () => {
  const boards = { BOARD_1: board('BOARD_1', ['p0', 'p1']), BOARD_2: board('BOARD_2', ['p2', 'p3']) };
  assert.equal(tableView(room({ scoringMode: 'TEAM_2V2', phase: 'DEALING', boards })).myTurn, false);
  assert.equal(tableView(room({ scoringMode: 'TEAM_2V2', boards })).myTurn, true);
});

test('match point is announced, but never promised in 2v2', () => {
  const last = (overrides: Partial<Room>) => {
    const table = room({ targetScore: 1, trickNumber: 5, ...overrides });
    return stakesFor(table, tableView(table)).title;
  };
  assert.match(last({}), /match point/);
  const boards = { BOARD_1: board('BOARD_1', ['p0', 'p1'], { trickNumber: 5 }) };
  assert.doesNotMatch(last({ scoringMode: 'TEAM_2V2', boards }), /match point/);
});

test('an empty chair is explained, but the AI opponents of a solo match are not', () => {
  const [me, other] = players(2);
  const table = { myPlayerId: 'p0', gameMode: 'PRIVATE' };
  assert.equal(seatStatus(table, other!), null);
  assert.equal(seatStatus(table, { ...other!, connected: false }), 'Away');
  assert.equal(seatStatus(table, { ...other!, connected: false, autopilot: true }), 'AI playing');
  assert.equal(seatStatus({ ...table, gameMode: 'AI' }, { ...other!, autopilot: true }), null);
  assert.equal(seatStatus(table, { ...me!, connected: false }), null);
});

test('somebody can always deal the next round, even when an AI won the last one', () => {
  const table = { myPlayerId: 'p0', gameMode: 'PRIVATE', roundWinnerId: 'p1', players: players(2) };
  assert.equal(canDealNextRound(table), false);
  assert.equal(canDealNextRound({ ...table, roundWinnerId: 'p0' }), true);
  assert.equal(canDealNextRound({ ...table, gameMode: 'AI' }), true);
  const [me, other] = table.players;
  assert.equal(canDealNextRound({ ...table, players: [me!, { ...other!, autopilot: true }] }), true);
});

test('nobody has the turn while a card is in the air', () => {
  assert.equal(tableView(room({})).myTurn, true);
  const flying = tableView(room({ turnReadyAt: 123, turnEndsAt: 456 }));
  assert.deepEqual([flying.myTurn, flying.turnPlayerId, flying.turnEndsAt], [false, null, null]);
});

test('a finished trick stays on show without being counted twice', () => {
  const finished = trick(1, play('p1', 9, 'HEARTS'));
  const view = tableView(room({ phase: 'TRICK_RESOLVING', trickResults: [finished], currentTrick: finished.plays }));
  assert.equal(view.settled, finished);
  assert.deepEqual(view.plays, finished.plays);
  assert.deepEqual(view.earlier, []);
});

test('a player whose 2v2 board is done watches the other board', () => {
  const boards = {
    BOARD_1: board('BOARD_1', ['p0', 'p1'], { phase: 'WAITING_FOR_OTHER_BOARD' }),
    BOARD_2: board('BOARD_2', ['p2', 'p3']),
  };
  const watching = tableView(room({ boards }));
  assert.deepEqual([watching.boardId, watching.spectating, watching.myTurn], ['BOARD_2', true, false]);
  assert.equal(watching.anchorId, 'p2');
  boards.BOARD_2.phase = 'WAITING_FOR_OTHER_BOARD';
  const done = tableView(room({ boards }));
  assert.deepEqual([done.boardId, done.spectating], ['BOARD_1', false]);
});

test('hints match the cards the server will accept', () => {
  const hand = [card(9, 'HEARTS'), card(14, 'CLUBS')];
  const following = [play('p1', 8, 'HEARTS')];
  assert.deepEqual(legalCards(hand, following), [hand[0]]);
  assert.deepEqual(legalCards(hand, [play('p1', 8, 'SPADES')]), hand);
  assert.equal(handHint(tableView(room({ currentTrick: following })), hand), 'Follow suit: ♥\uFE0E Yet');
  assert.match(handHint(tableView(room({ currentTrick: [play('p1', 8, 'SPADES')] })), hand)!, /No ♠\uFE0E Spa left/);
  assert.equal(handHint(tableView(room({ turnPlayerId: 'p1' })), hand), null);
});

test('only a card of the led suit can be ahead', () => {
  assert.equal(leadingPlay([]), null);
  const plays = [play('p0', 9, 'HEARTS'), play('p1', 14, 'CLUBS'), play('p2', 11, 'HEARTS'), play('p3', 10, 'HEARTS')];
  assert.equal(leadingPlay(plays)?.playerId, 'p2');
});

test('the stakes explain that only the last trick scores', () => {
  const stakes = (overrides: Partial<Room>) => {
    const state = room(overrides);
    return stakesFor(state, tableView(state));
  };
  assert.equal(stakes({ trickNumber: 2 }).scoring, false);
  assert.match(stakes({ trickNumber: 4 }).detail, /starts a chain/);
  assert.match(stakes({ trickNumber: 5 }).detail, /6 = 3 points/);
  const chain = stakes({ trickNumber: 5, trickResults: [trick(4, play('p0', 6, 'CLUBS'))] });
  assert.match(chain.detail, /You are on a chain.*3 extra/);
  const nearlyDone = players(4).map((player) => ({ ...player, score: player.id === 'p2' ? 9 : 0 }));
  assert.match(stakes({ trickNumber: 5, players: nearlyDone }).detail, /takes the match for P2/);
});

test('headlines name the dry cards and chains', () => {
  assert.deepEqual(trickHeadline(trick(2, play('p0', 9, 'CLUBS')), 'p0'), { title: 'You win trick 2', points: 0, dry: false });
  assert.deepEqual(trickHeadline(trick(5, play('p1', 6, 'CLUBS'), 3), 'p0'), { title: 'Dry 6! P1 wins', points: 3, dry: true });
  assert.equal(trickHeadline(trick(5, play('p0', 6, 'CLUBS'), 5, '7-to-6'), 'p0').title, '7-to-6! You win');
  assert.equal(trickHeadline(trick(5, play('p0', 13, 'CLUBS'), 1), 'p0').title, 'You win the round');
});

test('the deck size follows the aces in it', () => {
  assert.deepEqual([deckSize({}), deckSize({ includeAceOfSpades: true }), deckSize({ includeAces: false })], [35, 36, 32]);
  for (const { rule, cards } of ACE_RULES) assert.equal(deckSize(aceSettings(rule)), cards);
});
