import type { Card, Play, Player, Room, Trick } from './types';

export type Direction = 'north' | 'east' | 'south' | 'west';

const TRICKS_PER_ROUND = 5;

export const rankLabel = (rank: number) =>
  ({ 14: 'A', 13: 'K', 12: 'Q', 11: 'J' })[rank] ?? String(rank);
/** \uFE0E asks for a plain sign. As an emoji, a black spade cannot be read on a dark table. */
export const suitLabel = (suit: string) =>
  ({ SPADES: '♠\uFE0E', HEARTS: '♥\uFE0E', CLUBS: '♣\uFE0E', DIAMONDS: '♦\uFE0E' })[suit] ?? '';
/** The names Spa players use for the suits. */
export const suitName = (suit: string) =>
  ({ SPADES: 'Spa', HEARTS: 'Yet', CLUBS: 'Krin', DIAMONDS: 'Kelo' })[suit] ?? '';
export const isRedSuit = (suit: string) => suit === 'HEARTS' || suit === 'DIAMONDS';
export const cardLabel = (card: Card) => `${rankLabel(card.rank)}${suitLabel(card.suit)}`;

/** Which aces are in the deck. */
export type AceRule = 'NONE' | 'NO_SPADE' | 'ALL';
type AceSettings = Pick<Room, 'includeAceOfSpades' | 'includeAces'>;
export const ACE_RULES: Array<{ rule: AceRule; title: string; cards: number }> = [
  { rule: 'NONE', title: 'No aces', cards: 32 },
  { rule: 'NO_SPADE', title: 'No A♠\uFE0E', cards: 35 },
  { rule: 'ALL', title: 'All aces', cards: 36 },
];
/** The usual deck, unless the table says otherwise. */
export const acesOf = (room: AceSettings) => ACE_RULES[room.includeAces === false ? 0 : room.includeAceOfSpades ? 2 : 1]!;
export const aceSettings = (rule: AceRule) => ({ includeAces: rule !== 'NONE', includeAceOfSpades: rule === 'ALL' });
export const deckSize = (room: AceSettings) => acesOf(room).cards;

export function legalCards(hand: Card[], plays: Play[]): Card[] {
  const ledSuit = plays[0]?.card.suit;
  const following = hand.filter((card) => card.suit === ledSuit);
  return following.length > 0 ? following : hand;
}

/** The play that would win the trick if it ended now. */
export function leadingPlay(plays: Play[]): Play | null {
  const ledSuit = plays[0]?.card.suit;
  return plays
    .filter((play) => play.card.suit === ledSuit)
    .reduce<Play | null>((best, play) => (best && best.card.rank > play.card.rank ? best : play), null);
}

export function nameOf(room: Pick<Room, 'players'>, id: string | null): string {
  return room.players.find((player) => player.id === id)?.name ?? 'Player';
}

/** Why someone else's seat is not being played by them right now, if it is not. */
export function seatStatus(room: Pick<Room, 'myPlayerId' | 'gameMode'>, player: Player): string | null {
  if (player.id === room.myPlayerId) return null;
  if (player.autopilot && room.gameMode !== 'AI') return 'AI playing';
  return player.connected ? null : 'Away';
}

/** The round's winner deals the next one. An AI cannot press the button, so anyone may do it for one. */
export function canDealNextRound(
  room: Pick<Room, 'myPlayerId' | 'gameMode' | 'roundWinnerId' | 'players'>,
): boolean {
  if (room.gameMode === 'AI' || room.roundWinnerId === room.myPlayerId) return true;
  return room.players.find((player) => player.id === room.roundWinnerId)?.autopilot === true;
}

/** Two-, three-, and four-player tables and both 2v2 boards, all described the same way. */
export interface TableView {
  boardId: string | null;
  players: Player[];
  /** The player drawn at the bottom of the table. */
  anchorId: string;
  trickNumber: number;
  /** Cards of the trick being played, or of the finished trick still on show. */
  plays: Play[];
  /** The latest of those cards while it is still on its way to the table. */
  inAir: Play | null;
  /** Tricks completed before that one. */
  earlier: Trick[];
  /** The finished trick on show, if any. */
  settled: Trick | null;
  /** Whose move it is; null while a card is in the air or a trick is on show. */
  turnPlayerId: string | null;
  turnEndsAt: number | null;
  myTurn: boolean;
  /** True while the player's own 2v2 board is done and they watch the other one. */
  spectating: boolean;
}

export function tableView(room: Room): TableView {
  const boards = Object.values(room.boards ?? {});
  const mine = boards.find((board) => board.playerIds.includes(room.myPlayerId));
  const other = boards.find((board) => board !== mine);
  const spectating =
    mine?.phase === 'WAITING_FOR_OTHER_BOARD' &&
    other !== undefined &&
    other.phase !== 'WAITING_FOR_OTHER_BOARD';
  const board = spectating ? other : mine;

  const phase = board?.phase ?? room.phase;
  const tricks = board?.roundTricks ?? room.trickResults ?? [];
  const settled = phase === 'TRICK_RESOLVING' ? tricks.at(-1) ?? null : null;
  const cardInFlight = (board ? board.turnReadyAt : room.turnReadyAt) != null;
  // The 2v2 tables are set up, and call themselves in play, before the deal has finished.
  const turnPlayerId = room.phase === 'TRICK_PLAY' && phase === 'TRICK_PLAY' && !cardInFlight
    ? (board ? board.currentTurnPlayerId : room.turnPlayerId)
    : null;
  const plays = settled ? settled.plays : board?.currentTrick ?? room.currentTrick ?? [];
  const seated = [...room.players].sort((a, b) => a.seatIndex - b.seatIndex);
  const players = board
    ? seated.filter((player) => board.playerIds.includes(player.id))
    : seated;
  return {
    boardId: board?.boardId ?? null,
    players,
    anchorId: players.some((player) => player.id === room.myPlayerId)
      ? room.myPlayerId
      : players[0]?.id ?? room.myPlayerId,
    trickNumber: board?.trickNumber ?? room.trickNumber,
    plays,
    inAir: cardInFlight ? plays.at(-1) ?? null : null,
    earlier: settled ? tricks.slice(0, -1) : tricks,
    settled,
    turnPlayerId,
    turnEndsAt: turnPlayerId === null ? null : (board ? board.turnEndsAt : room.turnEndsAt) ?? null,
    myTurn: turnPlayerId === room.myPlayerId,
    spectating,
  };
}

/** Seats run clockwise from the bottom of the table. */
export function seatDirection(players: Player[], playerId: string, anchorId: string): Direction {
  const seat = players.findIndex((player) => player.id === playerId);
  const anchor = players.findIndex((player) => player.id === anchorId);
  if (seat < 0 || anchor < 0) return 'north';
  const relative = (seat - anchor + players.length) % players.length;
  if (players.length === 2) return relative === 0 ? 'south' : 'north';
  if (players.length === 3) return (['south', 'west', 'east'] as const)[relative]!;
  return (['south', 'west', 'north', 'east'] as const)[relative]!;
}

export interface Stakes {
  title: string;
  detail: string;
  scoring: boolean;
}

/** Says what the current trick is worth, because only the last one scores. */
export function stakesFor(room: Room, view: TableView): Stakes {
  // In 2v2 the other table's points count too, so no single win can promise the match.
  const matchPoint = room.scoringMode === 'TEAM_2V2'
    ? []
    : view.players.filter((player) => room.targetScore - player.score <= 1);
  if (view.trickNumber < TRICKS_PER_ROUND - 1) {
    return {
      title: `Trick ${view.trickNumber} · set-up`,
      detail: 'No points yet. Save a low card for the last trick.',
      scoring: false,
    };
  }
  if (view.trickNumber === TRICKS_PER_ROUND - 1) {
    return {
      title: 'Trick 4 · win the lead',
      detail: 'The winner leads the last trick. A 6 or 7 here starts a chain.',
      scoring: false,
    };
  }
  const trickFour = view.earlier.find((trick) => trick.trickNumber === TRICKS_PER_ROUND - 1);
  const chainRank = trickFour?.winningCard?.rank ?? 14;
  if (trickFour && chainRank <= 7) {
    const holder = trickFour.winnerId === room.myPlayerId ? 'You are' : `${trickFour.winnerName} is`;
    return {
      title: 'Last trick · chain on',
      detail: `${holder} on a chain: win with a 6 or 7 for ${chainRank === 6 ? 3 : 2} extra.`,
      scoring: true,
    };
  }
  if (matchPoint.length > 0) {
    const names = matchPoint.map((player) => (player.id === room.myPlayerId ? 'you' : player.name));
    return {
      title: 'Last trick · match point',
      detail: `Any win here takes the match for ${names.join(' or ')}.`,
      scoring: true,
    };
  }
  return { title: 'Last trick · this one scores', detail: '6 = 3 points · 7 = 2 · 8 to A = 1', scoring: true };
}

/** One line telling the player what they may play, and why. */
export function handHint(view: TableView, hand: Card[]): string | null {
  if (!view.myTurn) return null;
  const led = view.plays[0]?.card.suit;
  if (!led) return 'You lead. Play any card.';
  const suit = `${suitLabel(led)} ${suitName(led)}`;
  return hand.some((card) => card.suit === led)
    ? `Follow suit: ${suit}`
    : `No ${suit} left. Play anything, but it cannot win.`;
}

/** The headline for a finished trick. */
export function trickHeadline(trick: Trick, myPlayerId: string): { title: string; points: number; dry: boolean } {
  const winner = trick.winnerId === myPlayerId ? 'You win' : `${trick.winnerName} wins`;
  if (trick.trickNumber < TRICKS_PER_ROUND) {
    return { title: `${winner} trick ${trick.trickNumber}`, points: 0, dry: false };
  }
  const rank = trick.winningCard?.rank ??
    trick.plays.find((play) => play.playerId === trick.winnerId)?.card.rank ?? 14;
  const style = trick.comboName ?? (rank === 6 ? 'Dry 6' : rank === 7 ? 'Dry 7' : null);
  return { title: style ? `${style}! ${winner}` : `${winner} the round`, points: trick.points, dry: rank <= 7 };
}
