import assert from "node:assert/strict";
import { WebSocket } from "ws";
import { Chess } from "chess.js";
import { startServer } from "../src/server.js";
import { chooseMove, botAcceptsDraw } from "../src/bot.js";
import { update, START } from "../src/glicko.js";
import { RatingStore } from "../src/ratings.js";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { generateKeyPair, exportJWK, createLocalJWKSet, SignJWT } from "jose";

const PORT = 18080;
// A stand-in for Google's signing key, so sign-in can be tested offline.
const GOOGLE_CLIENT = "test-client.apps.googleusercontent.com";
const googleKey = await generateKeyPair("RS256");
const forgerKey = await generateKeyPair("RS256");
const googleKeys = createLocalJWKSet({ keys: [{ ...(await exportJWK(googleKey.publicKey)), kid: "k1", alg: "RS256", use: "sig" }] });

async function idToken(o: { sub: string; aud?: string; expired?: boolean; forged?: boolean }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  return new SignJWT({ email: "ana@example.com", email_verified: true, name: "Ana Banda" })
    .setProtectedHeader({ alg: "RS256", kid: "k1" })
    .setSubject(o.sub)
    .setIssuer("https://accounts.google.com")
    .setAudience(o.aud ?? GOOGLE_CLIENT)
    .setIssuedAt(o.expired ? now - 7200 : now)
    .setExpirationTime(o.expired ? now - 3600 : now + 3600)
    .sign(o.forged ? forgerKey.privateKey : googleKey.privateKey);
}

// One clock "minute" lasts 1.5 s here, so a 1-minute game times out quickly.
const server = startServer({
  port: PORT,
  googleClientIds: [GOOGLE_CLIENT],
  googleKeys,
  minuteMs: 1500,
  botDelayMs: 10,
  botBudgetMs: 300,
  legacyBotWaitMs: 300,
  drawReplyMs: 50,
});

type Msg = Record<string, any>;

class TestClient {
  ws = new WebSocket(`ws://127.0.0.1:${PORT}`);
  msgs: Msg[] = [];
  cursor = 0;
  constructor() {
    this.ws.on("message", (d) => this.msgs.push(JSON.parse(d.toString())));
  }
  open(): Promise<void> {
    return new Promise((res, rej) => {
      this.ws.once("open", () => res());
      this.ws.once("error", rej);
    });
  }
  send(o: Msg): void {
    this.ws.send(JSON.stringify(o));
  }
  async waitFor(pred: (m: Msg) => boolean, ms = 3000): Promise<Msg> {
    const end = Date.now() + ms;
    while (Date.now() < end) {
      for (let i = this.cursor; i < this.msgs.length; i++) {
        const m = this.msgs[i]!;
        if (pred(m)) {
          this.cursor = i + 1;
          return m;
        }
      }
      await new Promise((r) => setTimeout(r, 15));
    }
    throw new Error("timed out waiting for message");
  }
  state(pred: (m: Msg) => boolean = () => true, ms?: number): Promise<Msg> {
    return this.waitFor((m) => m["type"] === "state" && pred(m), ms);
  }
  close(): void {
    this.ws.close();
  }
}

async function client(): Promise<TestClient> {
  const c = new TestClient();
  await c.open();
  await c.waitFor((m) => m["type"] === "hello");
  return c;
}

async function quickPair(minutes = 5): Promise<{ w: TestClient; b: TestClient }> {
  const a = await client();
  const b = await client();
  a.send({ type: "find", mode: "quick", minutes, name: "Ana" });
  await a.waitFor((m) => m["type"] === "queued");
  b.send({ type: "find", mode: "quick", minutes, name: "Ben" });
  const [sa] = await Promise.all([a.state(), b.state()]);
  return sa["you"] === "w" ? { w: a, b } : { w: b, b: a };
}

async function play(w: TestClient, b: TestClient, moves: Array<[string, string, string?]>): Promise<Msg> {
  let last: Msg = {};
  for (let i = 0; i < moves.length; i++) {
    const [from, to, promotion] = moves[i]!;
    const who = i % 2 === 0 ? w : b;
    who.send(promotion ? { type: "move", from, to, promotion } : { type: "move", from, to });
    last = await w.state((m) => m["history"].length === i + 1);
    await b.state((m) => m["history"].length === i + 1);
  }
  return last;
}

async function main(): Promise<void> {
  // 1. Two people in the quick queue are paired; fool's mate ends the game.
  {
    const { w, b } = await quickPair();
    const s0 = w.msgs.find((m) => m["type"] === "state")!;
    assert.equal(s0["mode"], "quick");
    assert.equal(s0["opponent"], "player");
    assert.ok(["Ana", "Ben"].includes(s0["opponentName"]));
    const end = await play(w, b, [
      ["f2", "f3"],
      ["e7", "e5"],
      ["g2", "g4"],
      ["d8", "h4"],
    ]);
    assert.equal(end["over"], true);
    assert.equal(end["result"], "0-1");
    assert.equal(end["reason"], "checkmate");
    assert.deepEqual(end["history"], ["f3", "e5", "g4", "Qh4#"]);
    w.close();
    b.close();
    console.log("ok: quick pairing and checkmate");
  }

  // 2. Illegal and out-of-turn moves are rejected and cost no time.
  {
    const { w, b } = await quickPair();
    w.send({ type: "move", from: "e2", to: "e5" });
    assert.equal((await w.waitFor((m) => m["type"] === "error"))["code"], "move_rejected");
    b.send({ type: "move", from: "d7", to: "d5" });
    const e2 = await b.waitFor((m) => m["type"] === "error");
    assert.equal(e2["message"], "It's not your turn.");
    w.close();
    b.close();
    console.log("ok: illegal and out-of-turn moves rejected");
  }

  // 3. Free game against the hard computer: it answers with a legal move.
  {
    const c = await client();
    c.send({ type: "find", mode: "bot", level: "hard", color: "w", minutes: 10, name: "Ana" });
    const s = await c.state();
    assert.equal(s["you"], "w");
    assert.equal(s["opponent"], "bot");
    assert.equal(s["opponentName"], "Computer · Hard");
    c.send({ type: "move", from: "e2", to: "e4" });
    const reply = await c.state((m) => m["history"].length === 2);
    assert.equal(reply["turn"], "w");
    c.close();
    console.log("ok: computer replies");
  }

  // 4. Playing black against the computer: it moves first.
  {
    const c = await client();
    c.send({ type: "find", mode: "bot", level: "easy", color: "b" });
    const s = await c.state((m) => m["history"].length === 1);
    assert.equal(s["you"], "b");
    assert.ok(Object.keys(s["moves"]).length > 0);
    c.close();
    console.log("ok: computer opens when you choose black");
  }

  // 5. Friend codes: a wrong code is refused, the right one starts the game.
  {
    const host = await client();
    const guest = await client();
    guest.send({ type: "friend_join", code: "ZZZZZZ" });
    assert.equal((await guest.waitFor((m) => m["type"] === "error"))["code"], "no_code");
    host.send({ type: "friend_create", minutes: 10, name: "Host" });
    const { code } = await host.waitFor((m) => m["type"] === "friend_code");
    assert.match(code, /^[A-Z2-9]{6}$/);
    host.send({ type: "friend_join", code });
    assert.equal((await host.waitFor((m) => m["type"] === "error"))["code"], "own_code");
    guest.send({ type: "friend_join", code: ` ${code.toLowerCase()} `, name: "Guest" });
    const [hs, gs] = await Promise.all([host.state(), guest.state()]);
    assert.equal(hs["mode"], "friend");
    assert.equal(hs["minutes"], 10);
    assert.equal(hs["opponentName"], "Guest");
    assert.equal(gs["opponentName"], "Host");
    host.close();
    guest.close();
    console.log("ok: friend code");
  }

  // 6. Draw offers: a move withdraws an offer; accepting ends the game drawn.
  {
    const { w, b } = await quickPair();
    w.send({ type: "offer_draw" });
    assert.equal((await w.waitFor((m) => m["type"] === "error"))["code"], "too_early");
    await play(w, b, [
      ["e2", "e4"],
      ["e7", "e5"],
    ]);
    w.send({ type: "offer_draw" });
    await b.state((m) => m["drawOffer"] === "opponent");
    w.send({ type: "move", from: "g1", to: "f3" }); // any move withdraws the offer
    await b.state((m) => m["history"].length === 3 && m["drawOffer"] === null);
    b.send({ type: "offer_draw" });
    await w.state((m) => m["drawOffer"] === "opponent");
    w.send({ type: "accept_draw" });
    const end = await b.state((m) => m["over"] === true);
    assert.equal(end["result"], "1/2-1/2");
    assert.equal(end["reason"], "agreement");

    // 7. Rematch: both ask, colours swap.
    w.send({ type: "rematch" });
    await b.state((m) => m["rematch"]["opponent"] === true);
    b.send({ type: "rematch" });
    const next = await b.state((m) => m["over"] === false && m["history"].length === 0);
    assert.equal(next["you"], "w");
    w.close();
    b.close();
    console.log("ok: draw offers, agreement and rematch");
  }

  // 8. The computer declines a draw in a level position; rematch against it is immediate.
  {
    const c = await client();
    c.send({ type: "find", mode: "bot", level: "medium", color: "w" });
    await c.state();
    c.send({ type: "move", from: "g1", to: "f3" });
    await c.state((m) => m["history"].length === 2);
    c.send({ type: "offer_draw" });
    const info = await c.waitFor((m) => m["type"] === "info");
    assert.equal(info["message"], "The computer declined the draw.");
    c.send({ type: "resign" });
    await c.state((m) => m["over"] === true && m["reason"] === "resignation");
    c.send({ type: "rematch" });
    const again = await c.state((m) => m["over"] === false && m["you"] === "b");
    assert.equal(again["mode"], "bot");
    assert.equal(again["level"], "medium");
    c.close();
    console.log("ok: computer declines draw; instant rematch");
  }

  // 9. Promotion to a knight (under-promotion is honoured).
  {
    const { w, b } = await quickPair();
    const end = await play(w, b, [
      ["h2", "h4"],
      ["g7", "g5"],
      ["h4", "g5"],
      ["h7", "h6"],
      ["g5", "h6"],
      ["g8", "f6"],
      ["h6", "h7"],
      ["h8", "g8"],
      ["h7", "g8", "n"],
    ]);
    assert.equal(new Chess(end["fen"]).get("g8")?.type, "n");
    assert.equal(end["history"][8], "hxg8=N");
    w.close();
    b.close();
    console.log("ok: under-promotion");
  }

  // 10. The server's clock ends a 1-minute game with no moves.
  {
    const { w, b } = await quickPair(1);
    const end = await w.state((m) => m["over"] === true, 4000);
    assert.equal(end["reason"], "timeout");
    assert.equal(end["result"], "0-1");
    w.close();
    b.close();
    console.log("ok: timeout");
  }

  // 11. Reconnect: a dropped phone takes back its seat with its token.
  {
    const { w, b } = await quickPair();
    const token = w.msgs.find((m) => m["type"] === "hello")!["token"];
    w.close();
    await b.state((m) => m["opponentOnline"] === false);
    const back = await client();
    back.send({ type: "resume", token });
    assert.equal((await back.waitFor((m) => m["type"] === "resumed"))["game"], true);
    const s = await back.state();
    assert.equal(s["you"], "w");
    await b.state((m) => m["opponentOnline"] === true);
    back.send({ type: "move", from: "e2", to: "e4" });
    await b.state((m) => m["history"].length === 1);
    back.close();
    b.close();
    console.log("ok: reconnect");
  }

  // 12. Cancel leaves the queue; an older client without a mode still gets a computer.
  {
    const a = await client();
    a.send({ type: "find", mode: "quick", minutes: 3 });
    await a.waitFor((m) => m["type"] === "queued");
    a.send({ type: "cancel" });
    await a.waitFor((m) => m["type"] === "cancelled");
    const b = await client();
    b.send({ type: "find", mode: "quick", minutes: 3 });
    await b.waitFor((m) => m["type"] === "queued"); // a is no longer waiting
    a.close();
    b.close();

    const old = await client();
    old.send({ type: "find" });
    await old.waitFor((m) => m["type"] === "queued");
    const s = await old.state();
    assert.equal(s["opponent"], "bot");
    assert.equal(s["minutes"], 5);
    old.close();
    console.log("ok: cancel and legacy computer fallback");
  }

  // 13. Computer strength checks, called directly.
  {
    const fixed = () => 0.5;
    // Takes a free queen.
    assert.deepEqual(chooseMove("4k3/8/8/3q4/8/8/3R4/4K3 w - - 0 1", "medium", 1000, fixed), { from: "d2", to: "d5" });
    // Finds mate in one (back rank).
    const mate = chooseMove("6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1", "hard", 1000, fixed);
    assert.deepEqual(mate, { from: "a1", to: "a8" });
    // Does not take a defended pawn with its queen at hard level.
    const safe = chooseMove("4k3/8/2p5/3p4/8/8/8/3QK3 w - - 0 1", "hard", 1000, fixed);
    assert.notDeepEqual(safe, { from: "d1", to: "d5" });
    // Accepts a draw only when clearly worse.
    assert.equal(botAcceptsDraw("4k3/8/8/8/8/8/8/3QK3 b - - 0 1", "b"), true);
    assert.equal(botAcceptsDraw(new Chess().fen(), "b"), false);
    console.log("ok: computer strength checks");
  }

  // 14. Glicko-2 matches the worked example in Glickman's paper.
  {
    const r = update({ rating: 1500, rd: 200, vol: 0.06 }, [
      { opponent: { rating: 1400, rd: 30, vol: 0.06 }, score: 1 },
      { opponent: { rating: 1550, rd: 100, vol: 0.06 }, score: 0 },
      { opponent: { rating: 1700, rd: 300, vol: 0.06 }, score: 0 },
    ], { clamp: false });
    assert.ok(Math.abs(r.rating - 1464.06) < 0.01, `rating ${r.rating}`);
    assert.ok(Math.abs(r.rd - 151.52) < 0.01, `rd ${r.rd}`);
    assert.ok(Math.abs(r.vol - 0.05999) < 0.00001, `vol ${r.vol}`);
    // A newcomer's RD shrinks after a game and stays within our bounds.
    const n = update(START, [{ opponent: START, score: 1 }]);
    assert.ok(n.rating > 1500 && n.rd < 350 && n.rd >= 50);
    console.log("ok: glicko-2 worked example");
  }

  // 15. Identified players are rated; the rating follows the key to a new connection.
  {
    const keyA = "test-key-aaaaaaaaaaaa";
    const keyB = "test-key-bbbbbbbbbbbb";
    const a = await client();
    const b = await client();
    a.send({ type: "identify", key: keyA, name: "Ana" });
    const pa = await a.waitFor((m) => m["type"] === "profile");
    assert.deepEqual([pa["rating"], pa["provisional"], pa["games"]], [1500, true, 0]);
    b.send({ type: "identify", key: keyB, name: "Ben" });
    await b.waitFor((m) => m["type"] === "profile");
    a.send({ type: "find", mode: "quick", minutes: 15 });
    await a.waitFor((m) => m["type"] === "queued");
    b.send({ type: "find", mode: "quick", minutes: 15 });
    const [sa] = await Promise.all([a.state(), b.state()]);
    assert.deepEqual(sa["yourRating"], { rating: 1500, provisional: true });
    assert.deepEqual(sa["opponentRating"], { rating: 1500, provisional: true });
    assert.equal(sa["ratingChange"], null);
    const w = sa["you"] === "w" ? a : b;
    const bl = w === a ? b : a;
    const end = await play(w, bl, [["f2", "f3"], ["e7", "e5"], ["g2", "g4"], ["d8", "h4"]]);
    assert.equal(end["result"], "0-1");
    assert.ok(end["ratingChange"]["you"] < 0, "white lost rating");
    const endB = bl.msgs.filter((m) => m["type"] === "state").at(-1)!;
    assert.equal(endB["over"], true);
    assert.ok(endB["ratingChange"]["you"] > 0, "black gained rating");
    assert.equal(endB["ratingChange"]["opponent"], end["ratingChange"]["you"]);
    const pBlack = await bl.waitFor((m) => m["type"] === "profile");
    assert.equal(pBlack["games"], 1);
    assert.equal(pBlack["rating"], 1500 + endB["ratingChange"]["you"]);
    // The same key on a new connection gets the same rating.
    const keyBlack = bl === a ? keyA : keyB;
    const again = await client();
    again.send({ type: "identify", key: keyBlack });
    const p2 = await again.waitFor((m) => m["type"] === "profile");
    assert.equal(p2["rating"], pBlack["rating"]);
    for (const c of [a, b, again]) c.close();
    console.log("ok: rated game, rating kept by key");
  }

  // 16. A game that ends before both sides move is not rated; bad keys are refused.
  {
    const a = await client();
    const b = await client();
    a.send({ type: "identify", key: "test-key-cccccccccccc" });
    b.send({ type: "identify", key: "test-key-dddddddddddd" });
    await a.waitFor((m) => m["type"] === "profile");
    await b.waitFor((m) => m["type"] === "profile");
    a.send({ type: "find", mode: "quick", minutes: 30 });
    await a.waitFor((m) => m["type"] === "queued");
    b.send({ type: "find", mode: "quick", minutes: 30 });
    await Promise.all([a.state(), b.state()]);
    a.send({ type: "resign" });
    const end = await a.state((m) => m["over"]);
    assert.equal(end["reason"], "resignation");
    assert.equal(end["ratingChange"], null);
    const c = await client();
    c.send({ type: "identify", key: "short" });
    assert.equal((await c.waitFor((m) => m["type"] === "error"))["code"], "bad_key");
    for (const x of [a, b, c]) x.close();
    console.log("ok: unrated short game, bad key refused");
  }

  // 17. Ratings are saved to a file and read back; session-only keys are not saved.
  {
    const dir = mkdtempSync(join(tmpdir(), "chess-ratings-"));
    const file = join(dir, "ratings.json");
    const s1 = new RatingStore(file);
    assert.equal(s1.get("bot:medium").rating, 1200);
    s1.set("p:abc", { rating: 1612.4, rd: 80, vol: 0.06 }, 7);
    s1.set("s:temp", { rating: 1400, rd: 300, vol: 0.06 }, 1);
    s1.flush();
    const saved = JSON.parse(readFileSync(file, "utf8"));
    assert.ok(!("s:temp" in saved));
    const s2 = new RatingStore(file);
    assert.deepEqual(s2.get("p:abc"), { rating: 1612.4, rd: 80, vol: 0.06, games: 7 });
    rmSync(dir, { recursive: true, force: true });
    console.log("ok: ratings saved and loaded");
  }

  // 18. Google sign-in: the token is checked, the phone's rating moves to the
  // account, a session works on another phone, and signing out ends it.
  {
    const keyA = "test-key-gggggggggggg";
    const a = await client();
    const b = await client();
    a.send({ type: "identify", key: keyA });
    b.send({ type: "identify", key: "test-key-hhhhhhhhhhhh" });
    await a.waitFor((m) => m["type"] === "profile");
    await b.waitFor((m) => m["type"] === "profile");
    // Build a rating on the phone first: a wins with fool's mate as black, or loses as white.
    a.send({ type: "find", mode: "quick", minutes: 3 });
    await a.waitFor((m) => m["type"] === "queued");
    b.send({ type: "find", mode: "quick", minutes: 3 });
    const [sa] = await Promise.all([a.state(), b.state()]);
    const w = sa["you"] === "w" ? a : b;
    await play(w, w === a ? b : a, [["f2", "f3"], ["e7", "e5"], ["g2", "g4"], ["d8", "h4"]]);
    const before = await a.waitFor((m) => m["type"] === "profile");
    assert.equal(before["games"], 1);
    assert.equal(before["account"], null);

    // Tokens that must be refused.
    for (const bad of [
      await idToken({ sub: "g-1", aud: "someone-elses-app" }),
      await idToken({ sub: "g-1", expired: true }),
      await idToken({ sub: "g-1", forged: true }),
      "not-a-token",
    ]) {
      a.send({ type: "sign_in", provider: "google", idToken: bad });
      assert.equal((await a.waitFor((m) => m["type"] === "error"))["code"], "sign_in_failed");
    }

    a.send({ type: "sign_in", provider: "google", idToken: await idToken({ sub: "g-1" }) });
    const signed = await a.waitFor((m) => m["type"] === "signed_in");
    assert.equal(signed["email"], "ana@example.com");
    assert.equal(typeof signed["session"], "string");
    const after = await a.waitFor((m) => m["type"] === "profile");
    assert.equal(after["rating"], before["rating"], "rating moved to the account");
    assert.equal(after["games"], 1);
    assert.deepEqual(after["account"], { name: "Ana Banda", email: "ana@example.com" });

    // Another phone with the session gets the account's rating.
    const c = await client();
    c.send({ type: "identify", key: "test-key-iiiiiiiiiiii", session: signed["session"] });
    const pc = await c.waitFor((m) => m["type"] === "profile");
    assert.equal(pc["rating"], before["rating"]);
    assert.equal(pc["account"]["email"], "ana@example.com");

    // Signing out: back to the phone's own (new) rating, and the session stops working.
    c.send({ type: "sign_out", session: signed["session"] });
    const out = await c.waitFor((m) => m["type"] === "profile");
    assert.deepEqual([out["rating"], out["games"], out["account"]], [1500, 0, null]);
    const d = await client();
    d.send({ type: "identify", key: "test-key-jjjjjjjjjjjj", session: signed["session"] });
    const pd = await d.waitFor((m) => m["type"] === "profile");
    assert.equal(pd["sessionExpired"], true);
    assert.equal(pd["account"], null);
    for (const x of [a, b, c, d]) x.close();
    console.log("ok: google sign-in");
  }
}

main()
  .then(async () => {
    await server.close();
    console.log("all tests passed");
    process.exit(0);
  })
  .catch(async (e) => {
    console.error("FAILED:", e);
    await server.close();
    process.exit(1);
  });
