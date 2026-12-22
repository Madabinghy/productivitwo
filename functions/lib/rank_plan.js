"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.RANK_NAME_RULE = exports.limitOf = exports.needFor = exports.wallNow = exports.rankFloorMin = exports.rankLevelOf = exports.PROPOSE_RATIO = exports.PLAN_DAY_MAX = exports.RANK_MAX = exports.RANK_STEP_MIN = void 0;
exports.isLeisureDomain = isLeisureDomain;
exports.leisureIds = leisureIds;
exports.wallOf = wallOf;
exports.activeMinBetween = activeMinBetween;
exports.dayRule = dayRule;
exports.planSunday = planSunday;
exports.parseDayLimits = parseDayLimits;
exports.evenEffort = evenEffort;
exports.rankPlan = rankPlan;
exports.parseRankGoal = parseRankGoal;
exports.goalOf = goalOf;
exports.planGoalChange = planGoalChange;
exports.postedActiveMin = postedActiveMin;
exports.span = span;
exports.rankPlanText = rankPlanText;
exports.rankDayLines = rankDayLines;
// « Monter de rang » côté Claude (outils MCP get_rank_plan / set_rank_goal, 2026-12-22).
// Port de lib/utils/{rank_plan,hours_rank,week_hours,life_natures}.dart : GARDER ALIGNÉS.
// Logique pure, testée dans test/rank_plan.test.mjs. Les heures sont des « heures murales » en ms UTC.
const elan_1 = require("./elan");
exports.RANK_STEP_MIN = 240;
exports.RANK_MAX = 25;
exports.PLAN_DAY_MAX = 17 * 60;
/** Part de l'effort visé qu'on programme : le reste du temps actif ne se programme pas. */
exports.PROPOSE_RATIO = 0.8;
const WEEK_MIN = 168 * 60;
const MIN = 60000;
const DAY = 86400000;
const rankLevelOf = (activeMin) => Math.min(exports.RANK_MAX, Math.floor(Math.max(0, activeMin) / exports.RANK_STEP_MIN));
exports.rankLevelOf = rankLevelOf;
const rankFloorMin = (level) => Math.min(exports.RANK_MAX, Math.max(0, level)) * exports.RANK_STEP_MIN;
exports.rankFloorMin = rankFloorMin;
const NATURES = ["night", "sessions", "meals", "money", "work", "practice", "tracking", "upkeep", "leisure"];
const SPORT = ["sport", "muscu", "fitness", "course", "running", "natation", "yoga", "vélo", "velo", "gym", "cardio", "entraînement", "entrainement"];
/** Domaine de détente : la nature choisie dans l'app (`data/meta.lifeNatures`), sinon devinée par le nom. */
function isLeisureDomain(d, natures) {
    var _a;
    const chosen = natures && typeof natures === "object" ? natures[d.id] : undefined;
    if (typeof chosen === "string" && NATURES.includes(chosen))
        return chosen === "leisure";
    const n = ((_a = d.name) !== null && _a !== void 0 ? _a : "").toLowerCase();
    if (/sommeil|nuit|repos/.test(n) || SPORT.some((k) => n.includes(k)) || /repas|nutrition|alimentation|cuisine|manger/.test(n))
        return false;
    return /chill|détente|detente|loisir|divertissement|hobb|relax|plaisir|amus|temps libre|\bfun\b|\bjeux?\b/.test(n);
}
function leisureIds(domains, activities, natures) {
    const dom = new Set(domains.filter((d) => d.deleted !== true && isLeisureDomain(d, natures)).map((d) => d.id));
    return new Set(activities.filter((a) => { var _a; return a.deleted !== true && dom.has((_a = a.domainId) !== null && _a !== void 0 ? _a : ""); }).map((a) => a.id));
}
/** Heure murale (ms) : l'app écrit sans fuseau, le serveur en UTC « …Z ». */
function wallOf(iso, offsetMin) {
    if (!/([zZ]|[+-]\d{2}:?\d{2})$/.test(iso))
        return Date.parse(`${iso}Z`);
    const ms = Date.parse(iso);
    return ms + (offsetMin !== null && offsetMin !== void 0 ? offsetMin : (0, elan_1.parisOffsetMin)(new Date(ms))) * MIN;
}
const wallNow = (now, offsetMin) => now.getTime() + (offsetMin !== null && offsetMin !== void 0 ? offsetMin : (0, elan_1.parisOffsetMin)(now)) * MIN;
exports.wallNow = wallNow;
/** Minutes actives entre chaque paire de `cuts` : une minute compte une fois, sommeil > besoins de base > détente > actif. */
function activeMinBetween(o) {
    var _a;
    const { cuts } = o;
    const from = cuts[0];
    const n = Math.floor((cuts[cuts.length - 1] - from) / MIN);
    const cells = new Uint8Array(n); // 0 libre · 1 actif · 2 détente, besoin de base ou sommeil
    const names = new Map(o.activities.map((a) => [a.id, a.name]));
    for (const s of o.sessions) {
        if (s.deleted === true || !s.startAt)
            continue;
        const start = wallOf(s.startAt, o.offsetMin);
        const end = s.endAt ? wallOf(s.endAt, o.offsetMin) : o.nowWall;
        if (!isFinite(start) || !isFinite(end) || end <= from)
            continue;
        const id = (_a = s.activityId) !== null && _a !== void 0 ? _a : "";
        const name = names.get(id);
        const kind = (0, elan_1.isSleepName)(name) || (0, elan_1.isBasicNeedName)(name) || o.leisure.has(id) ? 2 : 1;
        const i1 = Math.min(n, Math.floor((end - from) / MIN));
        for (let i = Math.max(0, Math.floor((start - from) / MIN)); i < i1; i++)
            if (kind > cells[i])
                cells[i] = kind;
    }
    return cuts.slice(1).map((to, k) => {
        let sum = 0;
        for (let i = Math.floor((cuts[k] - from) / MIN); i < Math.floor((to - from) / MIN); i++)
            if (cells[i] === 1)
                sum++;
        return sum;
    });
}
const addDays = (ymd, n) => new Date(Date.parse(`${ymd}T00:00:00Z`) + n * DAY).toISOString().slice(0, 10);
const dayMs = (ymd) => Date.parse(`${ymd}T00:00:00Z`);
const sum = (l) => l.reduce((a, b) => a + b, 0);
/** `past` = les 7 jours vécus d'avant, le même jour de la semaine passée d'abord ; `done` = aujourd'hui. */
function dayRule(o) {
    const nowWall = (0, exports.wallNow)(o.now, o.offsetMin);
    const nowMin = Math.floor(nowWall / MIN) * MIN;
    const today = new Date(nowWall - o.dayStartMin * MIN).toISOString().slice(0, 10);
    const base = { sessions: o.sessions, activities: o.activities, leisure: o.leisure, nowWall, offsetMin: o.offsetMin };
    const cuts = Array.from({ length: 9 }, (_, k) => dayMs(addDays(today, k - 7)) + o.dayStartMin * MIN);
    const v = activeMinBetween(Object.assign(Object.assign({}, base), { cuts }));
    const [activeMin] = activeMinBetween(Object.assign(Object.assign({}, base), { cuts: [nowMin - WEEK_MIN * MIN, nowMin] }));
    return {
        today, past: v.slice(0, 7), done: v[7], activeMin, level: (0, exports.rankLevelOf)(activeMin),
        leftMin: Math.max(0, Math.floor((cuts[8] - nowWall) / MIN)),
    };
}
const needFor = (r, level) => Math.max(0, (0, exports.rankFloorMin)(level) - sum(r.past.slice(1)));
exports.needFor = needFor;
/** Le dimanche visé : celui de la semaine tant qu'il reste 4 jours avec aujourd'hui, sinon le suivant. */
function planSunday(today) {
    const left = (7 - new Date(dayMs(today)).getUTCDay()) % 7;
    return addDays(today, left >= 3 ? left : left + 7);
}
const DAY_KEYS = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];
function parseDayLimits(limits, window) {
    const perDay = {};
    if (limits && typeof limits === "object") {
        for (const k of DAY_KEYS) {
            const v = limits[k];
            if (typeof v === "number" && v >= 0 && v <= 1440)
                perDay[k] = Math.trunc(v);
        }
    }
    const { startMin: s, endMin: e } = (window && typeof window === "object" ? window : {});
    const ok = typeof s === "number" && typeof e === "number" && s >= 0 && e <= 1440 && e - s >= 240;
    return { perDay, spanMin: ok ? e - s : 14 * 60 };
}
/** La limite posée ce jour-là ; undefined = libre. */
const limitOf = (l, ymd) => l === null || l === void 0 ? void 0 : l.perDay[DAY_KEYS[new Date(dayMs(ymd)).getUTCDay()]];
exports.limitOf = limitOf;
const capOf = (l, ymd) => { var _a, _b; return Math.min((_a = (0, exports.limitOf)(l, ymd)) !== null && _a !== void 0 ? _a : exports.PLAN_DAY_MAX, (_b = l === null || l === void 0 ? void 0 : l.spanMin) !== null && _b !== void 0 ? _b : exports.PLAN_DAY_MAX, exports.PLAN_DAY_MAX); };
/** L'effort commun le plus petit qui suffit quand chaque jour s'arrête à sa limite ; hors d'atteinte = le maximum. */
function evenEffort(r, goal, limits) {
    const n = Math.round((dayMs(planSunday(r.today)) - dayMs(r.today)) / DAY) + 1;
    const need = (0, exports.rankFloorMin)(goal) - (n >= 7 ? 0 : sum(r.past.slice(n)));
    const caps = [];
    for (let i = Math.max(0, n - 7); i < n; i++)
        caps.push({ i, cap: capOf(limits, addDays(r.today, i)) });
    const total = (e) => sum(caps.map((c) => Math.max(Math.min(e, c.cap), c.i === 0 ? r.done : 0)));
    let lo = 0;
    let hi = Math.max(...caps.map((c) => c.cap));
    while (lo < hi) {
        const mid = Math.floor((lo + hi) / 2);
        if (total(mid) >= need)
            hi = mid;
        else
            lo = mid + 1;
    }
    return lo;
}
/** Un jour réglé à la main passe avant sa limite et ne change pas les autres. */
function rankPlan(r, goal, edits = {}, limits) {
    var _a, _b;
    const sunday = planSunday(r.today);
    const e = evenEffort(r, goal, limits);
    const all = [...r.past];
    const out = [];
    for (let i = 0;; i++) {
        const ymd = addDays(r.today, i);
        if (ymd > sunday)
            return out;
        const m = Math.max((_a = edits[ymd]) !== null && _a !== void 0 ? _a : Math.min(e, capOf(limits, ymd)), i === 0 ? r.done : 0);
        all.push(m);
        out.push({
            ymd, min: m, lastWeek: all[all.length - 8], lastWeekPlanned: i >= 7, level: (0, exports.rankLevelOf)(sum(all.slice(-7))),
            rest: m === 0 && ((_b = edits[ymd]) !== null && _b !== void 0 ? _b : (0, exports.limitOf)(limits, ymd)) === 0,
        });
    }
}
function parseRankGoal(raw) {
    var _a;
    if (!raw || typeof raw !== "object")
        return null;
    const m = raw;
    if (typeof m.sunday !== "string" || typeof m.goal !== "number")
        return null;
    const edits = {};
    for (const [k, v] of Object.entries((_a = m.edits) !== null && _a !== void 0 ? _a : {})) {
        if (typeof v === "number")
            edits[k] = Math.min(exports.PLAN_DAY_MAX, Math.max(0, Math.trunc(v)));
    }
    return { sunday: m.sunday, goal: Math.min(exports.RANK_MAX, Math.max(1, Math.trunc(m.goal))), edits };
}
/** La stratégie de l'app : celle enregistrée pour ce dimanche, sinon le rang suivant à parts égales. */
function goalOf(r, saved) {
    const sunday = planSunday(r.today);
    if (saved && saved.sunday === sunday)
        return { goal: saved, chosen: true };
    return { goal: { sunday, goal: Math.min(exports.RANK_MAX, Math.max(1, r.level + 1)), edits: {} }, chosen: false };
}
/** Le nouveau réglage, ou la raison du refus. Comme dans l'app, changer de rang visé remet les jours à parts égales. */
function planGoalChange(r, saved, c) {
    var _a, _b, _c, _d;
    if (c.goal === undefined && !((_a = c.days) === null || _a === void 0 ? void 0 : _a.length) && c.even !== true)
        return { error: "Donne goal, days ou even:true." };
    const cur = goalOf(r, saved).goal;
    if (c.goal !== undefined && !(Number.isInteger(c.goal) && c.goal >= 1 && c.goal <= exports.RANK_MAX))
        return { error: `goal : un rang entier de 1 à ${exports.RANK_MAX}.` };
    const goal = (_b = c.goal) !== null && _b !== void 0 ? _b : cur.goal;
    const edits = c.even === true || goal !== cur.goal ? {} : Object.assign({}, cur.edits);
    for (const d of (_c = c.days) !== null && _c !== void 0 ? _c : []) {
        if (!/^\d{4}-\d{2}-\d{2}$/.test((_d = d === null || d === void 0 ? void 0 : d.date) !== null && _d !== void 0 ? _d : "") || d.date < r.today || d.date > cur.sunday) {
            return { error: `Jour ${d === null || d === void 0 ? void 0 : d.date} hors de la stratégie (${r.today} → ${cur.sunday}).` };
        }
        if (d.minutes === null) {
            delete edits[d.date];
            continue;
        }
        if (typeof d.minutes !== "number" || !isFinite(d.minutes) || d.minutes < 0 || d.minutes > exports.PLAN_DAY_MAX) {
            return { error: `minutes du ${d.date} : de 0 à ${exports.PLAN_DAY_MAX} (17 h), ou null pour revenir à parts égales.` };
        }
        edits[d.date] = Math.round(d.minutes);
    }
    return { sunday: cur.sunday, goal, edits };
}
/** Le temps actif posé au programme d'un jour (à faire, hors pauses, besoins de base, détente ; le parallèle une fois). */
function postedActiveMin(blocks, names, leisure, fromMin = 0) {
    var _a, _b, _c, _d, _e;
    const spans = [];
    for (const b of blocks) {
        const len = (_a = b.durationMin) !== null && _a !== void 0 ? _a : 0;
        if (((_b = b.status) !== null && _b !== void 0 ? _b : "pending") !== "pending" || b.category === "break" || len <= 0)
            continue;
        if (b.timeBlock === "leisure" || leisure.has((_c = b.activityId) !== null && _c !== void 0 ? _c : "") || (0, elan_1.isBasicNeedName)(b.title) || (0, elan_1.isBasicNeedName)(names.get((_d = b.activityId) !== null && _d !== void 0 ? _d : "")))
            continue;
        const [h, m] = ((_e = b.startTime) !== null && _e !== void 0 ? _e : "").split(":");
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
function span(min) {
    const m = Math.max(0, Math.round(min));
    if (m < 60)
        return `${m} min`;
    return m % 60 === 0 ? `${m / 60} h` : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")}`;
}
const NAMES = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"];
const label = (ymd) => `${NAMES[new Date(dayMs(ymd)).getUTCDay()]} ${ymd}`;
exports.RANK_NAME_RULE = "Parle des rangs par leur NUMÉRO seulement : leurs noms se découvrent dans l'app, n'en invente ni n'en révèle aucun.";
/** Ce que Claude lit : la règle du jour, la stratégie jour par jour, le programme en face. */
function rankPlanText(o) {
    const { rule: r, goal, posted } = o;
    if (o.frozen)
        return `Rang figé : l'utilisateur est au minimum (période difficile). Rien à tenir ni à viser, ne propose pas d'effort.\n${exports.RANK_NAME_RULE}`;
    const plan = rankPlan(r, goal.goal, goal.edits, o.limits);
    const best = rankPlan(r, goal.goal, {}, o.limits)[plan.length - 1].level;
    const leftFor = (l) => Math.max(0, (0, exports.needFor)(r, l) - r.done);
    const left = (l, verb) => leftFor(l) === 0 ? `rang ${l} acquis ce soir`
        : leftFor(l) <= r.leftMin ? `encore ${span(leftFor(l))} pour ${verb} le rang ${l}`
            : `le rang ${l} n'est plus atteignable aujourd'hui`;
    const end = plan[plan.length - 1];
    const todo = sum(plan.map((d) => d.min)) - r.done;
    const inPlan = sum(plan.map((d) => { var _a; return (_a = posted[d.ymd]) !== null && _a !== void 0 ? _a : 0; }));
    return [
        `RANG ${r.level} sur ${exports.RANK_MAX} · ${span(r.activeMin)} actives sur les 7 derniers jours (un rang = 4 h actives).`,
        `AUJOURD'HUI (${label(r.today)}) : ${span(r.done)} actives faites · ${left(r.level, "garder")}${r.level < exports.RANK_MAX ? ` · ${left(r.level + 1, "gagner")}` : ""}.`,
        `RANG VISÉ : ${goal.goal} le ${label(goal.sunday)} (${o.preview ? "simulation, rien d'enregistré" : o.chosen ? "choisi par l'utilisateur" : "par défaut, l'utilisateur n'a rien choisi"}).`,
        end.level < goal.goal ? `⚠️ Avec cette répartition, la semaine finit au rang ${end.level}, pas au ${goal.goal}.` : "",
        best < goal.goal ? `Ses limites rendent le rang ${goal.goal} hors d'atteinte : ${best} au mieux. Propose ce rang, ne contourne pas une limite.` : "",
        "",
        "Jour · effort actif visé · le même jour la semaine passée · déjà posé au programme · rang du soir :",
        ...plan.map((d, i) => {
            var _a;
            const p = (_a = posted[d.ymd]) !== null && _a !== void 0 ? _a : 0;
            const limit = (0, exports.limitOf)(o.limits, d.ymd);
            const missing = d.min - p - (i === 0 ? r.done : 0);
            return `- ${label(d.ymd)} : ${span(d.min)}${goal.edits[d.ymd] !== undefined ? " (réglé à la main)" : limit === 0 ? " (jour de repos)" : limit !== undefined ? ` (limite ${span(limit)})` : ""} · ${d.lastWeekPlanned ? "prévu " : ""}${span(d.lastWeek)} · posé ${span(p)}${missing > 0 ? `, manque ${span(missing)}` : ", couvert"} · rang ${d.level}`;
        }),
        `Au programme : ${span(inPlan)} sur ${span(todo)} à faire.`,
        "",
        "Une journée remplace le même jour de la semaine passée : faire plus = monter, faire moins = descendre.",
        `Pour remplir une journée : schedule_day(mode:"fill"), blocs de temps ou d'activité, jusqu'à ${exports.PROPOSE_RATIO * 100} % de l'effort visé (le reste du temps actif ne se programme pas), 15 min d'air, déjeuner gardé. Sommeil, repas, pauses et détente ne comptent pas.`,
        exports.RANK_NAME_RULE,
    ].filter((l, i, a) => l !== "" || a[i - 1] !== "").join("\n");
}
/** Les lignes de plan_day : l'effort visé d'une stratégie choisie, sinon le repos ou la limite du jour. */
function rankDayLines(o, date) {
    var _a;
    const d = o.frozen || !o.chosen ? undefined : rankPlan(o.rule, o.goal.goal, o.goal.edits, o.limits).find((x) => x.ymd === date);
    const limit = (0, exports.limitOf)(o.limits, date);
    if (d ? d.rest : limit === 0)
        return [``, `── JOUR DE REPOS ──`, `L'utilisateur se repose ce jour-là : ne pose aucun travail, garde ce qui est déjà posé.`];
    if (!d)
        return limit === undefined ? [] : [``, `── LIMITE DU JOUR ──`, `${span(limit)} actives au plus ce jour-là, blocs déjà posés compris.`];
    const covered = ((_a = o.posted[date]) !== null && _a !== void 0 ? _a : 0) + (date === o.rule.today ? o.rule.done : 0);
    const room = Math.round(d.min * exports.PROPOSE_RATIO) - covered;
    return [
        ``,
        `── EFFORT VISÉ (rang ${o.goal.goal} le ${o.goal.sunday}) ──`,
        `${span(d.min)} actives visées ce jour · ${span(covered)} déjà faites ou posées.`,
        room >= 30
            ? `Pose encore ${span(room)} de travail au plus (80 % de l'effort visé), si la journée le permet.`
            : `Assez posé : n'ajoute pas de travail pour le rang, garde de l'air.`,
    ];
}
//# sourceMappingURL=rank_plan.js.map