// Glicko-2 rating update, written from Mark Glickman's public description
// "Example of the Glicko-2 system" (glicko.net). Each finished game is treated
// as its own rating period, which is how most online chess sites run it.

export interface Rating {
  rating: number;
  rd: number; // rating deviation: how unsure we are
  vol: number; // volatility: how erratic the player's results are
}

export interface Result {
  opponent: Rating;
  score: number; // 1 win, 0.5 draw, 0 loss
}

export const START: Rating = { rating: 1500, rd: 350, vol: 0.06 };

/** Ratings with an RD above this are shown with a "?" (not settled yet). */
export const PROVISIONAL_RD = 110;

const SCALE = 173.7178;
const TAU = 0.5; // limits how fast volatility can change
const EPSILON = 0.000001;
// Our own bounds (not part of Glicko-2): an RD never drops so low that a rating
// stops moving, and never grows past a newcomer's.
const MIN_RD = 50;
const MAX_RD = 350;

const g = (phi: number): number => 1 / Math.sqrt(1 + (3 * phi * phi) / (Math.PI * Math.PI));
const expected = (mu: number, muJ: number, phiJ: number): number => 1 / (1 + Math.exp(-g(phiJ) * (mu - muJ)));

/**
 * New rating for a player after one period. Uses only the ratings as they were
 * before the period. `clamp: false` turns off our RD bounds (for checking
 * against the paper's worked example).
 */
export function update(player: Rating, results: readonly Result[], opts: { tau?: number; clamp?: boolean } = {}): Rating {
  const tau = opts.tau ?? TAU;
  const clampRd = (rd: number): number => (opts.clamp === false ? rd : Math.min(MAX_RD, Math.max(MIN_RD, rd)));
  const mu = (player.rating - 1500) / SCALE;
  const phi = player.rd / SCALE;
  const sigma = player.vol;

  if (results.length === 0) {
    const rd = Math.sqrt(phi * phi + sigma * sigma) * SCALE;
    return { rating: player.rating, rd: clampRd(rd), vol: sigma };
  }

  let vInv = 0;
  let sum = 0;
  for (const r of results) {
    const muJ = (r.opponent.rating - 1500) / SCALE;
    const phiJ = r.opponent.rd / SCALE;
    const gj = g(phiJ);
    const e = expected(mu, muJ, phiJ);
    vInv += gj * gj * e * (1 - e);
    sum += gj * (r.score - e);
  }
  const v = 1 / vInv;
  const delta = v * sum;

  // New volatility: solve f(x) = 0 with the Illinois method (step 5 of the paper).
  const a = Math.log(sigma * sigma);
  const f = (x: number): number => {
    const ex = Math.exp(x);
    const d = phi * phi + v + ex;
    return (ex * (delta * delta - phi * phi - v - ex)) / (2 * d * d) - (x - a) / (tau * tau);
  };
  let A = a;
  let B: number;
  if (delta * delta > phi * phi + v) {
    B = Math.log(delta * delta - phi * phi - v);
  } else {
    let k = 1;
    while (f(a - k * tau) < 0) k += 1;
    B = a - k * tau;
  }
  let fA = f(A);
  let fB = f(B);
  for (let i = 0; i < 100 && Math.abs(B - A) > EPSILON; i++) {
    const C = A + ((A - B) * fA) / (fB - fA);
    const fC = f(C);
    if (fC * fB <= 0) {
      A = B;
      fA = fB;
    } else {
      fA /= 2;
    }
    B = C;
    fB = fC;
  }
  const newSigma = Math.exp(A / 2);

  const phiStar = Math.sqrt(phi * phi + newSigma * newSigma);
  const newPhi = 1 / Math.sqrt(1 / (phiStar * phiStar) + 1 / v);
  const newMu = mu + newPhi * newPhi * sum;

  return { rating: newMu * SCALE + 1500, rd: clampRd(newPhi * SCALE), vol: newSigma };
}

export const isProvisional = (r: Rating): boolean => r.rd > PROVISIONAL_RD;
