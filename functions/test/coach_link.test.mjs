import test from "node:test";
import assert from "node:assert/strict";
import {
  newInviteCode, normalizeInviteCode, formatInviteCode, normalizeInviteToken,
  planClaim, pickFiche, coachDisplayName, escapeHtml,
} from "../lib/coach_link.js";

const base = {
  accept: true, uid: "me", anonymous: false, ficheUid: null, ficheAccountGone: false,
  consent: "pending", sharedDomainCount: 0, otherActive: false,
};

test("code d'invitation : généré, affiché, recopié", () => {
  let n = 0;
  const code = newInviteCode((max) => (n += 7) % max);
  assert.equal(code.length, 8);
  assert.equal(normalizeInviteCode(code), code);
  assert.equal(normalizeInviteCode(` ${formatInviteCode(code).toLowerCase()} `), code);
  assert.equal(normalizeInviteCode("ABC"), "");
  assert.equal(normalizeInviteCode("ABCD-EFG0"), "");
  assert.equal(normalizeInviteCode(undefined), "");
});

test("jeton : un id de document, jamais un chemin", () => {
  assert.equal(normalizeInviteToken("0b6f2c3e-1111-2222-3333-444455556666"), "0b6f2c3e-1111-2222-3333-444455556666");
  assert.equal(normalizeInviteToken("../users/quelqu-un/data"), "");
  assert.equal(normalizeInviteToken(""), "");
});

test("première acceptation : relie, partage vide", () => {
  assert.deepEqual(planClaim(base),
    { ok: true, setUid: true, consent: "granted", consentChanges: true, resetSharing: true });
});

test("déjà accepté sur la page web : relie sans redemander", () => {
  assert.deepEqual(planClaim({ ...base, consent: "granted" }),
    { ok: true, setUid: true, consent: "granted", consentChanges: false, resetSharing: true });
});

test("déjà relié et accepté : le partage choisi ne bouge pas", () => {
  assert.deepEqual(planClaim({ ...base, consent: "granted", ficheUid: "me", sharedDomainCount: 3 }),
    { ok: true, setUid: false, consent: "granted", consentChanges: false, resetSharing: false });
});

test("fiche d'un autre compte : reprise seulement si rien n'est partagé ou compte disparu", () => {
  const other = { ...base, ficheUid: "autre", consent: "granted" };
  assert.equal(planClaim({ ...other, sharedDomainCount: 2 }).reason, "already_linked");
  assert.equal(planClaim({ ...other, sharedDomainCount: 2, accept: false }).reason, "already_linked");
  assert.equal(planClaim(other).setUid, true);
  const gone = planClaim({ ...other, sharedDomainCount: 2, ficheAccountGone: true });
  assert.equal(gone.setUid, true);
  assert.equal(gone.resetSharing, true);
});

test("sans compte, ou avec un autre coach : refusé", () => {
  assert.equal(planClaim({ ...base, anonymous: true }).reason, "sign_in_required");
  assert.equal(planClaim({ ...base, otherActive: true }).reason, "other_coach");
  assert.equal(planClaim({ ...base, otherActive: true, accept: false }).consent, "revoked");
});

test("la fiche active passe devant, puis la plus récente", () => {
  const f = (id, consent, at) => ({ id, coacheeUid: null, consent, at });
  assert.equal(pickFiche([]), null);
  assert.equal(pickFiche([f("a", "revoked", 9), f("b", "pending", 1), f("c", "pending", 5)]).id, "c");
  assert.equal(pickFiche([f("a", "pending", 9), f("b", "granted", 1)]).id, "b");
});

test("nom du coach", () => {
  assert.equal(coachDisplayName(" Marie ", "x"), "Marie");
  assert.equal(coachDisplayName("", "Paul"), "Paul");
  assert.equal(coachDisplayName(null, null), "Ton coach");
  assert.equal(escapeHtml("<b>'A' & \"B\"</b>"), "&lt;b&gt;&#39;A&#39; &amp; &quot;B&quot;&lt;/b&gt;");
});
