import { randomInt } from 'node:crypto';

import { chooseCard } from './ai.js';
import {
  createDeck,
  legalCards,
  lowestCard,
  needsRedeal,
  trickFiveAward,
  winningPlay,
  type TrickFiveAward,
} from './cards.js';
import { timings } from './timing.js';
import type {
  BoardId,
  Card,
  DealBatch,
  MatchReport,
  MatchTally,
  Player,
  Rank,
  Room,
  RoomView,
  SubBoardState,
} from './types.js';

export class GameError extends Error {
  constructor(
    readonly code: string,
    message: string,
  ) {
    super(message);
  }
}

function compareCards(a: Card, b: Card): number {
  return a.rank - b.rank;
}

function teamForPlayer(room: Room, playerId: string): number | null {
  if (room.scoringMode !== 'TEAM_2V2') return null;
  const player = room.players.find((candidate) => candidate.id === playerId);
  return player?.teamId ?? null;
}

export function isAiPlayer(room: Room, playerId: string): boolean {
  return playerId.startsWith(`ai:${room.code}`);
}

/** True when the AI makes this seat's moves: an AI player, or a person who is not playing. */
export function isBotSeat(room: Room, playerId: string | null): boolean {
  if (playerId === null) return false;
  if (isAiPlayer(room, playerId)) return true;
  return room.players.find((player) => player.id === playerId)?.status !== 'PLAYING';
}

/** People still taking part, whether or not they are connected right now. */
export function humansPlaying(room: Room): Player[] {
  return room.players.filter((player) => !isBotSeat(room, player.id));
}

export function someoneIsHere(room: Room): boolean {
  return humansPlaying(room).some((player) => player.connected);
}

function turnDeadline(room: Room): number | null {
  return room.turnTimerSeconds === 0 ? null : Date.now() + room.turnTimerSeconds * 1_000;
}

/** Only private tables hurry a deck action: at a solo table nobody else is waiting. */
function actionDeadline(room: Room, limitMs: number): number | null {
  return room.gameMode === 'AI' ? null : Date.now() + limitMs;
}

export function prepareDeckCut(
  room: Room,
  shufflerId: string,
  cutterId: string,
): void {
  if (!room.players.some((player) => player.id === shufflerId) ||
      !room.players.some((player) => player.id === cutterId) ||
      shufflerId === cutterId) {
    throw new GameError('INVALID_DECK_CUT', 'Two different players are needed to cut the deck.');
  }

  room.deck = createDeck(room);
  room.shufflerId = shufflerId;
  room.cutterId = cutterId;
  room.cutCount = null;
  room.phase = 'SHUFFLING';
  room.shuffleToken += 1;
  room.shuffleEndsAt = Date.now() + timings.shuffle;
  room.actionEndsAt = null;
  room.cutEndsAt = null;
  room.reassemblyEndsAt = null;
  room.dealToken += 1;
  room.dealQueue = [];
  room.dealIndex = 0;
  room.dealFinalizing = false;
  room.dealEndsAt = null;
  room.lastDealtPlayerId = null;
  room.lastDealtBatchSize = 0;
  room.turnPlayerId = null;
  room.turnReadyAt = null;
  room.turnEndsAt = null;
  room.leadPlayerId = null;
  room.currentTrick = [];
  room.trickResults = [];
  room.pendingTrickWinnerId = null;
  room.boards = null;
  for (const player of room.players) player.hand = [];
}

export function finishShuffle(room: Room, token: number): void {
  if (room.phase !== 'SHUFFLING' || room.shuffleToken !== token) return;
  room.shuffleEndsAt = null;
  room.phase = 'CUT_DECK';
  room.actionEndsAt = actionDeadline(room, timings.deckActionLimit);
}

export function completeDeckCut(
  room: Room,
  cutterId: string,
  cutCount: number | null,
): void {
  if (room.phase !== 'CUT_DECK') {
    throw new GameError('CUT_NOT_ACTIVE', 'The deck is not waiting to be cut.');
  }
  if (room.cutterId !== cutterId) {
    throw new GameError('NOT_THE_CUTTER', 'Only the next player can tap or cut the deck.');
  }
  if (cutCount !== null &&
      (!Number.isSafeInteger(cutCount) || cutCount < 1 || cutCount >= room.deck.length)) {
    throw new GameError('INVALID_CUT', 'Choose a cut that leaves cards in both packets.');
  }

  room.cutCount = cutCount;
  room.phase = 'CUTTING_DECK';
  room.cutToken += 1;
  room.cutEndsAt = Date.now() + timings.deckCut;
  room.actionEndsAt = null;
  room.turnPlayerId = null;
  room.leadPlayerId = null;
}

export function finishDeckCut(room: Room, token: number): void {
  if (room.phase !== 'CUTTING_DECK' || room.cutToken !== token) return;
  room.cutEndsAt = null;
  if (room.cutCount === null) {
    const shufflerId = room.shufflerId;
    if (!shufflerId) throw new GameError('INVALID_DECK_CUT', 'The shuffler is missing.');
    dealRound(room, shufflerId, room.deck);
    return;
  }
  room.phase = 'REASSEMBLE_DECK';
  room.actionEndsAt = actionDeadline(room, timings.deckActionLimit);
}

export function completeDeckReassembly(room: Room, shufflerId: string): void {
  if (room.phase !== 'REASSEMBLE_DECK') {
    throw new GameError('REASSEMBLY_NOT_ACTIVE', 'The deck is not waiting to be reassembled.');
  }
  if (room.shufflerId !== shufflerId) {
    throw new GameError('NOT_THE_SHUFFLER', 'Only the shuffler can reassemble the deck.');
  }
  const cutCount = room.cutCount;
  if (cutCount === null || cutCount < 1 || cutCount >= room.deck.length) {
    throw new GameError('INVALID_DECK_CUT', 'The two card packets are invalid.');
  }

  // The lifted top packet is set aside; the shuffler puts the remaining packet on top.
  const finalDeck = [...room.deck.slice(cutCount), ...room.deck.slice(0, cutCount)];
  room.deck = finalDeck;
  room.phase = 'REASSEMBLING_DECK';
  room.reassemblyToken += 1;
  room.reassemblyEndsAt = Date.now() + timings.deckReassembly;
  room.actionEndsAt = null;
}

export function finishDeckReassembly(room: Room, token: number): void {
  if (room.phase !== 'REASSEMBLING_DECK' || room.reassemblyToken !== token) return;
  const shufflerId = room.shufflerId;
  if (!shufflerId) throw new GameError('INVALID_DECK_CUT', 'The shuffler is missing.');
  room.reassemblyEndsAt = null;
  dealRound(room, shufflerId, room.deck);
  room.cutCount = null;
}

export function chooseAiCut(room: Room, cutterId: string): number | null {
  if (room.phase !== 'CUT_DECK' || room.cutterId !== cutterId) {
    throw new GameError('NOT_THE_CUTTER', 'The AI does not own the cut.');
  }
  // Spa AI sometimes taps without cutting; otherwise it selects a cut point from the top.
  if (randomInt(100) < 20) return null;
  return randomInt(1, room.deck.length);
}

/** Picks a card for an AI seat using only what a person in that seat could see. */
export function chooseAiCard(room: Room, playerId: string, boardId?: BoardId): Card {
  const board = boardId ? room.boards?.[boardId] : undefined;
  const turnPlayerId = board ? board.currentTurnPlayerId : room.turnPlayerId;
  const player = room.players.find((candidate) => candidate.id === playerId);
  if (
    !player ||
    turnPlayerId !== playerId ||
    room.phase !== 'TRICK_PLAY' ||
    (board && board.phase !== 'TRICK_PLAY')
  ) {
    throw new GameError('NOT_AI_TURN', 'The AI does not own the current turn.');
  }
  if (player.hand.length === 0) throw new GameError('EMPTY_HAND', 'The AI has no cards to play.');

  const otherBoard = board && Object.values(room.boards!).find((other) => other !== board);
  return chooseCard(
    {
      hand: player.hand,
      plays: board ? board.currentTrick : room.currentTrick,
      trickNumber: board ? board.trickNumber : room.trickNumber,
      tricks: board ? board.roundTricks : room.trickResults,
      otherSeenCards: otherBoard
        ? [...otherBoard.roundTricks.flatMap((trick) => trick.plays), ...otherBoard.currentTrick]
            .map((play) => play.card)
        : [],
      turnOrder: turnOrderFrom(room, playerId, board),
      pointsNeeded: Object.fromEntries(
        room.players.map((candidate) => {
          const teamId = teamForPlayer(room, candidate.id);
          const score = teamId === null ? candidate.score : room.teamScores[teamId] ?? 0;
          return [candidate.id, Math.max(1, room.targetScore - score)];
        }),
      ),
      includeAceOfSpades: room.includeAceOfSpades,
      includeAces: room.includeAces,
    },
    room.aiDifficulty,
  );
}

/** Play runs anticlockwise, so each turn passes to the previous seat. */
function turnOrderFrom(room: Room, playerId: string, board?: SubBoardState): string[] {
  if (board) return [playerId, ...board.playerIds.filter((id) => id !== playerId)];
  const count = room.players.length;
  const start = room.players.findIndex((player) => player.id === playerId);
  return room.players.map((_, offset) => room.players[(start - offset + count) % count]!.id);
}

/** Plays the waiting move of any AI seat. Humans and unfinished card flights are left alone. */
export function playAiTurns(room: Room): void {
  if (room.phase !== 'TRICK_PLAY') return;
  if (room.boards) {
    for (const boardId of ['BOARD_1', 'BOARD_2'] as const) {
      const board = room.boards[boardId];
      if (
        board.phase === 'TRICK_PLAY' &&
        board.turnReadyAt === null &&
        isBotSeat(room, board.currentTurnPlayerId)
      ) {
        const playerId = board.currentTurnPlayerId;
        playCard(room, playerId, chooseAiCard(room, playerId, boardId).id, boardId);
      }
    }
    return;
  }
  const playerId = room.turnPlayerId;
  if (playerId !== null && room.turnReadyAt === null && isBotSeat(room, playerId)) {
    // AI moves pass through the same ownership, turn, and follow-suit checks.
    playCard(room, playerId, chooseAiCard(room, playerId).id);
  }
}

export function dealRound(
  room: Room,
  starterId: string,
  deck = createDeck(room),
): void {
  const starterIndex = room.players.findIndex((player) => player.id === starterId);
  if (starterIndex < 0) throw new GameError('NOT_IN_ROOM', 'The shuffler is not seated.');
  let dealOrder: Room['players'];
  if (room.scoringMode === 'TEAM_2V2') {
    room.boards = createDualBoards(room, starterId);
    dealOrder = [
      ...room.boards.BOARD_1.playerIds,
      ...room.boards.BOARD_2.playerIds,
    ].map((playerId) => room.players.find((player) => player.id === playerId)!) ;
  } else {
    // The cutter (clockwise after the dealer) receives the first packet.
    const firstRecipientIndex = (starterIndex + 1) % room.players.length;
    dealOrder = room.players.map(
      (_, offset) => room.players[(firstRecipientIndex + offset) % room.players.length]!,
    );
  }
  for (const player of dealOrder) player.hand = [];
  const dealQueue: DealBatch[] = [];
  if (room.scoringMode === 'TEAM_2V2' && room.boards) {
    // Deal Board 1's pair completely before dealing Board 2 from the same deck.
    for (const boardId of ['BOARD_1', 'BOARD_2'] as const) {
      const boardPlayers = room.boards[boardId].playerIds;
      for (const cardsPerPlayer of [3, 2]) {
        for (const playerId of boardPlayers) {
          dealQueue.push({ playerId, count: cardsPerPlayer as 2 | 3 });
        }
      }
    }
  } else {
    // Match the table rhythm: a three-card packet to each seat, then a two-card packet.
    for (const cardsPerPlayer of [3, 2]) {
      for (const player of dealOrder) {
        dealQueue.push({ playerId: player.id, count: cardsPerPlayer as 2 | 3 });
      }
    }
  }
  room.deck = [...deck];
  room.phase = 'DEALING_CARDS';
  room.dealToken += 1;
  room.dealQueue = dealQueue;
  room.dealIndex = 0;
  room.dealFinalizing = false;
  room.dealSequenceNumber = 0;
  room.lastDealtPlayerId = null;
  room.lastDealtBatchSize = 0;
  room.dealEndsAt = Date.now() + timings.dealLeadIn;
  room.trickNumber = 1;
  room.roundStarterId = starterId;
  room.leadPlayerId = null;
  room.turnPlayerId = null;
  room.turnReadyAt = null;
  room.currentTrick = [];
  room.trickResults = [];
  room.lastRoundPoints = 0;
  room.roundWinnerId = null;
  room.pendingTrickWinnerId = null;
}

function createDualBoards(room: Room, starterId: string): Record<BoardId, SubBoardState> {
  if (room.players.length !== 4) {
    throw new GameError('TEAM_MODE_REQUIRES_FOUR', 'Two 2v2 boards need four players.');
  }
  const bySeat = [...room.players].sort((a, b) => a.seatIndex - b.seatIndex);
  if (bySeat.some((player, seat) => player.seatIndex !== seat)) {
    throw new GameError('SEATS_NOT_READY', 'Every seat must be filled before dealing two boards.');
  }
  const boardPlayerIds: Record<BoardId, [string, string]> = {
    BOARD_1: [bySeat[0]!.id, bySeat[1]!.id],
    BOARD_2: [bySeat[2]!.id, bySeat[3]!.id],
  };
  const dealerIndex = bySeat.findIndex((player) => player.id === starterId);
  if (dealerIndex < 0) throw new GameError('ROOM_NOT_READY', 'The dealer is missing.');

  const makeBoard = (boardId: BoardId): SubBoardState => {
    const playerIds = boardPlayerIds[boardId];
    let firstLeaderId = playerIds[0];
    for (let offset = 1; offset <= bySeat.length; offset += 1) {
      const candidate = bySeat[(dealerIndex - offset + bySeat.length) % bySeat.length]!;
      if (playerIds.includes(candidate.id)) {
        firstLeaderId = candidate.id;
        break;
      }
    }
    return {
      boardId,
      playerIds,
      phase: 'TRICK_PLAY',
      currentTurnPlayerId: firstLeaderId,
      trickNumber: 1,
      ledSuit: null,
      currentTrick: [],
      roundTricks: [],
      roundResult: null,
      turnReadyAt: null,
      turnEndsAt: null,
      turnToken: 0,
      resolutionToken: 0,
      pendingTrickWinnerId: null,
    };
  };

  return { BOARD_1: makeBoard('BOARD_1'), BOARD_2: makeBoard('BOARD_2') };
}

export function dealNextBatch(room: Room, token: number): void {
  if (room.phase !== 'DEALING_CARDS' || room.dealToken !== token) return;
  if (room.dealFinalizing) {
    finishDeal(room);
    return;
  }

  const batch = room.dealQueue[room.dealIndex];
  if (!batch) return;
  const player = room.players.find((candidate) => candidate.id === batch.playerId);
  if (!player) throw new GameError('ROOM_NOT_READY', 'A dealt seat is missing.');
  const cards = room.deck.splice(0, batch.count);
  if (cards.length !== batch.count) throw new GameError('DECK_EMPTY', 'The deck ran out while dealing.');
  player.hand.push(...cards);
  room.dealIndex += 1;
  room.dealSequenceNumber += 1;
  room.lastDealtPlayerId = player.id;
  room.lastDealtBatchSize = batch.count;

  if (room.dealIndex === room.dealQueue.length) {
    const invalidHand = room.players.some((candidate) =>
      candidate.hand.length !== 5 || needsRedeal(candidate.hand),
    );
    if (invalidHand) {
      room.redealCount += 1;
      const dealerIndex = room.players.findIndex((candidate) => candidate.id === room.roundStarterId);
      const nextPlayer = room.players[(dealerIndex + 1) % room.players.length]!;
      prepareDeckCut(room, room.roundStarterId, nextPlayer.id);
      return;
    }
    sortHands(room.players);
    room.dealFinalizing = true;
    room.dealEndsAt = Date.now() + timings.dealSettle;
    return;
  }

  room.dealEndsAt = Date.now() + timings.dealBatch;
}

function finishDeal(room: Room): void {
  const dealerIndex = room.players.findIndex((player) => player.id === room.roundStarterId);
  if (dealerIndex < 0) throw new GameError('ROOM_NOT_READY', 'The dealer is missing.');
  const openingLeader = room.players[(dealerIndex - 1 + room.players.length) % room.players.length]!;
  if (room.boards) {
    for (const board of Object.values(room.boards)) {
      board.phase = 'TRICK_PLAY';
      board.turnEndsAt = turnDeadline(room);
      board.turnToken += 1;
    }
  }
  room.phase = 'TRICK_PLAY';
  room.roundNumber += 1;
  room.trickNumber = 1;
  room.leadPlayerId = openingLeader.id;
  room.turnPlayerId = openingLeader.id;
  room.turnReadyAt = null;
  room.turnEndsAt = turnDeadline(room);
  room.dealFinalizing = false;
  room.dealEndsAt = null;
}

function sortHands(players: Room['players']): void {
  for (const player of players) {
    player.hand.sort((a, b) =>
      a.suit === b.suit ? compareCards(a, b) : a.suit.localeCompare(b.suit),
    );
  }
}

export function playCard(room: Room, playerId: string, cardId: string, boardId?: BoardId): void {
  if (room.scoringMode === 'TEAM_2V2') {
    if (!boardId) throw new GameError('BOARD_REQUIRED', 'Choose the board you are playing on.');
    playCardOnBoard(room, boardId, playerId, cardId);
    return;
  }
  if (room.phase !== 'TRICK_PLAY') {
    throw new GameError('GAME_NOT_ACTIVE', 'The game is not accepting a card play.');
  }
  if (room.turnPlayerId !== playerId) {
    throw new GameError('NOT_YOUR_TURN', 'It is not your turn.');
  }
  if (room.turnReadyAt !== null) {
    throw new GameError('CARD_IN_FLIGHT', 'Wait for the card to reach the middle before playing.');
  }

  const player = room.players.find((candidate) => candidate.id === playerId);
  if (!player) throw new GameError('NOT_IN_ROOM', 'You are not seated in this room.');

  const cardIndex = player.hand.findIndex((card) => card.id === cardId);
  if (cardIndex < 0) {
    throw new GameError('CARD_NOT_IN_HAND', 'That card is not in your hand.');
  }

  const card = player.hand[cardIndex]!;
  const ledSuit = room.currentTrick[0]?.card.suit;
  if (ledSuit && card.suit !== ledSuit && player.hand.some((held) => held.suit === ledSuit)) {
    throw new GameError('MUST_FOLLOW_SUIT', 'Play a card in the suit that was led.');
  }

  player.hand.splice(cardIndex, 1);
  room.currentTrick.push({ playerId, playerName: player.name, card });

  if (room.currentTrick.length < room.players.length) {
    const currentIndex = room.players.findIndex((candidate) => candidate.id === playerId);
    room.turnPlayerId = room.players[(currentIndex - 1 + room.players.length) % room.players.length]!.id;
    room.turnReadyAt = Date.now() + timings.cardFlight;
    room.turnEndsAt = null;
    return;
  }

  const best = winningPlay(room.currentTrick);
  const winner = room.players.find((candidate) => candidate.id === best.playerId)!;
  const award = awardFor(room.trickNumber, room.trickResults, winner.id, best.card.rank);

  room.trickResults.push({
    trickNumber: room.trickNumber,
    winnerId: winner.id,
    winnerName: winner.name,
    winningCard: best.card,
    ...award,
    plays: room.currentTrick.map((play) => ({ ...play, card: { ...play.card } })),
  });

  room.pendingTrickWinnerId = winner.id;
  room.resolutionToken += 1;
  room.phase = 'TRICK_RESOLVING';
  room.turnPlayerId = null;
  room.turnReadyAt = null;
  room.turnEndsAt = null;
  if (room.trickNumber === 5) {
    winner.score += award.points;
    room.lastRoundPoints = award.points;
    room.roundWinnerId = winner.id;
    tallyRoundWin(room, winner.id, best.card.rank, award);
  }
}

/** Tricks 1-4 score nothing; Trick 5 scores, plus any chain from the same player's Trick 4. */
function awardFor(
  trickNumber: number,
  earlierTricks: Room['trickResults'],
  winnerId: string,
  rank: Rank,
): TrickFiveAward {
  if (trickNumber !== 5) return { points: 0, chainBonus: 0, comboName: null };
  const trickFour = earlierTricks.find((result) => result.trickNumber === 4);
  return trickFiveAward(
    rank,
    trickFour && trickFour.winnerId === winnerId ? trickFour.winningCard.rank : null,
  );
}

function tallyRoundWin(room: Room, winnerId: string, rank: Rank, award: TrickFiveAward): void {
  const tally = (room.tallies[winnerId] ??= emptyTally());
  tally.roundsWon += 1;
  tally.points += award.points;
  tally.bestRound = Math.max(tally.bestRound, award.points);
  if (rank === 6) tally.dry6 += 1;
  if (rank === 7) tally.dry7 += 1;
  if (award.chainBonus > 0) tally.chains += 1;
  if (award.comboName === 'Double 6') tally.doubleSixes += 1;
}

function emptyTally(): MatchTally {
  return {
    roundsWon: 0, points: 0, dry6: 0, dry7: 0, chains: 0, doubleSixes: 0, bestRound: 0,
  };
}

function playCardOnBoard(room: Room, boardId: BoardId, playerId: string, cardId: string): void {
  if (room.phase !== 'TRICK_PLAY' || !room.boards) {
    throw new GameError('GAME_NOT_ACTIVE', 'The game is not accepting a card play.');
  }
  const board = room.boards[boardId];
  if (board.phase !== 'TRICK_PLAY' || !board.playerIds.includes(playerId)) {
    throw new GameError('NOT_ON_BOARD', 'You are not playing on this active board.');
  }
  if (board.currentTurnPlayerId !== playerId) {
    throw new GameError('NOT_YOUR_TURN', 'It is not your turn on this board.');
  }
  if (board.turnReadyAt !== null) {
    throw new GameError('CARD_IN_FLIGHT', 'Wait for the card to reach the middle before playing.');
  }
  const player = room.players.find((candidate) => candidate.id === playerId);
  if (!player) throw new GameError('NOT_IN_ROOM', 'You are not seated in this room.');
  const cardIndex = player.hand.findIndex((card) => card.id === cardId);
  if (cardIndex < 0) throw new GameError('CARD_NOT_IN_HAND', 'That card is not in your hand.');

  const card = player.hand[cardIndex]!;
  if (board.ledSuit && card.suit !== board.ledSuit && player.hand.some((held) => held.suit === board.ledSuit)) {
    throw new GameError('MUST_FOLLOW_SUIT', 'Play a card in the suit that was led on this board.');
  }
  player.hand.splice(cardIndex, 1);
  board.currentTrick.push({ playerId, playerName: player.name, card });
  if (board.currentTrick.length === 1) board.ledSuit = card.suit;
  board.turnToken += 1;

  if (board.currentTrick.length < 2) {
    board.currentTurnPlayerId = board.playerIds.find((id) => id !== playerId)!;
    board.turnReadyAt = Date.now() + timings.cardFlight;
    board.turnEndsAt = null;
    return;
  }

  const winnerPlay = winningPlay(board.currentTrick);
  const winner = room.players.find((candidate) => candidate.id === winnerPlay.playerId)!;
  const award = awardFor(board.trickNumber, board.roundTricks, winner.id, winnerPlay.card.rank);

  board.roundTricks.push({
    trickNumber: board.trickNumber,
    winnerId: winner.id,
    winnerName: winner.name,
    winningCard: winnerPlay.card,
    ...award,
    plays: board.currentTrick.map((play) => ({ ...play, card: { ...play.card } })),
  });
  board.pendingTrickWinnerId = winner.id;
  board.phase = 'TRICK_RESOLVING';
  board.turnReadyAt = null;
  board.turnEndsAt = null;
  board.resolutionToken += 1;

  if (board.trickNumber === 5) {
    const teamId = winner.teamId;
    if (teamId === null) throw new GameError('TEAM_ASSIGNMENT_MISSING', 'This board winner has no team.');
    const reason = award.comboName ?? (winnerPlay.card.rank === 6
      ? 'Dry 6'
      : winnerPlay.card.rank === 7 ? 'Dry 7' : '8-Ace');
    board.roundResult = {
      winnerPlayerId: winner.id,
      winnerTeamId: teamId as 0 | 1,
      points: award.points,
      reason,
    };
    tallyRoundWin(room, winner.id, winnerPlay.card.rank, award);
  }
}

export function resolveBoardTrick(room: Room, boardId: BoardId, token: number): void {
  const board = room.boards?.[boardId];
  if (room.phase !== 'TRICK_PLAY' || !board || board.phase !== 'TRICK_RESOLVING' || board.resolutionToken !== token) return;
  const winnerId = board.pendingTrickWinnerId;
  if (!winnerId) return;

  board.currentTrick = [];
  board.ledSuit = null;
  board.pendingTrickWinnerId = null;
  board.turnToken += 1;
  board.turnReadyAt = null;
  if (board.trickNumber === 5) {
    board.phase = 'WAITING_FOR_OTHER_BOARD';
    board.turnEndsAt = null;
    checkBothBoardsFinished(room);
    return;
  }
  board.trickNumber += 1;
  board.currentTurnPlayerId = winnerId;
  board.phase = 'TRICK_PLAY';
  board.turnReadyAt = null;
  board.turnEndsAt = turnDeadline(room);
}

/** A played card has landed: unlock the next turn and start its clock. */
export function finishCardFlight(room: Room, boardId?: BoardId): void {
  const turn = boardId ? room.boards?.[boardId] : room;
  if (!turn || turn.turnReadyAt === null) return;
  turn.turnReadyAt = null;
  turn.turnEndsAt = turnDeadline(room);
}

export function timeoutTurn(room: Room, playerId: string): void {
  if (
    room.phase !== 'TRICK_PLAY' ||
    room.turnPlayerId !== playerId ||
    room.turnReadyAt !== null
  ) return;
  const player = room.players.find((candidate) => candidate.id === playerId);
  if (!player || player.hand.length === 0) return;
  playCard(room, playerId, lowestCard(legalCards(player.hand, room.currentTrick)).id);
}

export function timeoutBoardTurn(room: Room, boardId: BoardId, playerId: string): void {
  const board = room.boards?.[boardId];
  if (
    room.phase !== 'TRICK_PLAY' ||
    !board ||
    board.phase !== 'TRICK_PLAY' ||
    board.currentTurnPlayerId !== playerId ||
    board.turnReadyAt !== null
  ) return;
  const player = room.players.find((candidate) => candidate.id === playerId);
  if (!player) return;
  const fallbackCard = lowestCard(legalCards(player.hand, board.currentTrick));
  playCardOnBoard(room, boardId, playerId, fallbackCard.id);
}

export function checkBothBoardsFinished(room: Room): void {
  if (room.phase !== 'TRICK_PLAY' || !room.boards) return;
  const boards = Object.values(room.boards);
  if (boards.some((board) => board.phase !== 'WAITING_FOR_OTHER_BOARD' || !board.roundResult)) return;

  const points: [number, number] = [0, 0];
  for (const board of boards) {
    const result = board.roundResult!;
    points[result.winnerTeamId] += result.points;
  }
  room.roundTeamPoints = points;
  room.teamScores[0] += points[0];
  room.teamScores[1] += points[1];
  room.lastRoundPoints = points[0] + points[1];

  const roundWinningTeam = points[0] === points[1] ? null : points[0] > points[1] ? 0 : 1;
  const chosenRoundBoard = roundWinningTeam === null
    ? null
    : boards
        .filter((board) => board.roundResult?.winnerTeamId === roundWinningTeam)
        .sort((a, b) => (b.roundResult?.points ?? 0) - (a.roundResult?.points ?? 0))[0];
  room.roundWinnerId = chosenRoundBoard?.roundResult?.winnerPlayerId ?? room.roundStarterId;

  const reachedA = room.teamScores[0] >= room.targetScore;
  const reachedB = room.teamScores[1] >= room.targetScore;
  if (room.suddenDeath) {
    if (room.teamScores[0] !== room.teamScores[1]) {
      room.matchWinnerTeam = room.teamScores[0] > room.teamScores[1] ? 0 : 1;
      const winnerBoard = boards.find((board) => board.roundResult?.winnerTeamId === room.matchWinnerTeam);
      room.matchWinnerId = winnerBoard?.roundResult?.winnerPlayerId ?? room.roundWinnerId;
      room.phase = 'MATCH_OVER';
    } else {
      room.phase = 'ROUND_OVER';
    }
  } else if (reachedA && reachedB) {
    if (room.teamScores[0] === room.teamScores[1]) {
      room.suddenDeath = true;
      room.phase = 'ROUND_OVER';
    } else {
      room.matchWinnerTeam = room.teamScores[0] > room.teamScores[1] ? 0 : 1;
      const winnerBoard = boards.find((board) => board.roundResult?.winnerTeamId === room.matchWinnerTeam);
      room.matchWinnerId = winnerBoard?.roundResult?.winnerPlayerId ?? room.roundWinnerId;
      room.phase = 'MATCH_OVER';
    }
  } else if (reachedA || reachedB) {
    room.matchWinnerTeam = reachedA ? 0 : 1;
    const winnerBoard = boards.find((board) => board.roundResult?.winnerTeamId === room.matchWinnerTeam);
    room.matchWinnerId = winnerBoard?.roundResult?.winnerPlayerId ?? room.roundWinnerId;
    room.phase = 'MATCH_OVER';
  } else {
    room.phase = 'ROUND_OVER';
  }

  room.leadPlayerId = room.phase === 'ROUND_OVER' ? room.roundWinnerId : null;
  room.turnPlayerId = null;
  room.currentTrick = [];
  room.pendingTrickWinnerId = null;
  closeRound(room);
}

/** Starts the wait for the next deal, or writes the report of a finished match. */
function closeRound(room: Room): void {
  if (room.phase === 'ROUND_OVER') {
    room.actionEndsAt = actionDeadline(room, timings.nextRoundLimit);
  } else if (room.phase === 'MATCH_OVER') {
    room.matchReport = buildMatchReport(room);
  }
}

function buildMatchReport(room: Room): MatchReport {
  return {
    matchNumber: room.matchNumber,
    rounds: room.roundNumber,
    durationSeconds: Math.round((Date.now() - (room.matchStartedAt ?? Date.now())) / 1_000),
    players: room.players.map((player) => {
      const teamId = teamForPlayer(room, player.id);
      return {
        ...(room.tallies[player.id] ?? emptyTally()),
        playerId: player.id,
        name: player.name,
        teamId,
        score: teamId === null ? player.score : room.teamScores[teamId] ?? 0,
        won: teamId === null
          ? player.id === room.matchWinnerId
          : teamId === room.matchWinnerTeam,
      };
    }),
  };
}

export function resolveTrick(room: Room, token: number): void {
  if (room.phase !== 'TRICK_RESOLVING' || room.resolutionToken !== token) return;
  const winnerId = room.pendingTrickWinnerId;
  if (!winnerId) return;
  room.turnReadyAt = null;
  room.turnEndsAt = null;

  if (room.trickNumber === 5) {
    const winner = room.players.find((player) => player.id === winnerId)!;
    const reachedTarget = winner.score >= room.targetScore;
    room.phase = reachedTarget ? 'MATCH_OVER' : 'ROUND_OVER';
    room.matchWinnerId = reachedTarget ? winner.id : null;
    room.matchWinnerTeam = null;
    room.leadPlayerId = reachedTarget ? null : winner.id;
    room.turnPlayerId = null;
    closeRound(room);
  } else {
    room.trickNumber += 1;
    room.leadPlayerId = winnerId;
    room.turnPlayerId = winnerId;
    room.phase = 'TRICK_PLAY';
    room.turnEndsAt = turnDeadline(room);
  }
  room.currentTrick = [];
  room.pendingTrickWinnerId = null;
}

/*
 * The trick stays face-up in TRICK_RESOLVING. The server calls resolveTrick
 * after the display pause; the token makes old timers harmless.
 */

export function nextRound(room: Room, playerId: string): void {
  if (room.phase !== 'ROUND_OVER') {
    throw new GameError('ROUND_NOT_OVER', 'The current round is still in progress.');
  }
  // The winner still deals; when the AI holds that seat, any person may ask it to.
  if (playerId !== room.roundWinnerId && !isBotSeat(room, room.roundWinnerId)) {
    throw new GameError('ROUND_WINNER_ONLY', 'The player who won the round deals the next hand.');
  }
  const starterIndex = room.players.findIndex((player) => player.id === room.roundWinnerId);
  if (starterIndex < 0) throw new GameError('ROOM_NOT_READY', 'The round winner is missing.');
  const nextStarter = room.players[starterIndex]!;
  const nextCutter = room.players[(starterIndex + 1) % room.players.length]!;
  room.redealCount = 0;
  room.roundTeamPoints = [0, 0];
  room.boards = null;
  prepareDeckCut(room, nextStarter.id, nextCutter.id);
}

/** Starts another match at the same table. The last round's winner deals first. */
export function startRematch(room: Room): void {
  if (room.phase !== 'MATCH_OVER') {
    throw new GameError('MATCH_NOT_OVER', 'The current match is still in progress.');
  }
  const dealerIndex = Math.max(
    0,
    room.players.findIndex((player) => player.id === room.roundWinnerId),
  );
  for (const player of room.players) {
    player.score = 0;
    // Anyone who did not ask for this match has the AI play for them until they return.
    if (!isBotSeat(room, player.id) && !room.rematchVotes.includes(player.id)) {
      player.status = 'SITTING_OUT';
    }
  }
  room.matchNumber += 1;
  room.matchStartedAt = Date.now();
  room.tallies = {};
  room.matchReport = null;
  room.matchRecorded = false;
  room.rematchVotes = [];
  room.roundNumber = 0;
  room.redealCount = 0;
  room.lastRoundPoints = 0;
  room.roundWinnerId = null;
  room.matchWinnerId = null;
  room.matchWinnerTeam = null;
  room.teamScores = [0, 0];
  room.roundTeamPoints = [0, 0];
  room.suddenDeath = false;
  prepareDeckCut(
    room,
    room.players[dealerIndex]!.id,
    room.players[(dealerIndex + 1) % room.players.length]!.id,
  );
}

/** The people whose agreement a rematch needs: everyone still seated and connected. */
export function rematchVoters(room: Room): string[] {
  return humansPlaying(room).filter((player) => player.connected).map((player) => player.id);
}

/**
 * With the turn timer off, a disconnected player would stall the table forever.
 * Give that one turn a deadline, and lift it as soon as the player is back.
 */
export function syncAwayTurnDeadline(room: Room): void {
  if (room.turnTimerSeconds !== 0 || room.phase !== 'TRICK_PLAY') return;
  const deadline = (playerId: string | null, turnReadyAt: number | null, current: number | null) => {
    const player = room.players.find((candidate) => candidate.id === playerId);
    const isAway = player && !player.connected && !isBotSeat(room, player.id);
    if (!isAway || turnReadyAt !== null || !someoneIsHere(room)) return null;
    return current ?? Date.now() + timings.awayTurnLimit;
  };
  if (room.boards) {
    for (const board of Object.values(room.boards)) {
      if (board.phase !== 'TRICK_PLAY') continue;
      board.turnEndsAt = deadline(board.currentTurnPlayerId, board.turnReadyAt, board.turnEndsAt);
    }
    return;
  }
  room.turnEndsAt = deadline(room.turnPlayerId, room.turnReadyAt, room.turnEndsAt);
}

/** A table pauses while nobody is there; the first person back gets a full countdown. */
export function resumeTable(room: Room): void {
  if (room.actionEndsAt !== null) {
    room.actionEndsAt = actionDeadline(
      room,
      room.phase === 'ROUND_OVER' ? timings.nextRoundLimit : timings.deckActionLimit,
    );
  }
  if (room.phase !== 'TRICK_PLAY') return;
  if (room.boards) {
    for (const board of Object.values(room.boards)) {
      if (board.phase === 'TRICK_PLAY' && board.turnReadyAt === null) {
        board.turnEndsAt = turnDeadline(room);
      }
    }
  } else if (room.turnReadyAt === null) {
    room.turnEndsAt = turnDeadline(room);
  }
}

export function roomView(room: Room, playerId: string): RoomView {
  return {
    serverTime: Date.now(),
    roomCode: room.code,
    hostId: room.hostId,
    targetScore: room.targetScore,
    gameMode: room.gameMode,
    aiDifficulty: room.aiDifficulty,
    includeAceOfSpades: room.includeAceOfSpades,
    includeAces: room.includeAces,
    turnTimerSeconds: room.turnTimerSeconds,
    turnEndsAt: room.turnEndsAt,
    scoringMode: room.scoringMode,
    maxPlayers: room.maxPlayers,
    phase: room.phase,
    shufflerId: room.shufflerId,
    cutterId: room.cutterId,
    cutCount: room.cutCount,
    shuffleEndsAt: room.shuffleEndsAt,
    cutEndsAt: room.cutEndsAt,
    reassemblyEndsAt: room.reassemblyEndsAt,
    dealIndex: room.dealIndex,
    dealTotal: room.dealQueue.length,
    dealFinalizing: room.dealFinalizing,
    dealSequenceNumber: room.dealSequenceNumber,
    lastDealtPlayerId: room.lastDealtPlayerId,
    lastDealtBatchSize: room.lastDealtBatchSize,
    players: room.players.map((player) => ({
      id: player.id,
      name: player.name,
      connected: player.connected,
      score: room.scoringMode === 'TEAM_2V2'
        ? room.teamScores[player.teamId ?? 0] ?? 0
        : player.score,
      seatIndex: player.seatIndex,
      teamId: teamForPlayer(room, player.id),
      cardCount: player.hand.length,
      // A player's own hand is private; other hands are never sent to this socket.
      hand: player.id === playerId ? player.hand : null,
      autopilot: player.status !== 'PLAYING',
    })),
    myPlayerId: playerId,
    roundNumber: room.roundNumber,
    trickNumber: room.trickNumber,
    leadPlayerId: room.leadPlayerId,
    turnPlayerId: room.turnPlayerId,
    turnReadyAt: room.turnReadyAt,
    currentTrick: room.currentTrick,
    trickResults: room.trickResults,
    lastRoundPoints: room.lastRoundPoints,
    matchWinnerId: room.matchWinnerId,
    matchWinnerTeam: room.matchWinnerTeam,
    teamScores: room.teamScores,
    boards: room.boards,
    roundTeamPoints: room.roundTeamPoints,
    suddenDeath: room.suddenDeath,
    roundWinnerId: room.roundWinnerId,
    redealCount: room.redealCount,
    actionEndsAt: room.actionEndsAt,
    matchNumber: room.matchNumber,
    matchReport: room.matchReport,
    rematch: room.phase === 'MATCH_OVER' && room.tournament === null
      ? { votes: room.rematchVotes, needed: rematchVoters(room) }
      : null,
    tournament: room.tournament,
  };
}
