import { onRequest } from "firebase-functions/v2/https";
import * as admin from "firebase-admin";
import { db } from "./db";
import { revokeAllCoacheeLinks } from "./coaching";
import { disconnectGcal } from "./gcal";

// Suppression du compte demandée depuis l'app (exigée par l'App Store et Google
// Play) : le compte Auth part EN DERNIER, pour qu'un échec en route laisse la
// personne connectée et capable de relancer.

export interface DeletionSteps {
  isActiveCoach(uid: string): Promise<boolean>;
  revokeCoaching(uid: string, email: string): Promise<void>;
  disconnectCalendar(uid: string): Promise<void>;
  deleteRootDocs(uid: string, email: string): Promise<void>;
  deleteUserData(uid: string): Promise<void>;
  deleteAuth(uid: string): Promise<void>;
}

export type DeletionResult = "deleted" | "active_coach";

export async function runAccountDeletion(
  uid: string, email: string, steps: DeletionSteps,
): Promise<DeletionResult> {
  if (await steps.isActiveCoach(uid)) return "active_coach";
  const mail = email.trim().toLowerCase();
  await steps.revokeCoaching(uid, mail);
  // Avant les programmes du jour : leur effacement réveille la synchro Google.
  await steps.disconnectCalendar(uid);
  await steps.deleteRootDocs(uid, mail);
  await steps.deleteUserData(uid);
  await steps.deleteAuth(uid);
  return "deleted";
}

const firebaseSteps: DeletionSteps = {
  isActiveCoach: async (uid) => {
    const snap = await db.doc(`coaches/${uid}`).get();
    return snap.exists && snap.data()?.active === true;
  },
  revokeCoaching: revokeAllCoacheeLinks,
  disconnectCalendar: disconnectGcal,
  deleteRootDocs: async (uid, email) => {
    await db.doc(`formation_access/${uid}`).delete();
    await db.doc(`formation_sessions/${uid}`).delete();
    if (email) await db.doc(`allowlist/${email}`).delete();
    const runs = await db.collection("orion_runs")
      .where(admin.firestore.FieldPath.documentId(), ">=", `${uid}_`)
      .where(admin.firestore.FieldPath.documentId(), "<", `${uid}\``)
      .get();
    await Promise.all(runs.docs.map((d) => d.ref.delete()));
  },
  deleteUserData: async (uid) => {
    await db.recursiveDelete(db.doc(`users/${uid}`));
  },
  deleteAuth: async (uid) => {
    await admin.auth().deleteUser(uid);
  },
};

export const deleteAccount = onRequest(
  { cors: true, invoker: "public", timeoutSeconds: 300 },
  async (req, res) => {
    if (req.method === "OPTIONS") { res.status(204).send(""); return; }
    if (req.method !== "POST") { res.status(405).json({ error: "Method Not Allowed" }); return; }
    const auth = req.headers.authorization ?? "";
    if (!auth.startsWith("Bearer ")) { res.status(401).json({ error: "Authorization requis" }); return; }

    let uid: string; let email: string;
    try {
      const decoded = await admin.auth().verifyIdToken(auth.slice(7).trim());
      uid = decoded.uid;
      email = decoded.email ?? "";
    } catch {
      res.status(401).json({ error: "Token invalide ou expiré" }); return;
    }

    try {
      const result = await runAccountDeletion(uid, email, firebaseSteps);
      if (result === "active_coach") {
        res.status(409).json({ error: "active_coach" }); return;
      }
      res.status(200).json({ ok: true });
    } catch (e) {
      console.error("deleteAccount error:", uid, e);
      res.status(500).json({ error: "Suppression incomplète" });
    }
  }
);
