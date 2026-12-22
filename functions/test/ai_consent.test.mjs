import { test } from "node:test";
import assert from "node:assert/strict";
import mod from "../lib/ai_consent.js";

const { aiConsentGiven } = mod;

test("sans accord explicite, rien ne part à l'IA", () => {
  assert.equal(aiConsentGiven(undefined), false);
  assert.equal(aiConsentGiven({}), false);
  assert.equal(aiConsentGiven({ aiConsent: { granted: false } }), false);
  assert.equal(aiConsentGiven({ aiConsent: { granted: "true" } }), false);
  assert.equal(aiConsentGiven({ aiConsent: { granted: true } }), true);
});
