// « Monter de rang » côté Claude (outils MCP get_rank_plan / set_rank_goal, 2026-12-22).
// Port de lib/utils/{rank_plan,hours_rank,week_hours,life_natures}.dart : GARDER ALIGNÉS.
// Logique pure, testée dans test/rank_plan.test.mjs. Les heures sont des « heures murales » en ms UTC.
import { isBasicNeedName, isRestName, parisOffsetMin } from "./elan";

export const RANK_STEP_MIN = 240;
export const RANK_MAX = 25;
export const PLAN_DAY_MAX = 17 * 60;
/** Part de l'effort visé qu'on programme : le reste du temps actif ne se programme pas. */
export const PROPOSE_RATIO = 0.8;
const WEEK_MIN = 168 * 60;
const MIN = 60_000;
const DAY = 86_400_000;

export const rankLevelOf = (activeMin: number): number => Math.min(RANK_MAX, Math.floor(Math.max(0, activeMin) / RANK_STEP_MIN));
export const rankFloorMin = (level: number): number => Math.min(RANK_MAX, Math.max(0, level)) * RANK_STEP_MIN;

export interface PlanSession { activityId?: string; startAt?: string; endAt?: string | null; deleted?: boolean }
export interface PlanActivity { id: string; name?: string; domainId?: string; deleted?: boolean }
export interface PlanDomain { id: string; name?: string; deleted?: boolean }
export interface PlanBlock {
  title?: string; category?: string; status?: string; startTime?: string; durationMin?: number;
  activityId?: string | null; timeBlock?: string | null;
}

const NATURES = ["night", "sessions", "meals", "money", "work", "practice", "tracking", "upkeep", "leisure"];
const SPORT = ["sport", "muscu", "fitness", "course", "running", "natation", "yoga", "vélo", "velo", "gym", "cardio", "entraînement", "entrainement"];

/** Domaine de détente : la nature choisie dans l'app (`data/meta.lifeNatures`), sinon devinée par le nom. */
export function isLeisureDomain(d: PlanDomain, natures: unknown): boolean {
  const chosen = natures && typeof natures === "object" ? (natures as Record<string, unknown>)[d.id] : undefined;
  if (typeof chosen === "string" && NATURES.includes(chosen)) return chosen === "leisure";
  const n = (d.name ?? "").toLowerCase();
  if (/sommeil|nuit|repos/.test(n) || SPORT.some((k) => n.includes(k)) || /repas|nutrition|alimentation|cuisine|manger/.test(n)) return false;
  return /chill|détente|detente|loisir|divertissement|hobb|relax|plaisir|amus|temps libre|\bfun\b|\bjeux?\b/.test(n);
}

export function leisureIds(domains: PlanDomain[], activities: PlanActivity[], natures: unknown): Set<string> {
  const dom = new Set(domains.filter((d) => d.deleted !== true && isLeisureDomain(d, natures)).map((d) => d.id));
  return new Set(activities.filter((a) => a.deleted !== true && dom.has(a.domainId ?? "")).map((a) => a.id));
}

/** Heure murale (ms) : l'app écrit sans fuseau, le serveur en UTC « …Z ». */
export function wallOf(iso: string, offsetMin: number | null): number {
  if (!/([zZ]|[+-]\d{2}:?\d{2})$/.test(iso)) return Date.parse(`${iso}Z`);
  const ms = Date.parse(iso);
  return ms + (offsetMin ?? parisOffsetMin(new Date(ms))) * MIN;
}
export const wallNow = (now: Date, offsetMin: number | null): number => now.getTime() + (offsetMin ?? parisOffsetMin(now)) * MIN;

/** Minutes actives entre chaque paire de `cuts` : une minute compte une fois, sommeil > besoins de base > détente > actif. */
export function activeMinBetween(o: {
  sessions: PlanSession[]; activities: PlanActivity[]; leisure: Set<string>; nowWall: number; offsetMin: number | null; cuts: number[];
}): number[] {
  const { cuts } = o;
  const from = cuts[0];
  const n = Math.floor((cuts[cuts.length - 1] - from) / MIN);
  const cells = new Uint8Array(n); // 0 libre · 1 actif · 2 détente, besoin de base ou sommeil
  const names = new Map(o.activities.map((a) => [a.id, a.name]));
  for (const s of o.sessions) {
    if (s.deleted === true || !s.startAt) continue;
    const start = wallOf(s.startAt, o.offsetMin);
    const end = s.endAt ? wallOf(s.endAt, o.offsetMin) : o.nowWall;
    if (!isFinite(start) || !isFinite(end) || end <= from) continue;
    const id = s.activityId ?? "";
    const name = names.get(id);
    // Repas et douche comptent dans les heures actives (bien-être, 2026-12-29) ; sommeil, sieste et détente non.
    const kind = isRestName(name) || (o.leisure.has(id) && !isBasicNeedName(name)) ? 2 : 1;
    const i1 = Math.min(n, Math.floor((end - from) / MIN));
    for (let i = Math.max(0, Math.floor((start - from) / MIN)); i < i1; i++) if (kind > cells[i]) cells[i] = kind;
  }
  return cuts.slice(1).map((to, k) => {
    let sum = 0;
    for (let i = Math.floor((cuts[k] - from) / MIN); i < Math.floor((to - from) / MIN); i++) if (cells[i] === 1) sum++;
    return sum;
  });
}

const addDays = (ymd: string, n: number): string => new Date(Date.parse(`${ymd}T00:00:00Z`) + n * DAY).toISOString().slice(0, 10);
const dayMs = (ymd: string): number => Date.parse(`${ymd}T00:00:00Z`);
const sum = (l: number[]): number => l.reduce((a, b) => a + b, 0);

export interface DayRule { today: string; past: number[]; done: number; leftMin: number; level: number; activeMin: number }

/** `past` = les 7 jours vécus d'avant, le même jour de la semaine passée d'abord ; `done` = aujourd'hui. */
export function dayRule(o: {
  sessions: PlanSession[]; activities: PlanActivity[]; leisure: Set<string>; now: Date; offsetMin: number | null; dayStartMin: number;
}): DayRule {
  const nowWall = wallNow(o.now, o.offsetMin);
  const nowMin = Math.floor(nowWall / MIN) * MIN;
  const today = new Date(nowWall - o.dayStartMin * MIN).toISOString().slice(0, 10);
  const base = { sessions: o.sessions, activities: o.activities, leisure: o.leisure, nowWall, offsetMin: o.offsetMin };
  const cuts = Array.from({ length: 9 }, (_, k) => dayMs(addDays(today, k - 7)) + o.dayStartMin * MIN);
  const v = activeMinBetween({ ...base, cuts });
  const [activeMin] = activeMinBetween({ ...base, cuts: [nowMin - WEEK_MIN * MIN, nowMin] });
  return {
    today, past: v.slice(0, 7), done: v[7], activeMin, level: rankLevelOf(activeMin),
    leftMin: Math.max(0, Math.floor((cuts[8] - nowWall) / MIN)),
  };
}

export const needFor = (r: DayRule, level: number): number => Math.max(0, rankFloorMin(level) - sum(r.past.slice(1)));

/** Le dimanche visé : celui de la semaine tant qu'il reste 4 jours avec aujourd'hui, sinon le suivant. */
export function planSunday(today: string): string {
  const left = (7 - new Date(dayMs(today)).getUTCDay()) % 7;
  return addDays(today, left >= 3 ? left : left + 7);
}

export interface PlanDay { ymd: string; min: number; lastWeek: number; lastWeekPlanned: boolean; level: number }

export function evenEffort(r: DayRule, goal: number): number {
  const n = Math.round((dayMs(planSunday(r.today)) - dayMs(r.today)) / DAY) + 1;
  const need = rankFloorMin(goal) - (n >= 7 ? 0 : sum(r.past.slice(n)));
  const up = (m: number, k: number) => Math.max(0, Math.ceil(m / k));
  const window = Math.min(n, 7);
  let e = up(need, window);
  if (n <= 7 && e < r.done) e = window === 1 ? r.done : up(need - r.done, window - 1);
  return Math.min(e, PLAN_DAY_MAX);
}

export function rankPlan(r: DayRule, goal: number, edits: Record<string, number> = {}): PlanDay[] {
  const sunday = planSunday(r.today);
  const e = evenEffort(r, goal);
  const all = [...r.past];
  const out: PlanDay[] = [];
  for (let i = 0; ; i++) {
    const ymd = addDays(r.today, i);
    if (ymd > sunday) return out;
    const m = Math.max(edits[ymd] ?? e, i === 0 ? r.done : 0);
    all.push(m);
    out.push({ ymd, min: m, lastWeek: all[all.length - 8], lastWeekPlanned: i >= 7, level: rankLevelOf(sum(all.slice(-7))) });
  }
}

export interface RankGoal { sunday: string; goal: number; edits: Record<string, number> }

export function parseRankGoal(raw: unknown): RankGoal | null {
  if (!raw || typeof raw !== "object") return null;
  const m = raw as Record<string, unknown>;
  if (typeof m.sunday !== "string" || typeof m.goal !== "number") return null;
  const edits: Record<string, number> = {};
  for (const [k, v] of Object.entries((m.edits as Record<string, unknown>) ?? {})) {
    if (typeof v === "number") edits[k] = Math.min(PLAN_DAY_MAX, Math.max(0, Math.trunc(v)));
  }
  return { sunday: m.sunday, goal: Math.min(RANK_MAX, Math.max(1, Math.trunc(m.goal))), edits };
}

/** La stratégie de l'app : celle enregistrée pour ce dimanche, sinon le rang suivant à parts égales. */
export function goalOf(r: DayRule, saved: RankGoal | null): { goal: RankGoal; chosen: boolean } {
  const sunday = planSunday(r.today);
  if (saved && saved.sunday === sunday) return { goal: saved, chosen: true };
  return { goal: { sunday, goal: Math.min(RANK_MAX, Math.max(1, r.level + 1)), edits: {} }, chosen: false };
}

export interface GoalChange { goal?: number; days?: Array<{ date: string; minutes: number | null }>; even?: boolean }

/** Le nouveau réglage, ou la raison du refus. Comme dans l'app, changer de rang visé remet les jours à parts égales. */
export function planGoalChange(r: DayRule, saved: RankGoal | null, c: GoalChange): RankGoal | { error: string } {
  if (c.goal === undefined && !c.days?.length && c.even !== true) return { error: "Donne goal, days ou even:true." };
  const cur = goalOf(r, saved).goal;
  if (c.goal !== undefined && !(Number.isInteger(c.goal) && c.goal >= 1 && c.goal <= RANK_MAX)) return { error: `goal : un rang entier de 1 à ${RANK_MAX}.` };
  const goal = c.goal ?? cur.goal;
  const edits = c.even === true || goal !== cur.goal ? {} : { ...cur.edits };
  for (const d of c.days ?? []) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(d?.date ?? "") || d.date < r.today || d.date > cur.sunday) {
      return { error: `Jour ${d?.date} hors de la stratégie (${r.today} → ${cur.sunday}).` };
    }
    if (d.minutes === null) {
      delete edits[d.date];
      continue;
    }
    if (typeof d.minutes !== "number" || !isFinite(d.minutes) || d.minutes < 0 || d.minutes > PLAN_DAY_MAX) {
      return { error: `minutes du ${d.date} : de 0 à ${PLAN_DAY_MAX} (17 h), ou null pour revenir à parts égales.` };
    }
    edits[d.date] = Math.round(d.minutes);
  }
  return { sunday: cur.sunday, goal, edits };
}

/** Le temps actif posé au programme d'un jour (à faire, hors pauses, besoins de base, détente ; le parallèle une fois). */
export function postedActiveMin(blocks: PlanBlock[], names: Map<string, string | undefined>, leisure: Set<string>, fromMin = 0): number {
  const spans: [number, number][] = [];
  for (const b of blocks) {
    const len = b.durationMin ?? 0;
    if ((b.status ?? "pending") !== "pending" || b.category === "break" || len <= 0) continue;
    if (b.timeBlock === "leisure" || leisure.has(b.activityId ?? "") || isRestName(b.title) || isRestName(names.get(b.activityId ?? ""))) continue;
    const [h, m] = (b.startTime ?? "").split(":");
    const at = (parseInt(h, 10) || 0) * 60 + (parseInt(m, 10) || 0);
    spans.push([at, at + len]);
  }
  spans.sort((a, b) => a[0] - b[0]);
  let total = 0;
  let end = fromMin;
  for (const [a, b] of spans) {
    total += Math.max(0, b - Math.max(a, end));
    end = Math.max(end, b);
  }
  return total;
}

/** « 45 min », « 12 h », « 12 h 27 ». */
export function span(min: number): string {
  const m = Math.max(0, Math.round(min));
  if (m < 60) return `${m} min`;
  return m % 60 === 0 ? `${m / 60} h` : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")}`;
}

const NAMES = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"];
const label = (ymd: string): string => `${NAMES[new Date(dayMs(ymd)).getUTCDay()]} ${ymd}`;

export const RANK_NAME_RULE =
  "Parle des rangs par leur NUMÉRO seulement : leurs noms se découvrent dans l'app, n'en invente ni n'en révèle aucun.";

/** Ce que Claude lit : la règle du jour, la stratégie jour par jour, le programme en face. */
export function rankPlanText(o: { rule: DayRule; goal: RankGoal; chosen: boolean; preview?: boolean; posted: Record<string, number>; frozen: boolean }): string {
  const { rule: r, goal, posted } = o;
  if (o.frozen) return `Rang figé : l'utilisateur est au minimum (période difficile). Rien à tenir ni à viser, ne propose pas d'effort.\n${RANK_NAME_RULE}`;
  const plan = rankPlan(r, goal.goal, goal.edits);
  const leftFor = (l: number) => Math.max(0, needFor(r, l) - r.done);
  const left = (l: number, verb: string) =>
    leftFor(l) === 0 ? `rang ${l} acquis ce soir`
      : leftFor(l) <= r.leftMin ? `encore ${span(leftFor(l))} pour ${verb} le rang ${l}`
        : `le rang ${l} n'est plus atteignable aujourd'hui`;
  const end = plan[plan.length - 1];
  const todo = sum(plan.map((d) => d.min)) - r.done;
  const inPlan = sum(plan.map((d) => posted[d.ymd] ?? 0));
  return [
    `RANG ${r.level} sur ${RANK_MAX} · ${span(r.activeMin)} actives sur les 7 derniers jours (un rang = 4 h actives).`,
    `AUJOURD'HUI (${label(r.today)}) : ${span(r.done)} actives faites · ${left(r.level, "garder")}${r.level < RANK_MAX ? ` · ${left(r.level + 1, "gagner")}` : ""}.`,
    `RANG VISÉ : ${goal.goal} le ${label(goal.sunday)} (${o.preview ? "simulation, rien d'enregistré" : o.chosen ? "choisi par l'utilisateur" : "par défaut, l'utilisateur n'a rien choisi"}).`,
    end.level < goal.goal ? `⚠️ Avec cette répartition, la semaine finit au rang ${end.level}, pas au ${goal.goal}.` : "",
    "",
    "Jour · effort actif visé · le même jour la semaine passée · déjà posé au programme · rang du soir :",
    ...plan.map((d, i) => {
      const p = posted[d.ymd] ?? 0;
      const missing = d.min - p - (i === 0 ? r.done : 0);
      return `- ${label(d.ymd)} : ${span(d.min)}${goal.edits[d.ymd] !== undefined ? " (réglé à la main)" : ""} · ${d.lastWeekPlanned ? "prévu " : ""}${span(d.lastWeek)} · posé ${span(p)}${missing > 0 ? `, manque ${span(missing)}` : ", couvert"} · rang ${d.level}`;
    }),
    `Au programme : ${span(inPlan)} sur ${span(todo)} à faire.`,
    "",
    "Une journée remplace le même jour de la semaine passée : faire plus = monter, faire moins = descendre.",
    `Pour remplir une journée : schedule_day(mode:"fill"), blocs de temps ou d'activité, jusqu'à ${PROPOSE_RATIO * 100} % de l'effort visé (le reste du temps actif ne se programme pas), 15 min d'air, déjeuner gardé. Sommeil, pauses et détente ne comptent pas.`,
    RANK_NAME_RULE,
  ].filter((l, i, a) => l !== "" || a[i - 1] !== "").join("\n");
}

/** La ligne de plan_day pour un jour de la stratégie choisie ; vide sinon. */
export function rankDayLines(o: { rule: DayRule; goal: RankGoal; chosen: boolean; posted: Record<string, number>; frozen: boolean }, date: string): string[] {
  if (o.frozen || !o.chosen) return [];
  const d = rankPlan(o.rule, o.goal.goal, o.goal.edits).find((x) => x.ymd === date);
  if (!d) return [];
  const covered = (o.posted[date] ?? 0) + (date === o.rule.today ? o.rule.done : 0);
  const room = Math.round(d.min * PROPOSE_RATIO) - covered;
  return [
    ``,
    `── EFFORT VISÉ (rang ${o.goal.goal} le ${o.goal.sunday}) ──`,
    `${span(d.min)} actives visées ce jour · ${span(covered)} déjà faites ou posées.`,
    room >= 30
      ? `Pose encore ${span(room)} de travail au plus (80 % de l'effort visé), si la journée le permet.`
      : `Assez posé : n'ajoute pas de travail pour le rang, garde de l'air.`,
  ];
}
