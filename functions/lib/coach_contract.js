"use strict";
// Le contrat d'engagement tel que le coach le lit : objectifs en cours, heures
// promises, routines, et la tendance sur quatre semaines. Fonctions pures : le
// périmètre (domaines partagés, granularité) est appliqué ICI, avant de sortir.
Object.defineProperty(exports, "__esModule", { value: true });
exports.KEPT_RATIO = void 0;
exports.mondayOf = mondayOf;
exports.wallMsOf = wallMsOf;
exports.toWall = toWall;
exports.fromWall = fromWall;
exports.livedYmdOfWall = livedYmdOfWall;
exports.visibleObjectives = visibleObjectives;
exports.contractSinceYmd = contractSinceYmd;
exports.buildContract = buildContract;
exports.blocksForCoach = blocksForCoach;
exports.engagementText = engagementText;
exports.objectiveLines = objectiveLines;
exports.contractReportLines = contractReportLines;
const elan_1 = require("./elan");
const objective_trajectory_1 = require("./objective_trajectory");
// Engagement « tenu » dès 80 % de sa cible, même règle que
// lib/utils/engagement_stats.dart (kKeptRatio).
exports.KEPT_RATIO = 0.8;
const DAY = 86400000;
function addDays(ymd, n) {
    return new Date(Date.parse(`${ymd}T12:00:00Z`) + n * DAY).toISOString().slice(0, 10);
}
function daysBetween(a, b) {
    return Math.round((Date.parse(`${b}T12:00:00Z`) - Date.parse(`${a}T12:00:00Z`)) / DAY);
}
/** Lundi de la semaine de `ymd`. */
function mondayOf(ymd) {
    return addDays(ymd, -((new Date(`${ymd}T12:00:00Z`).getUTCDay() + 6) % 7));
}
function list(v) {
    return Array.isArray(v) ? v.filter((x) => x && typeof x === "object") : [];
}
/** Heure murale (ms) de la personne : l'app écrit ses dates SANS fuseau (heure
 *  de son téléphone), le serveur en UTC « …Z ». Toute comparaison passe par là. */
function wallMsOf(v, tz) {
    if (v && typeof v.toDate === "function") {
        return toWall(v.toDate().getTime(), tz);
    }
    if (typeof v === "number")
        return toWall(v, tz);
    if (typeof v !== "string" || v === "")
        return null;
    const zoned = /(Z|[+-]\d{2}:?\d{2})$/.test(v) && v.includes("T");
    const t = Date.parse(zoned || !v.includes("T") ? v : `${v}Z`);
    if (!Number.isFinite(t))
        return null;
    return zoned ? toWall(t, tz) : t;
}
function toWall(ms, tz) {
    return ms + (tz !== null && tz !== void 0 ? tz : (0, elan_1.parisOffsetMin)(new Date(ms))) * 60000;
}
/** Instant réel d'une heure murale. */
function fromWall(wall, tz) {
    return wall - (tz !== null && tz !== void 0 ? tz : (0, elan_1.parisOffsetMin)(new Date(wall))) * 60000;
}
/** Jour vécu (bascule à `dayStart`) d'une heure murale. */
function livedYmdOfWall(wall, dayStart) {
    return new Date(wall - dayStart * 60000).toISOString().slice(0, 10);
}
function toYmd(v, tz, dayStart) {
    const w = wallMsOf(v, tz);
    return w == null ? null : livedYmdOfWall(w, dayStart);
}
function isActive(o) {
    return o.deleted !== true && (o.status === undefined || o.status === null || o.status === "active");
}
/** Objectifs en cours que le coach a le droit de lire : celui d'un domaine
 *  partagé, ou sans domaine si TOUS ses engagements sont dans le périmètre. */
function visibleObjectives(objectives, activityDomain, shared) {
    return objectives.filter((o) => {
        var _a;
        if (!isActive(o))
            return false;
        const d = String((_a = o.domainId) !== null && _a !== void 0 ? _a : "");
        if (d)
            return shared.has(d);
        const ids = [...list(o.timeCommitments), ...list(o.routineCommitments)].map((c) => { var _a; return String((_a = c.activityId) !== null && _a !== void 0 ? _a : ""); });
        return ids.length > 0 && ids.every((id) => { var _a; return shared.has((_a = activityDomain.get(id)) !== null && _a !== void 0 ? _a : ""); });
    });
}
/** Premier jour à relire pour mesurer les heures promises (400 jours au plus). */
function contractSinceYmd(objectives, todayYmd, tz, dayStart) {
    const starts = objectives
        .filter((o) => list(o.timeCommitments).length > 0)
        .map((o) => (0, objective_trajectory_1.objectiveStartYmd)(o, todayYmd, (v) => toYmd(v, tz, dayStart)));
    const floor = addDays(todayYmd, -400);
    const min = [addDays(mondayOf(todayYmd), -21), ...starts].sort()[0];
    return min < floor ? floor : min;
}
function buildContract(input) {
    var _a, _b, _c, _d, _e, _f, _g, _h;
    const { sharedDomains, now, tz, detail } = input;
    const dayStart = input.dayStartMin;
    const nowMs = toWall(now.getTime(), tz);
    const today = livedYmdOfWall(nowMs, dayStart);
    const rollingFrom = nowMs - 7 * DAY;
    const activityDomain = new Map(input.activities.map((a) => { var _a; return [String(a.id), String((_a = a.domainId) !== null && _a !== void 0 ? _a : "")]; }));
    const shared = new Map(input.activities
        .filter((a) => { var _a; return a.deleted !== true && sharedDomains.has(String((_a = a.domainId) !== null && _a !== void 0 ? _a : "")); })
        .map((a) => [String(a.id), a]));
    const objectives = visibleObjectives(input.objectives, activityDomain, sharedDomains);
    // ── Chronos des activités partagées (un chrono ouvert compte jusqu'à maintenant) ──
    const spans = [];
    for (const s of input.sessions) {
        const id = String((_a = s.activityId) !== null && _a !== void 0 ? _a : "");
        if (s.deleted === true || !shared.has(id))
            continue;
        const start = wallMsOf(s.startAt, tz);
        const end = s.endAt ? wallMsOf(s.endAt, tz) : nowMs;
        if (start == null || end == null || end <= start)
            continue;
        // Un chrono oublié ouvert depuis plus de 16 h ne vaut pas des heures tenues.
        if (!s.endAt && end - start > 16 * 3600000)
            continue;
        spans.push({ id, start, min: (end - start) / 60000, ymd: livedYmdOfWall(start, dayStart) });
    }
    const minutes = (id, keep) => Math.round(spans.reduce((sum, s) => (s.id === id && keep(s) ? sum + s.min : sum), 0));
    const hitsOf = new Map();
    for (const h of input.hits) {
        const t = wallMsOf(h.ts, tz);
        const id = String((_b = h.habitId) !== null && _b !== void 0 ? _b : "");
        if (h.deleted === true || t == null || !shared.has(id))
            continue;
        if (!hitsOf.has(id))
            hitsOf.set(id, []);
        hitsOf.get(id).push({ t, ymd: livedYmdOfWall(t, dayStart) });
    }
    // ── Heures promises : par activité, la plus grande promesse des objectifs ──
    const startOf = (o) => (0, objective_trajectory_1.objectiveStartYmd)(o, today, (v) => toYmd(v, tz, dayStart));
    const promised = new Map();
    for (const o of objectives) {
        for (const c of list(o.timeCommitments)) {
            const id = String((_c = c.activityId) !== null && _c !== void 0 ? _c : "");
            const weeklyMin = Math.round(Number(c.weeklyMin) || 0);
            if (!shared.has(id) || weeklyMin <= 0)
                continue;
            const cur = promised.get(id);
            const start = startOf(o);
            promised.set(id, {
                weeklyMin: Math.max(weeklyMin, (_d = cur === null || cur === void 0 ? void 0 : cur.weeklyMin) !== null && _d !== void 0 ? _d : 0),
                start: cur && cur.start < start ? cur.start : start,
            });
        }
    }
    // ── Routines suivies : celles des objectifs, sinon toutes celles du périmètre ──
    const habits = [...shared.values()].filter((a) => a.type === "habit" && (a.habitFreq === 0 || a.habitFreq === 1));
    const engaged = new Set(objectives.flatMap((o) => list(o.routineCommitments).map((c) => { var _a; return String((_a = c.activityId) !== null && _a !== void 0 ? _a : ""); })));
    const engagedHabits = habits.filter((h) => engaged.has(String(h.id)));
    const followed = engagedHabits.length > 0 || promised.size > 0 ? engagedHabits : habits;
    const weekTarget = (h) => {
        var _a;
        const base = Number((_a = h.habitTarget) !== null && _a !== void 0 ? _a : 1) || 1;
        return Math.max(1, h.habitFreq === 0 ? base * 7 : base);
    };
    const engagements = [];
    const rolling = [];
    for (const [id, p] of promised) {
        const done = minutes(id, (s) => s.start >= rollingFrom);
        // Un objectif commencé il y a trois jours ne doit que trois jours.
        const days = Math.min(7, Math.max(1, daysBetween(p.start, today) + 1));
        const target = Math.max(1, Math.round((p.weeklyMin * days) / 7));
        rolling.push(Math.min(1, done / target));
        engagements.push({
            id, kind: "time", domainId: activityDomain.get(id) || null,
            label: String((_e = shared.get(id).name) !== null && _e !== void 0 ? _e : ""),
            target: detail ? target : null, done: detail ? done : null,
            kept: done / target >= exports.KEPT_RATIO,
        });
    }
    for (const h of followed) {
        const id = String(h.id);
        const target = weekTarget(h);
        const done = ((_f = hitsOf.get(id)) !== null && _f !== void 0 ? _f : []).filter((x) => x.t >= rollingFrom && x.t <= nowMs).length;
        rolling.push(Math.min(1, done / target));
        engagements.push({
            id, kind: "routine", domainId: activityDomain.get(id) || null,
            label: String((_g = h.name) !== null && _g !== void 0 ? _g : ""), target, done, kept: done / target >= exports.KEPT_RATIO,
        });
    }
    // ── Tendance : trois semaines closes, puis les 7 derniers jours ──
    const pctOf = (r) => (r.length === 0 ? 0 : Math.round((r.reduce((a, b) => a + b, 0) / r.length) * 100));
    const monday = mondayOf(today);
    const weeks = [3, 2, 1].map((back) => {
        var _a;
        const from = addDays(monday, -7 * back);
        const to = addDays(from, 7);
        const inWeek = (x) => x.ymd >= from && x.ymd < to;
        const ratios = [];
        for (const [id, p] of promised) {
            const days = Math.min(7, daysBetween(p.start, to));
            if (days <= 0)
                continue; // pas encore promis cette semaine-là
            ratios.push(Math.min(1, minutes(id, inWeek) / Math.max(1, (p.weeklyMin * days) / 7)));
        }
        for (const h of followed) {
            ratios.push(Math.min(1, ((_a = hitsOf.get(String(h.id))) !== null && _a !== void 0 ? _a : []).filter(inWeek).length / weekTarget(h)));
        }
        return { startYmd: from, label: `S-${back}`, pct: pctOf(ratios) };
    });
    weeks.push({ startYmd: livedYmdOfWall(rollingFrom, dayStart), label: "7 j", pct: pctOf(rolling) });
    const out = objectives.map((o) => {
        var _a, _b;
        const start = startOf(o);
        const mine = list(o.timeCommitments).filter((c) => { var _a; return promised.has(String((_a = c.activityId) !== null && _a !== void 0 ? _a : "")); });
        const since = new Map(mine.map((c) => {
            const id = String(c.activityId);
            return [id, minutes(id, (s) => s.ymd >= start)];
        }));
        const t = (0, objective_trajectory_1.summarizeTrajectory)(Object.assign(Object.assign({}, o), { timeCommitments: mine }), start, since, today);
        const ids = new Set(engagements.map((e) => e.id));
        return {
            id: String((_a = o.id) !== null && _a !== void 0 ? _a : ""),
            title: String((_b = o.title) !== null && _b !== void 0 ? _b : ""),
            rush: o.horizon === "tactical",
            domainId: o.domainId ? String(o.domainId) : null,
            endDate: t.end,
            meansStatus: t.means.status,
            resultStatus: t.result ? t.result.status : null,
            readingDue: t.readingDue,
            engagementIds: [...mine, ...list(o.routineCommitments)]
                .map((c) => { var _a; return String((_a = c.activityId) !== null && _a !== void 0 ? _a : ""); }).filter((id) => ids.has(id)),
            doneMin: detail && mine.length > 0 ? t.means.doneMin : null,
            expectedMin: detail && mine.length > 0 ? t.means.expectedMin : null,
            metric: detail && t.result ? {
                label: t.result.label, unit: t.result.unit,
                start: t.result.startValue, target: t.result.targetValue,
                latest: t.result.latestValue, latestDate: t.result.latestDate, expected: t.result.expectedValue,
            } : null,
        };
    });
    const minutesByActivity = {};
    for (const s of spans)
        if (s.start >= rollingFrom)
            minutesByActivity[s.id] = ((_h = minutesByActivity[s.id]) !== null && _h !== void 0 ? _h : 0) + s.min;
    for (const id of Object.keys(minutesByActivity))
        minutesByActivity[id] = Math.round(minutesByActivity[id]);
    const moments = [...spans.map((s) => s.start), ...[...hitsOf.values()].flat().map((h) => h.t)];
    const last = moments.length === 0 ? null : Math.max(...moments);
    return {
        objectives: out, engagements, weeks, minutesByActivity,
        lastActivityAt: last == null ? null : new Date(fromWall(last, tz)).toISOString(),
    };
}
/** Les blocs du jour que le coach peut lire : jamais un domaine fermé, et un
 *  bloc sans domaine (rendez-vous privé…) ne livre que son créneau. */
function blocksForCoach(blocks, activityDomain, projectDomain, shared) {
    var _a, _b;
    const out = [];
    for (const b of blocks) {
        if (b.status === "deleted")
            continue;
        const refs = [
            ...(b.activityId ? [(_a = activityDomain.get(String(b.activityId))) !== null && _a !== void 0 ? _a : ""] : []),
            ...(b.projectId ? [(_b = projectDomain.get(String(b.projectId))) !== null && _b !== void 0 ? _b : ""] : []),
            ...list(b.extraTargets).map((x) => { var _a, _b; return (_b = projectDomain.get(String((_a = x.projectId) !== null && _a !== void 0 ? _a : ""))) !== null && _b !== void 0 ? _b : ""; }),
        ];
        const known = refs.filter((d) => d !== "");
        if (known.some((d) => !shared.has(d)))
            continue;
        const named = (known.length > 0 && known.length === refs.length) || (refs.length === 0 && !!b.timeBlock);
        out.push({
            startTime: b.startTime, durationMin: b.durationMin,
            title: named ? b.title : "Créneau personnel",
            status: b.status, challenge: b.challenge === true,
        });
    }
    return out;
}
const hours = (min) => {
    const m = Math.round(min);
    const h = Math.floor(m / 60);
    return h === 0 ? `${m} min` : m % 60 === 0 ? `${h} h` : `${h} h ${String(m % 60).padStart(2, "0")}`;
};
const num = (v) => String(Math.round(v * 100) / 100).replace(".", ",");
const STATUS_TEXT = {
    ahead: "en avance", onTrack: "au rythme", behind: "en retard", unknown: "pas encore mesuré",
};
function engagementText(e) {
    if (e.done == null || e.target == null)
        return `${e.label} : ${e.kept ? "tenu" : "en retard"}`;
    return e.kind === "time"
        ? `${e.label} : ${hours(e.done)} sur ${hours(e.target)} promises`
        : `${e.label} : ${e.done} / ${e.target}`;
}
/** Une ou deux phrases par objectif, partagées par la console et le rapport. */
function objectiveLines(o) {
    var _a;
    const out = [];
    if (o.meansStatus !== "unknown") {
        out.push(o.doneMin != null && o.expectedMin != null
            ? `Temps investi : ${hours(o.doneMin)} sur ${hours(o.expectedMin)} attendues à ce jour, ${STATUS_TEXT[o.meansStatus]}`
            : `Temps investi : ${STATUS_TEXT[o.meansStatus]}`);
    }
    if (o.metric) {
        const u = o.metric.unit ? ` ${o.metric.unit}` : "";
        out.push(o.metric.latest == null
            ? `${o.metric.label || "Résultat"} : aucun relevé (cible ${num(o.metric.target)}${u})`
            : `${o.metric.label || "Résultat"} : ${num(o.metric.latest)}${u}, attendu ${num(o.metric.expected)}, cible ${num(o.metric.target)}, ${STATUS_TEXT[(_a = o.resultStatus) !== null && _a !== void 0 ? _a : "unknown"]}`);
    }
    else if (o.resultStatus) {
        out.push(`Résultat : ${STATUS_TEXT[o.resultStatus]}`);
    }
    if (o.readingDue)
        out.push("Un relevé est attendu");
    return out;
}
/** Bloc « Contrat » du rapport de pré-séance. */
function contractReportLines(objectives, engagements) {
    const lines = [];
    if (objectives.length > 0) {
        lines.push("Objectifs en cours :");
        for (const o of objectives) {
            lines.push(`  ◎ ${o.title}${o.rush ? " (rush)" : ""}${o.endDate ? `, jusqu'au ${o.endDate.split("-").reverse().join("/")}` : ""}`);
            for (const l of objectiveLines(o))
                lines.push(`     ${l}`);
        }
        lines.push("");
    }
    const kept = engagements.filter((e) => e.kept).length;
    lines.push(`Engagements (7 derniers jours) : ${kept} / ${engagements.length} tenus`);
    for (const e of engagements)
        lines.push(`  ${e.kept ? "✅" : "▢"} ${engagementText(e)}`);
    return lines;
}
//# sourceMappingURL=coach_contract.js.map