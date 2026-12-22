"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.gcalOnScheduleWrite = exports.gcalOauthCallback = exports.gcalApi = void 0;
exports.isOurEvent = isOurEvent;
exports.isNativeEvent = isNativeEvent;
exports.isCopyOfBlock = isCopyOfBlock;
exports.importGcalDay = importGcalDay;
exports.syncDayToGcal = syncDayToGcal;
exports.disconnectGcal = disconnectGcal;
const schedule_dedupe_1 = require("./schedule_dedupe");
const gcal_events_1 = require("./gcal_events");
const https_1 = require("firebase-functions/v2/https");
const firestore_1 = require("firebase-functions/v2/firestore");
const firestore_2 = require("firebase-admin/firestore");
const crypto_1 = require("crypto");
const db_1 = require("./db");
const execute_1 = require("./execute");
const CALLBACK_URL = "https://gcaloauthcallback-dzos75b65q-uc.a.run.app";
// calendarlist.readonly : uniquement pour LISTER les calendriers (choix du
// calendrier cible) — les connexions antérieures sans ce scope reçoivent
// « rescope » et doivent se reconnecter pour choisir.
const SCOPES = "openid email https://www.googleapis.com/auth/calendar.events https://www.googleapis.com/auth/calendar.calendarlist.readonly";
const GCAL_SECRETS = ["GCAL_CLIENT_ID", "GCAL_CLIENT_SECRET"];
const tokensRef = (uid) => db_1.db.doc(`gcal_tokens/${uid}`);
const calBase = (calId) => `https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(calId)}`;
/** Calendrier cible de la sync — « primary » par défaut, modifiable via
 *  l'action setCalendar (agenda principal partagé pour raisons pro → l'app
 *  écrit sur un calendrier dédié). */
async function calendarIdFor(uid) {
    var _a;
    const snap = await tokensRef(uid).get();
    const v = (_a = snap.data()) === null || _a === void 0 ? void 0 : _a.calendarId;
    return typeof v === "string" && v.trim() !== "" ? v.trim() : "primary";
}
/** Fuseau VÉCU de l'utilisateur : fait `data/meta.tzOffsetMin` (minutes à
 *  ajouter à l'UTC, ex -240 en Guadeloupe) posé par l'app à l'ouverture.
 *  Null = fait absent → fallback Europe/Paris via userDayParts. */
async function userTzOffset(uid) {
    var _a;
    const snap = await db_1.db.doc(`users/${uid}/data/meta`).get();
    const v = (_a = snap.data()) === null || _a === void 0 ? void 0 : _a.tzOffsetMin;
    return typeof v === "number" && isFinite(v) ? v : null;
}
/** Offset RFC3339 (« -04:00 ») depuis des minutes. */
function offsetStr(offsetMin) {
    const sign = offsetMin < 0 ? "-" : "+";
    const abs = Math.abs(offsetMin);
    return `${sign}${String(Math.floor(abs / 60)).padStart(2, "0")}:${String(abs % 60).padStart(2, "0")}`;
}
/** Offset Europe/Paris (minutes) pour un jour donné — fallback quand le fait
 *  tzOffsetMin n'existe pas encore (gère l'heure d'été/hiver). */
function parisOffsetMin(ymd) {
    const utcNoon = new Date(`${ymd}T12:00:00Z`);
    // sv-SE → « YYYY-MM-DD HH:mm » ; l'écart avec midi UTC = l'offset.
    const wall = utcNoon.toLocaleString("sv-SE", { timeZone: "Europe/Paris" });
    const h = parseInt(wall.slice(11, 13), 10);
    const m = parseInt(wall.slice(14, 16), 10);
    return (h - 12) * 60 + m;
}
// ── Access token : lit le cache, sinon refresh. Null = pas connecté. ────────
async function accessTokenFor(uid) {
    var _a, _b, _c;
    const snap = await tokensRef(uid).get();
    if (!snap.exists)
        return null;
    const d = snap.data();
    if (!d.refreshToken)
        return null;
    if (d.accessToken && typeof d.accessTokenExp === "number" &&
        d.accessTokenExp > Date.now() + 60000) {
        return d.accessToken;
    }
    const res = await fetch("https://oauth2.googleapis.com/token", {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({
            client_id: (_a = process.env.GCAL_CLIENT_ID) !== null && _a !== void 0 ? _a : "",
            client_secret: (_b = process.env.GCAL_CLIENT_SECRET) !== null && _b !== void 0 ? _b : "",
            refresh_token: d.refreshToken,
            grant_type: "refresh_token",
        }).toString(),
    });
    const body = (await res.json());
    if (!res.ok || !body.access_token) {
        // Accès révoqué côté Google : on le note, le statut app le montrera.
        console.error("gcal refresh failed:", res.status, JSON.stringify(body));
        if (body.error === "invalid_grant") {
            await tokensRef(uid).set({ revoked: true }, { merge: true });
        }
        return null;
    }
    await tokensRef(uid).set({
        accessToken: body.access_token,
        accessTokenExp: Date.now() + (Number((_c = body.expires_in) !== null && _c !== void 0 ? _c : 3600) - 60) * 1000,
        revoked: firestore_2.FieldValue.delete(),
    }, { merge: true });
    return body.access_token;
}
// ── Sync d'un jour : diff programme ↔ agenda (idempotent) ────────────────────
const hmToMin = (hm) => parseInt(hm.slice(0, 2), 10) * 60 + parseInt(hm.slice(3, 5), 10);
/** date + minutes depuis minuit → {ymd, HH:mm} (gère le passage de minuit). */
function dateTimeOf(date, minutes) {
    const dayShift = Math.floor(minutes / 1440);
    const m = ((minutes % 1440) + 1440) % 1440;
    let ymd = date;
    if (dayShift !== 0) {
        const d = new Date(`${date}T12:00:00Z`);
        d.setUTCDate(d.getUTCDate() + dayShift);
        ymd = d.toISOString().slice(0, 10);
    }
    return {
        ymd,
        hm: `${String(Math.floor(m / 60)).padStart(2, "0")}:${String(m % 60).padStart(2, "0")}`,
    };
}
// ── Import agenda → programme (blocs MIROIRS) ────────────────────────────────
//
// Les événements de l'agenda qui ne viennent PAS de nous deviennent des blocs
// « miroirs » (gcalEventId) dans le programme : le coach les voit (trous,
// horizon, proposition AUTOUR). L'AGENDA est leur source de vérité — déplacé
// dans GCal → le bloc suit ; supprimé dans GCal → le bloc part ; swipé dans
// l'app → masqué SANS toucher au vrai rendez-vous (jamais recréé). La sync
// sortante les ignore : chaque objet ne se supprime que chez son propriétaire.
/** Event créé par Productivitwo (sync natif ou Claude via connecteur GCal). */
function isOurEvent(ev) {
    var _a, _b, _c, _d;
    if (((_b = (_a = ev.extendedProperties) === null || _a === void 0 ? void 0 : _a.private) === null || _b === void 0 ? void 0 : _b.pwo) === "1")
        return true;
    const desc = String((_c = ev.description) !== null && _c !== void 0 ? _c : "").toLowerCase();
    if (desc.includes("source: productivitwo") || desc.includes("source:productivitwo"))
        return true;
    const title = String((_d = ev.summary) !== null && _d !== void 0 ? _d : "").trim().toLowerCase();
    return title.endsWith(" - productivitwo") || title.endsWith(" – productivitwo");
}
/**
 * Poussé par la synchro de l'app elle-même (propriété privée pwo) POUR CE JOUR : jamais importé. Une copie faite à la
 * main dans Google Agenda (« Dupliquer ») garde la propriété avec le jour d'origine : posée un autre jour, c'est un
 * rendez-vous de l'utilisateur (retour user 2026-11-16, « Cléa Num » dupliqué du 13 vers le 17 et le 20).
 */
function isNativeEvent(ev, date) {
    var _a;
    const p = (_a = ev.extendedProperties) === null || _a === void 0 ? void 0 : _a.private;
    if ((p === null || p === void 0 ? void 0 : p.pwo) !== "1")
        return false;
    return date == null || p.pwoDate == null || String(p.pwoDate) === date;
}
/**
 * Événement marqué « source: productivitwo » sans propriété privée (créé par Claude via son connecteur) :
 * c'est la copie d'un bloc du programme SEULEMENT si un bloc ordinaire (même retiré ou sauté : sa copie ne doit
 * pas revenir en miroir) a le même créneau (même début et même titre ou même durée). Sinon c'est un vrai rendez-vous posé par Claude (bug user
 * 2026-11-16 : « Cléa Num » du 17 et du 20 nov. créés par Claude n'arrivaient jamais dans l'app).
 */
function isCopyOfBlock(slot, blocks) {
    return blocks.some((b) => b.gcalEventId == null && (0, schedule_dedupe_1.sameSlot)(b, slot));
}
/** Pose l'heure, la durée (et le titre) d'un bloc sur son événement Google. */
async function patchEvent(base, token, eventId, date, startTime, durationMin, tzOff, title) {
    const startMin = hmToMin(startTime);
    const start = dateTimeOf(date, startMin);
    const end = dateTimeOf(date, startMin + Math.round(durationMin));
    const patch = {
        start: { dateTime: `${start.ymd}T${start.hm}:00${offsetStr(tzOff)}` },
        end: { dateTime: `${end.ymd}T${end.hm}:00${offsetStr(tzOff)}` },
    };
    if (typeof title === "string" && title.trim() !== "")
        patch.summary = title.trim();
    const r = await fetch(`${base}/events/${encodeURIComponent(eventId)}`, {
        method: "PATCH",
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
        body: JSON.stringify(patch),
    });
    if (!r.ok)
        console.error("gcal patchEvent failed:", r.status, await r.text());
    return r.ok;
}
/** L'agenda a suivi : le bloc retouché dans l'app n'a plus à être repoussé. */
async function clearMirrorDirty(uid, date, eventId) {
    var _a, _b, _c;
    const ref = db_1.db.doc(`users/${uid}/daily_schedules/${date}`);
    const snap = await ref.get();
    const blocks = ((_b = (_a = snap.data()) === null || _a === void 0 ? void 0 : _a.blocks) !== null && _b !== void 0 ? _b : []).slice();
    let changed = false;
    for (const b of blocks) {
        if (String((_c = b.gcalEventId) !== null && _c !== void 0 ? _c : "") === eventId && b.gcalDirty === true) {
            delete b.gcalDirty;
            changed = true;
        }
    }
    if (changed)
        await ref.update({ blocks });
}
async function importGcalDay(uid, date) {
    var _a, _b, _c, _d, _e, _f, _g, _h, _j;
    const none = { imported: 0, updated: 0, removed: 0 };
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date))
        return Object.assign(Object.assign({ ok: false }, none), { reason: "bad_date" });
    const token = await accessTokenFor(uid);
    if (!token)
        return Object.assign(Object.assign({ ok: false }, none), { reason: "not_connected" });
    const base = calBase(await calendarIdFor(uid));
    const tzOff = (_a = (await userTzOffset(uid))) !== null && _a !== void 0 ? _a : parisOffsetMin(date);
    const off = offsetStr(tzOff);
    const listRes = await fetch(`${base}/events?` +
        new URLSearchParams({
            timeMin: `${date}T00:00:00${off}`,
            timeMax: `${date}T23:59:59${off}`,
            singleEvents: "true",
            orderBy: "startTime",
            maxResults: "100",
        }).toString(), { headers: { Authorization: `Bearer ${token}` } });
    if (!listRes.ok) {
        console.error("gcal import list failed:", listRes.status, await listRes.text());
        return Object.assign(Object.assign({ ok: false }, none), { reason: `list_http_${listRes.status}` });
    }
    const items = (_b = (await listRes.json()).items) !== null && _b !== void 0 ? _b : [];
    // Événements retenus : PAS les nôtres, avec une heure (pas de « journée
    // entière » en v1), non annulés, non refusés par l'utilisateur.
    // « Les nôtres » = propriété privée pwo (sync natif) OU les conventions que
    // Claude suit via son connecteur Google Calendar (description
    // « source: productivitwo », titre « … - Productivitwo ») : ce connecteur ne
    // peut pas poser de propriété privée, et sans ce filtre ces events revenaient
    // en blocs MIROIRS protégés — doublons + réorganisation figée (constaté).
    // Depuis le 2026-11-16, un événement marqué par Claude n'est ignoré que s'il
    // recopie un bloc du programme (`isCopyOfBlock`) ; sinon c'est un vrai rendez-vous.
    // Merge dans le doc du jour — écrit UNIQUEMENT si quelque chose change.
    const ref = db_1.db.doc(`users/${uid}/daily_schedules/${date}`);
    const snap = await ref.get();
    const blocks = ((_d = (_c = snap.data()) === null || _c === void 0 ? void 0 : _c.blocks) !== null && _d !== void 0 ? _d : []).slice();
    const events = new Map();
    for (const ev of items) {
        if (ev.status === "cancelled")
            continue;
        if (isNativeEvent(ev, date))
            continue;
        const startIso = (_e = ev.start) === null || _e === void 0 ? void 0 : _e.dateTime;
        const endIso = (_f = ev.end) === null || _f === void 0 ? void 0 : _f.dateTime;
        if (!startIso || !endIso)
            continue; // journée entière
        const self = ((_g = ev.attendees) !== null && _g !== void 0 ? _g : []).find((a) => a.self === true);
        if ((self === null || self === void 0 ? void 0 : self.responseStatus) === "declined")
            continue;
        const startMs = Date.parse(startIso);
        const endMs = Date.parse(endIso);
        if (!isFinite(startMs) || !isFinite(endMs))
            continue;
        const local = new Date(startMs + tzOff * 60000).toISOString();
        if (local.slice(0, 10) !== date)
            continue; // instance d'un autre jour vécu
        const slot = {
            title: String((_h = ev.summary) !== null && _h !== void 0 ? _h : "(Sans titre)").trim() || "(Sans titre)",
            startMin: parseInt(local.slice(11, 13), 10) * 60 + parseInt(local.slice(14, 16), 10),
            durationMin: Math.max(5, Math.round((endMs - startMs) / 60000)),
        };
        // Marqué « source: productivitwo » (Claude, ou copie d'un envoi de l'app) : ignoré seulement s'il recopie un bloc du programme.
        if (isOurEvent(ev)) {
            const hm = `${String(Math.floor(slot.startMin / 60)).padStart(2, "0")}:${String(slot.startMin % 60).padStart(2, "0")}`;
            if (isCopyOfBlock({ startTime: hm, durationMin: slot.durationMin, title: slot.title }, blocks))
                continue;
        }
        events.set(String(ev.id), slot);
    }
    let imported = 0, updated = 0, removed = 0;
    // Un miroir qui a perdu son lien (réécrit par l'app) le retrouve, et ses
    // doubles au même id partent : sinon il était recréé à chaque import.
    const relink = (0, schedule_dedupe_1.relinkMirrors)(blocks, events.keys());
    blocks.splice(0, blocks.length, ...relink.blocks);
    updated += relink.relinked;
    removed += relink.removed;
    for (let i = blocks.length - 1; i >= 0; i--) {
        const b = blocks[i];
        if (!b.gcalEventId)
            continue;
        const ev = events.get(String(b.gcalEventId));
        if (ev == null) {
            blocks.splice(i, 1); // l'événement a disparu de l'agenda → le miroir part
            removed++;
            continue;
        }
        events.delete(String(b.gcalEventId)); // déjà représenté
        if (b.status === "deleted")
            continue; // swipé : masqué, on respecte
        const hm = `${String(Math.floor(ev.startMin / 60)).padStart(2, "0")}:${String(ev.startMin % 60).padStart(2, "0")}`;
        const dir = (0, schedule_dedupe_1.mirrorDirection)(b, { title: ev.title, startTime: hm, durationMin: ev.durationMin });
        if (dir === "push") {
            // Retouché dans l'app : l'agenda suit. En cas d'échec, le bloc reste marqué et on réessaie à la prochaine synchro.
            const ok = await patchEvent(base, token, String(b.gcalEventId), date, String(b.startTime), Number(b.durationMin), tzOff, String((_j = b.title) !== null && _j !== void 0 ? _j : ""));
            if (ok) {
                delete b.gcalDirty;
                updated++;
            }
        }
        else if (dir === "clear") {
            delete b.gcalDirty;
            updated++;
        }
        else if (dir === "pull") {
            delete b.gcalDirty;
            b.startTime = hm;
            b.durationMin = ev.durationMin;
            b.title = ev.title;
            updated++;
        }
    }
    for (const [eventId, ev] of events) {
        blocks.push({
            id: `gcal-${eventId}`,
            startTime: `${String(Math.floor(ev.startMin / 60)).padStart(2, "0")}:${String(ev.startMin % 60).padStart(2, "0")}`,
            durationMin: ev.durationMin,
            title: ev.title,
            category: "personal",
            projectId: null,
            taskId: null,
            activityId: null,
            actionId: null,
            status: "pending",
            doneAt: null,
            subtitle: "Agenda Google",
            gcalEventId: eventId,
        });
        imported++;
    }
    // Copies ordinaires d'un miroir (recréées par un planificateur qui voyait le
    // rendez-vous dans l'agenda) : retirées, le miroir suffit.
    const dedup = (0, schedule_dedupe_1.dropPlainDuplicates)(blocks);
    const finalBlocks = dedup.blocks;
    removed += dedup.removed;
    if (imported + updated + removed > 0) {
        if (snap.exists) {
            await ref.update({ blocks: finalBlocks });
        }
        else {
            await ref.set({
                date,
                generatedBy: "gcal",
                generatedAt: firestore_2.FieldValue.serverTimestamp(),
                blocks: finalBlocks,
            });
        }
    }
    return { ok: true, imported, updated, removed };
}
async function syncDayToGcal(uid, date) {
    var _a, _b, _c, _d, _e, _f, _g, _h, _j, _k, _l, _m, _o, _p, _q, _r, _s;
    const none = { created: 0, updated: 0, deleted: 0 };
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date))
        return Object.assign(Object.assign({ ok: false }, none), { reason: "bad_date" });
    const token = await accessTokenFor(uid);
    if (!token)
        return Object.assign(Object.assign({ ok: false }, none), { reason: "not_connected" });
    const auth = { Authorization: `Bearer ${token}` };
    const base = calBase(await calendarIdFor(uid));
    // Les heures du programme sont des heures de MUR du téléphone : l'événement
    // porte l'offset du fuseau vécu (fait) — sinon fallback Europe/Paris.
    const tzOff = await userTzOffset(uid);
    // Blocs vivants du programme (doc absent = tout supprimer côté agenda).
    // Les MIROIRS (gcalEventId) sont ignorés : l'événement existe déjà dans
    // l'agenda et lui appartient — jamais re-poussé, jamais dupliqué.
    const snap = await db_1.db.doc(`users/${uid}/daily_schedules/${date}`).get();
    const blocks = ((_b = (_a = snap.data()) === null || _a === void 0 ? void 0 : _a.blocks) !== null && _b !== void 0 ? _b : []).filter((b) => {
        var _a, _b;
        return !b.gcalEventId &&
            (b.status === "pending" || b.status === "done") &&
            /^\d{2}:\d{2}$/.test(String((_a = b.startTime) !== null && _a !== void 0 ? _a : "")) &&
            String((_b = b.title) !== null && _b !== void 0 ? _b : "").trim() !== "" &&
            b.id;
    });
    // Événements Productivitwo existants pour CE jour (jamais les personnels).
    const listRes = await fetch(`${base}/events?privateExtendedProperty=${encodeURIComponent(`pwoDate=${date}`)}&maxResults=250&showDeleted=false`, { headers: auth });
    if (!listRes.ok) {
        console.error("gcal list failed:", listRes.status, await listRes.text());
        return Object.assign(Object.assign({ ok: false }, none), { reason: `list_http_${listRes.status}` });
    }
    const listBody = (await listRes.json());
    const byBlock = new Map();
    for (const ev of (_c = listBody.items) !== null && _c !== void 0 ? _c : []) {
        const bid = (_e = (_d = ev.extendedProperties) === null || _d === void 0 ? void 0 : _d.private) === null || _e === void 0 ? void 0 : _e.pwoBlockId;
        // Une copie faite à la main posée un autre jour garde pwoDate : ce n'est plus notre événement, on n'y touche pas.
        const startIso = String((_g = (_f = ev.start) === null || _f === void 0 ? void 0 : _f.dateTime) !== null && _g !== void 0 ? _g : "");
        if (tzOff != null && startIso) {
            const local = new Date(Date.parse(startIso) + tzOff * 60000).toISOString().slice(0, 10);
            if (local !== date)
                continue;
        }
        if (bid)
            byBlock.set(String(bid), [...((_h = byBlock.get(String(bid))) !== null && _h !== void 0 ? _h : []), ev]);
    }
    let created = 0, updated = 0, deleted = 0;
    const remove = async (ev) => {
        const r = await fetch(`${base}/events/${ev.id}`, { method: "DELETE", headers: auth });
        if (r.ok || r.status === 404 || r.status === 410)
            deleted++;
        else
            console.error("gcal delete failed:", r.status, await r.text());
    };
    // Un seul événement par bloc : les doubles nés de deux envois simultanés partent.
    const existing = new Map();
    for (const [bid, evs] of byBlock) {
        const { keep, extra } = (0, gcal_events_1.splitDuplicates)(evs, (0, gcal_events_1.eventIdFor)(date, bid));
        if (keep)
            existing.set(bid, keep);
        for (const ev of extra)
            await remove(ev);
    }
    const seen = new Set();
    for (const b of blocks) {
        const id = String(b.id);
        seen.add(id);
        const startMin = hmToMin(String(b.startTime));
        const dur = Math.max(5, Number((_j = b.durationMin) !== null && _j !== void 0 ? _j : 30));
        const start = dateTimeOf(date, startMin);
        const end = dateTimeOf(date, startMin + dur);
        const desired = {
            summary: String(b.title),
            description: [
                b.subtitle ? String(b.subtitle) : null,
                "source: productivitwo",
            ].filter(Boolean).join("\n"),
            start: tzOff != null
                ? { dateTime: `${start.ymd}T${start.hm}:00${offsetStr(tzOff)}` }
                : { dateTime: `${start.ymd}T${start.hm}:00`, timeZone: "Europe/Paris" },
            end: tzOff != null
                ? { dateTime: `${end.ymd}T${end.hm}:00${offsetStr(tzOff)}` }
                : { dateTime: `${end.ymd}T${end.hm}:00`, timeZone: "Europe/Paris" },
            extendedProperties: { private: { pwo: "1", pwoBlockId: id, pwoDate: date } },
        };
        const ev = existing.get(id);
        if (ev == null) {
            const insert = (body) => fetch(`${base}/events`, {
                method: "POST",
                headers: Object.assign(Object.assign({}, auth), { "Content-Type": "application/json" }),
                body: JSON.stringify(body),
            });
            const fixedId = (0, gcal_events_1.eventIdFor)(date, id);
            let r = await insert(Object.assign(Object.assign({}, desired), { id: fixedId }));
            if (r.status === 409) {
                // Déjà créé par un envoi simultané, ou retiré puis remis au programme : on pose l'état voulu dessus.
                r = await fetch(`${base}/events/${fixedId}`, {
                    method: "PATCH",
                    headers: Object.assign(Object.assign({}, auth), { "Content-Type": "application/json" }),
                    body: JSON.stringify(Object.assign(Object.assign({}, desired), { status: "confirmed" })),
                });
                // Google refuse de le rétablir : nouvel événement, retrouvé ensuite par son bloc.
                if (r.status === 403 || r.status === 404 || r.status === 410)
                    r = await insert(desired);
            }
            if (r.ok)
                created++;
            else
                console.error("gcal insert failed:", r.status, await r.text());
        }
        else {
            // Avec offset connu : comparaison d'INSTANTS (Google peut renvoyer la
            // même heure sous une autre représentation). Sinon, heure de mur.
            const sameStart = tzOff != null
                ? Date.parse(String((_l = (_k = ev.start) === null || _k === void 0 ? void 0 : _k.dateTime) !== null && _l !== void 0 ? _l : "")) ===
                    Date.parse(`${start.ymd}T${start.hm}:00${offsetStr(tzOff)}`)
                : String((_o = (_m = ev.start) === null || _m === void 0 ? void 0 : _m.dateTime) !== null && _o !== void 0 ? _o : "").startsWith(`${start.ymd}T${start.hm}`);
            const sameEnd = tzOff != null
                ? Date.parse(String((_q = (_p = ev.end) === null || _p === void 0 ? void 0 : _p.dateTime) !== null && _q !== void 0 ? _q : "")) ===
                    Date.parse(`${end.ymd}T${end.hm}:00${offsetStr(tzOff)}`)
                : String((_s = (_r = ev.end) === null || _r === void 0 ? void 0 : _r.dateTime) !== null && _s !== void 0 ? _s : "").startsWith(`${end.ymd}T${end.hm}`);
            if (ev.summary !== desired.summary || !sameStart || !sameEnd) {
                const r = await fetch(`${base}/events/${ev.id}`, {
                    method: "PATCH",
                    headers: Object.assign(Object.assign({}, auth), { "Content-Type": "application/json" }),
                    body: JSON.stringify(desired),
                });
                if (r.ok)
                    updated++;
                else
                    console.error("gcal patch failed:", r.status, await r.text());
            }
        }
    }
    // Blocs supprimés/sautés du programme → leurs événements partent aussi.
    for (const [bid, ev] of existing) {
        if (!seen.has(bid))
            await remove(ev);
    }
    return { ok: true, created, updated, deleted };
}
// ── API app : status / authUrl / setAutoSync / syncDay / disconnect ──────────
/** Révoque l'accès chez Google (au mieux) puis efface la connexion : c'est la
 *  suppression du doc qui fait foi. */
async function disconnectGcal(uid) {
    var _a;
    const snap = await tokensRef(uid).get();
    const refresh = (_a = snap.data()) === null || _a === void 0 ? void 0 : _a.refreshToken;
    if (refresh) {
        await fetch("https://oauth2.googleapis.com/revoke", {
            method: "POST",
            headers: { "Content-Type": "application/x-www-form-urlencoded" },
            body: new URLSearchParams({ token: refresh }).toString(),
        }).catch(() => null);
    }
    await tokensRef(uid).delete();
}
exports.gcalApi = (0, https_1.onRequest)({ cors: true, invoker: "public", secrets: GCAL_SECRETS }, async (req, res) => {
    var _a, _b, _c, _d, _e, _f, _g, _h;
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
        res.status(401).json({ error: "Missing Authorization header" });
        return;
    }
    const { uid, action, date, value, calendarId, calendarSummary, eventId, startTime, durationMin, title } = req.body;
    if (!uid || !action) {
        res.status(400).json({ error: "uid et action requis" });
        return;
    }
    const valid = await (0, execute_1.validateToken)(uid, authHeader.slice(7).trim());
    if (!valid) {
        res.status(401).json({ error: "Token invalide ou révoqué" });
        return;
    }
    try {
        if (action === "status") {
            const snap = await tokensRef(uid).get();
            const d = snap.data();
            res.status(200).json({
                connected: snap.exists && !!(d === null || d === void 0 ? void 0 : d.refreshToken),
                email: (_b = d === null || d === void 0 ? void 0 : d.email) !== null && _b !== void 0 ? _b : null,
                autoSync: (d === null || d === void 0 ? void 0 : d.autoSync) !== false,
                revoked: (d === null || d === void 0 ? void 0 : d.revoked) === true,
                calendarId: (_c = d === null || d === void 0 ? void 0 : d.calendarId) !== null && _c !== void 0 ? _c : "primary",
                calendarSummary: (_d = d === null || d === void 0 ? void 0 : d.calendarSummary) !== null && _d !== void 0 ? _d : null,
            });
            return;
        }
        // Calendriers ACCESSIBLES EN ÉCRITURE du compte — pour choisir la cible
        // de la sync (agenda principal partagé → calendrier dédié). Connexions
        // antérieures sans le scope calendarlist → « rescope » (reconnexion).
        if (action === "listCalendars") {
            const token = await accessTokenFor(uid);
            if (!token) {
                res.status(200).json({ ok: false, reason: "not_connected" });
                return;
            }
            const r = await fetch("https://www.googleapis.com/calendar/v3/users/me/calendarList?minAccessRole=writer&maxResults=100", { headers: { Authorization: `Bearer ${token}` } });
            if (r.status === 403) {
                res.status(200).json({ ok: false, reason: "rescope" });
                return;
            }
            if (!r.ok) {
                res.status(200).json({ ok: false, reason: `http_${r.status}` });
                return;
            }
            const body = (await r.json());
            res.status(200).json({
                ok: true,
                current: await calendarIdFor(uid),
                calendars: ((_e = body.items) !== null && _e !== void 0 ? _e : []).map((c) => {
                    var _a, _b;
                    return ({
                        id: c.id,
                        summary: (_b = (_a = c.summaryOverride) !== null && _a !== void 0 ? _a : c.summary) !== null && _b !== void 0 ? _b : c.id,
                        primary: c.primary === true,
                    });
                }),
            });
            return;
        }
        if (action === "setCalendar") {
            const newId = typeof calendarId === "string" && calendarId.trim() !== ""
                ? calendarId.trim()
                : "primary";
            const oldId = await calendarIdFor(uid);
            // Nettoyage best-effort de l'ANCIEN calendrier sur la fenêtre de sync
            // (aujourd'hui + demain) : sans lui, les événements Productivitwo
            // existeraient en double après la re-sync sur le nouveau.
            if (newId !== oldId) {
                const token = await accessTokenFor(uid);
                if (token) {
                    const auth = { Authorization: `Bearer ${token}` };
                    const today = (0, execute_1.userDayParts)(await userTzOffset(uid)).ymd;
                    const tmr = new Date(`${today}T12:00:00Z`);
                    tmr.setUTCDate(tmr.getUTCDate() + 1);
                    for (const d of [today, tmr.toISOString().slice(0, 10)]) {
                        try {
                            const lr = await fetch(`${calBase(oldId)}/events?privateExtendedProperty=${encodeURIComponent(`pwoDate=${d}`)}&maxResults=250&showDeleted=false`, { headers: auth });
                            if (!lr.ok)
                                continue;
                            const items = (_f = (await lr.json()).items) !== null && _f !== void 0 ? _f : [];
                            for (const ev of items) {
                                await fetch(`${calBase(oldId)}/events/${ev.id}`, {
                                    method: "DELETE",
                                    headers: auth,
                                }).catch(() => null);
                            }
                        }
                        catch ( /* best-effort */_j) { /* best-effort */ }
                    }
                }
            }
            await tokensRef(uid).set({ calendarId: newId, calendarSummary: calendarSummary !== null && calendarSummary !== void 0 ? calendarSummary : null }, { merge: true });
            res.status(200).json({ ok: true, calendarId: newId });
            return;
        }
        if (action === "authUrl") {
            const state = (0, crypto_1.randomUUID)();
            await db_1.db.doc(`gcal_oauth_states/${state}`).set({
                uid,
                createdAt: firestore_2.FieldValue.serverTimestamp(),
                expiresAt: Date.now() + 15 * 60000,
            });
            const url = "https://accounts.google.com/o/oauth2/v2/auth?" +
                new URLSearchParams({
                    client_id: (_g = process.env.GCAL_CLIENT_ID) !== null && _g !== void 0 ? _g : "",
                    redirect_uri: CALLBACK_URL,
                    response_type: "code",
                    scope: SCOPES,
                    access_type: "offline",
                    prompt: "consent",
                    state,
                }).toString();
            res.status(200).json({ url });
            return;
        }
        if (action === "setAutoSync") {
            await tokensRef(uid).set({ autoSync: value === true }, { merge: true });
            res.status(200).json({ ok: true, autoSync: value === true });
            return;
        }
        if (action === "syncDay") {
            // Bidirectionnel : import (agenda → miroirs) PUIS push (programme →
            // agenda) — l'import écrit le doc, le trigger re-poussera de toute
            // façon, mais on répond avec l'état complet tout de suite.
            const d = date && /^\d{4}-\d{2}-\d{2}$/.test(date)
                ? date
                : (0, execute_1.userDayParts)(await userTzOffset(uid)).ymd;
            const imp = await importGcalDay(uid, d);
            const push = await syncDayToGcal(uid, d);
            res.status(200).json(Object.assign(Object.assign({}, push), { imported: imp.imported, updatedFromCal: imp.updated, removedFromCal: imp.removed }));
            return;
        }
        // ── WYSIWYG bidirectionnel (test) : éditer/supprimer un ÉVÉNEMENT réel
        // de l'agenda depuis l'app — le miroir modifié dans la timeline pousse
        // sa nouvelle heure/durée/titre sur le vrai rendez-vous.
        if (action === "updateEvent") {
            if (!eventId || !date || !/^\d{4}-\d{2}-\d{2}$/.test(date) ||
                !startTime || !/^\d{2}:\d{2}$/.test(startTime) ||
                typeof durationMin !== "number" || durationMin < 1) {
                res.status(400).json({ ok: false, reason: "bad_args" });
                return;
            }
            const token = await accessTokenFor(uid);
            if (!token) {
                res.status(200).json({ ok: false, reason: "not_connected" });
                return;
            }
            const base = calBase(await calendarIdFor(uid));
            const tzOff = (_h = (await userTzOffset(uid))) !== null && _h !== void 0 ? _h : parisOffsetMin(date);
            const ok = await patchEvent(base, token, eventId, date, startTime, durationMin, tzOff, typeof title === "string" ? title : undefined);
            if (ok)
                await clearMirrorDirty(uid, date, eventId);
            res.status(200).json({ ok });
            return;
        }
        if (action === "deleteEvent") {
            if (!eventId) {
                res.status(400).json({ ok: false, reason: "bad_args" });
                return;
            }
            const token = await accessTokenFor(uid);
            if (!token) {
                res.status(200).json({ ok: false, reason: "not_connected" });
                return;
            }
            const base = calBase(await calendarIdFor(uid));
            const r = await fetch(`${base}/events/${encodeURIComponent(eventId)}`, {
                method: "DELETE",
                headers: { Authorization: `Bearer ${token}` },
            });
            const ok = r.ok || r.status === 404 || r.status === 410;
            if (!ok)
                console.error("gcal deleteEvent failed:", r.status, await r.text());
            res.status(200).json({ ok, status: r.status });
            return;
        }
        if (action === "disconnect") {
            await disconnectGcal(uid);
            res.status(200).json({ ok: true });
            return;
        }
        res.status(400).json({ error: `action inconnue : ${action}` });
    }
    catch (e) {
        console.error("gcalApi error:", e);
        res.status(500).json({ error: "Erreur Google Agenda" });
    }
});
// ── Callback OAuth (navigateur) ───────────────────────────────────────────────
const htmlPage = (title, body) => `<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title}</title>
<style>body{font-family:-apple-system,sans-serif;background:#101418;color:#e8eef2;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0}
main{text-align:center;padding:32px;max-width:420px}h1{font-size:20px}p{color:#9fb0bb;line-height:1.5}</style>
</head><body><main><h1>${title}</h1><p>${body}</p></main></body></html>`;
exports.gcalOauthCallback = (0, https_1.onRequest)({ cors: true, invoker: "public", secrets: GCAL_SECRETS }, async (req, res) => {
    var _a, _b, _c, _d, _e, _f, _g, _h, _j;
    const code = String((_a = req.query.code) !== null && _a !== void 0 ? _a : "");
    const state = String((_b = req.query.state) !== null && _b !== void 0 ? _b : "");
    const fail = (msg) => res.status(400).send(htmlPage("Connexion impossible", msg));
    if (!code || !state) {
        fail("Paramètres manquants — relance la connexion depuis l'app.");
        return;
    }
    try {
        const stateRef = db_1.db.doc(`gcal_oauth_states/${state}`);
        const stateSnap = await stateRef.get();
        const st = stateSnap.data();
        await stateRef.delete().catch(() => null);
        if (!stateSnap.exists || !(st === null || st === void 0 ? void 0 : st.uid) || Number((_c = st.expiresAt) !== null && _c !== void 0 ? _c : 0) < Date.now()) {
            fail("Lien expiré — relance la connexion depuis l'app.");
            return;
        }
        const uid = String(st.uid);
        const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
            method: "POST",
            headers: { "Content-Type": "application/x-www-form-urlencoded" },
            body: new URLSearchParams({
                code,
                client_id: (_d = process.env.GCAL_CLIENT_ID) !== null && _d !== void 0 ? _d : "",
                client_secret: (_e = process.env.GCAL_CLIENT_SECRET) !== null && _e !== void 0 ? _e : "",
                redirect_uri: CALLBACK_URL,
                grant_type: "authorization_code",
            }).toString(),
        });
        const body = (await tokenRes.json());
        if (!tokenRes.ok || !body.refresh_token) {
            console.error("gcal token exchange failed:", tokenRes.status, JSON.stringify(body));
            fail("Google n'a pas accordé l'accès. Réessaie depuis l'app.");
            return;
        }
        // Email depuis l'id_token (scope openid email) — zéro appel API en plus.
        let email = null;
        try {
            const payload = String((_f = body.id_token) !== null && _f !== void 0 ? _f : "").split(".")[1];
            if (payload) {
                email =
                    (_g = JSON.parse(Buffer.from(payload, "base64url").toString("utf8"))
                        .email) !== null && _g !== void 0 ? _g : null;
            }
        }
        catch (_) { /* l'email est un confort, pas un prérequis */ }
        await tokensRef(uid).set({
            refreshToken: body.refresh_token,
            accessToken: (_h = body.access_token) !== null && _h !== void 0 ? _h : null,
            accessTokenExp: Date.now() + (Number((_j = body.expires_in) !== null && _j !== void 0 ? _j : 3600) - 60) * 1000,
            email,
            autoSync: true,
            connectedAt: firestore_2.FieldValue.serverTimestamp(),
            revoked: firestore_2.FieldValue.delete(),
        }, { merge: true });
        // Première sync immédiate (best-effort), dans les deux sens : le
        // programme du jour apparaît dans l'agenda ET les rendez-vous du jour
        // apparaissent dans le programme.
        const ymd0 = (0, execute_1.userDayParts)(await userTzOffset(uid)).ymd;
        await importGcalDay(uid, ymd0).catch(() => null);
        await syncDayToGcal(uid, ymd0).catch(() => null);
        res.status(200).send(htmlPage("✅ Google Agenda connecté", `Ton programme du jour est synchronisé${email ? ` sur <b>${email}</b>` : ""}. Tu peux fermer cette page et revenir dans Productivitwo.`));
    }
    catch (e) {
        console.error("gcalOauthCallback error:", e);
        fail("Erreur inattendue — réessaie depuis l'app.");
    }
});
// ── Trigger : TOUTE écriture d'un programme synchronise l'agenda ─────────────
//
// Un seul chemin de sync pour tous les écrivains (app, schedule_day,
// add_event, défis ORION, check-in). Jours passés ignorés (l'agenda n'est pas
// un journal). La sync n'écrit jamais dans Firestore → aucune boucle.
exports.gcalOnScheduleWrite = (0, firestore_1.onDocumentWritten)({ document: "users/{uid}/daily_schedules/{date}", secrets: GCAL_SECRETS }, async (event) => {
    const uid = event.params.uid;
    const date = event.params.date;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date))
        return; // brouillons & docs annexes
    if (date < (0, execute_1.userDayParts)(await userTzOffset(uid)).ymd)
        return; // jour vécu
    const snap = await tokensRef(uid).get();
    const d = snap.data();
    if (!snap.exists || !(d === null || d === void 0 ? void 0 : d.refreshToken) || d.autoSync === false)
        return;
    const r = await syncDayToGcal(uid, date);
    if (!r.ok)
        console.error(`gcal auto-sync ${uid}/${date}:`, r.reason);
});
//# sourceMappingURL=gcal.js.map