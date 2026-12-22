"use strict";
// Un bloc du programme = UN événement Google (bug user 2026-12-22 : doublons).
// `syncDay` importe (ce qui réécrit le programme, donc réveille le trigger) puis
// pousse : deux envois tournaient en même temps, ne voyaient rien dans l'agenda
// et créaient chacun l'événement.
Object.defineProperty(exports, "__esModule", { value: true });
exports.RACE_MS = exports.eventIdFor = void 0;
exports.splitDuplicates = splitDuplicates;
const crypto_1 = require("crypto");
/** Id d'événement FIXE pour (jour, bloc) : une 2e création est refusée par Google (409). Alphabet permis : a-v, 0-9. */
const eventIdFor = (date, blockId) => "p2" + (0, crypto_1.createHash)("sha256").update(`${date}|${blockId}`).digest("hex").slice(0, 40);
exports.eventIdFor = eventIdFor;
/** Deux créations aussi proches = deux envois simultanés de l'app, pas une copie faite à la main. */
exports.RACE_MS = 30000;
/**
 * Événements de l'app pour un même bloc : celui qu'on garde (id fixe d'abord,
 * sinon le plus ancien puis l'id : deux envois simultanés font le même choix) et
 * les doubles à retirer. Une copie faite à la main (créée bien après) reste.
 */
function splitDuplicates(events, fixedId) {
    var _a;
    const at = (e) => { var _a; return Date.parse(String((_a = e.created) !== null && _a !== void 0 ? _a : "")); };
    const sorted = [...events].sort((a, b) => Number(b.id === fixedId) - Number(a.id === fixedId) ||
        (at(a) || 0) - (at(b) || 0) ||
        (String(a.id) < String(b.id) ? -1 : 1));
    const keep = (_a = sorted[0]) !== null && _a !== void 0 ? _a : null;
    if (!keep)
        return { keep: null, extra: [] };
    return { keep, extra: sorted.slice(1).filter((e) => Math.abs(at(e) - at(keep)) <= exports.RACE_MS) };
}
//# sourceMappingURL=gcal_events.js.map