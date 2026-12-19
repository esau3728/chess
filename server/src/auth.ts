// Google sign-in. The phone gets an ID token from Google and sends it once; the
// server checks it against Google's published keys (never trusting the phone),
// then hands back its own session token. Later connections use the session.
import { createRemoteJWKSet, jwtVerify, type JWTVerifyGetKey } from "jose";
import { createHash, randomBytes } from "node:crypto";
import { readFileSync, writeFileSync, renameSync, mkdirSync } from "node:fs";
import { dirname } from "node:path";

export interface GoogleUser {
  sub: string; // Google's stable id for the person
  email: string | null; // only if Google says it is verified
  name: string | null;
}

const GOOGLE_ISSUERS = ["https://accounts.google.com", "accounts.google.com"];
const GOOGLE_KEYS_URL = "https://www.googleapis.com/oauth2/v3/certs";

export type GoogleVerifier = (idToken: string) => Promise<GoogleUser>;

/**
 * Checks a Google ID token: Google's signature, issuer, expiry, and that it was
 * issued to one of our own app client ids.
 */
export function googleVerifier(clientIds: readonly string[], keys?: JWTVerifyGetKey): GoogleVerifier {
  const keySet = keys ?? createRemoteJWKSet(new URL(GOOGLE_KEYS_URL));
  return async (idToken) => {
    if (clientIds.length === 0) throw new Error("Google sign-in is not set up on the server.");
    const { payload } = await jwtVerify(idToken, keySet, {
      issuer: GOOGLE_ISSUERS,
      audience: [...clientIds],
      algorithms: ["RS256"],
    });
    if (typeof payload.sub !== "string" || payload.sub.length === 0) throw new Error("Token has no subject.");
    const email = payload["email_verified"] === true && typeof payload["email"] === "string" ? payload["email"] : null;
    const name = typeof payload["name"] === "string" ? payload["name"] : null;
    return { sub: payload.sub, email, name };
  };
}

interface Account {
  sub: string;
  name: string | null;
  email: string | null;
  created: string;
}

interface Session {
  sub: string;
  expires: number; // ms since epoch
}

interface Saved {
  accounts: Record<string, Account>;
  sessions: Record<string, Session>; // keyed by SHA-256 of the token, never the token itself
}

const SESSION_DAYS = 30;
export const SESSION = /^[A-Za-z0-9_-]{32,128}$/;

const hash = (token: string): string => createHash("sha256").update(token).digest("hex");

/** Google accounts and their sessions, kept in a JSON file until PostgreSQL exists. */
export class AccountStore {
  private data: Saved = { accounts: {}, sessions: {} };

  /** `file` null keeps everything in memory (tests). */
  constructor(private readonly file: string | null) {
    if (!file) return;
    try {
      const raw = JSON.parse(readFileSync(file, "utf8")) as Partial<Saved>;
      if (raw.accounts && typeof raw.accounts === "object") this.data.accounts = raw.accounts;
      if (raw.sessions && typeof raw.sessions === "object") this.data.sessions = raw.sessions;
    } catch {
      // No file yet: start empty.
    }
  }

  account(sub: string): Account | undefined {
    return this.data.accounts[sub];
  }

  /** Record a verified sign-in and start a session. Returns the session token (shown once). */
  signIn(user: GoogleUser, now = Date.now()): { token: string; isNew: boolean } {
    const isNew = !this.data.accounts[user.sub];
    const prev = this.data.accounts[user.sub];
    this.data.accounts[user.sub] = {
      sub: user.sub,
      name: user.name ?? prev?.name ?? null,
      email: user.email ?? prev?.email ?? null,
      created: prev?.created ?? new Date(now).toISOString(),
    };
    const token = randomBytes(32).toString("base64url");
    this.data.sessions[hash(token)] = { sub: user.sub, expires: now + SESSION_DAYS * 86_400_000 };
    this.prune(now);
    this.save();
    return { token, isNew };
  }

  /** The account a session token belongs to, if the session is still valid. */
  session(token: string, now = Date.now()): Account | undefined {
    if (!SESSION.test(token)) return undefined;
    const s = this.data.sessions[hash(token)];
    if (!s || s.expires <= now) return undefined;
    return this.data.accounts[s.sub];
  }

  signOut(token: string): void {
    if (!SESSION.test(token)) return;
    delete this.data.sessions[hash(token)];
    this.save();
  }

  private prune(now: number): void {
    for (const [k, s] of Object.entries(this.data.sessions)) if (s.expires <= now) delete this.data.sessions[k];
  }

  private save(): void {
    if (!this.file) return;
    mkdirSync(dirname(this.file), { recursive: true });
    const tmp = `${this.file}.tmp`;
    writeFileSync(tmp, JSON.stringify(this.data, null, 1));
    renameSync(tmp, this.file);
  }
}
