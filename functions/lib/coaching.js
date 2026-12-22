"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.coacheeApi = exports.coachConsent = exports.coachAlertsCron = exports.coachApi = void 0;
exports.revokeAllCoacheeLinks = revokeAllCoacheeLinks;
const https_1 = require("firebase-functions/v2/https");
const scheduler_1 = require("firebase-functions/v2/scheduler");
const firestore_1 = require("firebase-admin/firestore");
const admin = require("firebase-admin");
const crypto_1 = require("crypto");
const db_1 = require("./db");
const execute_1 = require("./execute");
const elan_1 = require("./elan");
const badges_mcp_1 = require("./badges_mcp");
const modules_coach_1 = require("./modules_coach");
const coach_link_1 = require("./coach_link");
const coach_signals_1 = require("./coach_signals");
// Engagement « tenu » dès 80 % de sa cible (crédit partiel, 2026-10) — même règle que
// lib/utils/engagement_stats.dart (kKeptRatio).
const KEPT_RATIO = 0.8;
const COACHING_STATUSES = ["prospect", "explo", "actif", "autonome", "termine"];
const CONSENT_URL = "https://coachconsent-dzos75b65q-uc.a.run.app";
const coachingRef = (id) => db_1.db.doc(`coaching/${id}`);
/** Point de départ de tout consentement : rien n'est partagé. */
const emptySharing = () => ({ domainIds: [], granularity: "status", state: false, games: false, sleep: false });
function sharingOf(data) {
    var _a;
    const s = ((_a = data.sharing) !== null && _a !== void 0 ? _a : {});
    return {
        domainIds: Array.isArray(s.domainIds) ? s.domainIds.map(String) : [],
        granularity: s.granularity === "detail" ? "detail" : "status",
        state: s.state === true,
        games: s.games === true,
        sleep: s.sleep === true,
    };
}
/** Journal RGPD : chaque transition de consentement/périmètre est horodatée,
 *  avec un snapshot du périmètre alors en vigueur. Jamais purgé. */
async function logConsentEvent(coachingId, event, scope) {
    await db_1.db.collection(`coaching/${coachingId}/consent_log`).doc((0, crypto_1.randomUUID)()).set(Object.assign({ event, actor: "coachee", at: firestore_1.FieldValue.serverTimestamp() }, (scope ? { scope } : {})));
}
/** L'appelant (ID token Firebase) est-il un coach actif ? → uid ou null. */
async function coachUidFrom(authHeader) {
    var _a;
    if (!authHeader.startsWith("Bearer "))
        return null;
    try {
        const uid = (await admin.auth().verifyIdToken(authHeader.slice(7).trim())).uid;
        const snap = await db_1.db.doc(`coaches/${uid}`).get();
        return snap.exists && ((_a = snap.data()) === null || _a === void 0 ? void 0 : _a.active) === true ? uid : null;
    }
    catch (_b) {
        return null;
    }
}
/** Nom du coach tel que ses clients le lisent. */
async function coachNameOf(coachUid) {
    var _a;
    const [doc, user] = await Promise.all([
        db_1.db.doc(`coaches/${coachUid}`).get(),
        admin.auth().getUser(coachUid).catch(() => null),
    ]);
    return (0, coach_link_1.coachDisplayName)((_a = doc.data()) === null || _a === void 0 ? void 0 : _a.name, user === null || user === void 0 ? void 0 : user.displayName);
}
/** Ce compte n'existe plus. Dans le doute (erreur réseau), il existe. */
async function accountGone(uid) {
    try {
        await admin.auth().getUser(uid);
        return false;
    }
    catch (e) {
        return e.code === "auth/user-not-found";
    }
}
/** Invitation encore valable, par jeton (lien) ou par code (recopié). */
async function inviteBy(token, code) {
    var _a;
    const t = (0, coach_link_1.normalizeInviteToken)(token);
    let snap;
    if (t) {
        snap = await db_1.db.doc(`coaching_consents/${t}`).get();
    }
    else {
        const c = (0, coach_link_1.normalizeInviteCode)(code);
        if (!c)
            return null;
        snap = (await db_1.db.collection("coaching_consents").where("code", "==", c).limit(1).get()).docs[0];
    }
    const d = snap === null || snap === void 0 ? void 0 : snap.data();
    if (!snap || !d || Number((_a = d.expiresAt) !== null && _a !== void 0 ? _a : 0) < Date.now())
        return null;
    return { id: snap.id, data: d };
}
/** Un AUTRE lien est-il déjà actif pour cette personne (un seul coach à la fois) ? */
async function hasOtherActiveCoach(ficheId, uid, emails) {
    const granted = db_1.db.collection("coaching").where("consent", "==", "granted");
    const wanted = [...new Set(emails.map((e) => e.trim().toLowerCase()).filter(Boolean))];
    const snaps = await Promise.all([
        ...(uid ? [granted.where("coacheeUid", "==", uid).get()] : []),
        ...wanted.map((e) => granted.where("email", "==", e).get()),
    ]);
    return snaps.some((s) => s.docs.some((d) => d.id !== ficheId));
}
/** Résout (et mémorise) l'uid Firebase du coaché à partir de son email. */
async function resolveCoacheeUid(docId, data) {
    if (typeof data.coacheeUid === "string" && data.coacheeUid !== "") {
        return data.coacheeUid;
    }
    try {
        const user = await admin.auth().getUserByEmail(data.email);
        await coachingRef(docId).set({ coacheeUid: user.uid }, { merge: true });
        return user.uid;
    }
    catch (_a) {
        return null; // pas encore de compte — la fiche vit quand même (phase explo)
    }
}
/** Tableau de bord LECTURE d'un coaché : composé côté serveur, jamais de
 *  passe-plat des règles Firestore d'un user vers un autre. Minimisation :
 *  seuls les domaines du périmètre apparaissent — nulle part ailleurs, même
 *  pas agrégés ; le mode "status" omet temps, blocs et boîte à idées. */
async function buildDashboard(coacheeUid, sharing) {
    var _a, _b, _c, _d, _e, _f, _g, _h, _j, _k, _l, _m, _o, _p, _q, _r, _s, _t;
    var _u;
    const detail = sharing.granularity === "detail";
    const sharedDomains = new Set(sharing.domainIds);
    const now = new Date();
    const today = new Date(now.getTime());
    const ymd = `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, "0")}-${String(today.getDate()).padStart(2, "0")}`;
    const weekAgo = new Date(now.getTime() - 7 * 86400000);
    // Lundi de la semaine courante (les engagements sont hebdo) puis S-3 :
    // fenêtre des 4 semaines de la tendance (console coach 8a / US-2).
    const monday = new Date(today.getFullYear(), today.getMonth(), today.getDate());
    monday.setDate(monday.getDate() - ((monday.getDay() + 6) % 7));
    const fourWeeksAgo = new Date(monday.getTime() - 3 * 7 * 86400000);
    const [domSnap, actSnap, schedSnap, sessSnap, capSnap, hitsSnap] = await Promise.all([
        db_1.db.collection(`users/${coacheeUid}/domains`).get(),
        db_1.db.collection(`users/${coacheeUid}/activities`).get(),
        db_1.db.doc(`users/${coacheeUid}/daily_schedules/${ymd}`).get(),
        db_1.db.collection(`users/${coacheeUid}/sessions`)
            .where("startAt", ">=", fourWeeksAgo.toISOString()).get()
            .catch(() => null),
        db_1.db.collection(`users/${coacheeUid}/captures`)
            .where("status", "==", "pending").get()
            .catch(() => null),
        db_1.db.collection(`users/${coacheeUid}/habitHits`)
            .where("ts", ">=", fourWeeksAgo.toISOString()).get()
            .catch(() => null),
    ]);
    const domains = domSnap.docs
        .map((d) => d.data())
        .filter((v) => v.deleted !== true && sharedDomains.has(String(v.id)))
        .map((v) => {
        var _a, _b;
        return ({
            id: v.id, name: v.name,
            intention: (_a = v.intention) !== null && _a !== void 0 ? _a : null,
            definitionStatus: (_b = v.definitionStatus) !== null && _b !== void 0 ? _b : null,
        });
    });
    // Domaine de CHAQUE activité (partagée ou non) — sert à écarter les blocs
    // rattachés à un domaine hors périmètre.
    const domainOfActivity = {};
    for (const d of actSnap.docs) {
        const v = d.data();
        domainOfActivity[String(v.id)] = String((_a = v.domainId) !== null && _a !== void 0 ? _a : "");
    }
    const activities = actSnap.docs
        .map((d) => d.data())
        .filter((v) => { var _a; return v.deleted !== true && sharedDomains.has(String((_a = v.domainId) !== null && _a !== void 0 ? _a : "")); })
        .map((v) => {
        var _a, _b, _c, _d;
        return ({
            id: v.id, name: v.name, type: (_a = v.type) !== null && _a !== void 0 ? _a : "time",
            domainId: (_b = v.domainId) !== null && _b !== void 0 ? _b : null,
            goalMin: (_c = v.goalMin) !== null && _c !== void 0 ? _c : null,
            habitTarget: (_d = v.habitTarget) !== null && _d !== void 0 ? _d : null,
        });
    });
    const sharedActivityIds = new Set(activities.map((a) => String(a.id)));
    // Minutes loggées sur 7 jours, par activité partagée (mode détail seulement).
    const minutesByActivity = {};
    for (const d of (_b = sessSnap === null || sessSnap === void 0 ? void 0 : sessSnap.docs) !== null && _b !== void 0 ? _b : []) {
        const v = d.data();
        const start = Date.parse(String((_c = v.startAt) !== null && _c !== void 0 ? _c : ""));
        const end = Date.parse(String((_d = v.endAt) !== null && _d !== void 0 ? _d : ""));
        if (!isFinite(start) || !isFinite(end) || end <= start)
            continue;
        if (start < weekAgo.getTime())
            continue;
        const id = String((_e = v.activityId) !== null && _e !== void 0 ? _e : "");
        if (!sharedActivityIds.has(id))
            continue;
        minutesByActivity[id] =
            ((_f = minutesByActivity[id]) !== null && _f !== void 0 ? _f : 0) + Math.round((end - start) / 60000);
    }
    // ── Les 3 chiffres de l'US-2 (console 8a) — disponibles dès "status" ────────
    // Engagements hebdo = routines des domaines partagés (habitFreq 0=daily,
    // 1=weekly ; monthly hors tendance). Cible daily ramenée à la semaine (×7).
    // « Ma semaine » ne juge que les routines RATTACHÉES à un objectif en cours
    // (décision 2026-10, même règle que l'app) ; aucune → toutes les routines.
    const objSnap = await db_1.db.collection(`users/${coacheeUid}/strategic_objectives`).get();
    const engagedIds = new Set();
    for (const d of objSnap.docs) {
        const o = d.data();
        if (o.status !== "active" && o.status !== undefined)
            continue;
        for (const c of (Array.isArray(o.routineCommitments) ? o.routineCommitments : [])) {
            if (typeof c.activityId === "string")
                engagedIds.add(c.activityId);
        }
    }
    const habits = actSnap.docs
        .map((d) => d.data())
        .filter((v) => {
        var _a, _b;
        return v.deleted !== true &&
            v.type === "habit" &&
            (v.habitFreq === 0 || v.habitFreq === 1) &&
            sharedDomains.has(String((_a = v.domainId) !== null && _a !== void 0 ? _a : "")) &&
            (engagedIds.size === 0 || engagedIds.has(String((_b = v.id) !== null && _b !== void 0 ? _b : "")));
    });
    const hitsByHabit = {}; // habitId → timestamps
    for (const d of (_g = hitsSnap === null || hitsSnap === void 0 ? void 0 : hitsSnap.docs) !== null && _g !== void 0 ? _g : []) {
        const v = d.data();
        const t = Date.parse(String((_h = v.ts) !== null && _h !== void 0 ? _h : ""));
        if (!isFinite(t))
            continue;
        ((_k = hitsByHabit[_u = String((_j = v.habitId) !== null && _j !== void 0 ? _j : "")]) !== null && _k !== void 0 ? _k : (hitsByHabit[_u] = [])).push(t);
    }
    const weekTarget = (h) => {
        var _a;
        const base = Number((_a = h.habitTarget) !== null && _a !== void 0 ? _a : 1) || 1;
        return Math.max(1, h.habitFreq === 0 ? base * 7 : base);
    };
    const doneInRange = (habitId, from, to) => { var _a; return ((_a = hitsByHabit[habitId]) !== null && _a !== void 0 ? _a : []).filter((t) => t >= from && t < to).length; };
    const doneInWeek = (habitId, weekStart) => doneInRange(habitId, weekStart.getTime(), weekStart.getTime() + 7 * 86400000);
    // Suivi AU FIL DE L'EAU : fenêtre GLISSANTE de 7 jours — un lundi matin,
    // la semaine calendaire serait quasi vide (chiffres anxiogènes sans info).
    const rollingFrom = now.getTime() - 7 * 86400000;
    const engagements = habits.map((h) => {
        var _a;
        const target = weekTarget(h);
        const done = doneInRange(String(h.id), rollingFrom, now.getTime() + 1);
        return {
            id: h.id, domainId: (_a = h.domainId) !== null && _a !== void 0 ? _a : null, label: h.name,
            target, done, kept: done / target >= KEPT_RATIO,
        };
    });
    // Pourcentage = moyenne des parts faites (crédit partiel), comme l'app.
    const pctOf = (ratios) => ratios.length === 0 ? 0 : Math.round((ratios.reduce((s, r) => s + r, 0) / ratios.length) * 100);
    // Tendance : 3 semaines calendaires RÉVOLUES (S-3 → S-1), puis les
    // 7 jours glissants comme dernier bloc — cohérent avec les engagements.
    const weeks = [3, 2, 1].map((back) => {
        const ws = new Date(monday.getTime() - back * 7 * 86400000);
        return {
            startYmd: ws.toISOString().slice(0, 10),
            label: `S-${back}`,
            pct: pctOf(habits.map((h) => Math.min(doneInWeek(String(h.id), ws) / weekTarget(h), 1))),
        };
    });
    weeks.push({
        startYmd: new Date(rollingFrom).toISOString().slice(0, 10),
        label: "7 j",
        pct: pctOf(habits.map((h) => Math.min(doneInRange(String(h.id), rollingFrom, now.getTime() + 1) / weekTarget(h), 1))),
    });
    // Dernière activité — périmètre partagé uniquement (minimisation).
    let lastActivityAt = null;
    for (const d of (_l = sessSnap === null || sessSnap === void 0 ? void 0 : sessSnap.docs) !== null && _l !== void 0 ? _l : []) {
        const v = d.data();
        if (!sharedActivityIds.has(String((_m = v.activityId) !== null && _m !== void 0 ? _m : "")))
            continue;
        const t = Date.parse(String((_o = v.startAt) !== null && _o !== void 0 ? _o : ""));
        if (isFinite(t) && (lastActivityAt == null || t > lastActivityAt)) {
            lastActivityAt = t;
        }
    }
    const sharedHabitIds = new Set(habits.map((h) => String(h.id)));
    for (const [habitId, ts] of Object.entries(hitsByHabit)) {
        if (!sharedHabitIds.has(habitId))
            continue;
        for (const t of ts) {
            if (lastActivityAt == null || t > lastActivityAt)
                lastActivityAt = t;
        }
    }
    // Blocs du jour (mode détail) — un bloc rattaché à une activité d'un domaine
    // NON partagé est écarté ; les blocs sans rattachement domaine passent.
    const blocks = ((_q = (_p = schedSnap.data()) === null || _p === void 0 ? void 0 : _p.blocks) !== null && _q !== void 0 ? _q : [])
        .filter((b) => b.status !== "deleted")
        .filter((b) => {
        var _a, _b;
        const actId = String((_a = b.activityId) !== null && _a !== void 0 ? _a : "");
        return actId === "" || sharedDomains.has((_b = domainOfActivity[actId]) !== null && _b !== void 0 ? _b : "");
    })
        .map((b) => ({
        startTime: b.startTime, durationMin: b.durationMin,
        title: b.title, status: b.status, challenge: b.challenge === true,
    }));
    // Intention du jour (onglet Objectifs du coaché) — détail uniquement,
    // comme le programme dont elle fait partie.
    const rawIntention = (_r = schedSnap.data()) === null || _r === void 0 ? void 0 : _r.intention;
    const intention = typeof rawIntention === "string" && rawIntention.trim() !== ""
        ? rawIntention.trim()
        : null;
    // Badges (des faits, périmètre des domaines partagés pour les séries) et,
    // si la granularité « état » est accordée, l'élan de la semaine.
    const [badgesDoc, metaDoc] = await Promise.all([
        db_1.db.doc(`users/${coacheeUid}/data/badges`).get(),
        db_1.db.doc(`users/${coacheeUid}/data/meta`).get(),
    ]);
    const metaData = metaDoc.exists ? metaDoc.data() : {};
    const badges = (0, badges_mcp_1.badgesSummary)((0, badges_mcp_1.badgesForCoach)(badgesDoc.exists ? (0, badges_mcp_1.parseSnapshot)(badgesDoc.data()) : null, sharedDomains), (0, badges_mcp_1.parseHunts)(metaData.badgeHunts));
    if (badges)
        delete badges._hint;
    // Signaux de la semaine (instantané de l'app), filtrés par le consentement.
    const signals = (0, coach_signals_1.signalsForCoach)(badgesDoc.exists ? badgesDoc.data().signals : null, sharing, sharedDomains);
    let elan = null;
    if (sharing.state) {
        const tz = typeof metaData.tzOffsetMin === "number" ? metaData.tzOffsetMin : null;
        const dayStart = typeof metaData.dayStartMin === "number" ? metaData.dayStartMin : elan_1.DEFAULT_DAY_START_MIN;
        const fromYmd = new Date(now.getTime() - 8 * 86400000).toISOString().slice(0, 10);
        const [moodSnap, schedSnapW, hitsSnapW] = await Promise.all([
            db_1.db.collection(`users/${coacheeUid}/mood_marks`).where("ymd", ">=", fromYmd).get(),
            db_1.db.collection(`users/${coacheeUid}/daily_schedules`).where(admin.firestore.FieldPath.documentId(), ">=", fromYmd).get(),
            db_1.db.collection(`users/${coacheeUid}/habitHits`).where("ts", ">=", new Date(now.getTime() - 9 * 86400000).toISOString()).get(),
        ]);
        const s = (0, elan_1.elanSummary)({
            marks: moodSnap.docs.map((d) => d.data()),
            schedulesByYmd: new Map(schedSnapW.docs.map((d) => [d.id, (d.data().blocks || [])])),
            hits: hitsSnapW.docs.map((d) => d.data()),
            sessions: ((_s = sessSnap === null || sessSnap === void 0 ? void 0 : sessSnap.docs) !== null && _s !== void 0 ? _s : []).map((d) => d.data()),
            activities: actSnap.docs.map((d) => (Object.assign({ id: d.id }, d.data()))),
            todayYmd: (0, elan_1.livedParts)(now, tz, dayStart).ymd,
            offsetMin: tz,
            dayStartMin: dayStart,
        });
        const line = (0, elan_1.formatElanSummary)(s);
        elan = line === null ? { summary: null } : {
            summary: line,
            meanElan: s.mean,
            marks: s.count,
            lowWindows: s.lowCount,
            lowWindowsWon: s.lowWon,
            discipline: s.discipline,
            days: s.days.map((d) => ({ ymd: d.ymd, marks: d.marks, mood: d.mood })),
        };
    }
    return {
        date: ymd,
        granularity: sharing.granularity,
        stateShared: sharing.state,
        gamesShared: sharing.games,
        sleepShared: sharing.sleep,
        signals,
        signalTiles: signals ? (0, coach_signals_1.signalTiles)(signals) : null,
        talkingPoints: signals ? (0, coach_signals_1.talkingPoints)(signals) : [],
        watchFlag: (0, coach_signals_1.watchFlag)(signals),
        badges,
        elan,
        domains,
        activities,
        engagements,
        weeks,
        lastActivityAt: lastActivityAt == null
            ? null
            : new Date(lastActivityAt).toISOString(),
        todayBlocks: detail ? blocks : null,
        weekMinutesByActivity: detail ? minutesByActivity : null,
        pendingIdeas: detail ? ((_t = capSnap === null || capSnap === void 0 ? void 0 : capSnap.size) !== null && _t !== void 0 ? _t : 0) : null,
        intention: detail ? intention : null,
    };
}
// ── Rapport de pré-séance (US-3) : composé serveur, périmètre consenti ───────
// Texte déterministe prêt à relire/copier avant séance — les chiffres du
// dashboard + la fiche (notes, prochaine séance). Aucune IA : les faits.
function buildPresessionReport(fiche, dash) {
    var _a, _b, _c, _d, _e, _f, _g, _h, _j, _k, _l;
    const name = (_b = (_a = fiche.name) !== null && _a !== void 0 ? _a : fiche.email) !== null && _b !== void 0 ? _b : "Coaché";
    const today = new Date().toISOString().slice(0, 10);
    const engagements = (_c = dash.engagements) !== null && _c !== void 0 ? _c : [];
    const kept = engagements.filter((e) => e.kept === true).length;
    const weeks = (_d = dash.weeks) !== null && _d !== void 0 ? _d : [];
    const lines = [];
    lines.push(`RAPPORT DE PRÉ-SÉANCE — ${name} — ${today}`);
    lines.push("");
    lines.push(`Engagements (7 derniers jours) : ${kept} / ${engagements.length} tenus`);
    for (const e of engagements) {
        lines.push(`  ${e.kept === true ? "✅" : "▢"} ${e.label} — ${e.done} / ${e.target}`);
    }
    if (weeks.length > 0) {
        lines.push("");
        lines.push(`Tendance : ${weeks.map((w) => { var _a; return `${(_a = w.label) !== null && _a !== void 0 ? _a : w.startYmd} ${w.pct} %`; }).join(" · ")}`);
    }
    if (dash.lastActivityAt != null) {
        lines.push(`Dernière activité : ${String(dash.lastActivityAt).slice(0, 10)}`);
    }
    if (typeof dash.intention === "string") {
        lines.push(`Intention du jour : « ${dash.intention} »`);
    }
    const badges = dash.badges;
    if (badges) {
        lines.push(`Badges : ${badges.acquired} / ${badges.total} paliers${badges.lastObtained ? ` · dernier obtenu : ${badges.lastObtained}` : ""}`);
        const hunts = (_e = badges.hunts) !== null && _e !== void 0 ? _e : [];
        if (hunts.length)
            lines.push(`  En chasse : ${hunts.join(" · ")}`);
        const embers = badges.embers;
        if (embers) {
            const re = (_f = embers.rekindled) !== null && _f !== void 0 ? _f : [];
            lines.push(`  Braises : ${embers.stock} en réserve${re.length ? ` · séries rallumées (30 j) : ${re.join(" · ")}` : ""}`);
        }
    }
    const elan = dash.elan;
    if (elan && typeof elan.summary === "string")
        lines.push(elan.summary);
    const sig = dash.signals;
    if (sig) {
        for (const l of (0, coach_signals_1.signalReportLines)(sig))
            lines.push(l);
        const pts = (_g = dash.talkingPoints) !== null && _g !== void 0 ? _g : [];
        if (pts.length) {
            lines.push("");
            lines.push("À aborder en séance :");
            for (const p of pts)
                lines.push(`  • ${p}`);
        }
    }
    const minutes = (_h = dash.weekMinutesByActivity) !== null && _h !== void 0 ? _h : null;
    const actNames = new Map(((_j = dash.activities) !== null && _j !== void 0 ? _j : []).map((a) => [String(a.id), String(a.name)]));
    if (minutes != null && Object.keys(minutes).length > 0) {
        const top = Object.entries(minutes)
            .sort((a, b) => b[1] - a[1])
            .slice(0, 5)
            .map(([id, m]) => { var _a; return `${(_a = actNames.get(id)) !== null && _a !== void 0 ? _a : id} ${Math.round(m / 6) / 10} h`; });
        lines.push(`Temps (7 j) : ${top.join(" · ")}`);
    }
    lines.push("");
    if ((_k = fiche.nextSession) === null || _k === void 0 ? void 0 : _k.trim()) {
        lines.push(`Prochaine séance : ${fiche.nextSession.trim()}`);
    }
    if ((_l = fiche.notes) === null || _l === void 0 ? void 0 : _l.trim()) {
        lines.push(`Notes de coaching :`);
        lines.push(fiche.notes.trim());
    }
    lines.push("");
    lines.push("— Données limitées au périmètre partagé par le coaché. Les chiffres " +
        "disent quoi ; le pourquoi se demande en séance.");
    return lines.join("\n");
}
// ── coachApi : POST + Authorization: Bearer <ID token Firebase du coach> ──────
exports.coachApi = (0, https_1.onRequest)({ cors: true, invoker: "public" }, async (req, res) => {
    var _a, _b, _c, _d, _e, _f, _g;
    if (req.method === "OPTIONS") {
        res.status(204).send("");
        return;
    }
    if (req.method !== "POST") {
        res.status(405).json({ error: "Method Not Allowed" });
        return;
    }
    const coachUid = await coachUidFrom((_a = req.headers.authorization) !== null && _a !== void 0 ? _a : "");
    if (!coachUid) {
        res.status(403).json({ error: "Accès coach requis" });
        return;
    }
    const { action, id, email, name, status, notes, nextSession, text, targetDate, module } = req.body;
    /** Fiche appartenant à CE coach — null sinon (jamais celle d'un autre). */
    const ownDoc = async (docId) => {
        if (!docId)
            return null;
        const snap = await coachingRef(docId).get();
        const d = snap.data();
        return snap.exists && (d === null || d === void 0 ? void 0 : d.coachUid) === coachUid ? Object.assign(Object.assign({}, d), { id: docId }) : null;
    };
    try {
        if (action === "listClients") {
            const snap = await db_1.db.collection("coaching")
                .where("coachUid", "==", coachUid).get();
            const clients = snap.docs.map((d) => {
                var _a, _b, _c, _d, _e;
                const v = d.data();
                const sharing = sharingOf(v);
                return {
                    id: d.id, email: v.email, name: (_a = v.name) !== null && _a !== void 0 ? _a : null,
                    coacheeUid: (_b = v.coacheeUid) !== null && _b !== void 0 ? _b : null,
                    status: v.status, notes: (_c = v.notes) !== null && _c !== void 0 ? _c : "",
                    nextSession: (_d = v.nextSession) !== null && _d !== void 0 ? _d : null,
                    consent: (_e = v.consent) !== null && _e !== void 0 ? _e : "pending",
                    sharing: {
                        domainCount: sharing.domainIds.length,
                        granularity: sharing.granularity,
                        state: sharing.state,
                        games: sharing.games,
                        sleep: sharing.sleep,
                    },
                };
            });
            const me = (_b = (await db_1.db.doc(`coaches/${coachUid}`).get()).data()) !== null && _b !== void 0 ? _b : {};
            res.status(200).json({
                clients,
                coachName: await coachNameOf(coachUid),
                coachNameSet: String((_c = me.name) !== null && _c !== void 0 ? _c : "").trim() !== "",
            });
            return;
        }
        if (action === "setCoachName") {
            // Le nom que ses clients lisent (invitation, messages, « Mon coach »).
            await db_1.db.doc(`coaches/${coachUid}`).set({ name: (name !== null && name !== void 0 ? name : "").trim().slice(0, 60) || null }, { merge: true });
            res.status(200).json({ ok: true, coachName: await coachNameOf(coachUid) });
            return;
        }
        if (action === "createClient") {
            const em = (email !== null && email !== void 0 ? email : "").trim().toLowerCase();
            if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(em)) {
                res.status(400).json({ error: "Email invalide" });
                return;
            }
            // Une fiche par email et par coach — la phase explo crée la fiche
            // AVANT que le compte du coaché existe.
            const dup = await db_1.db.collection("coaching")
                .where("coachUid", "==", coachUid).where("email", "==", em).get();
            if (!dup.empty) {
                res.status(409).json({ error: "Fiche déjà existante", id: dup.docs[0].id });
                return;
            }
            const docId = (0, crypto_1.randomUUID)();
            await coachingRef(docId).set({
                id: docId,
                coachUid,
                email: em,
                name: (name !== null && name !== void 0 ? name : "").trim() || null,
                coacheeUid: null,
                status: COACHING_STATUSES.includes(status !== null && status !== void 0 ? status : "") ? status : "prospect",
                notes: notes !== null && notes !== void 0 ? notes : "",
                nextSession: null,
                consent: "pending",
                createdAt: firestore_1.FieldValue.serverTimestamp(),
                updatedAt: firestore_1.FieldValue.serverTimestamp(),
            });
            res.status(200).json({ ok: true, id: docId });
            return;
        }
        if (action === "updateClient") {
            const doc = await ownDoc(id);
            if (!doc) {
                res.status(404).json({ error: "Fiche introuvable" });
                return;
            }
            const patch = { updatedAt: firestore_1.FieldValue.serverTimestamp() };
            if (status != null && COACHING_STATUSES.includes(status))
                patch.status = status;
            if (notes != null)
                patch.notes = notes;
            if (name != null)
                patch.name = name.trim() || null;
            if (nextSession != null)
                patch.nextSession = nextSession.trim() || null;
            await coachingRef(doc.id).set(patch, { merge: true });
            res.status(200).json({ ok: true });
            return;
        }
        if (action === "deleteClient") {
            // Suppression DURE assumée (cas explicite : fiche mal créée — mauvais
            // email). Collection racine server-only : aucun merge client ne peut
            // la ressusciter. Nettoie aussi l'allowlist si C'EST CE COACH qui
            // avait invité cet email, et les jetons de consentement du doc.
            const doc = await ownDoc(id);
            if (!doc) {
                res.status(404).json({ error: "Fiche introuvable" });
                return;
            }
            const allowRef = db_1.db.collection("allowlist").doc(doc.email);
            const allowSnap = await allowRef.get();
            if (allowSnap.exists && ((_d = allowSnap.data()) === null || _d === void 0 ? void 0 : _d.addedBy) === `coach:${coachUid}`) {
                await allowRef.delete();
            }
            const toks = await db_1.db.collection("coaching_consents")
                .where("coachingId", "==", doc.id).get();
            await Promise.all(toks.docs.map((t) => t.ref.delete()));
            await coachingRef(doc.id).delete();
            res.status(200).json({ ok: true });
            return;
        }
        if (action === "invite") {
            // Ouvre l'accès app au coaché : allowlist → sendMagicLink passera.
            const doc = await ownDoc(id);
            if (!doc) {
                res.status(404).json({ error: "Fiche introuvable" });
                return;
            }
            await db_1.db.collection("allowlist").doc(doc.email).set({ addedAt: firestore_1.FieldValue.serverTimestamp(), addedBy: `coach:${coachUid}` }, { merge: true });
            res.status(200).json({ ok: true, email: doc.email });
            return;
        }
        if (action === "consentLink") {
            // Lien de consentement PARTAGEABLE (WhatsApp, mail…) — le coaché
            // accepte ou refuse sur une page web, révocable par le même lien.
            const doc = await ownDoc(id);
            if (!doc) {
                res.status(404).json({ error: "Fiche introuvable" });
                return;
            }
            // Générer le lien VAUT invitation : l'email du coaché passe en
            // allowlist, sinon sendMagicLink lui répond « réservé à la
            // formation » au moment de créer son compte. Même marquage que
            // l'action invite → nettoyé si la fiche est supprimée.
            await db_1.db.collection("allowlist").doc(doc.email).set({ addedAt: firestore_1.FieldValue.serverTimestamp(), addedBy: `coach:${coachUid}` }, { merge: true });
            const token = (0, crypto_1.randomUUID)();
            const inviteCode = (0, coach_link_1.newInviteCode)((max) => (0, crypto_1.randomInt)(max));
            await db_1.db.doc(`coaching_consents/${token}`).set({
                coachingId: doc.id,
                email: doc.email,
                code: inviteCode,
                createdAt: firestore_1.FieldValue.serverTimestamp(),
                expiresAt: Date.now() + 14 * 86400000,
            });
            res.status(200).json({
                ok: true,
                url: `${CONSENT_URL}?token=${token}`,
                code: (0, coach_link_1.formatInviteCode)(inviteCode),
            });
            return;
        }
        if (action === "dashboard") {
            const doc = await ownDoc(id);
            if (!doc) {
                res.status(404).json({ error: "Fiche introuvable" });
                return;
            }
            if (doc.consent !== "granted") {
                res.status(200).json({ ok: false, reason: "consent_required" });
                return;
            }
            const coacheeUid = await resolveCoacheeUid(doc.id, doc);
            if (!coacheeUid) {
                res.status(200).json({ ok: false, reason: "no_account" });
                return;
            }
            const sharing = sharingOf(doc);
            if (sharing.domainIds.length === 0) {
                res.status(200).json({ ok: false, reason: "no_scope" });
                return;
            }
            const dash = await buildDashboard(coacheeUid, sharing);
            // Modules (lot 5) : ceux qu'il a allumés, jamais Liberté.
            const meta = (_e = (await db_1.db.doc(`users/${coacheeUid}/data/meta`).get()).data()) !== null && _e !== void 0 ? _e : {};
            res.status(200).json({ ok: true, dashboard: Object.assign(Object.assign({}, dash), { modules: (0, modules_coach_1.coachModuleView)(meta.modules) }) });
            return;
        }
        if (action === "proposeModule") {
            // Le coach propose un module ; le coaché l'accepte ou non dans son app (carte « Nouveau pour toi »).
            const doc = await ownDoc(id);
            if (!doc) {
                res.status(404).json({ error: "Fiche introuvable" });
                return;
            }
            if (doc.consent !== "granted") {
                res.status(200).json({ ok: false, reason: "consent_required" });
                return;
            }
            const coacheeUid = await resolveCoacheeUid(doc.id, doc);
            if (!coacheeUid) {
                res.status(200).json({ ok: false, reason: "no_account" });
                return;
            }
            const metaRef = db_1.db.doc(`users/${coacheeUid}/data/meta`);
            const meta = (_f = (await metaRef.get()).data()) !== null && _f !== void 0 ? _f : {};
            const coachName = (_g = (await admin.auth().getUser(coachUid)).displayName) !== null && _g !== void 0 ? _g : "Ton coach";
            const plan = (0, modules_coach_1.planCoachProposal)(meta.modules, module !== null && module !== void 0 ? module : "", coachName, new Date().toISOString().slice(0, 10));
            if ("error" in plan) {
                res.status(200).json({ ok: false, reason: plan.error });
                return;
            }
            await metaRef.set({ modules: plan.patch }, { merge: true });
            res.status(200).json({ ok: true });
            return;
        }
        if (action === "presession") {
            // US-3 : rapport de pré-séance — dashboard + fiche, texte prêt à
            // copier. Mêmes gardes que le dashboard (consentement + périmètre).
            const doc = await ownDoc(id);
            if (!doc) {
                res.status(404).json({ error: "Fiche introuvable" });
                return;
            }
            if (doc.consent !== "granted") {
                res.status(200).json({ ok: false, reason: "consent_required" });
                return;
            }
            const coacheeUid = await resolveCoacheeUid(doc.id, doc);
            if (!coacheeUid) {
                res.status(200).json({ ok: false, reason: "no_account" });
                return;
            }
            const sharing = sharingOf(doc);
            if (sharing.domainIds.length === 0) {
                res.status(200).json({ ok: false, reason: "no_scope" });
                return;
            }
            const dash = await buildDashboard(coacheeUid, sharing);
            res.status(200).json({ ok: true, report: buildPresessionReport(doc, dash) });
            return;
        }
        if (action === "message") {
            // Message du coach dans l'app du coaché — même canal qu'ORION
            // (assistant_messages), signé du nom du coach.
            const doc = await ownDoc(id);
            if (!doc) {
                res.status(404).json({ error: "Fiche introuvable" });
                return;
            }
            if (doc.consent !== "granted") {
                res.status(200).json({ ok: false, reason: "consent_required" });
                return;
            }
            const coacheeUid = await resolveCoacheeUid(doc.id, doc);
            if (!coacheeUid) {
                res.status(200).json({ ok: false, reason: "no_account" });
                return;
            }
            const body = (text !== null && text !== void 0 ? text : "").trim();
            if (!body) {
                res.status(400).json({ error: "text requis" });
                return;
            }
            const coachName = await coachNameOf(coachUid);
            const date = targetDate && /^\d{4}-\d{2}-\d{2}$/.test(targetDate)
                ? targetDate
                : new Date().toISOString().slice(0, 10);
            await (0, execute_1.executePushAssistantMessage)(coacheeUid, {
                targetDate: date,
                text: body,
                condition: { type: "always" },
                characterName: coachName,
                expiresAfterDays: 5,
                sender: "coach",
            });
            res.status(200).json({ ok: true });
            return;
        }
        res.status(400).json({ error: `action inconnue : ${action}` });
    }
    catch (e) {
        console.error("coachApi error:", e);
        res.status(500).json({ error: "Erreur serveur coaching" });
    }
});
// ── Alerte décrochage (US-5) : cron quotidien, max 1 alerte/coaché/semaine ───
// Deux déclencheurs : silence (aucune activité visible depuis ≥ 5 jours) ou
// retard installé (S-1 ET 7 j glissants < 60 %). L'alerte arrive dans l'app
// DU COACH (canal assistant, signée « Espace coach ») et pointe vers la
// console. Anti-spam : lastAlertAt sur la fiche, 7 jours mini entre deux.
exports.coachAlertsCron = (0, scheduler_1.onSchedule)({ schedule: "0 7 * * *", timeZone: "Europe/Paris" }, async () => {
    var _a, _b, _c, _d, _e, _f;
    const snap = await db_1.db.collection("coaching")
        .where("consent", "==", "granted").get();
    for (const doc of snap.docs) {
        const fiche = Object.assign(Object.assign({}, doc.data()), { id: doc.id });
        try {
            const sharing = sharingOf(fiche);
            if (sharing.domainIds.length === 0)
                continue;
            const lastAlert = Date.parse(String((_a = fiche.lastAlertAt) !== null && _a !== void 0 ? _a : ""));
            if (isFinite(lastAlert) && Date.now() - lastAlert < 7 * 86400000) {
                continue; // quota : max 1 alerte par coaché et par semaine
            }
            const coacheeUid = await resolveCoacheeUid(doc.id, fiche);
            if (!coacheeUid)
                continue;
            const dash = await buildDashboard(coacheeUid, sharing);
            const name = (_c = (_b = fiche.name) !== null && _b !== void 0 ? _b : fiche.email) !== null && _c !== void 0 ? _c : "Un coaché";
            const last = Date.parse(String((_d = dash.lastActivityAt) !== null && _d !== void 0 ? _d : ""));
            const silentDays = isFinite(last)
                ? Math.floor((Date.now() - last) / 86400000)
                : null;
            const weeks = (_e = dash.weeks) !== null && _e !== void 0 ? _e : [];
            const totalEng = ((_f = dash.engagements) !== null && _f !== void 0 ? _f : []).length;
            const lastTwoLow = totalEng > 0 && weeks.length >= 2 &&
                weeks.slice(-2).every((w) => { var _a; return Number((_a = w.pct) !== null && _a !== void 0 ? _a : 0) < 60; });
            let text = null;
            if (silentDays == null || silentDays >= 5) {
                text = `⚠️ ${name} : aucune activité visible depuis ` +
                    `${silentDays == null ? "l'ouverture du partage" : `${silentDays} jours`}. ` +
                    `Un mot HORS de l'app vaut peut-être mieux qu'une notification. ` +
                    `Détails dans ta console coach (🎓).`;
            }
            else if (lastTwoLow) {
                text = `⚠️ ${name} : engagements sous 60 % deux périodes de suite. ` +
                    `C'est le moment d'un constat — les chiffres sont dans ta console coach (🎓).`;
            }
            if (text == null)
                continue;
            await (0, execute_1.executePushAssistantMessage)(fiche.coachUid, {
                targetDate: new Date().toISOString().slice(0, 10),
                text,
                condition: { type: "always" },
                characterName: "Espace coach",
                expiresAfterDays: 3,
                sender: "coach",
            });
            await coachingRef(doc.id).set({ lastAlertAt: new Date().toISOString() }, { merge: true });
        }
        catch (e) {
            console.error(`coachAlertsCron: fiche ${doc.id}`, e);
        }
    }
});
// ── coachConsent : page web du coaché (GET, sans compte requis) ───────────────
const consentPage = (title, body) => `<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title}</title>
<style>body{font-family:-apple-system,sans-serif;background:#101418;color:#e8eef2;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0}
main{text-align:center;padding:32px;max-width:440px}h1{font-size:20px}p{color:#9fb0bb;line-height:1.5}
.btn{display:inline-block;margin:8px;padding:12px 22px;border-radius:12px;text-decoration:none;font-weight:700}
.ok{background:#1a9e6e;color:#fff}.no{background:#2a3440;color:#e8eef2}
ol{color:#9fb0bb;line-height:1.6;text-align:left;padding-left:22px}
.code{font-size:26px;font-weight:800;letter-spacing:3px;color:#e8eef2;margin:6px 0 14px}</style>
</head><body><main><h1>${title}</h1>${body}</main></body></html>`;
/** Après l'acceptation : ce qui reste à faire, sur le téléphone. Le lien
 *  ouvre l'app et y relie le compte, quel que soit l'email utilisé ; le code
 *  sert quand la page est ouverte sur un ordinateur. */
const nextSteps = (token, code) => `
  <ol>
    <li>Installe Productivitwo sur ton téléphone et connecte-toi, avec Apple ou avec ton email.</li>
    <li>Touche « Ouvrir l'app » ci-dessous.</li>
    <li>Choisis les domaines que tu partages.</li>
  </ol>
  <a class="btn ok" href="com.madabinghy.productivitwo://coach?token=${token}">Ouvrir l'app</a>
  ${code ? `<p>L'app ne s'ouvre pas ? Dans Paramètres, « Mon coach », tape ce code :</p>
  <p class="code">${(0, coach_link_1.formatInviteCode)(code)}</p>` : ""}`;
exports.coachConsent = (0, https_1.onRequest)({ cors: true, invoker: "public" }, async (req, res) => {
    var _a, _b, _c, _d, _e;
    const token = (0, coach_link_1.normalizeInviteToken)(req.query.token);
    const decision = String((_a = req.query.decision) !== null && _a !== void 0 ? _a : "");
    const fail = (msg) => res.status(400).send(consentPage("Lien invalide", `<p>${msg}</p>`));
    if (!token) {
        fail("Ce lien est incomplet — redemande-le à ton coach.");
        return;
    }
    try {
        const tokSnap = await db_1.db.doc(`coaching_consents/${token}`).get();
        const tok = tokSnap.data();
        if (!tokSnap.exists || Number((_b = tok === null || tok === void 0 ? void 0 : tok.expiresAt) !== null && _b !== void 0 ? _b : 0) < Date.now()) {
            fail("Ce lien a expiré — redemande-le à ton coach.");
            return;
        }
        const docSnap = await coachingRef(tok.coachingId).get();
        if (!docSnap.exists) {
            fail("Fiche introuvable.");
            return;
        }
        const d = docSnap.data();
        const coachName = (0, coach_link_1.escapeHtml)(await coachNameOf(d.coachUid));
        // Pas de décision → page de choix (jamais d'action sur simple ouverture :
        // les scanners d'emails ouvrent les liens).
        if (decision !== "accept" && decision !== "refuse") {
            res.status(200).send(consentPage("Accompagnement Productivitwo", `<p><b>${coachName}</b> souhaite t'accompagner dans Productivitwo.
           Accepter ouvre le lien, mais <b>ne partage rien</b> : c'est toi qui
           choisiras ensuite, dans l'app (Paramètres → Mon coach), quels
           domaines de vie il peut voir et à quel niveau de détail. Rien n'est
           modifié sans toi, et tu peux tout révoquer à n'importe quel moment.</p>
           <a class="btn ok" href="?token=${token}&decision=accept">J'accepte</a>
           <a class="btn no" href="?token=${token}&decision=refuse">Je refuse</a>`));
            return;
        }
        const granted = decision === "accept";
        // Un seul coach par coaché (V1.1) : refuse l'acceptation si un AUTRE
        // lien est déjà actif pour cet email.
        if (granted) {
            if (await hasOtherActiveCoach(tok.coachingId, String((_c = d.coacheeUid) !== null && _c !== void 0 ? _c : ""), [String((_d = d.email) !== null && _d !== void 0 ? _d : "")])) {
                res.status(200).send(consentPage("Un coach à la fois", `<p>Tu as déjà un accompagnement actif avec un autre coach.
             Révoque d'abord cet accès (depuis ton app : Paramètres → Mon
             coach) avant d'en accepter un nouveau.</p>`));
                return;
            }
        }
        // Rouvrir la page et accepter à nouveau ne remet pas à zéro un partage
        // déjà choisi dans l'app.
        const prevConsent = String((_e = d.consent) !== null && _e !== void 0 ? _e : "pending");
        if (!(granted && prevConsent === "granted")) {
            const empty = emptySharing();
            await coachingRef(tok.coachingId).set(Object.assign({ consent: granted ? "granted" : "revoked", consentAt: firestore_1.FieldValue.serverTimestamp() }, (granted ? { sharing: empty } : {})), { merge: true });
            await logConsentEvent(tok.coachingId, granted ? "granted" : prevConsent === "granted" ? "revoked" : "refused", granted ? empty : sharingOf(d));
        }
        // Lier l'uid si le compte existe déjà (sinon l'app le liera) ; un compte
        // déjà relié ne change pas.
        if (!d.coacheeUid) {
            try {
                const user = await admin.auth().getUserByEmail(d.email);
                await coachingRef(tok.coachingId)
                    .set({ coacheeUid: user.uid }, { merge: true });
            }
            catch ( /* pas encore de compte */_f) { /* pas encore de compte */ }
        }
        res.status(200).send(consentPage(granted ? "C'est noté ✓" : "Accès refusé", granted
            ? `<p>Le lien avec ${coachName} est actif, mais il ne voit encore
             <b>rien</b> : c'est toi qui choisis ce que tu partages, dans l'app.</p>
             ${nextSteps(token, (0, coach_link_1.normalizeInviteCode)(tok.code))}
             <p>Tu peux révoquer cet accès à tout moment, depuis l'app ou en
             rouvrant ce lien.</p>
             <a class="btn no" href="?token=${token}&decision=refuse">Révoquer l'accès</a>`
            : `<p>Aucun accès n'est ouvert. Tu peux changer d'avis avec ce même
             lien.</p>
             <a class="btn ok" href="?token=${token}&decision=accept">Finalement, j'accepte</a>`));
    }
    catch (e) {
        console.error("coachConsent error:", e);
        fail("Erreur serveur — réessaie dans un instant.");
    }
});
// ── coacheeApi : le CÔTÉ COACHÉ du lien (US-1) ────────────────────────────────
//
// POST + Authorization: Bearer <ID token Firebase du coaché>.
// Le coaché gère seul son partage depuis son app : voir le lien (getLink),
// choisir domaines + granularité (updateSharing), tout couper (revoke).
// La fiche racine reste server-only — jamais d'accès Firestore direct.
/** Fiche coaching du coaché appelant : reliée à son compte, ou à son email
 *  tant qu'aucun autre compte ne la porte (on mémorise alors l'uid). */
async function coacheeFiche(uid, email) {
    var _a, _b;
    const col = db_1.db.collection("coaching");
    const [mine, byEmail] = await Promise.all([
        col.where("coacheeUid", "==", uid).get(),
        email ? col.where("email", "==", email.toLowerCase()).get() : null,
    ]);
    const docs = new Map(mine.docs.map((d) => [d.id, d]));
    for (const d of (_a = byEmail === null || byEmail === void 0 ? void 0 : byEmail.docs) !== null && _a !== void 0 ? _a : []) {
        if (docs.has(d.id))
            continue;
        const other = String((_b = d.data().coacheeUid) !== null && _b !== void 0 ? _b : "");
        if (!other || await accountGone(other))
            docs.set(d.id, d);
    }
    const best = (0, coach_link_1.pickFiche)([...docs.values()].map((d) => {
        var _a, _b, _c, _d, _e;
        const v = d.data();
        return {
            id: d.id,
            coacheeUid: (_a = v.coacheeUid) !== null && _a !== void 0 ? _a : null,
            consent: String((_b = v.consent) !== null && _b !== void 0 ? _b : "pending"),
            at: Number((_e = (_d = (_c = v.createdAt) === null || _c === void 0 ? void 0 : _c.toMillis) === null || _d === void 0 ? void 0 : _d.call(_c)) !== null && _e !== void 0 ? _e : 0),
        };
    }));
    if (!best)
        return null;
    const doc = docs.get(best.id);
    if (best.coacheeUid !== uid) {
        await doc.ref.set({ coacheeUid: uid }, { merge: true });
    }
    return { id: doc.id, data: doc.data() };
}
/** Périme les liens et codes d'invitation déjà envoyés pour cette fiche. */
async function dropInvites(coachingId) {
    const toks = await db_1.db.collection("coaching_consents")
        .where("coachingId", "==", coachingId).get();
    await Promise.all(toks.docs.map((t) => t.ref.delete()));
}
/** Compte supprimé : coupe TOUS les liens coach de la personne (par uid et par
 *  email). La fiche reste au coach, sans plus aucun accès à des données. */
async function revokeAllCoacheeLinks(uid, email) {
    const coaching = db_1.db.collection("coaching");
    const found = await Promise.all([
        coaching.where("coacheeUid", "==", uid).get(),
        ...(email ? [coaching.where("email", "==", email).get()] : []),
    ]);
    const docs = new Map(found.flatMap((s) => s.docs).map((d) => [d.id, d]));
    for (const doc of docs.values()) {
        const data = doc.data();
        await doc.ref.set({
            coacheeUid: firestore_1.FieldValue.delete(),
            consent: "revoked",
            consentAt: firestore_1.FieldValue.serverTimestamp(),
        }, { merge: true });
        if (data.consent === "granted") {
            await logConsentEvent(doc.id, "revoked", sharingOf(data));
        }
        await dropInvites(doc.id);
    }
}
exports.coacheeApi = (0, https_1.onRequest)({ cors: true, invoker: "public" }, async (req, res) => {
    var _a, _b, _c, _d, _e, _f, _g, _h, _j;
    if (req.method === "OPTIONS") {
        res.status(204).send("");
        return;
    }
    if (req.method !== "POST") {
        res.status(405).json({ error: "Method Not Allowed" });
        return;
    }
    const authHeader = (_a = req.headers.authorization) !== null && _a !== void 0 ? _a : "";
    if (!authHeader.startsWith("Bearer ")) {
        res.status(401).json({ error: "Authorization requis" });
        return;
    }
    let uid;
    let email;
    let anonymous;
    try {
        const decoded = await admin.auth().verifyIdToken(authHeader.slice(7).trim());
        uid = decoded.uid;
        // Un email non vérifié ne prouve pas que la fiche est la sienne.
        email = decoded.email_verified === true ? (_b = decoded.email) !== null && _b !== void 0 ? _b : "" : "";
        // Un compte anonyme devenu nommé peut garder ce fournisseur : ce sont ses identités qui font foi.
        anonymous = ((_c = decoded.firebase) === null || _c === void 0 ? void 0 : _c.sign_in_provider) === "anonymous" &&
            Object.keys((_e = (_d = decoded.firebase) === null || _d === void 0 ? void 0 : _d.identities) !== null && _e !== void 0 ? _e : {}).length === 0;
    }
    catch (_k) {
        res.status(401).json({ error: "Token invalide ou expiré" });
        return;
    }
    const { action, token, code, accept, domainIds, granularity, state, games, sleep } = req.body;
    try {
        // Qui m'invite ? Lisible avant même d'être connecté : le lien ou le
        // code font foi, et la réponse ne dit que le nom du coach.
        if (action === "invitePreview" || action === "claim") {
            const invite = await inviteBy(token, code);
            const snap = invite ? await coachingRef(String(invite.data.coachingId)).get() : null;
            if (!invite || !(snap === null || snap === void 0 ? void 0 : snap.exists)) {
                res.status(200).json({ ok: false, reason: "invalid_invite" });
                return;
            }
            const d = snap.data();
            const coachName = await coachNameOf(String(d.coachUid));
            if (action === "invitePreview") {
                res.status(200).json({
                    ok: true, coachName,
                    consent: (_f = d.consent) !== null && _f !== void 0 ? _f : "pending",
                    mine: d.coacheeUid === uid,
                    signedIn: !anonymous,
                });
                return;
            }
            const ficheUid = String((_g = d.coacheeUid) !== null && _g !== void 0 ? _g : "") || null;
            const plan = (0, coach_link_1.planClaim)({
                accept: accept !== false,
                uid, anonymous, ficheUid,
                ficheAccountGone: !!ficheUid && ficheUid !== uid && await accountGone(ficheUid),
                consent: String((_h = d.consent) !== null && _h !== void 0 ? _h : "pending"),
                sharedDomainCount: sharingOf(d).domainIds.length,
                otherActive: await hasOtherActiveCoach(snap.id, uid, [email]),
            });
            if (!plan.ok) {
                res.status(200).json({ ok: false, reason: plan.reason, coachName });
                return;
            }
            const empty = emptySharing();
            await snap.ref.set(Object.assign(Object.assign(Object.assign(Object.assign({}, (plan.setUid ? { coacheeUid: uid } : {})), (plan.consentChanges ? { consent: plan.consent, consentAt: firestore_1.FieldValue.serverTimestamp() } : {})), (plan.resetSharing ? { sharing: empty } : {})), { updatedAt: firestore_1.FieldValue.serverTimestamp() }), { merge: true });
            if (plan.consentChanges) {
                await logConsentEvent(snap.id, plan.consent === "granted" ? "granted" : d.consent === "granted" ? "revoked" : "refused", plan.consent === "granted" ? empty : sharingOf(d));
            }
            res.status(200).json({ ok: true, coachName, consent: plan.consent });
            return;
        }
        const fiche = anonymous ? null : await coacheeFiche(uid, email);
        // Répondre depuis l'app à une invitation trouvée par l'email du compte.
        if (action === "answer") {
            if (!fiche || fiche.data.consent !== "pending") {
                res.status(400).json({ error: "Aucune invitation en attente" });
                return;
            }
            const yes = accept !== false;
            if (yes && await hasOtherActiveCoach(fiche.id, uid, [email])) {
                res.status(200).json({ ok: false, reason: "other_coach" });
                return;
            }
            const empty = emptySharing();
            await coachingRef(fiche.id).set({
                consent: yes ? "granted" : "revoked",
                consentAt: firestore_1.FieldValue.serverTimestamp(),
                sharing: empty,
            }, { merge: true });
            await logConsentEvent(fiche.id, yes ? "granted" : "refused", empty);
            res.status(200).json({ ok: true, consent: yes ? "granted" : "revoked" });
            return;
        }
        if (action === "getLink") {
            if (!fiche) {
                res.status(200).json({ linked: false });
                return;
            }
            const coachName = await coachNameOf(fiche.data.coachUid);
            res.status(200).json({
                linked: true,
                coachName,
                consent: (_j = fiche.data.consent) !== null && _j !== void 0 ? _j : "pending",
                sharing: sharingOf(fiche.data),
            });
            return;
        }
        if (action === "updateSharing") {
            if (!fiche || fiche.data.consent !== "granted") {
                res.status(400).json({ error: "Aucun lien coach actif" });
                return;
            }
            const gran = granularity === "detail" ? "detail" : "status";
            const wanted = Array.isArray(domainIds) ? domainIds.map(String) : [];
            // Uniquement des domaines existants (non supprimés) du coaché.
            const domSnap = await db_1.db.collection(`users/${uid}/domains`).get();
            const valid = new Set(domSnap.docs
                .map((d) => d.data())
                .filter((v) => v.deleted !== true)
                .map((v) => String(v.id)));
            const sharing = {
                domainIds: [...new Set(wanted.filter((id) => valid.has(id)))],
                granularity: gran,
                state: state === true,
                games: games === true,
                sleep: sleep === true,
            };
            await coachingRef(fiche.id).set({ sharing, updatedAt: firestore_1.FieldValue.serverTimestamp() }, { merge: true });
            await logConsentEvent(fiche.id, "sharing_updated", sharing);
            res.status(200).json({ ok: true, sharing });
            return;
        }
        if (action === "revoke") {
            if (!fiche) {
                res.status(400).json({ error: "Aucun lien coach" });
                return;
            }
            await coachingRef(fiche.id).set({
                consent: "revoked",
                consentAt: firestore_1.FieldValue.serverTimestamp(),
            }, { merge: true });
            await logConsentEvent(fiche.id, "revoked", sharingOf(fiche.data));
            // Les anciens liens d'invitation ne doivent pas pouvoir rouvrir l'accès.
            await dropInvites(fiche.id);
            res.status(200).json({ ok: true });
            return;
        }
        res.status(400).json({ error: `action inconnue : ${action}` });
    }
    catch (e) {
        console.error("coacheeApi error:", e);
        res.status(500).json({ error: "Erreur serveur coaching" });
    }
});
//# sourceMappingURL=coaching.js.map