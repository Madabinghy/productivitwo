// Le contrat d'engagement tel que le coach le lit : objectifs en cours, heures
// promises, routines, et la tendance sur quatre semaines. Fonctions pures : le
// périmètre (domaines partagés, granularité) est appliqué ICI, avant de sortir.

import { parisOffsetMin } from "./elan";
import { objectiveStartYmd, summarizeTrajectory, TrajectoryStatus } from "./objective_trajectory";

type Json = Record<string, unknown>;

// Engagement « tenu » dès 80 % de sa cible, même règle que
// lib/utils/engagement_stats.dart (kKeptRatio).
export const KEPT_RATIO = 0.8;
const DAY = 86400000;

export interface ContractEngagement {
  id: string;
  kind: "time" | "routine";
  domainId: string | null;
  label: string;
  // Minutes pour "time", occurrences pour "routine". Null = le temps n'est pas
  // partagé (granularité « statuts seulement ») : il ne reste que `kept`.
  target: number | null;
  done: number | null;
  kept: boolean;
}

export interface ContractObjective {
  id: string;
  title: string;
  rush: boolean;
  domainId: string | null;
  endDate: string | null;
  // Moyens (heures promises depuis le début) et résultat (relevés).
  meansStatus: TrajectoryStatus;
  resultStatus: TrajectoryStatus | null;
  readingDue: boolean;
  engagementIds: string[];
  // Granularité « détail » seulement.
  doneMin: number | null;
  expectedMin: number | null;
  metric: {
    label: string; unit: string | null;
    start: number; target: number; latest: number | null; latestDate: string | null; expected: number;
  } | null;
}

export interface ContractWeek { startYmd: string; label: string; pct: number }

export interface Contract {
  objectives: ContractObjective[];
  engagements: ContractEngagement[];
  weeks: ContractWeek[];
  minutesByActivity: Record<string, number>; // 7 derniers jours, activités partagées
  lastActivityAt: string | null; // instant réel, périmètre partagé
}

function addDays(ymd: string, n: number): string {
  return new Date(Date.parse(`${ymd}T12:00:00Z`) + n * DAY).toISOString().slice(0, 10);
}
function daysBetween(a: string, b: string): number {
  return Math.round((Date.parse(`${b}T12:00:00Z`) - Date.parse(`${a}T12:00:00Z`)) / DAY);
}
/** Lundi de la semaine de `ymd`. */
export function mondayOf(ymd: string): string {
  return addDays(ymd, -((new Date(`${ymd}T12:00:00Z`).getUTCDay() + 6) % 7));
}
function list(v: unknown): Json[] {
  return Array.isArray(v) ? (v as Json[]).filter((x) => x && typeof x === "object") : [];
}

/** Heure murale (ms) de la personne : l'app écrit ses dates SANS fuseau (heure
 *  de son téléphone), le serveur en UTC « …Z ». Toute comparaison passe par là. */
export function wallMsOf(v: unknown, tz: number | null): number | null {
  if (v && typeof (v as { toDate?: unknown }).toDate === "function") {
    return toWall((v as { toDate(): Date }).toDate().getTime(), tz);
  }
  if (typeof v === "number") return toWall(v, tz);
  if (typeof v !== "string" || v === "") return null;
  const zoned = /(Z|[+-]\d{2}:?\d{2})$/.test(v) && v.includes("T");
  const t = Date.parse(zoned || !v.includes("T") ? v : `${v}Z`);
  if (!Number.isFinite(t)) return null;
  return zoned ? toWall(t, tz) : t;
}
export function toWall(ms: number, tz: number | null): number {
  return ms + (tz ?? parisOffsetMin(new Date(ms))) * 60000;
}
/** Instant réel d'une heure murale. */
export function fromWall(wall: number, tz: number | null): number {
  return wall - (tz ?? parisOffsetMin(new Date(wall))) * 60000;
}
/** Jour vécu (bascule à `dayStart`) d'une heure murale. */
export function livedYmdOfWall(wall: number, dayStart: number): string {
  return new Date(wall - dayStart * 60000).toISOString().slice(0, 10);
}
function toYmd(v: unknown, tz: number | null, dayStart: number): string | null {
  const w = wallMsOf(v, tz);
  return w == null ? null : livedYmdOfWall(w, dayStart);
}

function isActive(o: Json): boolean {
  return o.deleted !== true && (o.status === undefined || o.status === null || o.status === "active");
}

/** Objectifs en cours que le coach a le droit de lire : celui d'un domaine
 *  partagé, ou sans domaine si TOUS ses engagements sont dans le périmètre. */
export function visibleObjectives(objectives: Json[], activityDomain: Map<string, string>, shared: Set<string>): Json[] {
  return objectives.filter((o) => {
    if (!isActive(o)) return false;
    const d = String(o.domainId ?? "");
    if (d) return shared.has(d);
    const ids = [...list(o.timeCommitments), ...list(o.routineCommitments)].map((c) => String(c.activityId ?? ""));
    return ids.length > 0 && ids.every((id) => shared.has(activityDomain.get(id) ?? ""));
  });
}

/** Premier jour à relire pour mesurer les heures promises (400 jours au plus). */
export function contractSinceYmd(objectives: Json[], todayYmd: string, tz: number | null, dayStart: number): string {
  const starts = objectives
    .filter((o) => list(o.timeCommitments).length > 0)
    .map((o) => objectiveStartYmd(o, todayYmd, (v) => toYmd(v, tz, dayStart)));
  const floor = addDays(todayYmd, -400);
  const min = [addDays(mondayOf(todayYmd), -21), ...starts].sort()[0];
  return min < floor ? floor : min;
}

export function buildContract(input: {
  objectives: Json[];
  activities: Json[]; // toutes, supprimées comprises
  sharedDomains: Set<string>;
  sessions: Json[]; // vivantes
  hits: Json[];
  now: Date;
  tz: number | null;
  dayStartMin: number;
  detail: boolean;
}): Contract {
  const { sharedDomains, now, tz, detail } = input;
  const dayStart = input.dayStartMin;
  const nowMs = toWall(now.getTime(), tz);
  const today = livedYmdOfWall(nowMs, dayStart);
  const rollingFrom = nowMs - 7 * DAY;

  const activityDomain = new Map(input.activities.map((a) => [String(a.id), String(a.domainId ?? "")]));
  const shared = new Map(
    input.activities
      .filter((a) => a.deleted !== true && sharedDomains.has(String(a.domainId ?? "")))
      .map((a) => [String(a.id), a]));
  const objectives = visibleObjectives(input.objectives, activityDomain, sharedDomains);

  // ── Chronos des activités partagées (un chrono ouvert compte jusqu'à maintenant) ──
  const spans: Array<{ id: string; start: number; min: number; ymd: string }> = [];
  for (const s of input.sessions) {
    const id = String(s.activityId ?? "");
    if (s.deleted === true || !shared.has(id)) continue;
    const start = wallMsOf(s.startAt, tz);
    const end = s.endAt ? wallMsOf(s.endAt, tz) : nowMs;
    if (start == null || end == null || end <= start) continue;
    // Un chrono oublié ouvert depuis plus de 16 h ne vaut pas des heures tenues.
    if (!s.endAt && end - start > 16 * 3600000) continue;
    spans.push({ id, start, min: (end - start) / 60000, ymd: livedYmdOfWall(start, dayStart) });
  }
  const minutes = (id: string, keep: (s: { start: number; ymd: string }) => boolean): number =>
    Math.round(spans.reduce((sum, s) => (s.id === id && keep(s) ? sum + s.min : sum), 0));

  const hitsOf = new Map<string, Array<{ t: number; ymd: string }>>();
  for (const h of input.hits) {
    const t = wallMsOf(h.ts, tz);
    const id = String(h.habitId ?? "");
    if (h.deleted === true || t == null || !shared.has(id)) continue;
    if (!hitsOf.has(id)) hitsOf.set(id, []);
    hitsOf.get(id)!.push({ t, ymd: livedYmdOfWall(t, dayStart) });
  }

  // ── Heures promises : par activité, la plus grande promesse des objectifs ──
  const startOf = (o: Json) => objectiveStartYmd(o, today, (v) => toYmd(v, tz, dayStart));
  const promised = new Map<string, { weeklyMin: number; start: string }>();
  for (const o of objectives) {
    for (const c of list(o.timeCommitments)) {
      const id = String(c.activityId ?? "");
      const weeklyMin = Math.round(Number(c.weeklyMin) || 0);
      if (!shared.has(id) || weeklyMin <= 0) continue;
      const cur = promised.get(id);
      const start = startOf(o);
      promised.set(id, {
        weeklyMin: Math.max(weeklyMin, cur?.weeklyMin ?? 0),
        start: cur && cur.start < start ? cur.start : start,
      });
    }
  }

  // ── Routines suivies : celles des objectifs, sinon toutes celles du périmètre ──
  const habits = [...shared.values()].filter((a) =>
    a.type === "habit" && (a.habitFreq === 0 || a.habitFreq === 1));
  const engaged = new Set(
    objectives.flatMap((o) => list(o.routineCommitments).map((c) => String(c.activityId ?? ""))));
  const engagedHabits = habits.filter((h) => engaged.has(String(h.id)));
  const followed = engagedHabits.length > 0 || promised.size > 0 ? engagedHabits : habits;
  const weekTarget = (h: Json): number => {
    const base = Number(h.habitTarget ?? 1) || 1;
    return Math.max(1, h.habitFreq === 0 ? base * 7 : base);
  };

  const engagements: ContractEngagement[] = [];
  const rolling: number[] = [];
  for (const [id, p] of promised) {
    const done = minutes(id, (s) => s.start >= rollingFrom);
    // Un objectif commencé il y a trois jours ne doit que trois jours.
    const days = Math.min(7, Math.max(1, daysBetween(p.start, today) + 1));
    const target = Math.max(1, Math.round((p.weeklyMin * days) / 7));
    rolling.push(Math.min(1, done / target));
    engagements.push({
      id, kind: "time", domainId: activityDomain.get(id) || null,
      label: String(shared.get(id)!.name ?? ""),
      target: detail ? target : null, done: detail ? done : null,
      kept: done / target >= KEPT_RATIO,
    });
  }
  for (const h of followed) {
    const id = String(h.id);
    const target = weekTarget(h);
    const done = (hitsOf.get(id) ?? []).filter((x) => x.t >= rollingFrom && x.t <= nowMs).length;
    rolling.push(Math.min(1, done / target));
    engagements.push({
      id, kind: "routine", domainId: activityDomain.get(id) || null,
      label: String(h.name ?? ""), target, done, kept: done / target >= KEPT_RATIO,
    });
  }

  // ── Tendance : trois semaines closes, puis les 7 derniers jours ──
  const pctOf = (r: number[]) => (r.length === 0 ? 0 : Math.round((r.reduce((a, b) => a + b, 0) / r.length) * 100));
  const monday = mondayOf(today);
  const weeks: ContractWeek[] = [3, 2, 1].map((back) => {
    const from = addDays(monday, -7 * back);
    const to = addDays(from, 7);
    const inWeek = (x: { ymd: string }) => x.ymd >= from && x.ymd < to;
    const ratios: number[] = [];
    for (const [id, p] of promised) {
      const days = Math.min(7, daysBetween(p.start, to));
      if (days <= 0) continue; // pas encore promis cette semaine-là
      ratios.push(Math.min(1, minutes(id, inWeek) / Math.max(1, (p.weeklyMin * days) / 7)));
    }
    for (const h of followed) {
      ratios.push(Math.min(1, (hitsOf.get(String(h.id)) ?? []).filter(inWeek).length / weekTarget(h)));
    }
    return { startYmd: from, label: `S-${back}`, pct: pctOf(ratios) };
  });
  weeks.push({ startYmd: livedYmdOfWall(rollingFrom, dayStart), label: "7 j", pct: pctOf(rolling) });

  const out: ContractObjective[] = objectives.map((o) => {
    const start = startOf(o);
    const mine = list(o.timeCommitments).filter((c) => promised.has(String(c.activityId ?? "")));
    const since = new Map(mine.map((c) => {
      const id = String(c.activityId);
      return [id, minutes(id, (s) => s.ymd >= start)] as [string, number];
    }));
    const t = summarizeTrajectory({ ...o, timeCommitments: mine }, start, since, today);
    const ids = new Set(engagements.map((e) => e.id));
    return {
      id: String(o.id ?? ""),
      title: String(o.title ?? ""),
      rush: o.horizon === "tactical",
      domainId: o.domainId ? String(o.domainId) : null,
      endDate: t.end,
      meansStatus: t.means.status,
      resultStatus: t.result ? t.result.status : null,
      readingDue: t.readingDue,
      engagementIds: [...mine, ...list(o.routineCommitments)]
        .map((c) => String(c.activityId ?? "")).filter((id) => ids.has(id)),
      doneMin: detail && mine.length > 0 ? t.means.doneMin : null,
      expectedMin: detail && mine.length > 0 ? t.means.expectedMin : null,
      metric: detail && t.result ? {
        label: t.result.label, unit: t.result.unit,
        start: t.result.startValue, target: t.result.targetValue,
        latest: t.result.latestValue, latestDate: t.result.latestDate, expected: t.result.expectedValue,
      } : null,
    };
  });

  const minutesByActivity: Record<string, number> = {};
  for (const s of spans) if (s.start >= rollingFrom) minutesByActivity[s.id] = (minutesByActivity[s.id] ?? 0) + s.min;
  for (const id of Object.keys(minutesByActivity)) minutesByActivity[id] = Math.round(minutesByActivity[id]);

  const moments = [...spans.map((s) => s.start), ...[...hitsOf.values()].flat().map((h) => h.t)];
  const last = moments.length === 0 ? null : Math.max(...moments);

  return {
    objectives: out, engagements, weeks, minutesByActivity,
    lastActivityAt: last == null ? null : new Date(fromWall(last, tz)).toISOString(),
  };
}

/** Les blocs du jour que le coach peut lire : jamais un domaine fermé, et un
 *  bloc sans domaine (rendez-vous privé…) ne livre que son créneau. */
export function blocksForCoach(
  blocks: Json[], activityDomain: Map<string, string>, projectDomain: Map<string, string>, shared: Set<string>
): Json[] {
  const out: Json[] = [];
  for (const b of blocks) {
    if (b.status === "deleted") continue;
    const refs = [
      ...(b.activityId ? [activityDomain.get(String(b.activityId)) ?? ""] : []),
      ...(b.projectId ? [projectDomain.get(String(b.projectId)) ?? ""] : []),
      ...list(b.extraTargets).map((x) => projectDomain.get(String(x.projectId ?? "")) ?? ""),
    ];
    const known = refs.filter((d) => d !== "");
    if (known.some((d) => !shared.has(d))) continue;
    const named = (known.length > 0 && known.length === refs.length) || (refs.length === 0 && !!b.timeBlock);
    out.push({
      startTime: b.startTime, durationMin: b.durationMin,
      title: named ? b.title : "Créneau personnel",
      status: b.status, challenge: b.challenge === true,
    });
  }
  return out;
}

const hours = (min: number): string => {
  const m = Math.round(min);
  const h = Math.floor(m / 60);
  return h === 0 ? `${m} min` : m % 60 === 0 ? `${h} h` : `${h} h ${String(m % 60).padStart(2, "0")}`;
};
const num = (v: number): string => String(Math.round(v * 100) / 100).replace(".", ",");

const STATUS_TEXT: Record<TrajectoryStatus, string> = {
  ahead: "en avance", onTrack: "au rythme", behind: "en retard", unknown: "pas encore mesuré",
};

export function engagementText(e: ContractEngagement): string {
  if (e.done == null || e.target == null) return `${e.label} : ${e.kept ? "tenu" : "en retard"}`;
  return e.kind === "time"
    ? `${e.label} : ${hours(e.done)} sur ${hours(e.target)} promises`
    : `${e.label} : ${e.done} / ${e.target}`;
}

/** Une ou deux phrases par objectif, partagées par la console et le rapport. */
export function objectiveLines(o: ContractObjective): string[] {
  const out: string[] = [];
  if (o.meansStatus !== "unknown") {
    out.push(o.doneMin != null && o.expectedMin != null
      ? `Temps investi : ${hours(o.doneMin)} sur ${hours(o.expectedMin)} attendues à ce jour, ${STATUS_TEXT[o.meansStatus]}`
      : `Temps investi : ${STATUS_TEXT[o.meansStatus]}`);
  }
  if (o.metric) {
    const u = o.metric.unit ? ` ${o.metric.unit}` : "";
    out.push(o.metric.latest == null
      ? `${o.metric.label || "Résultat"} : aucun relevé (cible ${num(o.metric.target)}${u})`
      : `${o.metric.label || "Résultat"} : ${num(o.metric.latest)}${u}, attendu ${num(o.metric.expected)}, cible ${num(o.metric.target)}, ${STATUS_TEXT[o.resultStatus ?? "unknown"]}`);
  } else if (o.resultStatus) {
    out.push(`Résultat : ${STATUS_TEXT[o.resultStatus]}`);
  }
  if (o.readingDue) out.push("Un relevé est attendu");
  return out;
}

/** Bloc « Contrat » du rapport de pré-séance. */
export function contractReportLines(objectives: ContractObjective[], engagements: ContractEngagement[]): string[] {
  const lines: string[] = [];
  if (objectives.length > 0) {
    lines.push("Objectifs en cours :");
    for (const o of objectives) {
      lines.push(`  ◎ ${o.title}${o.rush ? " (rush)" : ""}${o.endDate ? `, jusqu'au ${o.endDate.split("-").reverse().join("/")}` : ""}`);
      for (const l of objectiveLines(o)) lines.push(`     ${l}`);
    }
    lines.push("");
  }
  const kept = engagements.filter((e) => e.kept).length;
  lines.push(`Engagements (7 derniers jours) : ${kept} / ${engagements.length} tenus`);
  for (const e of engagements) lines.push(`  ${e.kept ? "✅" : "▢"} ${engagementText(e)}`);
  return lines;
}
