// Practice-mode game server. No money: every game here is free, with no entry
// fee and no prize. The server is authoritative for every move, every clock and
// every result; the phone only displays the game.
//
// Modes:
//   bot    - free game against the computer (easy / medium / hard)
//   quick  - free game against anyone else searching with the same time control
//   friend - free game against someone who joins with a 6-character code
// Accounts: optional Google sign-in (auth.ts). A signed-in player's rating is
// kept under their Google account instead of the phone's key.
// Ratings: a phone sends `identify` with its own random key; the server keeps a
// Glicko-2 practice rating under that key (see ratings.ts). Practice only: the
// prize rating will be separate.
// A client that sends `find` with no mode gets the original v0.1 behaviour:
// a human if one turns up within legacyBotWaitMs, otherwise the easy computer.
import { WebSocketServer, WebSocket, type RawData } from "ws";
import { Chess, type Square } from "chess.js";
import { randomUUID, randomInt } from "node:crypto";
import { pathToFileURL } from "node:url";
import { chooseMove, botAcceptsDraw, isLevel, type Level } from "./bot.js";
import { update, isProvisional, type Rating } from "./glicko.js";
import { RatingStore, KEY, type Entry } from "./ratings.js";
import { AccountStore, googleVerifier, SESSION } from "./auth.js";
import type { JWTVerifyGetKey } from "jose";

type Color = "w" | "b";
type Mode = "quick" | "bot" | "friend";

export const MINUTES: readonly number[] = [1, 3, 5, 10, 15, 30];
const DEFAULT_MINUTES = 5;
const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // no 0/O, 1/I/L
const CODE_TTL_MS = 30 * 60_000;
const RESUME_TTL_MS = 10 * 60_000;

interface Player {
  id: string;
  token: string; // lets a reconnecting phone take back its seat
  key: string; // whose rating this is: "g:<google id>", "p:<phone key>", "bot:<level>", or "s:<id>" before the phone identifies
  deviceKey: string | null; // the phone's own key, used again after signing out
  accountSub: string | null; // Google account, when signed in
  ws: WebSocket | null;
  bot: boolean;
  name: string;
  level: Level | null;
  dropTimer: NodeJS.Timeout | null;
}

interface Game {
  id: string;
  mode: Mode;
  minutes: number;
  level: Level | null;
  chess: Chess;
  players: Record<Color, Player>;
  clocks: Record<Color, number>; // ms remaining as of lastTick
  lastTick: number;
  over: boolean;
  result: string | null; // "1-0" | "0-1" | "1/2-1/2"
  reason: string | null;
  lastMove: { from: string; to: string } | null;
  history: string[]; // SAN
  drawOffer: Color | null;
  rematch: Record<Color, boolean>;
  appLeaves: number;
  ratings: Record<Color, Entry>; // as they were when the game started
  change: Record<Color, number> | null; // rating change, once a rated game ends
}

interface QueueEntry {
  player: Player;
  minutes: number;
  timer: NodeJS.Timeout | null; // legacy clients get a computer after a wait
}

interface FriendInvite {
  code: string;
  host: Player;
  minutes: number;
  timer: NodeJS.Timeout;
}

export interface ServerOptions {
  port: number;
  minuteMs?: number; // length of one clock minute (tests shorten it)
  botDelayMs?: number; // minimum pause before a computer move
  botBudgetMs?: number; // computer thinking time limit
  legacyBotWaitMs?: number;
  drawReplyMs?: number; // computer's pause before answering a draw offer
  ratingsFile?: string | null; // where practice ratings are kept; null = memory only
  accountsFile?: string | null; // Google accounts and sessions; null = memory only
  googleClientIds?: string[]; // our app's OAuth client ids; empty = Google sign-in off
  googleKeys?: JWTVerifyGetKey; // tests only: stand-in for Google's public keys
}

function log(event: string, data: Record<string, unknown> = {}): void {
  console.log(JSON.stringify({ t: new Date().toISOString(), event, ...data }));
}

function send(ws: WebSocket | null, obj: unknown): void {
  if (ws && ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(obj));
}

function err(ws: WebSocket | null, code: string, message: string): void {
  send(ws, { type: "error", code, message });
}

const other = (c: Color): Color => (c === "w" ? "b" : "w");
const SQUARE = /^[a-h][1-8]$/;

export function cleanName(v: unknown, fallback = "Player"): string {
  if (typeof v !== "string") return fallback;
  const s = v.replace(/[\u0000-\u001f\u007f-\u009f]/g, "").replace(/\s+/g, " ").trim().slice(0, 20);
  return s.length > 0 ? s : fallback;
}

function readMinutes(v: unknown): number {
  return typeof v === "number" && MINUTES.includes(v) ? v : DEFAULT_MINUTES;
}

const levelLabel = (l: Level): string => l[0]!.toUpperCase() + l.slice(1);

const shown = (r: Rating) => ({ rating: Math.round(r.rating), provisional: isProvisional(r) });

/** Games shorter than this many half-moves end without changing anyone's rating. */
export const MIN_RATED_PLIES = 2;

export function startServer(opts: ServerOptions) {
  const minuteMs = opts.minuteMs ?? 60_000;
  const botDelayMs = opts.botDelayMs ?? 500;
  const botBudgetMs = opts.botBudgetMs ?? 1000;
  const legacyBotWaitMs = opts.legacyBotWaitMs ?? 4000;
  const drawReplyMs = opts.drawReplyMs ?? 700;
  const store = new RatingStore(opts.ratingsFile ?? null);
  const accounts = new AccountStore(opts.accountsFile ?? null);
  const verifyGoogle = googleVerifier(opts.googleClientIds ?? [], opts.googleKeys);

  const wss = new WebSocketServer({ port: opts.port, maxPayload: 4096 });
  const games = new Set<Game>();
  const gameOf = new Map<string, Game>(); // player id -> active game
  const lastGameOf = new Map<string, Game>(); // player id -> finished game, for rematch
  const byToken = new Map<string, Player>();
  const queue = new Map<number, QueueEntry>(); // minutes -> the one player waiting
  const invites = new Map<string, FriendInvite>(); // code -> invite
  const timers = new Set<NodeJS.Timeout>();

  function later(ms: number, fn: () => void): void {
    const t = setTimeout(() => {
      timers.delete(t);
      fn();
    }, ms).unref();
    timers.add(t);
  }

  const remaining = (g: Game, c: Color): number =>
    g.clocks[c] - (!g.over && g.chess.turn() === c ? Date.now() - g.lastTick : 0);

  function legalMoves(g: Game): Record<string, string[]> {
    const out: Record<string, string[]> = {};
    for (const m of g.chess.moves({ verbose: true })) {
      const list = (out[m.from] ??= []);
      if (!list.includes(m.to)) list.push(m.to);
    }
    return out;
  }

  function stateFor(g: Game, you: Color) {
    const opp = g.players[other(you)];
    return {
      type: "state",
      gameId: g.id,
      mode: g.mode,
      minutes: g.minutes,
      level: g.level,
      you,
      opponent: opp.bot ? "bot" : "player",
      yourName: g.players[you].name,
      opponentName: opp.name,
      opponentOnline: opp.bot || opp.ws !== null,
      fen: g.chess.fen(),
      turn: g.chess.turn(),
      clocks: {
        w: Math.max(0, Math.round(remaining(g, "w"))),
        b: Math.max(0, Math.round(remaining(g, "b"))),
      },
      moves: !g.over && g.chess.turn() === you ? legalMoves(g) : {},
      lastMove: g.lastMove,
      history: g.history,
      check: g.chess.inCheck(),
      over: g.over,
      result: g.result,
      reason: g.reason,
      drawOffer: g.drawOffer === null ? null : g.drawOffer === you ? "you" : "opponent",
      rematch: { you: g.rematch[you], opponent: g.rematch[other(you)] },
      yourRating: shown(g.ratings[you]),
      // The computer's rating is shown without the "not settled" mark.
      opponentRating: opp.bot ? { ...shown(g.ratings[other(you)]), provisional: false } : shown(g.ratings[other(you)]),
      ratingChange: g.change ? { you: g.change[you], opponent: g.change[other(you)] } : null,
    };
  }

  function broadcast(g: Game): void {
    for (const c of ["w", "b"] as const) {
      const p = g.players[c];
      if (p.ws) send(p.ws, stateFor(g, c));
    }
  }

  const colorOf = (g: Game, p: Player): Color => (g.players.w === p ? "w" : "b");

  function endGame(g: Game, result: string, reason: string): void {
    if (g.over) return;
    g.clocks.w = Math.max(0, remaining(g, "w"));
    g.clocks.b = Math.max(0, remaining(g, "b"));
    g.over = true;
    g.result = result;
    g.reason = reason;
    g.drawOffer = null;
    rate(g, result);
    log("game_over", { gameId: g.id, mode: g.mode, result, reason, moves: g.history.length, appLeaves: g.appLeaves, change: g.change });
    for (const c of ["w", "b"] as const) {
      const p = g.players[c];
      gameOf.delete(p.id);
      if (!p.bot) lastGameOf.set(p.id, g);
    }
    broadcast(g);
    if (g.change) for (const p of [g.players.w, g.players.b]) if (!p.bot) sendProfile(p);
    later(10 * 60_000, () => games.delete(g));
  }

  /** Update both ratings once a game ends. Very short games are not rated. */
  function rate(g: Game, result: string): void {
    const { w, b } = g.players;
    if (g.history.length < MIN_RATED_PLIES || w.key === b.key) return;
    const before = { w: store.get(w.key), b: store.get(b.key) };
    const scoreW = result === "1-0" ? 1 : result === "0-1" ? 0 : 0.5;
    const after = {
      w: update(before.w, [{ opponent: before.b, score: scoreW }]),
      b: update(before.b, [{ opponent: before.w, score: 1 - scoreW }]),
    };
    store.set(w.key, after.w, before.w.games + 1);
    store.set(b.key, after.b, before.b.games + 1);
    g.change = {
      w: Math.round(after.w.rating) - Math.round(before.w.rating),
      b: Math.round(after.b.rating) - Math.round(before.b.rating),
    };
  }

  function sendProfile(p: Player, extra: Record<string, unknown> = {}): void {
    const e = store.get(p.key);
    const acc = p.accountSub ? accounts.account(p.accountSub) : undefined;
    send(p.ws, {
      type: "profile",
      ...shown(e),
      games: e.games,
      account: acc ? { name: acc.name, email: acc.email } : null,
      ...extra,
    });
  }

  /** Rating key when not signed in. */
  const guestKey = (p: Player): string => (p.deviceKey ? `p:${p.deviceKey}` : `s:${p.id}`);

  async function signInGoogle(p: Player, idToken: string): Promise<void> {
    let user;
    try {
      user = await verifyGoogle(idToken);
    } catch (e) {
      log("sign_in_failed", { playerId: p.id, reason: e instanceof Error ? e.message : String(e) });
      return err(p.ws, "sign_in_failed", "Google sign-in didn't work. Try again.");
    }
    if (gameOf.has(p.id)) return err(p.ws, "in_game", "Finish your game first.");
    const key = `g:${user.sub}`;
    // First sign-in: the rating built on this phone moves to the account.
    const guest = store.get(p.key);
    if (!store.has(key) && guest.games > 0 && p.key.startsWith("p:")) store.set(key, guest, guest.games);
    const { token, isNew } = accounts.signIn(user);
    p.key = key;
    p.accountSub = user.sub;
    log("signed_in", { playerId: p.id, isNew });
    send(p.ws, { type: "signed_in", session: token, name: user.name, email: user.email });
    sendProfile(p);
  }

  function applyMove(g: Game, color: Color, from: string, to: string, promotion: string | undefined): string | null {
    if (g.over) return "The game is over.";
    if (g.chess.turn() !== color) return "It's not your turn.";
    const now = Date.now();
    const spent = now - g.lastTick;
    if (g.clocks[color] - spent <= 0) {
      endGame(g, color === "w" ? "0-1" : "1-0", "timeout");
      return "You ran out of time.";
    }
    const piece = g.chess.get(from as Square);
    const promotes = piece?.type === "p" && (to[1] === "8" || to[1] === "1");
    const promo = promotes ? (promotion && "qrbn".includes(promotion) && promotion.length === 1 ? promotion : "q") : undefined;
    let san: string;
    try {
      san = g.chess.move(promo ? { from, to, promotion: promo } : { from, to }).san;
    } catch {
      return "That move isn't legal.";
    }
    g.clocks[color] -= spent;
    g.lastTick = now;
    g.lastMove = { from, to };
    g.history.push(san);
    g.drawOffer = null;

    if (g.chess.isCheckmate()) {
      endGame(g, color === "w" ? "1-0" : "0-1", "checkmate");
    } else if (g.chess.isDraw()) {
      const reason = g.chess.isStalemate()
        ? "stalemate"
        : g.chess.isInsufficientMaterial()
          ? "insufficient material"
          : g.chess.isThreefoldRepetition()
            ? "repetition"
            : "fifty-move rule";
      endGame(g, "1/2-1/2", reason);
    } else {
      broadcast(g);
      scheduleBot(g);
    }
    return null;
  }

  function scheduleBot(g: Game): void {
    const color = g.chess.turn();
    const bot = g.players[color];
    if (g.over || !bot.bot) return;
    const ply = g.history.length;
    later(botDelayMs + Math.random() * botDelayMs, () => {
      if (g.over || g.history.length !== ply) return;
      // Never think for more than a small share of the clock that is left.
      const budget = Math.max(50, Math.min(botBudgetMs, remaining(g, color) / 40));
      const m = chooseMove(g.chess.fen(), bot.level ?? "easy", budget);
      if (m) applyMove(g, color, m.from, m.to, m.promotion);
    });
  }

  function makeBot(level: Level): Player {
    return {
      id: randomUUID(),
      token: "",
      key: `bot:${level}`,
      deviceKey: null,
      accountSub: null,
      ws: null,
      bot: true,
      name: `Computer · ${levelLabel(level)}`,
      level,
      dropTimer: null,
    };
  }

  function startGame(mode: Mode, minutes: number, white: Player, black: Player): Game {
    const level = white.bot ? white.level : black.bot ? black.level : null;
    const g: Game = {
      id: randomUUID(),
      mode,
      minutes,
      level,
      chess: new Chess(),
      players: { w: white, b: black },
      clocks: { w: minutes * minuteMs, b: minutes * minuteMs },
      lastTick: Date.now(),
      over: false,
      result: null,
      reason: null,
      lastMove: null,
      history: [],
      drawOffer: null,
      rematch: { w: false, b: false },
      appLeaves: 0,
      ratings: { w: store.get(white.key), b: store.get(black.key) },
      change: null,
    };
    games.add(g);
    for (const p of [white, black]) {
      gameOf.set(p.id, g);
      lastGameOf.delete(p.id);
    }
    log("game_start", { gameId: g.id, mode, minutes, level });
    broadcast(g);
    scheduleBot(g);
    return g;
  }

  const randomSeats = (a: Player, b: Player): [Player, Player] => (Math.random() < 0.5 ? [a, b] : [b, a]);

  /** Take a player out of every queue and invite they are in. */
  function leaveSearch(p: Player): boolean {
    let left = false;
    for (const [m, e] of queue) {
      if (e.player === p) {
        if (e.timer) clearTimeout(e.timer);
        queue.delete(m);
        left = true;
      }
    }
    for (const [code, inv] of invites) {
      if (inv.host === p) {
        clearTimeout(inv.timer);
        invites.delete(code);
        left = true;
      }
    }
    return left;
  }

  function findQuick(p: Player, minutes: number, legacy: boolean): void {
    const waiting = queue.get(minutes);
    if (waiting && waiting.player !== p && waiting.player.ws) {
      leaveSearch(waiting.player);
      const [w, b] = randomSeats(waiting.player, p);
      startGame("quick", minutes, w, b);
      return;
    }
    let timer: NodeJS.Timeout | null = null;
    if (legacy) {
      timer = setTimeout(() => {
        if (queue.get(minutes)?.player !== p) return;
        queue.delete(minutes);
        const [w, b] = randomSeats(p, makeBot("easy"));
        startGame("bot", minutes, w, b);
      }, legacyBotWaitMs).unref();
    }
    queue.set(minutes, { player: p, minutes, timer });
    send(p.ws, { type: "queued", mode: "quick", minutes });
  }

  function newCode(): string {
    for (;;) {
      let c = "";
      for (let i = 0; i < 6; i++) c += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
      if (!invites.has(c)) return c;
    }
  }

  function handle(p: Player, m: Record<string, unknown>): void {
    const g = gameOf.get(p.id);
    switch (m["type"]) {
      case "find": {
        if (g) return err(p.ws, "in_game", "You're already in a game.");
        leaveSearch(p);
        if (m["name"] !== undefined) p.name = cleanName(m["name"]);
        const minutes = readMinutes(m["minutes"]);
        const mode = m["mode"];
        if (mode === "bot") {
          const level = isLevel(m["level"]) ? m["level"] : "medium";
          const pref = m["color"];
          const bot = makeBot(level);
          const humanWhite = pref === "w" ? true : pref === "b" ? false : Math.random() < 0.5;
          startGame("bot", minutes, humanWhite ? p : bot, humanWhite ? bot : p);
          return;
        }
        if (mode === "quick") return findQuick(p, minutes, false);
        if (mode === undefined) return findQuick(p, DEFAULT_MINUTES, true);
        return err(p.ws, "bad_mode", "Unknown game mode.");
      }
      case "friend_create": {
        if (g) return err(p.ws, "in_game", "You're already in a game.");
        leaveSearch(p);
        if (m["name"] !== undefined) p.name = cleanName(m["name"]);
        const minutes = readMinutes(m["minutes"]);
        const code = newCode();
        const timer = setTimeout(() => invites.delete(code), CODE_TTL_MS).unref();
        invites.set(code, { code, host: p, minutes, timer });
        send(p.ws, { type: "friend_code", code, minutes });
        return;
      }
      case "friend_join": {
        if (g) return err(p.ws, "in_game", "You're already in a game.");
        if (m["name"] !== undefined) p.name = cleanName(m["name"]);
        const code = typeof m["code"] === "string" ? m["code"].toUpperCase().replace(/[^A-Z0-9]/g, "") : "";
        const inv = invites.get(code);
        if (!inv || !inv.host.ws || gameOf.has(inv.host.id)) {
          if (inv) invites.delete(code);
          return err(p.ws, "no_code", "No game with that code. Check it and try again.");
        }
        if (inv.host === p) return err(p.ws, "own_code", "That's your own code. Send it to a friend.");
        leaveSearch(p);
        clearTimeout(inv.timer);
        invites.delete(code);
        const [w, b] = randomSeats(inv.host, p);
        startGame("friend", inv.minutes, w, b);
        return;
      }
      case "identify": {
        // The phone's own key, so its rating lasts between connections. It
        // cannot change mid-game (that would dodge a rating loss).
        const key = m["key"];
        if (typeof key !== "string" || !KEY.test(key)) return err(p.ws, "bad_key", "Bad player key.");
        if (m["name"] !== undefined) p.name = cleanName(m["name"]);
        p.deviceKey = key;
        const session = m["session"];
        const acc = typeof session === "string" ? accounts.session(session) : undefined;
        if (!g) {
          p.accountSub = acc?.sub ?? null;
          p.key = acc ? `g:${acc.sub}` : guestKey(p);
        }
        // Tell the phone if its saved session is no longer valid, so it can forget it.
        sendProfile(p, typeof session === "string" && !acc ? { sessionExpired: true } : {});
        return;
      }
      case "sign_in": {
        if (g) return err(p.ws, "in_game", "Finish your game first.");
        const idToken = m["idToken"];
        if (m["provider"] !== "google" || typeof idToken !== "string" || idToken.length > 4096) {
          return err(p.ws, "bad_sign_in", "Bad sign-in request.");
        }
        void signInGoogle(p, idToken);
        return;
      }
      case "sign_out": {
        if (g) return err(p.ws, "in_game", "Finish your game first.");
        const session = m["session"];
        if (typeof session === "string" && SESSION.test(session)) accounts.signOut(session);
        p.accountSub = null;
        p.key = guestKey(p);
        sendProfile(p);
        return;
      }
      case "cancel": {
        leaveSearch(p);
        send(p.ws, { type: "cancelled" });
        return;
      }
      case "move": {
        if (!g) return err(p.ws, "no_game", "You're not in a game.");
        const from = m["from"];
        const to = m["to"];
        const promotion = typeof m["promotion"] === "string" ? m["promotion"] : undefined;
        if (typeof from !== "string" || typeof to !== "string" || !SQUARE.test(from) || !SQUARE.test(to)) {
          return err(p.ws, "bad_move", "Bad move.");
        }
        const e = applyMove(g, colorOf(g, p), from, to, promotion);
        if (e) {
          err(p.ws, "move_rejected", e);
          send(p.ws, stateFor(g, colorOf(g, p))); // put the phone back in step
        }
        return;
      }
      case "resign": {
        if (!g) return;
        return endGame(g, colorOf(g, p) === "w" ? "0-1" : "1-0", "resignation");
      }
      case "offer_draw": {
        if (!g || g.over) return;
        const me = colorOf(g, p);
        if (g.drawOffer === other(me)) return endGame(g, "1/2-1/2", "agreement");
        if (g.drawOffer === me) return;
        if (g.history.length < 2) return err(p.ws, "too_early", "Make a move before offering a draw.");
        g.drawOffer = me;
        broadcast(g);
        const opp = g.players[other(me)];
        if (opp.bot) {
          const ply = g.history.length;
          later(drawReplyMs, () => {
            if (g.over || g.drawOffer !== me || g.history.length !== ply) return;
            if (botAcceptsDraw(g.chess.fen(), other(me))) {
              endGame(g, "1/2-1/2", "agreement");
            } else {
              g.drawOffer = null;
              send(p.ws, { type: "info", message: "The computer declined the draw." });
              broadcast(g);
            }
          });
        }
        return;
      }
      case "accept_draw": {
        if (!g || g.over || g.drawOffer !== other(colorOf(g, p))) return;
        return endGame(g, "1/2-1/2", "agreement");
      }
      case "decline_draw": {
        if (!g || g.over || g.drawOffer !== other(colorOf(g, p))) return;
        g.drawOffer = null;
        send(g.players[other(colorOf(g, p))].ws, { type: "info", message: "Draw offer declined." });
        broadcast(g);
        return;
      }
      case "rematch": {
        if (g) return err(p.ws, "in_game", "You're already in a game.");
        const last = lastGameOf.get(p.id);
        if (!last || !last.over) return err(p.ws, "no_rematch", "There's no game to replay.");
        const me = colorOf(last, p);
        const opp = last.players[other(me)];
        // Colours swap for the new game.
        if (opp.bot) {
          startGame(last.mode, last.minutes, me === "w" ? opp : p, me === "w" ? p : opp);
          return;
        }
        if (!opp.ws || gameOf.has(opp.id) || lastGameOf.get(opp.id) !== last) {
          return err(p.ws, "opponent_left", "Your opponent has left.");
        }
        last.rematch[me] = true;
        if (last.rematch[other(me)]) {
          leaveSearch(p);
          leaveSearch(opp);
          startGame(last.mode, last.minutes, last.players.b, last.players.w);
        } else {
          broadcast(last);
        }
        return;
      }
      case "app_left": {
        if (!g) return;
        g.appLeaves += 1;
        log("app_left", { gameId: g.id, playerId: p.id, count: g.appLeaves });
        return;
      }
      default:
        return err(p.ws, "unknown", "Unknown message.");
    }
  }

  function detach(p: Player): void {
    p.ws = null;
    leaveSearch(p);
    const g = gameOf.get(p.id) ?? lastGameOf.get(p.id);
    if (g) broadcast(g); // the opponent sees "offline"; the clock keeps running
    if (p.dropTimer) clearTimeout(p.dropTimer);
    p.dropTimer = setTimeout(() => {
      if (p.ws) return;
      byToken.delete(p.token);
      lastGameOf.delete(p.id);
    }, RESUME_TTL_MS).unref();
  }

  wss.on("connection", (ws) => {
    const id = randomUUID();
    let me: Player = {
      id,
      token: randomUUID(),
      key: `s:${id}`,
      deviceKey: null,
      accountSub: null,
      ws,
      bot: false,
      name: "Player",
      level: null,
      dropTimer: null,
    };
    byToken.set(me.token, me);
    send(ws, { type: "hello", playerId: me.id, token: me.token, mode: "practice", noMoney: true, minutes: MINUTES, levels: ["easy", "medium", "hard"] });

    ws.on("message", (raw: RawData) => {
      let m: unknown;
      try {
        m = JSON.parse(raw.toString());
      } catch {
        return err(ws, "bad_json", "Bad message.");
      }
      if (typeof m !== "object" || m === null) return err(ws, "bad_message", "Bad message.");
      const msg = m as Record<string, unknown>;
      if (msg["type"] === "resume") {
        // Reconnect: take back an earlier seat (same game, same clock).
        const prev = typeof msg["token"] === "string" ? byToken.get(msg["token"]) : undefined;
        if (!prev || prev === me) return send(ws, { type: "resumed", game: false });
        if (prev.ws && prev.ws !== ws) prev.ws.close();
        if (prev.dropTimer) clearTimeout(prev.dropTimer);
        prev.dropTimer = null;
        byToken.delete(me.token);
        prev.ws = ws;
        me = prev;
        const g = gameOf.get(me.id) ?? lastGameOf.get(me.id);
        send(ws, { type: "resumed", game: !!g, playerId: me.id, token: me.token });
        if (g) broadcast(g);
        return;
      }
      handle(me, msg);
    });

    ws.on("close", () => {
      if (me.ws === ws) detach(me);
    });
  });

  const ticker = setInterval(() => {
    for (const g of games) {
      if (g.over) continue;
      const turn = g.chess.turn();
      if (remaining(g, turn) <= 0) endGame(g, turn === "w" ? "0-1" : "1-0", "timeout");
    }
  }, 250);

  log("listening", { port: opts.port });

  return {
    close(): Promise<void> {
      clearInterval(ticker);
      store.flush();
      for (const t of timers) clearTimeout(t);
      for (const e of queue.values()) if (e.timer) clearTimeout(e.timer);
      for (const inv of invites.values()) clearTimeout(inv.timer);
      for (const p of byToken.values()) if (p.dropTimer) clearTimeout(p.dropTimer);
      for (const c of wss.clients) c.terminate();
      return new Promise((resolve) => wss.close(() => resolve()));
    },
  };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  startServer({
    port: Number(process.env["PORT"] ?? 8080),
    ratingsFile: process.env["RATINGS_FILE"] ?? new URL("../data/ratings.json", import.meta.url).pathname,
    accountsFile: process.env["ACCOUNTS_FILE"] ?? new URL("../data/accounts.json", import.meta.url).pathname,
    // Comma-separated OAuth client ids of our apps (iOS, Android). Unset = Google sign-in off.
    googleClientIds: (process.env["GOOGLE_CLIENT_IDS"] ?? "").split(",").map((x) => x.trim()).filter(Boolean),
  });
}
