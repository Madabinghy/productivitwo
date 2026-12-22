// Un bloc du programme = UN événement Google (bug user 2026-12-22 : doublons).
// `syncDay` importe (ce qui réécrit le programme, donc réveille le trigger) puis
// pousse : deux envois tournaient en même temps, ne voyaient rien dans l'agenda
// et créaient chacun l'événement.

import { createHash } from "crypto";

type Ev = Record<string, any>;

/** Id d'événement FIXE pour (jour, bloc) : une 2e création est refusée par Google (409). Alphabet permis : a-v, 0-9. */
export const eventIdFor = (date: string, blockId: string): string =>
  "p2" + createHash("sha256").update(`${date}|${blockId}`).digest("hex").slice(0, 40);

/** Deux créations aussi proches = deux envois simultanés de l'app, pas une copie faite à la main. */
export const RACE_MS = 30_000;

/**
 * Événements de l'app pour un même bloc : celui qu'on garde (id fixe d'abord,
 * sinon le plus ancien puis l'id : deux envois simultanés font le même choix) et
 * les doubles à retirer. Une copie faite à la main (créée bien après) reste.
 */
export function splitDuplicates<T extends Ev>(events: T[], fixedId: string): { keep: T | null; extra: T[] } {
  const at = (e: Ev) => Date.parse(String(e.created ?? ""));
  const sorted = [...events].sort((a, b) =>
    Number(b.id === fixedId) - Number(a.id === fixedId) ||
    (at(a) || 0) - (at(b) || 0) ||
    (String(a.id) < String(b.id) ? -1 : 1));
  const keep = sorted[0] ?? null;
  if (!keep) return { keep: null, extra: [] };
  return { keep, extra: sorted.slice(1).filter((e) => Math.abs(at(e) - at(keep)) <= RACE_MS) };
}
