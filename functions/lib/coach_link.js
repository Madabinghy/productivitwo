"use strict";
// Relier un compte à la fiche de son coach (logique pure, testée).
//
// L'email de la fiche ne suffit pas : un client qui masque son adresse avec
// Apple, ou qui se connecte avec une autre, n'était jamais relié. Le lien
// d'invitation porte donc un jeton (ouverture directe de l'app) et un code
// court à recopier ; la personne connectée se relie elle-même.
Object.defineProperty(exports, "__esModule", { value: true });
exports.INVITE_CODE_LENGTH = void 0;
exports.newInviteCode = newInviteCode;
exports.normalizeInviteCode = normalizeInviteCode;
exports.formatInviteCode = formatInviteCode;
exports.normalizeInviteToken = normalizeInviteToken;
exports.planClaim = planClaim;
exports.pickFiche = pickFiche;
exports.coachDisplayName = coachDisplayName;
exports.escapeHtml = escapeHtml;
// Sans 0/O, 1/I/L : un code se dicte et se recopie.
const CODE_ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";
exports.INVITE_CODE_LENGTH = 8;
/** Code d'invitation tiré au hasard ; `randomInt(n)` rend un entier de 0 à n − 1. */
function newInviteCode(randomInt) {
    let out = "";
    for (let i = 0; i < exports.INVITE_CODE_LENGTH; i++)
        out += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
    return out;
}
/** « abcd-efgh » → « ABCDEFGH » ; "" si ce n'est pas un code possible. */
function normalizeInviteCode(raw) {
    const s = String(raw !== null && raw !== void 0 ? raw : "").toUpperCase().replace(/[\s\-–—.]/g, "");
    if (s.length !== exports.INVITE_CODE_LENGTH)
        return "";
    return [...s].every((c) => CODE_ALPHABET.includes(c)) ? s : "";
}
/** « ABCDEFGH » → « ABCD-EFGH ». */
function formatInviteCode(code) {
    return code.length === exports.INVITE_CODE_LENGTH ? `${code.slice(0, 4)}-${code.slice(4)}` : code;
}
/** Jeton de lien (UUID) ou "" : il sert d'id de document, jamais de chemin libre. */
function normalizeInviteToken(raw) {
    const s = String(raw !== null && raw !== void 0 ? raw : "").trim();
    return /^[A-Za-z0-9-]{16,64}$/.test(s) ? s : "";
}
/** Que faire quand la personne connectée répond à l'invitation.
 *  Une fiche déjà reliée à un AUTRE compte n'est reprise que si rien n'a
 *  encore été partagé, ou si cet ancien compte n'existe plus. */
function planClaim(i) {
    if (i.anonymous)
        return { ok: false, reason: "sign_in_required" };
    const linkedElsewhere = !!i.ficheUid && i.ficheUid !== i.uid;
    if (linkedElsewhere && !i.ficheAccountGone && i.sharedDomainCount > 0) {
        return { ok: false, reason: "already_linked" };
    }
    if (!i.accept) {
        return {
            ok: true, setUid: false, consent: "revoked",
            consentChanges: i.consent !== "revoked", resetSharing: false,
        };
    }
    if (i.otherActive)
        return { ok: false, reason: "other_coach" };
    const setUid = i.ficheUid !== i.uid;
    const consentChanges = i.consent !== "granted";
    // Nouveau consentement ou nouveau compte = on repart d'un partage vide.
    return { ok: true, setUid, consent: "granted", consentChanges, resetSharing: consentChanges || setUid };
}
/** La fiche qui parle à ce compte : lien actif, puis invitation en attente,
 *  puis lien coupé ; à égalité la plus récente. */
function pickFiche(fiches) {
    var _a;
    const rank = (f) => (f.consent === "granted" ? 0 : f.consent === "pending" ? 1 : 2);
    return (_a = [...fiches].sort((a, b) => rank(a) - rank(b) || b.at - a.at)[0]) !== null && _a !== void 0 ? _a : null;
}
/** Nom affiché au client : celui que le coach a choisi, sinon celui de son compte. */
function coachDisplayName(chosen, account) {
    for (const v of [chosen, account]) {
        const s = String(v !== null && v !== void 0 ? v : "").trim();
        if (s)
            return s.slice(0, 60);
    }
    return "Ton coach";
}
/** Pour une page HTML : un nom choisi à la main n'y injecte rien. */
function escapeHtml(s) {
    return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}
//# sourceMappingURL=coach_link.js.map