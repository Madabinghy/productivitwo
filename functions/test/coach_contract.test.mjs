import test from "node:test";
import assert from "node:assert/strict";
import { buildContract, blocksForCoach, contractReportLines, contractSinceYmd, mondayOf, visibleObjectives, wallMsOf } from "../lib/coach_contract.js";

const TZ = -240; // Martinique
const NOW = new Date("2026-12-22T16:00:00Z"); // mardi, midi sur place
const activities = [
  { id: "write", name: "Écrire", type: "time", domainId: "work" },
  { id: "run", name: "Courir", type: "time", domainId: "sport" },
  { id: "read", name: "Lecture", type: "habit", habitFreq: 0, habitTarget: 1, domainId: "work" },
  { id: "tidy", name: "Ranger", type: "habit", habitFreq: 1, habitTarget: 2, domainId: "work" },
  { id: "secret", name: "Thérapie", type: "time", domainId: "private" },
];
const book = {
  id: "book", title: "Finir le livre", domainId: "work", status: "active", startDate: "2026-12-01", endDate: "2027-01-31",
  timeCommitments: [{ activityId: "write", weeklyMin: 300 }, { activityId: "secret", weeklyMin: 60 }],
  routineCommitments: [{ activityId: "read" }],
  metric: { label: "Pages", unit: "p.", startValue: 0, targetValue: 200 },
  readings: [{ date: "2026-12-10", value: 40 }], checkInEvery: 7,
};
const build = (over = {}) => buildContract({
  objectives: [book], activities, sharedDomains: new Set(["work"]), hits: [], now: NOW, tz: TZ, dayStartMin: 300, detail: true,
  sessions: [
    { activityId: "write", startAt: "2026-12-21T09:00:00.000", endAt: "2026-12-21T12:00:00.000" },
    { activityId: "write", startAt: "2026-12-20T09:00:00.000", endAt: "2026-12-20T14:00:00.000", deleted: true },
    { activityId: "write", startAt: "2026-12-02T09:00:00.000", endAt: "2026-12-02T10:00:00.000" },
    { activityId: "secret", startAt: "2026-12-21T09:00:00.000", endAt: "2026-12-21T12:00:00.000" },
  ],
  ...over,
});

test("les heures promises deviennent un engagement, sans chrono supprimé ni domaine fermé", () => {
  const c = build();
  assert.deepEqual(c.engagements.map((e) => [e.id, e.kind, e.done, e.target, e.kept]), [
    ["write", "time", 180, 300, false],
    ["read", "routine", 0, 7, false],
  ]);
  assert.equal(c.objectives[0].doneMin, 240);
  assert.deepEqual(c.minutesByActivity, { write: 180 });
  assert.equal(JSON.stringify(c).includes("Thérapie"), false);
  assert.equal(JSON.stringify(c).includes("secret"), false);
});

test("statuts seulement : ni minutes ni valeur relevée", () => {
  const c = build({ detail: false });
  const e = c.engagements[0];
  assert.equal(e.done, null);
  assert.equal(e.target, null);
  assert.equal(c.objectives[0].doneMin, null);
  assert.equal(c.objectives[0].metric, null);
  assert.equal(c.objectives[0].resultStatus, "behind");
  const txt = contractReportLines(c.objectives, c.engagements).join("\n");
  assert.match(txt, /Écrire : en retard/);
  assert.doesNotMatch(txt, /promises|40/);
});

test("un objectif commencé il y a peu ne doit que ses jours", () => {
  const c = build({ objectives: [{ ...book, startDate: "2026-12-21" }] });
  assert.equal(c.engagements[0].target, 86); // 2 jours sur 7
  assert.equal(c.engagements[0].kept, true);
});

test("sans objectif, toutes les routines du périmètre ; avec, seulement les siennes", () => {
  assert.deepEqual(build({ objectives: [] }).engagements.map((e) => e.id), ["read", "tidy"]);
  assert.deepEqual(build().engagements.map((e) => e.id), ["write", "read"]);
});

test("objectifs visibles : domaine partagé, ou sans domaine si tout est partagé", () => {
  const dom = new Map(activities.map((a) => [a.id, a.domainId]));
  const o = (x) => ({ status: "active", ...x });
  const seen = visibleObjectives([
    o({ id: "a", domainId: "work" }), o({ id: "b", domainId: "private" }),
    o({ id: "c", timeCommitments: [{ activityId: "write" }] }),
    o({ id: "d", timeCommitments: [{ activityId: "write" }, { activityId: "secret" }] }),
    o({ id: "e" }), { id: "f", domainId: "work", status: "archived" },
  ], dom, new Set(["work"]));
  assert.deepEqual(seen.map((x) => x.id), ["a", "c"]);
});

test("heure de la personne : chrono sans fuseau, dernière activité en instant réel", () => {
  assert.equal(new Date(wallMsOf("2026-12-22T16:00:00Z", TZ)).toISOString(), "2026-12-22T12:00:00.000Z");
  assert.equal(new Date(wallMsOf("2026-12-22T12:00:00.000", TZ)).toISOString(), "2026-12-22T12:00:00.000Z");
  assert.equal(build().lastActivityAt, "2026-12-21T13:00:00.000Z");
});

test("chrono en cours compté, chrono oublié ignoré", () => {
  const open = (startAt) => build({ sessions: [{ activityId: "write", startAt, endAt: null }] }).engagements[0].done;
  assert.equal(open("2026-12-22T11:00:00.000"), 60);
  assert.equal(open("2026-12-20T11:00:00.000"), 0);
});

test("tendance : quatre barres, l'avant-promesse ne compte pas", () => {
  const c = build({ objectives: [{ ...book, routineCommitments: [], startDate: "2026-12-14" }] });
  assert.deepEqual(c.weeks.map((w) => [w.startYmd, w.label]), [["2026-11-30", "S-3"], ["2026-12-07", "S-2"], ["2026-12-14", "S-1"], ["2026-12-15", "7 j"]]);
  assert.equal(c.weeks[0].pct, 0);
  assert.equal(c.weeks[3].pct, 60);
  assert.equal(mondayOf("2026-12-22"), "2026-12-21");
});

test("relire assez loin, 400 jours au plus", () => {
  assert.equal(contractSinceYmd([], "2026-12-22", TZ, 300), "2026-11-30");
  assert.equal(contractSinceYmd([{ ...book, startDate: "2026-06-01" }], "2026-12-22", TZ, 300), "2026-06-01");
  assert.equal(contractSinceYmd([{ ...book, startDate: "2020-01-01" }], "2026-12-22", TZ, 300), "2025-11-17");
});

test("blocs du jour : domaine fermé écarté, rendez-vous privé sans titre", () => {
  const act = new Map(activities.map((a) => [a.id, a.domainId]));
  const proj = new Map([["p1", "work"], ["p2", "private"], ["p3", ""]]);
  const b = (x) => ({ startTime: "09:00", durationMin: 30, status: "pending", ...x });
  const out = blocksForCoach([
    b({ title: "Écrire", activityId: "write" }), b({ title: "Séance psy", activityId: "secret" }),
    b({ title: "Projet fermé", projectId: "p2" }), b({ title: "Projet ouvert", projectId: "p1" }),
    b({ title: "Dentiste" }), b({ title: "Flou", projectId: "p3" }), b({ title: "Deep work", timeBlock: "deep" }),
    b({ title: "Mixte", projectId: "p1", extraTargets: [{ projectId: "p2" }] }), b({ title: "X", status: "deleted" }),
  ], act, proj, new Set(["work"]));
  assert.deepEqual(out.map((x) => x.title), ["Écrire", "Projet ouvert", "Créneau personnel", "Créneau personnel", "Deep work"]);
});
