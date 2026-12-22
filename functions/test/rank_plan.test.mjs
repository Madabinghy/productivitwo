import { test } from "node:test";
import assert from "node:assert/strict";
import {
  dayRule, evenEffort, goalOf, isLeisureDomain, leisureIds, needFor, parseDayLimits, parseRankGoal, planGoalChange, planSunday, postedActiveMin,
  rankDayLines, rankPlan, rankPlanText, wallOf,
} from "../lib/rank_plan.js";

const acts = [{ id: "w", name: "Travail", domainId: "b" }, { id: "s", name: "Sommeil", domainId: "n" }, { id: "j", name: "Zelda", domainId: "c" }];
// Mêmes chiffres que test/rank_plan_test.dart : la règle doit dire pareil que l'app.
const H = (h, m = 0) => h * 60 + m;
const rule = (over = {}) => ({ today: "2026-12-21", past: [H(8), H(8), H(8), H(8), H(8), H(8), H(8)], done: H(2), leftMin: H(10), level: 14, activeMin: H(58), ...over });

test("les minutes : une fois chacune, détente et sommeil jamais actifs, fuseaux mêlés, chrono en cours", () => {
  const sessions = [
    { activityId: "w", startAt: "2026-12-21T08:00:00.000", endAt: "2026-12-21T10:00:00.000" },
    { activityId: "w", startAt: "2026-12-21T08:30:00.000Z", endAt: "2026-12-21T09:30:00.000Z" }, // 9 h 30 → 10 h 30 à Paris
    { activityId: "j", startAt: "2026-12-21T08:00:00.000", endAt: "2026-12-21T08:30:00.000" },
    { activityId: "s", startAt: "2026-12-20T22:00:00.000", endAt: "2026-12-21T06:00:00.000" },
    { activityId: "w", startAt: "2026-12-14T09:00:00.000", endAt: "2026-12-14T11:00:00.000" },
    { activityId: "w", startAt: "2026-12-21T18:00:00.000", endAt: null },
    { activityId: "w", startAt: "2026-12-21T12:00:00.000", endAt: "2026-12-21T13:00:00.000", deleted: true },
  ];
  const r = dayRule({ sessions, activities: acts, leisure: new Set(["j"]), now: new Date("2026-12-21T18:00:00Z"), offsetMin: 60, dayStartMin: 300 });
  assert.equal(r.today, "2026-12-21");
  assert.equal(r.done, H(3)); // 8 h 30 → 10 h 30, puis 18 h → 19 h
  assert.equal(r.past[0], H(2));
  assert.equal(r.activeMin, H(3)); // lundi matin d'avant est sorti des 168 h
  assert.equal(r.leftMin, H(10));
  // Après minuit, avant la bascule : encore la journée d'avant.
  assert.equal(dayRule({ sessions: [], activities: acts, leisure: new Set(), now: new Date("2026-12-22T01:00:00Z"), offsetMin: 60, dayStartMin: 300 }).today, "2026-12-21");
  assert.equal(wallOf("2026-07-01T10:00:00Z", null), Date.parse("2026-07-01T12:00:00Z"));
});

test("dimanche visé, parts égales, rang du soir", () => {
  assert.equal(planSunday("2026-12-21"), "2026-12-27");
  assert.equal(planSunday("2026-12-24"), "2026-12-27");
  assert.equal(planSunday("2026-12-25"), "2027-01-03");
  assert.equal(planSunday("2026-12-27"), "2027-01-03");
  const r = rule();
  assert.equal(needFor(r, 14), H(8));
  assert.equal(evenEffort(r, 17), Math.ceil(H(68) / 7));
  const plan = rankPlan(r, 17);
  assert.deepEqual([plan.length, plan[6].ymd, plan[6].level], [7, "2026-12-27", 17]);
  assert.equal(rankPlan(r, 17, { "2026-12-22": 0 })[6].level, 14);
  // Journée déjà au-dessus : elle allège les autres. Au-delà d'une semaine, on se compare au prévu.
  assert.equal(evenEffort(rule({ done: H(14) }), 14), H(7));
  const fri = rankPlan(rule({ today: "2026-12-25" }), 15);
  assert.deepEqual([fri.length, fri[7].lastWeekPlanned, fri[7].lastWeek], [10, true, fri[0].min]);
});

test("détente : le choix de l'app gagne, sinon le nom", () => {
  assert.equal(isLeisureDomain({ id: "c", name: "Chill" }, undefined), true);
  assert.equal(isLeisureDomain({ id: "c", name: "Chill" }, { c: "work" }), false);
  assert.equal(isLeisureDomain({ id: "b", name: "Business" }, { b: "leisure" }), true);
  assert.equal(isLeisureDomain({ id: "x", name: "Repos et loisirs" }, {}), false);
  assert.equal(isLeisureDomain({ id: "x", name: "Jeux" }, { x: "inconnue" }), true);
  assert.deepEqual([...leisureIds([{ id: "c", name: "Chill" }, { id: "b", name: "Business" }], acts, undefined)], ["j"]);
});

test("posé au programme : sans pause, repas ni détente, le parallèle une fois", () => {
  const b = (startTime, durationMin, o = {}) => ({ title: "Travail", category: "project", status: "pending", startTime, durationMin, ...o });
  const blocks = [b("09:00", 120), b("10:00", 90), b("12:00", 60, { title: "Déjeuner" }), b("14:00", 15, { category: "break" }), b("15:00", 60, { status: "done" }), b("20:00", 60, { timeBlock: "leisure" }), b("21:00", 60, { activityId: "j" })];
  const names = new Map(acts.map((a) => [a.id, a.name]));
  assert.equal(postedActiveMin(blocks, names, new Set(["j"])), 150);
  assert.equal(postedActiveMin(blocks, names, new Set(["j"]), 630), 60);
});

test("régler : refus clairs, changer de rang efface les jours, le reste est gardé", () => {
  const r = rule();
  assert.deepEqual(goalOf(r, { sunday: "2026-12-20", goal: 20, edits: {} }), { goal: { sunday: "2026-12-27", goal: 15, edits: {} }, chosen: false });
  const saved = { sunday: "2026-12-27", goal: 16, edits: { "2026-12-25": 540 } };
  assert.deepEqual(planGoalChange(r, saved, { days: [{ date: "2026-12-22", minutes: 300 }] }).edits, { "2026-12-25": 540, "2026-12-22": 300 });
  assert.deepEqual(planGoalChange(r, saved, { days: [{ date: "2026-12-25", minutes: null }] }).edits, {});
  assert.deepEqual(planGoalChange(r, saved, { goal: 17 }), { sunday: "2026-12-27", goal: 17, edits: {} });
  assert.deepEqual(planGoalChange(r, saved, { goal: 16 }).edits, saved.edits);
  assert.deepEqual(planGoalChange(r, saved, { even: true }).edits, {});
  for (const bad of [{}, { goal: 26 }, { goal: 0 }, { goal: 1.5 }, { days: [{ date: "2026-12-28", minutes: 60 }] }, { days: [{ date: "2026-12-22", minutes: 2000 }] }, { days: [{ date: "2026-12-22" }] }]) {
    assert.ok("error" in planGoalChange(r, saved, bad), JSON.stringify(bad));
  }
  assert.equal(parseRankGoal("oups"), null);
  assert.deepEqual(parseRankGoal({ sunday: "2026-12-27", goal: 40, edits: { a: 5000 } }), { sunday: "2026-12-27", goal: 25, edits: { a: 1020 } });
});

test("ce que Claude lit", () => {
  const goal = { sunday: "2026-12-27", goal: 17, edits: { "2026-12-22": 300 } };
  const o = { rule: rule(), goal, chosen: true, posted: { "2026-12-22": 360, "2026-12-23": 240 }, frozen: false };
  const t = rankPlanText(o);
  assert.match(t, /encore 6 h pour garder le rang 14 · encore 10 h pour gagner le rang 15/);
  assert.match(t, /mardi 2026-12-22 : 5 h \(réglé à la main\) · 8 h · posé 6 h, couvert/);
  assert.match(t, /mercredi 2026-12-23 : 9 h 43 · 8 h · posé 4 h, manque 5 h 43/);
  assert.match(t, /finit au rang 15, pas au 17/);
  assert.doesNotMatch(t, /Pilier|Forgeron|Machine|Udarnik/);
  assert.match(rankPlanText({ ...o, frozen: true }), /figé/);
  assert.match(rankDayLines(o, "2026-12-23").join("\n"), /9 h 43 actives visées ce jour · 4 h déjà.*\nPose encore 3 h 46/);
  assert.match(rankDayLines(o, "2026-12-22").join("\n"), /Assez posé/);
  assert.deepEqual(rankDayLines({ ...o, chosen: false }, "2026-12-23"), []);
  assert.deepEqual(rankDayLines(o, "2026-12-29"), []);
});

test("limites : mêmes chiffres que l'app, repos et limite dits à Claude", () => {
  const limits = parseDayLimits({ sat: 360, sun: 0, mon: -5, tue: "x" }, null);
  assert.deepEqual(limits, { perDay: { sat: 360, sun: 0 }, spanMin: 840 });
  assert.equal(parseDayLimits(null, { startMin: 240, endMin: 1200 }).spanMin, 960);
  const r = rule();
  const plan = rankPlan(r, 14, {}, limits);
  assert.deepEqual(plan.map((d) => d.min), [600, 600, 600, 600, 600, 360, 0]);
  assert.deepEqual([plan[6].rest, plan[6].level], [true, 14]);
  assert.equal(rankPlan(r, 14, { "2026-12-27": 240 }, limits)[6].min, 240);
  assert.equal(evenEffort(r, 25, limits), 840);
  assert.equal(evenEffort(r, 14, parseDayLimits({ sat: 720 }, null)), 480);
  const o = { rule: r, goal: { sunday: "2026-12-27", goal: 25, edits: {} }, chosen: true, posted: {}, frozen: false, limits };
  const t = rankPlanText(o);
  assert.match(t, /hors d'atteinte : 19 au mieux/);
  assert.match(t, /samedi 2026-12-26 : 6 h \(limite 6 h\)/);
  assert.match(t, /dimanche 2026-12-27 : 0 min \(jour de repos\)/);
  assert.match(rankDayLines(o, "2026-12-27").join("\n"), /JOUR DE REPOS/);
  // Sans rang choisi, ou au-delà du dimanche visé : la limite de la semaine compte encore.
  assert.match(rankDayLines({ ...o, chosen: false }, "2026-12-26").join("\n"), /6 h actives au plus/);
  assert.match(rankDayLines(o, "2027-01-03").join("\n"), /JOUR DE REPOS/);
  assert.deepEqual(rankDayLines({ ...o, chosen: false }, "2026-12-23"), []);
});
