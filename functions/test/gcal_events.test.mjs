import test from "node:test";
import assert from "node:assert/strict";
import { eventIdFor, splitDuplicates } from "../lib/gcal_events.js";

test("id fixe : le même pour le même bloc, accepté par Google", () => {
  const id = eventIdFor("2026-12-22", "f2a6515f-fcaa");
  assert.equal(id, eventIdFor("2026-12-22", "f2a6515f-fcaa"));
  assert.notEqual(id, eventIdFor("2026-12-23", "f2a6515f-fcaa"));
  assert.match(id, /^[a-v0-9]{5,1024}$/);
});

const ev = (id, created) => ({ id, created });

test("doubles créés à la même seconde : un seul reste, le même quel que soit l'ordre", () => {
  const a = ev("sg4u", "2026-12-22T03:17:57Z"), b = ev("22uf", "2026-12-22T03:17:58Z");
  for (const l of [[a, b], [b, a]]) {
    const r = splitDuplicates(l, "p2x");
    assert.equal(r.keep.id, "sg4u");
    assert.deepEqual(r.extra.map((e) => e.id), ["22uf"]);
  }
  const c = ev("b", "2026-12-22T03:17:58Z"), d = ev("a", "2026-12-22T03:17:58Z");
  assert.equal(splitDuplicates([c, d], "p2x").keep.id, "a");
  assert.equal(splitDuplicates([d, c], "p2x").keep.id, "a");
});

test("l'événement à id fixe est gardé", () => {
  const r = splitDuplicates([ev("a", "2026-12-22T03:17:57Z"), ev("p2x", "2026-12-22T03:17:59Z")], "p2x");
  assert.equal(r.keep.id, "p2x");
  assert.deepEqual(r.extra.map((e) => e.id), ["a"]);
});

test("une copie faite à la main plus tard, ou sans date, n'est jamais retirée", () => {
  assert.deepEqual(splitDuplicates([ev("a", "2026-12-22T03:17:57Z"), ev("b", "2026-12-22T03:25:00Z")], "p2x").extra, []);
  assert.deepEqual(splitDuplicates([ev("a", "2026-12-22T03:17:57Z"), ev("b")], "p2x").extra, []);
  assert.deepEqual(splitDuplicates([], "p2x"), { keep: null, extra: [] });
});
