// Practice computer opponent. Free play only: no entry fee is ever involved.
// A small alpha-beta search written for this project (no GPL engine code).
//
// Speed: chess.js's public moves({verbose}) builds notation and two FENs for every
// move, which is far too slow for a search. The search therefore uses chess.js's
// internal generator (_moves/_makeMove/_undoMove). That API is not public, so
// package.json pins chess.js to an exact version and assertInternals() fails fast
// at startup if an upgrade changes it.
import { Chess, type PieceSymbol } from "chess.js";

type Color = "w" | "b";
interface IMove {
  color: Color;
  from: number; // 0x88 index
  to: number;
  piece: PieceSymbol;
  captured?: PieceSymbol;
  promotion?: PieceSymbol;
  flags: number;
}
interface Internals {
  _moves(o: { legal: boolean }): IMove[];
  _makeMove(m: IMove): void;
  _undoMove(): unknown;
  _board: Array<{ type: PieceSymbol; color: Color } | undefined>;
  _turn: Color;
  _halfMoves: number;
  _isKingAttacked(c: Color): boolean;
}
const internals = (c: Chess): Internals => c as unknown as Internals;

function assertInternals(): void {
  const c = internals(new Chess());
  const ok =
    typeof c._moves === "function" &&
    typeof c._makeMove === "function" &&
    typeof c._undoMove === "function" &&
    typeof c._isKingAttacked === "function" &&
    Array.isArray(c._board) &&
    c._board.length === 128 &&
    c._moves({ legal: true }).length === 20;
  if (!ok) throw new Error("bot.ts: chess.js internals changed; check the pinned chess.js version");
}
assertInternals();

const squareName = (sq: number): string => "abcdefgh"[sq & 7]! + String(8 - (sq >> 4));

export type Level = "easy" | "medium" | "hard";
export const LEVELS: readonly Level[] = ["easy", "medium", "hard"];

export function isLevel(v: unknown): v is Level {
  return typeof v === "string" && (LEVELS as readonly string[]).includes(v);
}

interface LevelConfig {
  depth: number; // full-width plies
  quiescence: number; // extra capture-only plies at the horizon
  noise: number; // random centipawns added to each root move
  randomMove: number; // chance of playing any legal move
}

const CONFIG: Record<Level, LevelConfig> = {
  easy: { depth: 1, quiescence: 0, noise: 120, randomMove: 0.35 },
  medium: { depth: 2, quiescence: 2, noise: 30, randomMove: 0 },
  hard: { depth: 3, quiescence: 4, noise: 6, randomMove: 0 },
};

const VALUE: Record<PieceSymbol, number> = { p: 100, n: 320, b: 330, r: 500, q: 900, k: 0 };
const CENTRE = [0, 1, 2, 3, 3, 2, 1, 0];
const MATE = 100_000;

/** Static score in centipawns from the side to move's point of view. */
export function evaluate(chess: Chess): number {
  const raw = internals(chess);
  let score = 0;
  for (let i = 0; i < 128; i++) {
    if (i & 0x88) {
      i += 7;
      continue;
    }
    const sq = raw._board[i];
    if (!sq) continue;
    const r = i >> 4; // 0 is rank 8
    const f = i & 7;
    const centre = CENTRE[r]! + CENTRE[f]!; // 0..6
    let v = VALUE[sq.type];
    switch (sq.type) {
      case "n":
        v += centre * 6 - (centre === 0 ? 15 : 0);
        break;
      case "b":
        v += centre * 4;
        break;
      case "p": {
        const advance = sq.color === "w" ? 6 - r : r - 1; // 0 on the start rank
        v += advance * 8 + (f >= 2 && f <= 5 ? centre * 3 : 0);
        break;
      }
      case "q":
        v += centre * 2;
        break;
      case "k": {
        const home = sq.color === "w" ? r === 7 : r === 0;
        v += home ? 20 : 0;
        break;
      }
    }
    score += sq.color === "w" ? v : -v;
  }
  return raw._turn === "w" ? score : -score;
}

function orderKey(m: IMove): number {
  let k = 0;
  if (m.captured) k += 10 * VALUE[m.captured] - VALUE[m.piece] + 1000;
  if (m.promotion) k += VALUE[m.promotion] + 800;
  return k;
}

class OutOfTime extends Error {}

class Search {
  nodes = 0;
  private readonly raw: Internals;
  constructor(
    private readonly chess: Chess,
    private readonly deadline: number,
  ) {
    this.raw = internals(chess);
  }

  private tick(): void {
    if (++this.nodes % 256 === 0 && Date.now() > this.deadline) throw new OutOfTime();
  }

  quiesce(alpha: number, beta: number, depth: number): number {
    this.tick();
    const stand = evaluate(this.chess);
    if (depth === 0 || stand >= beta) return stand;
    if (stand > alpha) alpha = stand;
    const captures = this.raw
      ._moves({ legal: true })
      .filter((m) => m.captured || m.promotion)
      .sort((a, b) => orderKey(b) - orderKey(a));
    for (const m of captures) {
      this.raw._makeMove(m);
      const s = -this.quiesce(-beta, -alpha, depth - 1);
      this.raw._undoMove();
      if (s >= beta) return s;
      if (s > alpha) alpha = s;
    }
    return alpha;
  }

  negamax(depth: number, alpha: number, beta: number, ply: number, q: number): number {
    this.tick();
    if (depth === 0) return q > 0 ? this.quiesce(alpha, beta, q) : evaluate(this.chess);
    const moves = this.raw._moves({ legal: true });
    if (moves.length === 0) return this.raw._isKingAttacked(this.raw._turn) ? -MATE + ply : 0;
    if (this.raw._halfMoves >= 100) return 0;
    moves.sort((a, b) => orderKey(b) - orderKey(a));
    let best = -Infinity;
    for (const m of moves) {
      this.raw._makeMove(m);
      const s = -this.negamax(depth - 1, -beta, -alpha, ply + 1, q);
      this.raw._undoMove();
      if (s > best) best = s;
      if (best > alpha) alpha = best;
      if (alpha >= beta) break;
    }
    return best;
  }
}

export interface BotMove {
  from: string;
  to: string;
  promotion?: string;
}

/**
 * Choose a move for the side to move in `fen`. Iterative deepening up to the
 * level's depth, stopping at `budgetMs`. Returns null when there is no legal move.
 */
export function chooseMove(fen: string, level: Level, budgetMs = 1500, rng: () => number = Math.random): BotMove | null {
  const chess = new Chess(fen);
  const raw = internals(chess);
  const moves = raw._moves({ legal: true });
  if (moves.length === 0) return null;
  const cfg = CONFIG[level];
  const pick = (m: IMove): BotMove => {
    const out: BotMove = { from: squareName(m.from), to: squareName(m.to) };
    if (m.promotion) out.promotion = m.promotion;
    return out;
  };

  if (rng() < cfg.randomMove) return pick(moves[Math.floor(rng() * moves.length)]!);

  const deadline = Date.now() + budgetMs;
  const search = new Search(chess, deadline);
  moves.sort((a, b) => orderKey(b) - orderKey(a));
  let scored: Array<{ m: IMove; s: number }> = moves.map((m) => ({ m, s: 0 }));

  for (let depth = 1; depth <= cfg.depth; depth++) {
    const next: Array<{ m: IMove; s: number }> = [];
    let best = -Infinity;
    try {
      for (const { m } of scored) {
        // Moves far below the best can never win the noisy pick, so a cut-off window is enough for them.
        const alpha = best === -Infinity ? -Infinity : best - 2 * cfg.noise - 1;
        raw._makeMove(m);
        let s: number;
        try {
          s = -search.negamax(depth - 1, -Infinity, -alpha, 1, cfg.quiescence);
        } finally {
          raw._undoMove();
        }
        next.push({ m, s });
        if (s > best) best = s;
      }
    } catch (e) {
      if (e instanceof OutOfTime) break; // keep the last finished depth
      throw e;
    }
    next.sort((a, b) => b.s - a.s);
    scored = next;
    if (best >= MATE - 100) break; // found a forced mate
  }

  let choice = scored[0]!;
  let top = -Infinity;
  for (const c of scored) {
    const noisy = c.s + (rng() * 2 - 1) * cfg.noise;
    if (noisy > top) {
      top = noisy;
      choice = c;
    }
  }
  return pick(choice.m);
}

/** Whether a computer opponent accepts a draw offer in this position. */
export function botAcceptsDraw(fen: string, botColor: "w" | "b"): boolean {
  const chess = new Chess(fen);
  const fromBot = chess.turn() === botColor ? evaluate(chess) : -evaluate(chess);
  return fromBot <= -200;
}
