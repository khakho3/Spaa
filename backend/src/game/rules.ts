import { randomInt } from 'node:crypto';

import {
  RANKS,
  SUITS,
  type BoardId,
  type Card,
  type DealBatch,
  type PlayedCard,
  type Rank,
  type Room,
  type SubBoardState,
  type Suit,
} from './types.js';

export const CARD_FLIGHT_DURATION_MS = 2_000;

export class GameError extends Error {
  constructor(
    readonly code: string,
    message: string,
  ) {
    super(message);
  }
}

export function createDeck(includeAceOfSpades = false): Card[] {
  const cards: Card[] = [];
  for (const suit of SUITS) {
    for (const rank of RANKS) {
      if (suit === 'SPADES' && rank === 14 && !includeAceOfSpades) continue;
      cards.push({ id: `${rank}_${suit}`, suit, rank });
    }
  }

  for (let index = cards.length - 1; index > 0; index -= 1) {
    const swapIndex = randomInt(index + 1);
    [cards[index], cards[swapIndex]] = [cards[swapIndex]!, cards[index]!];
  }
  return cards;
}

function compareCards(a: Card, b: Card): number {
  return a.rank - b.rank;
}

export function scoreForWinningCard(rank: Rank): number {
  if (rank === 6) return 3;
  if (rank === 7) return 2;
  return 1;
}

function teamForPlayer(room: Room, playerId: string): number | null {
  if (room.scoringMode !== 'TEAM_2V2') return null;
  const player = room.players.find((candidate) => candidate.id === playerId);
  return player?.teamId ?? null;
}

function sameScoringSide(room: Room, firstPlayerId: string, secondPlayerId: string): boolean {
  if (room.scoringMode !== 'TEAM_2V2') return firstPlayerId === secondPlayerId;
  return teamForPlayer(room, firstPlayerId) === teamForPlayer(room, secondPlayerId);
}

function chainComboName(trickFourRank: Rank, trickFiveRank: Rank): string {
  const rankName = (rank: Rank) => rank === 6 ? '6' : '7';
  if (trickFourRank === trickFiveRank) return `Double ${rankName(trickFourRank)}`;
  return `${rankName(trickFourRank)}-to-${rankName(trickFiveRank)}`;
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

  room.deck = createDeck(room.includeAceOfSpades);
  room.shufflerId = shufflerId;
  room.cutterId = cutterId;
  room.cutCount = null;
  room.phase = 'SHUFFLING';
  room.shuffleToken += 1;
  room.shuffleEndsAt = Date.now() + 10_000;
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
  room.cutEndsAt = Date.now() + 850;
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
  room.reassemblyEndsAt = Date.now() + 900;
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

function legalCards(room: Room, playerId: string): Card[] {
  const player = room.players.find((candidate) => candidate.id === playerId);
  if (!player) throw new GameError('NOT_IN_ROOM', 'You are not seated in this room.');
  return legalCardsForPlays(player.hand, room.currentTrick);
}

function legalCardsForPlays(hand: Card[], plays: PlayedCard[]): Card[] {
  const ledSuit = plays[0]?.card.suit;
  const suitCards = ledSuit ? hand.filter((card) => card.suit === ledSuit) : [];
  return suitCards.length > 0 ? suitCards : hand;
}

function lowestCard(cards: Card[]): Card {
  return [...cards].sort((a, b) => a.rank - b.rank)[0]!;
}

export function chooseAiCard(room: Room, playerId: string): Card {
  if (room.phase !== 'TRICK_PLAY' || room.turnPlayerId !== playerId) {
    throw new GameError('NOT_AI_TURN', 'The AI does not own the current turn.');
  }

  const legal = legalCards(room, playerId);
  if (legal.length === 0) throw new GameError('EMPTY_HAND', 'The AI has no cards to play.');
  if (room.aiDifficulty === 'CASUAL') return legal[randomInt(legal.length)]!;

  const options = room.aiDifficulty === 'DRY_6_MASTER' && room.trickNumber < 5
    ? legal.filter((card) => card.rank > 7)
    : legal;
  const playable = options.length > 0 ? options : legal;

  const ledCard = room.currentTrick[0]?.card;
  if (!ledCard) {
    // On the scoring trick, lead a scoring card when one is available.
    if (room.trickNumber === 5) {
      const ai = room.players.find((player) => player.id === playerId)!;
      const aiTeam = teamForPlayer(room, playerId);
      const currentScore = aiTeam === null ? ai.score : room.teamScores[aiTeam] ?? 0;
      const needed = room.targetScore - currentScore;
      const preferredRank: Rank | null = needed >= 3 ? 6 : needed >= 2 ? 7 : null;
      const preferredCard = preferredRank === null
        ? undefined
        : playable.find((card) => card.rank === preferredRank);
      if (preferredCard) return preferredCard;
    }
    return lowestCard(playable);
  }

  const winningCards = playable.filter(
    (card) => card.suit === ledCard.suit && card.rank > ledCard.rank,
  );
  if (winningCards.length === 0) return lowestCard(playable);

  if (room.trickNumber === 5) {
    // Take the highest scoring card the AI can use to win the final trick.
    return [...winningCards].sort(
      (a, b) => scoreForWinningCard(b.rank) - scoreForWinningCard(a.rank) || a.rank - b.rank,
    )[0]!;
  }

  // Save stronger cards when a smaller legal card can take the trick.
  return lowestCard(winningCards);
}

export function playAiTurns(room: Room): void {
  if (room.scoringMode === 'TEAM_2V2' && room.boards) {
    for (const boardId of ['BOARD_1', 'BOARD_2'] as const) {
      const board = room.boards[boardId];
      if (
        room.phase === 'TRICK_PLAY' &&
        board.phase === 'TRICK_PLAY' &&
        board.turnReadyAt === null &&
        board.currentTurnPlayerId.startsWith(`ai:${room.code}`)
      ) {
        const aiPlayerId = board.currentTurnPlayerId;
        const card = chooseAiBoardCard(room, board, aiPlayerId);
        playCard(room, aiPlayerId, card.id, boardId);
      }
    }
    return;
  }
  if (
    room.gameMode === 'AI' &&
    room.phase === 'TRICK_PLAY' &&
    room.turnReadyAt === null &&
    room.turnPlayerId?.startsWith(`ai:${room.code}`)
  ) {
    const aiPlayerId = room.turnPlayerId;
    const card = chooseAiCard(room, aiPlayerId);
    // AI moves pass through the same ownership, turn, and follow-suit checks.
    playCard(room, aiPlayerId, card.id);
  }
}

function chooseAiBoardCard(room: Room, board: SubBoardState, playerId: string): Card {
  const player = room.players.find((candidate) => candidate.id === playerId);
  if (!player || board.currentTurnPlayerId !== playerId || board.phase !== 'TRICK_PLAY') {
    throw new GameError('NOT_AI_TURN', 'The AI does not own this board turn.');
  }
  const legal = legalCardsForPlays(player.hand, board.currentTrick);
  if (legal.length === 0) throw new GameError('EMPTY_HAND', 'The AI has no cards to play.');
  if (room.aiDifficulty === 'CASUAL') return legal[randomInt(legal.length)]!;
  const options = room.aiDifficulty === 'DRY_6_MASTER' && board.trickNumber < 5
    ? legal.filter((card) => card.rank > 7)
    : legal;
  const playable = options.length > 0 ? options : legal;
  const ledCard = board.currentTrick[0]?.card;
  if (!ledCard) {
    if (board.trickNumber === 5) {
      const needed = room.targetScore - (room.teamScores[player.teamId ?? 0] ?? 0);
      const preferredRank: Rank | null = needed >= 3 ? 6 : needed >= 2 ? 7 : null;
      const preferred = preferredRank === null
        ? undefined
        : playable.find((card) => card.rank === preferredRank);
      if (preferred) return preferred;
    }
    return lowestCard(playable);
  }
  const winning = playable.filter((card) => card.suit === ledCard.suit && card.rank > ledCard.rank);
  if (winning.length === 0) return lowestCard(playable);
  if (board.trickNumber === 5) {
    return [...winning].sort(
      (a, b) => scoreForWinningCard(b.rank) - scoreForWinningCard(a.rank) || a.rank - b.rank,
    )[0]!;
  }
  return lowestCard(winning);
}

export function dealRound(
  room: Room,
  starterId: string,
  deck = createDeck(room.includeAceOfSpades),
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
  room.dealEndsAt = Date.now() + 350;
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
      candidate.hand.length !== 5 ||
      candidate.hand.every((card) => card.rank <= 10) ||
      candidate.hand.every((card) => card.suit === candidate.hand[0]?.suit),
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
    room.dealEndsAt = Date.now() + 650;
    return;
  }

  room.dealEndsAt = Date.now() + 850;
}

function finishDeal(room: Room): void {
  const dealerIndex = room.players.findIndex((player) => player.id === room.roundStarterId);
  if (dealerIndex < 0) throw new GameError('ROOM_NOT_READY', 'The dealer is missing.');
  const openingLeader = room.players[(dealerIndex - 1 + room.players.length) % room.players.length]!;
  if (room.boards) {
    for (const board of Object.values(room.boards)) {
      board.phase = 'TRICK_PLAY';
      board.turnEndsAt = room.turnTimerSeconds === 0
        ? null
        : Date.now() + room.turnTimerSeconds * 1_000;
      board.turnToken += 1;
    }
  }
  room.phase = 'TRICK_PLAY';
  room.roundNumber += 1;
  room.trickNumber = 1;
  room.leadPlayerId = openingLeader.id;
  room.turnPlayerId = openingLeader.id;
  room.turnReadyAt = null;
  room.turnEndsAt = room.turnTimerSeconds === 0
    ? null
    : Date.now() + room.turnTimerSeconds * 1_000;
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
    room.turnReadyAt = Date.now() + CARD_FLIGHT_DURATION_MS;
    room.turnEndsAt = null;
    return;
  }

  const led = room.currentTrick[0]!.card.suit;
  const winningPlay = room.currentTrick
    .filter((play) => play.card.suit === led)
    .reduce((best, play) => (play.card.rank > best.card.rank ? play : best));
  const winner = room.players.find((candidate) => candidate.id === winningPlay.playerId)!;
  let points = 0;
  let chainBonus = 0;
  let comboName: string | null = null;
  if (room.trickNumber === 5) {
    points = scoreForWinningCard(winningPlay.card.rank);
    const trickFour = room.trickResults.find((result) => result.trickNumber === 4);
    const chainCards = [trickFour?.winningCard.rank, winningPlay.card.rank];
    if (
      trickFour &&
      chainCards.every((rank) => rank === 6 || rank === 7) &&
      sameScoringSide(room, trickFour.winnerId, winner.id)
    ) {
      chainBonus = scoreForWinningCard(trickFour.winningCard.rank);
      points += chainBonus;
      comboName = chainComboName(trickFour.winningCard.rank, winningPlay.card.rank);
    }
  }

  room.trickResults.push({
    trickNumber: room.trickNumber,
    winnerId: winner.id,
    winnerName: winner.name,
    winningCard: winningPlay.card,
    points,
    chainBonus,
    comboName,
    plays: room.currentTrick.map((play) => ({ ...play, card: { ...play.card } })),
  });

  room.pendingTrickWinnerId = winner.id;
  room.resolutionToken += 1;
  room.phase = 'TRICK_RESOLVING';
  room.turnPlayerId = null;
  room.turnReadyAt = null;
  room.turnEndsAt = null;
  if (room.trickNumber === 5) {
    const teamId = teamForPlayer(room, winner.id);
    if (teamId !== null) {
      room.teamScores[teamId] = (room.teamScores[teamId] ?? 0) + points;
      room.roundTeamPoints[teamId] = (room.roundTeamPoints[teamId] ?? 0) + points;
    } else {
      winner.score += points;
    }
    room.lastRoundPoints = points;
    room.roundWinnerId = winner.id;
  }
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
    board.turnReadyAt = Date.now() + CARD_FLIGHT_DURATION_MS;
    board.turnEndsAt = null;
    return;
  }

  const ledSuit = board.ledSuit!;
  const winnerPlay = board.currentTrick
    .filter((play) => play.card.suit === ledSuit)
    .reduce((best, play) => play.card.rank > best.card.rank ? play : best);
  const winner = room.players.find((candidate) => candidate.id === winnerPlay.playerId)!;
  let points = board.trickNumber === 5 ? scoreForWinningCard(winnerPlay.card.rank) : 0;
  let chainBonus = 0;
  let comboName: string | null = null;
  if (board.trickNumber === 5) {
    const trickFour = board.roundTricks.find((result) => result.trickNumber === 4);
    const ranks = [trickFour?.winningCard.rank, winnerPlay.card.rank];
    if (trickFour && trickFour.winnerId === winner.id && ranks.every((rank) => rank === 6 || rank === 7)) {
      chainBonus = scoreForWinningCard(trickFour.winningCard.rank);
      points += chainBonus;
      comboName = chainComboName(trickFour.winningCard.rank, winnerPlay.card.rank);
    }
  }

  const result = {
    trickNumber: board.trickNumber,
    winnerId: winner.id,
    winnerName: winner.name,
    winningCard: winnerPlay.card,
    points,
    chainBonus,
    comboName,
    plays: board.currentTrick.map((play) => ({ ...play, card: { ...play.card } })),
  };
  board.roundTricks.push(result);
  board.pendingTrickWinnerId = winner.id;
  board.phase = 'TRICK_RESOLVING';
  board.turnReadyAt = null;
  board.turnEndsAt = null;
  board.resolutionToken += 1;

  if (board.trickNumber === 5) {
    const teamId = winner.teamId;
    if (teamId === null) throw new GameError('TEAM_ASSIGNMENT_MISSING', 'This board winner has no team.');
    const reason = comboName ?? (winnerPlay.card.rank === 6
      ? 'Dry 6'
      : winnerPlay.card.rank === 7 ? 'Dry 7' : '8-Ace');
    board.roundResult = {
      winnerPlayerId: winner.id,
      winnerTeamId: teamId as 0 | 1,
      points,
      reason,
    };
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
  board.turnEndsAt = room.turnTimerSeconds === 0
    ? null
    : Date.now() + room.turnTimerSeconds * 1_000;
}

export function timeoutTurn(room: Room, playerId: string): void {
  if (
    room.phase !== 'TRICK_PLAY' ||
    room.turnPlayerId !== playerId ||
    room.turnReadyAt !== null
  ) return;
  const legal = legalCards(room, playerId);
  if (legal.length === 0) return;
  playCard(room, playerId, lowestCard(legal).id);
}

export function timeoutBoardTurn(room: Room, boardId: BoardId, playerId: string): void {
  const board = room.boards?.[boardId];
  if (room.phase !== 'TRICK_PLAY' || !board || board.phase !== 'TRICK_PLAY' || board.currentTurnPlayerId !== playerId) return;
  const player = room.players.find((candidate) => candidate.id === playerId);
  if (!player) return;
  const fallbackCard = lowestCard(legalCardsForPlays(player.hand, board.currentTrick));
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
  } else {
    room.trickNumber += 1;
    room.leadPlayerId = winnerId;
    room.turnPlayerId = winnerId;
    room.phase = 'TRICK_PLAY';
    room.turnEndsAt = room.turnTimerSeconds === 0
      ? null
      : Date.now() + room.turnTimerSeconds * 1_000;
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
  if (playerId !== room.roundWinnerId && !(room.gameMode === 'AI' && playerId === room.hostId)) {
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

export function roomView(room: Room, playerId: string) {
  return {
    roomCode: room.code,
    hostId: room.hostId,
    targetScore: room.targetScore,
    gameMode: room.gameMode,
    aiDifficulty: room.aiDifficulty,
    includeAceOfSpades: room.includeAceOfSpades,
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
  };
}
