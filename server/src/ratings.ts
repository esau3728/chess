// Practice ratings, kept in a JSON file until the PostgreSQL store exists.
// These are practice ratings only. Prize play will have its own rating that
// only paid games against people can change (see docs/MATCHMAKING.md).
import { readFileSync, writeFileSync, renameSync, mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { START, type Rating } from "./glicko.js";
import type { Level } from "./bot.js";

export interface Entry extends Rating {
  games: number;
}

/**
 * Starting points for the computer levels. They are guesses, not measurements:
 * the computer is rated like anyone else, so these move towards its real
 * strength as people play it.
 */
export const BOT_START: Record<Level, Rating> = {
  easy: { rating: 800, rd: 150, vol: 0.06 },
  medium: { rating: 1200, rd: 150, vol: 0.06 },
  hard: { rating: 1500, rd: 150, vol: 0.06 },
};

/** A phone's key: random, kept on the phone, sent once per connection. */
export const KEY = /^[A-Za-z0-9-]{16,64}$/;

export class RatingStore {
  private entries = new Map<string, Entry>();
  private timer: NodeJS.Timeout | null = null;

  /** `file` null keeps everything in memory (tests). */
  constructor(private readonly file: string | null) {
    if (!file) return;
    try {
      const raw = JSON.parse(readFileSync(file, "utf8")) as Record<string, Entry>;
      for (const [k, e] of Object.entries(raw)) {
        if (isEntry(e)) this.entries.set(k, e);
      }
    } catch {
      // No file yet, or unreadable: start empty.
    }
  }

  has(key: string): boolean {
    return this.entries.has(key);
  }

  get(key: string): Entry {
    const e = this.entries.get(key);
    if (e) return e;
    const bot = key.startsWith("bot:") ? BOT_START[key.slice(4) as Level] : undefined;
    return { ...(bot ?? START), games: 0 };
  }

  set(key: string, r: Rating, games: number): void {
    this.entries.set(key, { rating: r.rating, rd: r.rd, vol: r.vol, games });
    // Session-only keys (phones that never sent a key) are not written to disk.
    if (!key.startsWith("s:")) this.scheduleSave();
  }

  private scheduleSave(): void {
    if (!this.file || this.timer) return;
    this.timer = setTimeout(() => {
      this.timer = null;
      this.flush();
    }, 500);
    this.timer.unref();
  }

  flush(): void {
    if (!this.file) return;
    if (this.timer) {
      clearTimeout(this.timer);
      this.timer = null;
    }
    const out: Record<string, Entry> = {};
    for (const [k, e] of this.entries) if (!k.startsWith("s:")) out[k] = e;
    mkdirSync(dirname(this.file), { recursive: true });
    const tmp = `${this.file}.tmp`;
    writeFileSync(tmp, JSON.stringify(out, null, 1));
    renameSync(tmp, this.file); // never leave a half-written file
  }
}

function isEntry(e: unknown): e is Entry {
  if (typeof e !== "object" || e === null) return false;
  const o = e as Record<string, unknown>;
  return ["rating", "rd", "vol", "games"].every((k) => typeof o[k] === "number" && Number.isFinite(o[k]));
}
