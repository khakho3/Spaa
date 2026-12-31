/**
 * Every pause the server controls, in milliseconds. The shuffle, card flight,
 * and trick reveal are confirmed game rules (docs/03 and docs/11). Tests shrink
 * these values so whole matches finish in seconds.
 */
export const timings = {
  shuffle: 10_000,
  deckCut: 850,
  deckReassembly: 900,
  dealLeadIn: 350,
  dealBatch: 850,
  dealSettle: 650,
  cardFlight: 2_000,
  /** Extra time a finished trick stays face-up after its last card lands. */
  trickReview: 250,
  /** How long the AI appears to think before it taps, cuts, or stacks the deck. */
  aiDeckAction: 900,
  /** A private table waits this long for a cut or reassembly, then does it for them. */
  deckActionLimit: 20_000,
  /** A private table waits this long for the round winner to deal the next round. */
  nextRoundLimit: 30_000,
  /** With the turn timer off, a disconnected player's turn is played after this long. */
  awayTurnLimit: 20_000,
  /** Between two rounds of a tournament, so people can look at the results. */
  tournamentBreak: 12_000,
};
