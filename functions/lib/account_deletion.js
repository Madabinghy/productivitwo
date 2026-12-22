"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.deleteAccount = void 0;
exports.runAccountDeletion = runAccountDeletion;
const https_1 = require("firebase-functions/v2/https");
const admin = require("firebase-admin");
const db_1 = require("./db");
const coaching_1 = require("./coaching");
const gcal_1 = require("./gcal");
async function runAccountDeletion(uid, email, steps) {
    if (await steps.isActiveCoach(uid))
        return "active_coach";
    const mail = email.trim().toLowerCase();
    await steps.revokeCoaching(uid, mail);
    // Avant les programmes du jour : leur effacement réveille la synchro Google.
    await steps.disconnectCalendar(uid);
    await steps.deleteRootDocs(uid, mail);
    await steps.deleteUserData(uid);
    await steps.deleteAuth(uid);
    return "deleted";
}
const firebaseSteps = {
    isActiveCoach: async (uid) => {
        var _a;
        const snap = await db_1.db.doc(`coaches/${uid}`).get();
        return snap.exists && ((_a = snap.data()) === null || _a === void 0 ? void 0 : _a.active) === true;
    },
    revokeCoaching: coaching_1.revokeAllCoacheeLinks,
    disconnectCalendar: gcal_1.disconnectGcal,
    deleteRootDocs: async (uid, email) => {
        await db_1.db.doc(`formation_access/${uid}`).delete();
        await db_1.db.doc(`formation_sessions/${uid}`).delete();
        if (email)
            await db_1.db.doc(`allowlist/${email}`).delete();
        const runs = await db_1.db.collection("orion_runs")
            .where(admin.firestore.FieldPath.documentId(), ">=", `${uid}_`)
            .where(admin.firestore.FieldPath.documentId(), "<", `${uid}\``)
            .get();
        await Promise.all(runs.docs.map((d) => d.ref.delete()));
    },
    deleteUserData: async (uid) => {
        await db_1.db.recursiveDelete(db_1.db.doc(`users/${uid}`));
    },
    deleteAuth: async (uid) => {
        await admin.auth().deleteUser(uid);
    },
};
exports.deleteAccount = (0, https_1.onRequest)({ cors: true, invoker: "public", timeoutSeconds: 300 }, async (req, res) => {
    var _a, _b;
    if (req.method === "OPTIONS") {
        res.status(204).send("");
        return;
    }
    if (req.method !== "POST") {
        res.status(405).json({ error: "Method Not Allowed" });
        return;
    }
    const auth = (_a = req.headers.authorization) !== null && _a !== void 0 ? _a : "";
    if (!auth.startsWith("Bearer ")) {
        res.status(401).json({ error: "Authorization requis" });
        return;
    }
    let uid;
    let email;
    try {
        const decoded = await admin.auth().verifyIdToken(auth.slice(7).trim());
        uid = decoded.uid;
        email = (_b = decoded.email) !== null && _b !== void 0 ? _b : "";
    }
    catch (_c) {
        res.status(401).json({ error: "Token invalide ou expiré" });
        return;
    }
    try {
        const result = await runAccountDeletion(uid, email, firebaseSteps);
        if (result === "active_coach") {
            res.status(409).json({ error: "active_coach" });
            return;
        }
        res.status(200).json({ ok: true });
    }
    catch (e) {
        console.error("deleteAccount error:", uid, e);
        res.status(500).json({ error: "Suppression incomplète" });
    }
});
//# sourceMappingURL=account_deletion.js.map