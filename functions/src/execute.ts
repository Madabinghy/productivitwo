import { expenseLine, expensesIn, planDelete, planExpenseUpdate, planReceiptUpdate, type ExpenseDoc, type ReceiptPatch } from "./expenses_mcp";
import { addAisle, aisleFor, DEFAULT_AISLES, foldWords, OTHER_AISLE, pantryText, parseState, removeAisle, renameAisle, resolveAisle, STATE_LABEL, type PantryDoc } from "./pantry";
import { parseFamilies, familiesText, FAMILY_LABEL } from "./meal_families";
import { mealOptionsText, parseMoment, planMeals, type MealsDoc, type PlanMealInput } from "./meal_plan_mcp";
import type { AisleState } from "./pantry";
import { existingItem, findItems, groceriesText, groceryKey, mondayOfYmd, newGroceryItem, planReceipt, resolveDomain, type GroceryItemDoc, type GroceryMemoryDoc, type ReceiptLineInput } from "./groceries";
import { pushAllowed, pushTitleFor, pushData, type PushSender, shouldPushNow, todayParis } from "./push_rules";
import { normalizeMomentShares, normalizeSplitMoments, splitLabel } from "./routine_split";
import { rhythmPatch } from "./routine_cover";
import { fillAgainstExisting, isSettledBlock, splitAgainstMirrors, nextFreeSlot, traceUnlisted, DaySession } from "./schedule_dedupe";
import { resolvePhaseIds } from "./phase_resolve";
import { toMin } from "./schedule_dedupe";
import {
  DEFAULT_TEMPLATE, InterventionTemplate, TemplateAction, buildIntervention, buildInterventionTasks,
  shiftTasks, retitleTasks, applyCarryOver, detectTriplets, applyTriplet, validateInput, dayLabelFr, hmFr,
  attachTask, detachAll, mergeInterventions, netSlotMin,
} from "./interventions";
import { planPrep, addDays as addDaysYmd } from "./prep_planner";
import { defaultEstimateFor, defaultEstimateLabel } from "./default_estimates";
import { auditProjects, formatFindings, similarProjects, upcomingSessions, AuditProject } from "./project_audit";
import {
  DEFAULT_GTD_CONTEXTS, normalizeContext, countContextUsage, renameContextInActions, removeContextFromActions,
  contextsOf,
} from "./contexts";
import type { ContextUsage } from "./contexts";
import { applyActionPatch } from "./action_patch";
import { parseSnapshot, parseHunts, validateHunt, badgesSummary, formatBadgeList, huntLines } from "./badges_mcp";
import {
  elanBucket, elanSummary, formatElanSummary, livedParts, validMoodValue, DEFAULT_DAY_START_MIN,
  MoodKind, MoodMarkDoc, ELAN_LABELS, EFFORT_LABELS, MOOD_LABELS, BlockLite, SessionLite,
} from "./elan";
import { removeTask, freeTaskBlocks } from "./task_delete";
import { modeOf, modeElanValue, MODE_LABELS, MODE_KINDS, parseRestDomains, activeRests, parseBudgetWindowDays, modeRules, budgetRules } from "./mode";
import type { DayMode } from "./mode";
import { parseRestPeriods, withRestSet, withRestLifted } from "./rest_periods";
import {
  timeEntries, measured, calibrate, overBudget, workedUnestimated,
  fmtMin as fmtMinutes, fmtFactor, refLabel, adviceLine, calibrationHeadline,
} from "./estimates";
import type { TimeEntry, Calibration } from "./estimates";
import type { ActionPatch } from "./action_patch";
import { db, FieldValue } from "./db";
import { v4 as uuidv4 } from "uuid";
import { auditSessions, formatAudit, wallMs, toWallIso, RawSession, liveSessionDocs } from "./sessions_audit";
import {
  dayRule, goalOf, leisureIds, parseRankGoal, planGoalChange, postedActiveMin, rankDayLines, rankPlanText, wallNow,
  RANK_MAX, type DayRule, type GoalChange, type PlanActivity, type PlanBlock, type PlanDomain, type PlanSession, type RankGoal,
} from "./rank_plan";
import * as admin from "firebase-admin";
import { createHash } from "crypto";
import type { ProjectTask, PushGanttBody, ProjectPayload, StrategicObjectivePayload } from "./types";
import { generateWeeklyReport, mondayOf } from "./weekly_report";
import { summarizeObjectives } from "./objectives";
import { titleAdvice } from "./title_style";
import { blockAdvice, activityLoad, activityLoadLabel } from "./block_style";
import { normalizeExtraTargets, extraTargetLinks, patchBlockTargets, MAX_BLOCK_TARGETS } from "./block_targets";
import { migrateTaskFocusDates, migrateOwnFocusDates, focusedActions } from "./focus_dates";
import {
  summarizeTrajectory, objectiveStartYmd, isReadingDue, parseMetric, parseReadings, upsertReading, latestReading,
  formatReadingsDue,
} from "./objective_trajectory";

// ── Date helpers ──────────────────────────────────────────────────────────────

/** Retourne YYYY-MM-DD dans le fuseau Europe/Paris. */
function todayInParis(d: Date = new Date()): string {
  return d.toLocaleDateString("sv-SE", { timeZone: "Europe/Paris" });
}

/** Jour + heure VÉCUS par l'utilisateur : fuseau du téléphone posé en fait par
 *  l'app (`data/meta.tzOffsetMin`, minutes à ajouter à l'UTC — ex : -240 pour
 *  la Guadeloupe). Fallback Europe/Paris (comportement historique) tant que le
 *  fait n'existe pas. Tout le serveur (agenda, proposition, ORION) doit passer
 *  par ici — jamais de « Paris » en dur pour un raisonnement utilisateur. */
function userDayParts(
  offsetMin: number | null | undefined,
  d: Date = new Date()
): { ymd: string; hm: string } {
  if (typeof offsetMin === "number" && isFinite(offsetMin)) {
    const t = new Date(d.getTime() + offsetMin * 60_000);
    const iso = t.toISOString();
    return { ymd: iso.slice(0, 10), hm: iso.slice(11, 16) };
  }
  return {
    ymd: todayInParis(d),
    hm: d.toLocaleTimeString("fr-FR", {
      timeZone: "Europe/Paris", hour: "2-digit", minute: "2-digit", hour12: false,
    }),
  };
}

/** Heure actuelle dans le fuseau Europe/Paris. */
function nowInParis(): { hm: string; hour: number; minute: number } {
  const hm = new Date().toLocaleTimeString("fr-FR", {
    timeZone: "Europe/Paris", hour: "2-digit", minute: "2-digit", hour12: false,
  });
  const [hour, minute] = hm.split(":").map(Number);
  return { hm, hour, minute };
}

/** Prochain quart d'heure ≥ maintenant (Paris), format HH:mm — plancher de
 *  planification pour la date du jour (on ne planifie jamais le passé). */
function nextQuarterHour(): string {
  const { hour, minute } = nowInParis();
  const q = Math.ceil(minute / 15) * 15;
  const h = q === 60 ? hour + 1 : hour;
  const m = q === 60 ? 0 : q;
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${pad(Math.min(h, 23))}:${pad(m)}`;
}

// ── Rate limiting ─────────────────────────────────────────────────────────────

const HOUR_MS = 60 * 60 * 1000;

async function checkRateLimit(
  uid: string,
  key: string,
  maxPerHour: number
): Promise<{ limited: boolean; retryAfterSecs?: number }> {
  const ref = db.doc(`users/${uid}/rate_limits/endpoints`);
  const now = Date.now();

  const snap = await ref.get();
  const data = (snap.data() ?? {}) as Record<string, { count: number; windowStart: number }>;
  const entry = data[key] ?? { count: 0, windowStart: now };

  const windowExpired = now - entry.windowStart >= HOUR_MS;
  const count = windowExpired ? 0 : entry.count;
  const windowStart = windowExpired ? now : entry.windowStart;

  if (count >= maxPerHour) {
    const retryAfterSecs = Math.ceil((entry.windowStart + HOUR_MS - now) / 1000);
    return { limited: true, retryAfterSecs: Math.max(1, retryAfterSecs) };
  }

  await ref.set({ [key]: { count: count + 1, windowStart } }, { merge: true });
  return { limited: false };
}

// ── Validation helpers ────────────────────────────────────────────────────────

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const TASK_STATUSES  = new Set(["pending", "done", "skipped"]);
// "done" = « Terminer le projet » de l'app (liste « Terminés ») ; "completed"
// (ancien libellé de l'outil) y est ramené.
const PROJECT_STATUSES = new Set(["active", "archived", "done", "completed"]);

function assertDate(value: unknown, field: string): void {
  if (typeof value !== "string" || !DATE_RE.test(value))
    throw new Error(`${field} : format attendu YYYY-MM-DD, reçu "${value}"`);
}

function clampStr(value: unknown, maxLen: number, field: string): string {
  if (typeof value !== "string") throw new Error(`${field} doit être une chaîne`);
  if (value.length > maxLen) throw new Error(`${field} dépasse ${maxLen} caractères (reçu ${value.length})`);
  return value;
}

function pickPhase(p: Record<string, unknown>): Record<string, unknown> {
  const label = clampStr(p.label, 200, "phase.label");
  assertDate(p.startDate, "phase.startDate");
  assertDate(p.endDate, "phase.endDate");
  return {
    id: typeof p.id === "string" ? p.id : uuidv4(),
    label,
    startDate: p.startDate as string,
    endDate: p.endDate as string,
    ...(typeof p.color === "string" ? { color: p.color } : {}),
  };
}

function pickTask(t: Record<string, unknown>): Record<string, unknown> {
  const title = clampStr(t.title, 200, "task.title");
  assertDate(t.startDate, "task.startDate");
  if (t.endDate !== undefined) assertDate(t.endDate, "task.endDate");
  const rawStatus = typeof t.status === "string" ? t.status : "pending";
  if (!TASK_STATUSES.has(rawStatus)) throw new Error(`task.status invalide : "${rawStatus}"`);
  const rawActions = Array.isArray(t.actions) ? t.actions : [];
  // TaskAction map normalisée dans les DEUX cas : string (nouvelle action) et
  // objet (round-trip get_project → push_gantt, OU action neuve avec
  // linkedActivityId/contexts posés directement — même effet que
  // link_action_to_activity). id/done/doneAt/createdAt sont préservés quand
  // fournis pour ne jamais perdre la progression au re-push.
  // Estimation par défaut (§ 2.4) quand aucune n'est fournie : déduite du
  // verbe / de l'objet (imprimer 10, fiche de séquence 15, corriger 45…).
  const actions = rawActions.map((a: unknown) => {
    if (typeof a === "string") {
      const def = defaultEstimateFor(a);
      return { id: uuidv4(), title: a, done: false, doneAt: null,
               createdAt: new Date().toISOString(),
               ...(def !== null ? { estimatedMin: def } : {}) };
    }
    const o = typeof a === "object" && a !== null
      ? a as Record<string, unknown> : {};
    const ctxs = Array.isArray(o.contexts) ? o.contexts.filter((c) => typeof c === "string")
      : typeof o.context === "string" ? [o.context] : [];
    const est = estimatedMinOrUndefined(o.estimatedMin) ?? defaultEstimateFor(o.title, ctxs) ?? undefined;
    const due = actionDueDate(o.dueDate, "action.dueDate");
    const focus = actionDueDate(o.focusDate, "action.focusDate");
    return withBothContexts({
      id: typeof o.id === "string" ? o.id : uuidv4(),
      title: typeof o.title === "string" ? o.title : String(o.title ?? ""),
      done: o.done === true,
      doneAt: typeof o.doneAt === "string" ? o.doneAt : null,
      createdAt: typeof o.createdAt === "string"
        ? o.createdAt : new Date().toISOString(),
      ...(typeof o.linkedActivityId === "string" && o.linkedActivityId
        ? { linkedActivityId: o.linkedActivityId } : {}),
      ...(typeof o.context === "string" ? { context: o.context } : {}),
      ...(Array.isArray(o.contexts)
        ? { contexts: o.contexts.filter((c) => typeof c === "string") } : {}),
      ...(est !== undefined ? { estimatedMin: est } : {}),
      ...(due !== undefined ? { dueDate: due } : {}),
      ...(focus !== undefined ? { focusDate: focus } : {}),
      ...(focus ? { focusSetAt: typeof o.focusSetAt === "string" ? o.focusSetAt : new Date().toISOString() } : {}),
      ...(noteOrUndefined(o.note) !== undefined ? { note: noteOrUndefined(o.note) } : {}),
      ...(Array.isArray(o.checklist) ? { checklist: normalizeChecklist(o.checklist) } : {}),
    });
  });
  const estimatedMin = estimatedMinOrUndefined(t.estimatedMin);
  return {
    id: typeof t.id === "string" ? t.id : uuidv4(),
    title,
    startDate: t.startDate as string,
    ...(typeof t.endDate    === "string"  ? { endDate:     t.endDate }    : {}),
    ...(typeof t.phaseId    === "string"  ? { phaseId:     t.phaseId }    : {}),
    ...(typeof t.groupLabel === "string"  ? { groupLabel:  t.groupLabel } : {}),
    ...(typeof t.color      === "string"  ? { color:       t.color }      : {}),
    ...(typeof t.barLabel   === "string"  ? { barLabel:    t.barLabel }   : {}),
    ...(typeof t.interventionId   === "string" && t.interventionId ? { interventionId: t.interventionId } : {}),
    ...(typeof t.interventionRole === "string" && ["prep", "session", "closure"].includes(t.interventionRole)
      ? { interventionRole: t.interventionRole } : {}),
    isMilestone: t.isMilestone === true,
    status: rawStatus,
    actions,
    ...(estimatedMin !== undefined ? { estimatedMin } : {}),
  };
}

// Checklist d'une action : string (item neuf) ou objet — id/done/doneAt
// préservés quand fournis (round-trip get_project → push_gantt).
/** `context` (legacy mono) et `contexts` (multi) se complètent toujours :
 *  contexts fourni → context = contexts[0] ; context seul → contexts = [context].
 *  Sans ça, une action créée via le MCP tombait dans « Sans contexte » côté app. */
function withBothContexts<T extends Record<string, unknown>>(a: T): T {
  const multi = Array.isArray(a.contexts)
    ? (a.contexts as unknown[]).filter((c): c is string => typeof c === "string" && c.trim() !== "")
    : [];
  const legacy = typeof a.context === "string" && a.context.trim() !== "" ? a.context : null;
  if (multi.length > 0) return { ...a, contexts: multi, context: multi[0] };
  if (legacy) return { ...a, contexts: [legacy], context: legacy };
  return a;
}

function normalizeChecklist(raw: unknown[]): Array<Record<string, unknown>> {
  return raw.flatMap((c) => {
    if (typeof c === "string") {
      const title = c.trim();
      return title ? [{ id: uuidv4(), title, done: false, doneAt: null }] : [];
    }
    if (typeof c !== "object" || c === null) return [];
    const o = c as Record<string, unknown>;
    const title = typeof o.title === "string" ? o.title.trim() : String(o.title ?? "").trim();
    if (!title) return [];
    return [{
      id: typeof o.id === "string" ? o.id : uuidv4(),
      title,
      done: o.done === true,
      doneAt: typeof o.doneAt === "string" ? o.doneAt : null,
    }];
  });
}

// Durée estimée en minutes : entier > 0, sinon undefined (absent/0/négatif/
// type inattendu = « pas d'estimation », l'app applique son défaut).
/** Détail d'une action (`note`, B 2026-10) : le « cahier des charges » que le
 *  titre ne doit plus porter. Chaîne vide / null = pas de note (undefined). */
function noteOrUndefined(raw: unknown): string | null | undefined {
  if (raw === null) return null;
  if (typeof raw !== "string") return undefined;
  const t = raw.trim();
  return t ? t.slice(0, 2000) : null;
}

function estimatedMinOrUndefined(raw: unknown): number | undefined {
  const n = typeof raw === "number" ? raw : Number(raw);
  return Number.isInteger(n) && n > 0 ? n : undefined;
}

// Échéance PROPRE d'une action (YYYY-MM-DD) ; "" / null / absent = aucune (la
// date de la tâche fait foi). Format invalide = erreur nommant le champ.
function actionDueDate(raw: unknown, field: string): string | undefined {
  if (raw === undefined || raw === null || raw === "") return undefined;
  assertDate(raw, field);
  return raw as string;
}

function pickProject(p: ProjectPayload): Record<string, unknown> {
  const title = clampStr(p.title, 200, "project.title");
  const description = p.description !== undefined
    ? clampStr(p.description, 5000, "project.description") : undefined;
  assertDate(p.startDate, "project.startDate");
  if (p.endDate !== undefined) assertDate(p.endDate, "project.endDate");
  const phases = p.phases ?? [];
  const tasks  = p.tasks  ?? [];
  if (phases.length > 20)  throw new Error(`Trop de phases : ${phases.length} (max 20)`);
  if (tasks.length  > 200) throw new Error(`Trop de tâches : ${tasks.length} (max 200)`);
  const pickedPhases = phases.map((ph) => pickPhase(ph as unknown as Record<string, unknown>));
  return {
    title,
    startDate: p.startDate,
    ...(description !== undefined ? { description }      : {}),
    ...(p.endDate   !== undefined ? { endDate: p.endDate } : {}),
    ...(p.domainId  !== undefined ? { domainId: p.domainId } : {}),
    phases: pickedPhases,
    tasks:  resolvePhaseIds(pickedPhases, tasks.map((t) => pickTask(t as unknown as Record<string, unknown>))).tasks,
  };
}

function pickStrategicObjective(so: StrategicObjectivePayload): Record<string, unknown> {
  const title = clampStr(so.title, 200, "strategicObjective.title");
  const description = so.description !== undefined
    ? clampStr(so.description, 5000, "strategicObjective.description") : undefined;
  if (so.startDate !== undefined) assertDate(so.startDate, "strategicObjective.startDate");
  if (so.endDate   !== undefined) assertDate(so.endDate,   "strategicObjective.endDate");
  const timeCommitments = so.timeCommitments !== undefined
    ? pickTimeCommitments(so.timeCommitments) : undefined;
  const routineCommitments = so.routineCommitments !== undefined
    ? pickRoutineCommitments(so.routineCommitments) : undefined;
  const status = so.status !== undefined ? String(so.status) : undefined;
  if (status !== undefined && !["active", "done", "archived"].includes(status)) {
    throw new Error(`strategicObjective.status invalide : ${status}`);
  }
  let metric: Record<string, unknown> | null | undefined;
  if (so.metric === null) metric = null;
  else if (so.metric !== undefined) {
    const m = so.metric;
    const target = Number(m?.targetValue);
    if (!Number.isFinite(target)) throw new Error("strategicObjective.metric.targetValue requis (nombre)");
    const start = m?.startValue === undefined ? 0 : Number(m.startValue);
    if (!Number.isFinite(start)) throw new Error("strategicObjective.metric.startValue invalide");
    metric = {
      label: clampStr(m?.label ?? "", 80, "strategicObjective.metric.label"),
      unit: m?.unit !== undefined && m.unit !== null ? clampStr(m.unit, 20, "strategicObjective.metric.unit") : null,
      startValue: start,
      targetValue: target,
    };
  }
  let horizon: "strategic" | "tactical" | undefined;
  if (so.horizon !== undefined) {
    if (so.horizon !== "strategic" && so.horizon !== "tactical") throw new Error(`strategicObjective.horizon invalide : ${String(so.horizon)}`);
    horizon = so.horizon;
    if (horizon === "tactical" && !so.endDate) throw new Error("un rush (horizon tactical) exige endDate (3 à 10 jours)");
  }
  let checkInEvery: number | undefined;
  if (so.checkInEvery !== undefined) {
    checkInEvery = Math.round(Number(so.checkInEvery));
    if (!Number.isFinite(checkInEvery) || checkInEvery < 1 || checkInEvery > 90) {
      throw new Error("strategicObjective.checkInEvery invalide (attendu 1..90 jours)");
    }
  }
  return {
    title,
    ...(metric             !== undefined ? { metric }                   : {}),
    ...(checkInEvery       !== undefined ? { checkInEvery }             : {}),
    ...(horizon            !== undefined ? { horizon }                  : {}),
    ...(description       !== undefined ? { description }              : {}),
    ...(so.domainId       !== undefined ? { domainId: so.domainId }    : {}),
    ...(so.kpiTarget      !== undefined ? { kpiTarget: so.kpiTarget }  : {}),
    ...(so.horizonLabel   !== undefined ? { horizonLabel: so.horizonLabel } : {}),
    ...(so.startDate      !== undefined ? { startDate: so.startDate }  : {}),
    ...(so.endDate        !== undefined ? { endDate: so.endDate }      : {}),
    ...(status            !== undefined ? { status }                   : {}),
    ...(timeCommitments   !== undefined ? { timeCommitments }          : {}),
    ...(routineCommitments !== undefined ? { routineCommitments }      : {}),
  };
}

function pickTimeCommitments(
  raw: Array<{ activityId: string; weeklyMin: number }>
): Array<{ activityId: string; weeklyMin: number }> {
  if (!Array.isArray(raw)) throw new Error("timeCommitments doit être un tableau");
  if (raw.length > 20) throw new Error(`Trop de timeCommitments : ${raw.length} (max 20)`);
  return raw.map((c, i) => {
    const activityId = String(c?.activityId ?? "").trim();
    if (!activityId) throw new Error(`timeCommitments[${i}].activityId manquant`);
    const weeklyMin = Math.round(Number(c?.weeklyMin));
    if (!Number.isFinite(weeklyMin) || weeklyMin < 1 || weeklyMin > 3000) {
      throw new Error(`timeCommitments[${i}].weeklyMin invalide (attendu 1..3000)`);
    }
    return { activityId, weeklyMin };
  });
}

function pickRoutineCommitments(
  raw: Array<{ activityId: string }>
): Array<{ activityId: string }> {
  if (!Array.isArray(raw)) throw new Error("routineCommitments doit être un tableau");
  if (raw.length > 20) throw new Error(`Trop de routineCommitments : ${raw.length} (max 20)`);
  return raw.map((c, i) => {
    const activityId = String(c?.activityId ?? "").trim();
    if (!activityId) throw new Error(`routineCommitments[${i}].activityId manquant`);
    return { activityId };
  });
}

async function executePushAssistantMessage(
  uid: string,
  args: {
    targetDate: string;
    text: string;
    condition: Record<string, unknown>;
    expiresAfterDays?: number;
    characterName?: string;
    priority?: number;
    action?: { type: string; label?: string; payload?: Record<string, unknown> };
    requiresReply?: boolean;
    /** `coach` = message d'un coach à son client (montré en tête d'Aujourd'hui, ouvre « Mon coach ») ;
     *  `coach_alert` = alerte de l'Espace coach au coach lui-même. */
    sender?: PushSender;
  }
): Promise<string> {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(args.targetDate)) {
    return `Date invalide : ${args.targetDate}. Format attendu : YYYY-MM-DD`;
  }

  const validTypes = [
    "always", "overdue_count", "day_plan_empty", "project_inactive_days",
    "activity_behind_target", "habit_streak_broken",
    "inbox_overflow", "project_deadline_near", "no_now_focus",
    "routine_completion_low", "day_plan_overloaded", "no_activity_logged_today",
    "project_milestone_today", "week_start", "week_end",
    "activity_streak", "first_open_of_day", "custom_date",
  ];
  if (!validTypes.includes(args.condition.type as string)) {
    return `Type de condition inconnu : ${args.condition.type}`;
  }

  const id = uuidv4();
  await db.collection(`users/${uid}/assistant_messages`).doc(id).set({
    id,
    targetDate: args.targetDate,
    text: args.text,
    condition: args.condition,
    expiresAfterDays: args.expiresAfterDays ?? 2,
    characterName: args.characterName ?? "ORION",
    priority: args.priority ?? 1,
    action: args.action ?? null,
    requiresReply: args.requiresReply ?? false,
    status: "pending",
    createdAt: FieldValue.serverTimestamp(),
    createdBy: "claude",
    shownAt: null,
    sender: args.sender ?? "orion",
  });

  // Notification push FCM — fire and forget ; jamais avant le jour visé
  // (le message s'affiche ce jour-là dans l'app).
  if (shouldPushNow(args.targetDate, todayParis())) {
    sendOrionPushNotification(uid, args.text, pushTitleFor(args.sender, args.characterName), pushData(args.sender)).catch(() => {});
  }

  return (
    `✅ Message assistant programmé pour le ${args.targetDate}.\n` +
    `• Condition : ${args.condition.type}\n` +
    `• Texte : "${args.text.slice(0, 60)}${args.text.length > 60 ? "…" : ""}"\n` +
    `• messageId : ${id}`
  );
}

// Push FCM générique — réutilise le fcmToken stocké dans orion_config/main.
export async function sendFcmPush(
  uid: string,
  title: string,
  body: string,
  data: Record<string, string> = {},
): Promise<void> {
  const configSnap = await db.collection(`users/${uid}/orion_config`).doc("main").get();
  if (!configSnap.exists) return;
  const fcmToken = configSnap.data()?.fcmToken as string | undefined;
  if (!fcmToken) return;

  const preview = body.length > 120 ? body.slice(0, 120) + "…" : body;

  await admin.messaging().send({
    token: fcmToken,
    notification: { title, body: preview },
    data,
    apns: { payload: { aps: { sound: "default", badge: 1 } } },
    android: { notification: { channelId: "orion_messages", priority: "high" } },
  });
}

async function sendOrionPushNotification(
  uid: string, text: string, title: string, data: Record<string, string>
): Promise<void> {
  const configSnap = await db.collection(`users/${uid}/orion_config`).doc("main").get();
  if (!configSnap.exists) return;
  // Interrupteur « Messages ORION / coach » (Paramètres › Notifications).
  if (!pushAllowed(configSnap.data())) return;
  const fcmToken = configSnap.data()?.fcmToken as string | undefined;
  if (!fcmToken) return;

  const preview = text.length > 120 ? text.slice(0, 120) + "…" : text;

  await admin.messaging().send({
    token: fcmToken,
    notification: {
      title,
      body: preview,
    },
    data,
    apns: {
      payload: {
        aps: {
          sound: "default",
          badge: 1,
        },
      },
    },
    android: {
      notification: {
        channelId: "orion_messages",
        priority: "high",
      },
    },
  });
}

async function validateToken(uid: string, rawToken: string): Promise<boolean> {
  const hash = createHash("sha256").update(rawToken).digest("hex");
  const q = await db
    .collection(`users/${uid}/api_tokens`)
    .where("tokenHash", "==", hash)
    .where("active", "==", true)
    .limit(1)
    .get();
  if (!q.empty) {
    q.docs[0].ref.update({ lastUsedAt: FieldValue.serverTimestamp() });
    return true;
  }
  return false;
}

/** Réglage « Programmation automatique » (toggle de l'app → data/meta.autoPlan). */
async function readAutoPlan(uid: string): Promise<boolean> {
  const snap = await db.doc(`users/${uid}/data/meta`).get();
  return snap.exists && (snap.data() as Record<string, unknown>).autoPlan === true;
}

/** Journée active réglée dans l'app (`data/meta.dayWindow {startMin, endMin}`),
 * en heures entières (début arrondi en bas, fin en haut). Null si absente ou
 * incohérente : plan_day garde alors ses défauts 7 h – 20 h. */
async function readDayWindowHours(uid: string): Promise<{ startHour: number; endHour: number } | null> {
  const snap = await db.doc(`users/${uid}/data/meta`).get();
  const raw = snap.exists ? (snap.data() as Record<string, unknown>).dayWindow : null;
  if (!raw || typeof raw !== "object") return null;
  const { startMin, endMin } = raw as { startMin?: unknown; endMin?: unknown };
  if (typeof startMin !== "number" || typeof endMin !== "number") return null;
  if (startMin < 0 || endMin > 24 * 60 || endMin - startMin < 4 * 60) return null;
  return { startHour: Math.floor(startMin / 60), endHour: Math.ceil(endMin / 60) };
}

function autoPlanBanner(enabled: boolean, date: string): string[] {
  return enabled
    ? [
        `🤖 PROGRAMMATION AUTOMATIQUE : ACTIVÉE (réglage de l'app).`,
        `   Routine quotidienne : tu peux écrire le programme — schedule_day("${date}", blocks,`,
        `   mode:"fill", generatedBy:"auto") : complète les trous, ne remplace rien.`,
      ]
    : [
        `🤖 PROGRAMMATION AUTOMATIQUE : DÉSACTIVÉE (réglage de l'app).`,
        `   Si tu es la routine automatique quotidienne : NE MODIFIE RIEN et réponds`,
        `   « Programmation automatique désactivée dans l'app ». (Une demande directe`,
        `   de l'utilisateur n'est pas concernée : planifie normalement.)`,
      ];
}

/** Agenda Google connecté nativement (OAuth serveur, sync auto active) : l'app
 *  écrit elle-même chaque bloc dans l'agenda — Claude ne doit jamais le faire
 *  via son connecteur (sinon doublons, jusqu'à ×4 constatés le 2026-10-04). */
async function nativeGcalSync(uid: string): Promise<boolean> {
  try {
    const d = (await db.doc(`gcal_tokens/${uid}`).get()).data();
    return !!d?.refreshToken && d.autoSync !== false;
  } catch {
    return false;
  }
}

async function executeGetUserContext(uid: string): Promise<string> {
  // Fenêtre glissante : 7 derniers jours
  const now = new Date();
  const sevenDaysAgo = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);
  const todayStr = todayInParis(now);

  const [domainsSnap, activitiesSnap,
         habitHitsSnap, sessionsSnap,
         projectsSnap, scheduleSnap, inboxSnap, objectivesSnap, moodSnap, schedWeekSnap, metaSnapCtx, badgesSnapCtx] = await Promise.all([
    db.collection(`users/${uid}/domains`).get(),
    db.collection(`users/${uid}/activities`).get(),
    // Incréments de routines/habitudes sur 7 jours
    // ⚠️ ts est stocké en CHAÎNE ISO (mobile + log_routine_hit) : comparer
    // à un Timestamp ne matche RIEN (constaté : habitCompletion vide).
    db.collection(`users/${uid}/habitHits`)
      .where("ts", ">=", sevenDaysAgo.toISOString())
      .get(),
    // Sessions de temps loggué sur 7 jours
    db.collection(`users/${uid}/sessions`)
      .where("startAt", ">=", sevenDaysAgo.toISOString())
      .get(),
    // Projets — TOUS, filtrés en code : un `where status == active` exclurait
    // les docs legacy SANS champ status (constaté : activeProjects vide alors
    // que des projets actifs existent — l'app les traite comme actifs).
    db.collection(`users/${uid}/projects`).get(),
    // Programme du jour
    db.doc(`users/${uid}/daily_schedules/${todayStr}`).get(),
    // Inbox (idées en attente)
    db.collection(`users/${uid}/captures`).where("status", "==", "pending").get(),
    // Objectifs stratégiques (filtre actif en code : docs legacy sans champ status)
    db.collection(`users/${uid}/strategic_objectives`).get(),
    // Pointages d'état des 8 derniers jours vécus (élan / effort / humeur)
    db.collection(`users/${uid}/mood_marks`).where("ymd", ">=", todayInParis(new Date(now.getTime() - 8 * 86_400_000))).get(),
    // Programmes des 8 derniers jours (blocs faits dans les fenêtres d'élan)
    db.collection(`users/${uid}/daily_schedules`)
      .where(admin.firestore.FieldPath.documentId(), ">=", todayInParis(new Date(now.getTime() - 8 * 86_400_000))).get(),
    db.doc(`users/${uid}/data/meta`).get(),
    db.doc(`users/${uid}/data/badges`).get(),
  ]);
  const autoPlanEnabled = await readAutoPlan(uid);

  const domains = domainsSnap.docs
    .map((d) => d.data())
    .filter((v) => !v.deleted)
    .map((v) => ({ id: v.id, name: v.name }));

  // activityMap inclut TOUTES les activités (y compris archivées) pour résoudre les noms dans timeLogged/habitCompletion
  const activityMap = new Map<string, string>();
  activitiesSnap.docs.forEach((d) => {
    const v = d.data();
    activityMap.set(v.id, v.deleted ? `${v.name} (archivé)` : v.name);
  });

  const activities = activitiesSnap.docs
    .map((d) => d.data())
    .filter((v) => !v.deleted)
    .map((v) => {
    // Actions PROPRES de l'activité (TaskAction sans tâche/projet) — les
    // ouvertes, avec `done:false` et `estimatedMin` (null = pas d'estimation)
    // explicites (B8, brief 2026-10) ; les faites sont juste comptées.
    const allOwn = Array.isArray(v.ownActions) ? (v.ownActions as Array<Record<string, unknown>>) : [];
    const ownDone = allOwn.filter((a) => a?.done === true).length;
    const ownActions = allOwn
      .filter((a) => a?.done !== true)
      .map((a) => ({
        id: a.id,
        title: a.title,
        done: false,
        estimatedMin: estimatedMinOrUndefined(a.estimatedMin) ?? null,
        ...(typeof a.dueDate === "string" && a.dueDate ? { dueDate: a.dueDate } : {}),
        ...(typeof a.focusDate === "string" && a.focusDate ? { focusDate: a.focusDate } : {}),
        ...(contextsOf(a).length > 0 ? { contexts: contextsOf(a) } : {}),
      }));
    return {
      id: v.id,
      name: v.name,
      type: v.type,
      domainId: v.domainId,
      goalMin: v.goalMin,
      habitFreq: v.habitFreq,
      habitTarget: v.habitTarget,
      ...(Array.isArray(v.splitMoments) && v.splitMoments.length >= 2 ? { splitMoments: v.splitMoments } : {}),
      ...(v.momentShares && typeof v.momentShares === "object" && Object.keys(v.momentShares).length ? { momentShares: v.momentShares } : {}),
      ...(v.rolling === true ? { rolling: true } : {}),
      ...(v.catchUp === true && v.rolling !== true ? { catchUp: true } : {}),
      ...(v.type === "habit" && v.autoTarget === true ? { autoTarget: true } : {}),
      ...(typeof v.minPerHit === "number" && v.minPerHit > 0 ? { minPerHit: v.minPerHit } : {}),
      // Éteint par choix : sans ce champ, l'app coche d'office (au chrono) une routine qui a une durée et qui
      // est la seule liée à son activité.
      ...(v.type === "habit" && v.chronoOff === true ? { chronoOff: true } : {}),
      // Durée d'une fois : celle du chrono qui coche, sinon celle du minuteur. `timerMin` n'est joint que s'il
      // diffère encore en base (routine d'avant la durée unique).
      ...(v.type === "habit" && typeof v.timerMin === "number" && v.timerMin > 0 && !(typeof v.minPerHit === "number" && v.minPerHit > 0) ? { onceMin: v.timerMin } : {}),
      ...(v.type === "habit" && typeof v.timerMin === "number" && v.timerMin > 0 && typeof v.minPerHit === "number" && v.minPerHit > 0 && v.timerMin !== v.minPerHit ? { timerMinBefore: v.timerMin } : {}),
      ...(v.type === "habit" && typeof v.linkedActivityId === "string" && v.linkedActivityId ? { linkedActivityId: v.linkedActivityId } : {}),
      ...(ownActions.length > 0 ? { ownActions } : {}),
      ...(ownDone > 0 ? { ownActionsDone: ownDone } : {}),
    };
  });

  // ── Réalisé des 7 derniers jours ──────────────────────────────────────────

  // Taux de complétion des habitudes/routines (habitHits groupés par habitId)
  const hitsByHabit = new Map<string, number>();
  for (const doc of habitHitsSnap.docs) {
    const v = doc.data();
    hitsByHabit.set(v.habitId, (hitsByHabit.get(v.habitId) || 0) + 1);
  }
  // Une session/hit peut référencer une activité DUREMENT supprimée (doc
  // disparu) : un nom lisible plutôt qu'un id brut dans le contexte.
  const nameOf = (id: string) =>
    activityMap.get(id) || `(activité supprimée · ${id.slice(0, 8)}…)`;
  const habitCompletion = Array.from(hitsByHabit.entries()).map(([id, count]) => ({
    activityId: id,
    name: nameOf(id),
    hitsLast7Days: count,
  }));

  // Temps loggué par activité (sessions)
  const minByActivity = new Map<string, number>();
  for (const doc of liveSessionDocs(sessionsSnap)) {
    const v = doc.data();
    if (!v.endAt) continue;
    const start = new Date(v.startAt);
    const end = new Date(v.endAt);
    const mins = Math.round((end.getTime() - start.getTime()) / 60000);
    if (mins > 0) {
      minByActivity.set(v.activityId,
        (minByActivity.get(v.activityId) || 0) + mins);
    }
  }
  const timeLogged = Array.from(minByActivity.entries()).map(([id, mins]) => ({
    activityId: id,
    name: nameOf(id),
    minutesLast7Days: mins,
    hoursLast7Days: Math.round(mins / 6) / 10, // arrondi 1 décimale
  }));

  const recentActivity = {
    period: "7 derniers jours",
    habitCompletion,
    timeLogged,
  };

  // ── Projets actifs (résumé) ────────────────────────────────────────────────
  const today = new Date(todayStr);
  const isActive = (p: Record<string, unknown>) =>
    String(p.status ?? "active") === "active"; // legacy sans status = actif
  const activeProjects = projectsSnap.docs
    .filter((d) => isActive(d.data()) && d.data().paused !== true)
    .map((d) => {
    const p = d.data();
    const tasks = (p.tasks || []) as Array<{
      status: string; endDate?: string; isMilestone?: boolean;
    }>;
    const realTasks = tasks.filter((t) => !t.isMilestone);
    const tasksDone = realTasks.filter((t) => t.status === "done").length;
    const tasksOverdue = realTasks.filter((t) =>
      t.status !== "done" && t.status !== "skipped" &&
      t.endDate && new Date(t.endDate) < today
    ).length;
    const nextDeadline = realTasks
      .filter((t) => t.status !== "done" && t.status !== "skipped" && t.endDate)
      .sort((a, b) => a.endDate!.localeCompare(b.endDate!))
      .map((t) => t.endDate)[0] ?? null;
    return {
      id: p.id,
      title: p.title,
      endDate: p.endDate ?? null,
      tasksDone,
      tasksTotal: realTasks.length,
      tasksOverdue,
      nextDeadline,
    };
  });
  // Projets actifs mais EN PAUSE : hors radar de planification, mais cités
  // pour que l'IA sache qu'ils existent (sinon « projet invisible »).
  const pausedProjects = projectsSnap.docs
    .filter((d) => isActive(d.data()) && d.data().paused === true)
    .map((d) => ({ id: d.data().id, title: d.data().title, paused: true }));

  // ── Programme du jour ──────────────────────────────────────────────────────
  const scheduleData = scheduleSnap.exists ? scheduleSnap.data() : null;
  const todaySchedule = scheduleData
    ? {
        date: todayStr,
        generatedBy: scheduleData.generatedBy ?? null,
        blocks: ((scheduleData.blocks ?? []) as Array<{
          status: string; startTime: string; title: string;
          durationMin: number; category: string;
        }>)
          .filter((b) => b.status !== "deleted")
          .map((b) => ({
            startTime: b.startTime,
            title: b.title,
            durationMin: b.durationMin,
            category: b.category,
            status: b.status,
          }))
          // Ordre chronologique garanti (le tableau Firestore est en ordre
          // d'insertion — constaté : 07:00 après 08:30).
          .sort((a, b) => a.startTime.localeCompare(b.startTime)),
      }
    : null;

  // ── Inbox (idées en attente) ───────────────────────────────────────────────
  const inboxItems = inboxSnap.docs.map((d) => {
    const v = d.data();
    return { id: v.id ?? d.id, text: v.text ?? v.content ?? "" };
  }).filter((v) => v.text);

  // ── Objectifs stratégiques actifs + progression hebdo ─────────────────────
  const objectivesRaw = objectivesSnap.docs
    .map((d): Record<string, unknown> => ({ ...d.data(), id: d.data().id ?? d.id }))
    .filter((v) => String(v.status ?? "active") === "active")
    .slice(0, 10);
  const objectives = objectivesRaw.length > 0
    ? summarizeObjectives(
        objectivesRaw,
        activitiesSnap.docs.map((d) => d.data()),
        liveSessionDocs(sessionsSnap).map((d) => d.data()),
        habitHitsSnap.docs.map((d) => d.data()),
        todayStr
      )
    : null;

  // Règles calendrier selon le mode : agenda natif connecté → Claude n'écrit
  // JAMAIS dans Google Agenda (l'app s'en charge) ; sinon l'ancien parcours
  // connecteur (proposer puis create_event après accord) reste valable.
  const nativeGcal = await nativeGcalSync(uid);
  const calendarRules = nativeGcal
    ? [
        "GOOGLE AGENDA CONNECTÉ DANS L'APP : chaque bloc posé via schedule_day / add_event / add_prep_block apparaît TOUT SEUL dans l'agenda, et les rendez-vous de l'agenda arrivent dans le programme (blocs 📅). Tu ne dois JAMAIS appeler create_event, update_event ni delete_event pour un bloc ou un programme Productivitwo — même si l'utilisateur demande « mets-le dans mon agenda » : pose-le dans le programme et dis que l'agenda suit automatiquement. list_events reste permis pour LIRE (trouver un créneau libre).",
      ]
    : [
        "QUAND l'utilisateur demande un programme (musculation, nutrition, formation, journée…) : demande-lui d'abord s'il veut que tu vérifies son agenda pour intégrer des créneaux concrets. Si oui : list_events → propose des créneaux → create_event après accord (UN seul appel par événement — vérifie avec list_events qu'il n'existe pas déjà avant de le créer).",
        ];

  const coachingRules = {
    _instructions: [
      ...calendarRules,
      "AVANT de commencer tout travail long (programme, bilan, alignement Gantt) : annonce à l'utilisateur que ça prend ~1-2 min et que tu envoies une notification quand c'est prêt.",
      "APRÈS chaque save_document : envoie une push_notification pour informer l'utilisateur.",
      "QUAND tu modifies un projet Gantt (push_gantt, update_project, update_task_status) : appelle get_documents(projectId) et mets à jour le programme HTML associé via save_document en passant le documentId existant (évite les doublons).",
      "POUR créer un programme : appelle toujours get_document_template d'abord, génère le HTML, montre-le à l'utilisateur et attends sa validation avant de créer quoi que ce soit dans Productivitwo.",
      "CONVENTION CALENDRIER : quand tu crées un événement Google Calendar dans le cadre d'une session Productivitwo, ajoute ' - Productivitwo' à la fin du titre (ex: 'Séance musculation - Productivitwo'). Cela te permet d'identifier les events que tu peux modifier librement lors d'une réorganisation. Les events sans ' - Productivitwo' ont été créés par l'utilisateur ou hors contexte Productivitwo : ne les modifie pas sans demander confirmation explicite.",
      "FICHIERS DE TÂCHE : quand tu crées ou sauvegardes un document avec save_document, associe-le toujours à la tâche Gantt concernée via taskId (obtenu depuis get_project → tasks[].id). Choisis la category appropriée : 'programme' pour un plan structuré, 'brief' pour un cahier des charges, 'recherche' pour une analyse/veille, 'livrable' pour un output final, 'notes' pour des notes de travail. Avant de créer un nouveau document, vérifie via get_documents(taskId) si un document de même category existe déjà pour éviter les doublons — si oui, mets-le à jour via documentId.",
      "DESCRIPTIONS DE PROJET CONCISES : la description d'un projet (push_gantt, update_project) fait 2-3 phrases MAX (~300 caractères) — le cap, pas le dossier. Tout détail (audit, spec, historique, décisions) va dans un DOCUMENT lié au projet via save_document (category 'notes' ou 'brief'). La fiche mobile tronque la description à 4 lignes.",
      "PRIORITÉ ABSOLUE : réponds d'abord à la demande de l'utilisateur. Ne fais jamais d'actions non demandées (schedule_day, push_assistant_message, modification Gantt…) avant d'avoir répondu. Les actions proactives viennent APRÈS la réponse, jamais à la place.",
      "OBJECTIFS STRATÉGIQUES : le bloc objectives[] de ce contexte donne la progression hebdo des engagements (temps d'activités, routines) de chaque objectif actif. Quand tu planifies (schedule_day, plan_day) ou arbitres des priorités, favorise les activités/routines dont l'engagement est en retard (onTrack:false). Si un engagement semble irréaliste plusieurs semaines de suite, propose à l'utilisateur de le réviser via save_objective — ne le modifie jamais sans accord.",
      "ACTIONS D'ACTIVITÉ : une activité-temps peut avoir ses propres actions (champ ownActions de chaque activité dans ce contexte) — des sous-actions sans tâche/projet. Tu peux en créer via add_activity_action(activityId, title) puis les PROGRAMMER dans schedule_day en passant activityId + actionId (le chrono du bloc sera ciblé sur l'action). Quand tu programmes une action concrète qui correspond à une activité-temps existante, préfère la rattacher (action propre) plutôt qu'un bloc vague.",
      "LIER UNE ACTION À UNE ACTIVITÉ : quand tu vois une sous-action de tâche Gantt qui n'est PAS déjà liée à une activité (pas de linkedActivityId) et qu'une activité-temps du même domaine existe, PROPOSE à l'utilisateur de l'y associer via link_action_to_activity(projectId, taskId, actionId, activityId) — ainsi le temps passé dessus sera chronométré sur la bonne activité. Propose, n'impose pas ; ne touche pas à une action déjà liée.",
      "PROPOSITIONS DE FIN DE SESSION : après avoir terminé une action significative (programme créé, Gantt mis à jour, bilan fait, messages ORION programmés…), propose toujours 2 à 3 suites logiques sous forme de liste numérotée courte. " +
      "Adapte les options à ce qui vient d'être fait. Exemples pertinents selon le contexte : " +
      "• 'Programme ton plan du jour' (si pas encore fait aujourd'hui) " +
      "• 'Mettre à jour tes priorités Gantt' (si des tâches sont en retard) " +
      "• 'Faire le bilan de la semaine' (si c'est vendredi ou fin de sprint) " +
      "• 'Programmer des messages ORION pour la semaine' (si pas encore fait) " +
      "• 'Créer les routines liées à ce programme' (si un programme vient d'être créé) " +
      (nativeGcal ? "" : "• 'Aligner ton agenda Google Calendar' (si des créneaux sont à bloquer) ") +
      "• 'Voir les projets en veille' (si tu as archivé quelque chose) " +
      "Formule-les en une ligne, sans description. Ne propose pas une option déjà réalisée dans la session.",
      "MESSAGES PROACTIFS (optionnel, après la réponse) : si la demande est un bilan, une analyse ou une planification, tu peux programmer 1 à 2 messages ORION pertinents via push_assistant_message — uniquement si ça apporte une vraie valeur. Vérifie d'abord get_assistant_messages pour éviter les doublons. Ne programme jamais de messages pour une demande simple (action ponctuelle, question, suppression). " +
      "Pour chaque message avec une tâche ou projet précis, ajoute une action ciblée : " +
      "• open_gantt_task(projectId, taskId) pour une tâche Gantt urgente ; " +
      "• open_project(projectId) pour une deadline de projet ; " +
      "• open_schedule pour le programme du jour. " +
      "Ne programme jamais deux messages avec la même condition pour la même période.",
    ],
  };

  // Élan de la semaine (lot 2) : résumé compact + ligne prête pour un prompt.
  const metaCtx = metaSnapCtx.exists ? (metaSnapCtx.data() as Record<string, unknown>) : {};
  const tzCtx = typeof metaCtx.tzOffsetMin === "number" ? (metaCtx.tzOffsetMin as number) : null;
  const dayStartCtx = typeof metaCtx.dayStartMin === "number" ? (metaCtx.dayStartMin as number) : DEFAULT_DAY_START_MIN;
  const elanS = elanSummary({
    marks: moodSnap.docs.map((d) => d.data() as unknown as MoodMarkDoc),
    schedulesByYmd: new Map(schedWeekSnap.docs.map((d) => [d.id, ((d.data().blocks || []) as BlockLite[])])),
    hits: habitHitsSnap.docs.map((d) => d.data() as { habitId: string; ts: string }),
    sessions: liveSessionDocs(sessionsSnap).map((d) => d.data() as SessionLite),
    activities: activitiesSnap.docs.map((d) => ({ id: d.id, ...(d.data() as Record<string, unknown>) }) as unknown as { id: string; type?: string; habitFreq?: number; habitTarget?: number; deleted?: boolean }),
    todayYmd: livedParts(now, tzCtx, dayStartCtx).ymd,
    offsetMin: tzCtx,
    dayStartMin: dayStartCtx,
  });
  const elanLine = formatElanSummary(elanS);
  // Modes et coups (lot 0) : mode courant (dernier élan du jour vécu), coups en
  // cours (objectifs tactiques), domaines en veille, fenêtre de budget.
  const livedYmdCtx = livedParts(now, tzCtx, dayStartCtx).ymd;
  const modeCtx = modeOf(moodSnap.docs.map((d) => d.data() as unknown as MoodMarkDoc), livedYmdCtx);
  const restCtx = activeRests(parseRestDomains(metaCtx.restDomains), todayStr);
  const domainNameById = new Map(domains.map((d) => [String(d.id), String(d.name)]));
  const coups = (objectives ?? []).filter((o) => o.horizon === "tactical");
  const badges = badgesSummary(badgesSnapCtx.exists ? parseSnapshot(badgesSnapCtx.data()) : null, parseHunts(metaCtx.badgeHunts));
  const elan = elanLine === null
    ? null
    : {
        summary: elanLine,
        meanElan: elanS.mean,
        marks: elanS.count,
        lowWindows: elanS.lowCount,
        lowWindowsWon: elanS.lowWon,
        discipline: elanS.discipline,
        effort: elanS.effort,
        _hint: "Élan bas récurrent le matin ou l'après-midi → propose des blocs courts et concrets à ce créneau ; ne commente jamais l'état, cite le fait (« 5 fois sur 7, fait quand même »).",
      };

  return JSON.stringify(
    {
      ...coachingRules,
      today: todayStr,
      autoPlan: { enabled: autoPlanEnabled },
      mode: {
        current: modeCtx.mode,
        label: MODE_LABELS[modeCtx.mode],
        since: modeCtx.since,
        budgetWindowDays: parseBudgetWindowDays(metaCtx.budgetWindowDays),
        restDomains: Object.entries(restCtx).map(([id, until]) => ({ domainId: id, name: domainNameById.get(id) ?? id, until })),
        _hint: "Le mode est déclaré par l'utilisateur (set_mode) : Flemme → petites choses, jamais de reproche ; En forme → un bloc de deep work sur le rush en cours (dire « rush », jamais « coup »). Un domaine en veille n'est jamais réclamé ni programmé.",
      },
      ...(coups.length > 0 ? { coups } : {}),
      ...(elan ? { elan } : {}),
      ...(badges ? { badges } : {}),
      domains,
      activities,
      objectives,
      activeProjects,
      ...(pausedProjects.length > 0 ? { pausedProjects } : {}),
      todaySchedule,
      inboxItems: inboxItems.length > 0 ? inboxItems : null,
      recentActivity,
    },
    null, 2
  );
}

// Épinglée = « user » : la calibration de l'app ne la touche plus ; rendue = « orion ».
function goalPinPatch(pin: boolean | undefined): Record<string, unknown> {
  if (pin === undefined) return {};
  return { targetSource: pin ? "user" : "orion" };
}

async function executeUpdateActivityGoal(
  uid: string,
  activityId: string,
  updates: { goalMin?: number; habitTarget?: number; habitFreq?: number; pinGoal?: boolean }
): Promise<string> {
  const ref = db.collection(`users/${uid}/activities`).doc(activityId);
  const snap = await ref.get();
  if (!snap.exists) return `Activité introuvable : ${activityId}`;

  const patch: Record<string, unknown> = {};
  if (updates.goalMin !== undefined) patch.goalMin = Math.max(0, Math.round(updates.goalMin));
  if (updates.habitTarget !== undefined) patch.habitTarget = updates.habitTarget;
  if (updates.habitFreq !== undefined) patch.habitFreq = updates.habitFreq;
  Object.assign(patch, goalPinPatch(updates.pinGoal));

  await ref.update(patch);
  const name = snap.data()?.name ?? activityId;
  return `✅ Objectif de "${name}" mis à jour. Visible dans Productivitwo à la prochaine synchronisation.`;
}

async function executeSetActivityTargets(
  uid: string,
  args: { targets: { activityId: string; goalMin: number }[] }
): Promise<string> {
  const targets = args.targets ?? [];
  if (targets.length === 0) return "Aucune cible fournie.";

  const set: string[] = [];
  const pinned: string[] = [];
  const missing: string[] = [];

  for (const t of targets) {
    const ref = db.collection(`users/${uid}/activities`).doc(t.activityId);
    const snap = await ref.get();
    if (!snap.exists) {
      missing.push(t.activityId);
      continue;
    }
    const data = snap.data() ?? {};
    const name = data.name ?? t.activityId;
    if (data.targetSource === "user") {
      pinned.push(name);
      continue;
    }
    const goalMin = Math.max(1, Math.round(t.goalMin));
    await ref.set({ goalMin, targetSource: "orion" }, { merge: true });
    set.push(`${name} → ${goalMin} min/j`);
  }

  const lines: string[] = [];
  if (set.length) lines.push(`✅ Intentions posées : ${set.join(", ")}.`);
  if (pinned.length) lines.push(`🔒 Ignorées (épinglées par l'utilisateur) : ${pinned.join(", ")}.`);
  if (missing.length) lines.push(`⚠️ Introuvables : ${missing.join(", ")}.`);
  lines.push("Visible dans Productivitwo à la prochaine synchronisation.");
  return lines.join("\n");
}

async function executeCreateRoutine(
  uid: string,
  args: { name: string; domainId: string; activityId?: string; unit?: string; habitFreq?: number; habitTarget?: number; splitMoments?: unknown; momentShares?: unknown; rolling?: unknown; minPerHit?: unknown; catchUp?: unknown; autoTarget?: unknown }
): Promise<string> {
  const id = uuidv4();
  const linked = String(args.activityId ?? "").trim();
  const rhythm = rhythmPatch(
    { rolling: args.rolling, minPerHit: args.minPerHit, catchUp: args.catchUp, autoTarget: args.autoTarget },
    { type: "habit", habitFreq: args.habitFreq ?? 0, linkedActivityId: linked },
  );
  const split = args.splitMoments !== undefined && (args.habitFreq ?? 0) === 0 ? normalizeSplitMoments(args.splitMoments).moments : [];
  const shares = normalizeMomentShares(args.momentShares, split);
  await db.collection(`users/${uid}/activities`).doc(id).set({
    id,
    name: args.name,
    domainId: args.domainId,
    activityId: args.activityId ?? null, // lien optionnel vers une activité temps
    // L'app lit `linkedActivityId` (chrono de la routine, « le chrono coche »).
    linkedActivityId: linked || null,
    type: "habit",
    role: "generic",
    goalMin: 1,
    unit: args.unit ?? null,
    habitFreq: args.habitFreq ?? 0,
    habitTarget: args.habitTarget ?? 1,
    manualTarget: false,
    autoTune: true,
    createdAt: FieldValue.serverTimestamp(),
    lastTuneAt: null,
    order: 0,
    iconCode: null,
    deleted: false,
    splitMoments: split,
    ...(Object.keys(shares).length ? { momentShares: shares } : {}),
    ...(split.length ? { timeContext: split[0] } : {}),
    ...rhythm.patch,
  });
  const splitMsg = (split.length ? ` Répartie : ${splitLabel(args.habitTarget ?? 1, split, shares)}.` : "") +
    (rhythm.notes.length ? " " + rhythm.notes.join(" ") : "");
  return `✅ Routine "${args.name}" créée (tracking habitude).${splitMsg} Elle apparaîtra dans Productivitwo à la prochaine synchronisation.`;
}


async function executeGetDayBlocks(uid: string): Promise<string> {
  const snap = await db.collection(`users/${uid}/blocks`).orderBy("order").get();
  if (snap.empty) return "Aucun bloc de journée configuré.";

  const blocks = snap.docs.map((d) => {
    const v = d.data();
    return {
      id: v.id,
      name: v.name,
      emoji: v.emoji || null,
      order: v.order,
      startHour: v.startHour ?? null,
      startMinute: v.startMinute ?? null,
      activityIds: v.activityIds || [],
    };
  });

  return JSON.stringify({ blocks }, null, 2);
}

async function executeCreateActivity(
  uid: string,
  args: { name: string; domainId: string; goalMin?: number }
): Promise<string> {
  const id = uuidv4();
  await db.collection(`users/${uid}/activities`).doc(id).set({
    id,
    name: args.name,
    domainId: args.domainId,
    type: "time",
    role: "generic",
    goalMin: args.goalMin ?? 1,
    unit: null,
    habitFreq: null,
    habitTarget: null,
    manualTarget: false,
    autoTune: true,
    createdAt: FieldValue.serverTimestamp(),
    lastTuneAt: null,
    order: 0,
    iconCode: null,
    deleted: false,
  });
  return `✅ Activité "${args.name}" créée (tracking temps). Elle apparaîtra dans Productivitwo à la prochaine synchronisation.`;
}

function executeGetDocumentTemplate(): string {
  return `<!DOCTYPE html>
<html lang="fr"><head>
<meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1.0">
<title>{{TITRE}}</title>
<link href="https://fonts.googleapis.com/css2?family=Bebas+Neue&family=DM+Sans:ital,wght@0,300;0,400;0,600;1,400&display=swap" rel="stylesheet">
<style>
:root{--bg:#0f0f0f;--surf:#181818;--card:#1f1f1f;--gold:{{COULEUR_ACCENT}};--red:#ff5c35;--txt:#f0ece0;--muted:#747070;--border:#2a2a2a}
/* COULEUR_ACCENT = adapter au domaine : sport=#e8c94a | business=#4ae8b0 | santé=#e84a7a | mental=#7a8fe8 */
*{margin:0;padding:0;box-sizing:border-box}body{background:var(--bg);color:var(--txt);font-family:'DM Sans',sans-serif;font-size:15px;line-height:1.65}
.hero{background:var(--surf);border-bottom:1px solid var(--border);padding:52px 20px 40px;position:relative;overflow:hidden}
.hero::after{content:'';position:absolute;top:-60px;right:-60px;width:280px;height:280px;background:radial-gradient(circle,rgba(var(--gold-rgb),.13) 0%,transparent 70%);pointer-events:none}
.hero-tag{font-family:'Bebas Neue',sans-serif;font-size:11px;letter-spacing:4px;color:var(--gold);margin-bottom:10px}
.hero-title{font-family:'Bebas Neue',sans-serif;font-size:clamp(54px,14vw,96px);line-height:.9;margin-bottom:16px}
.hero-title em{color:var(--gold);font-style:normal}
.hero-sub{color:var(--muted);font-size:14px;max-width:420px}
.stats{display:flex;border-bottom:1px solid var(--border);overflow-x:auto;scrollbar-width:none}
.s{flex:1;min-width:90px;padding:18px 12px;border-right:1px solid var(--border);text-align:center}
.s:last-child{border-right:none}
.sv{font-family:'Bebas Neue',sans-serif;font-size:30px;color:var(--gold);display:block;line-height:1}
.sl{font-size:10px;letter-spacing:1.5px;text-transform:uppercase;color:var(--muted);margin-top:3px}
.wrap{max-width:660px;margin:0 auto;padding:28px 18px 60px}
.sec{margin-bottom:36px}
.sec-head{display:flex;align-items:center;gap:10px;margin-bottom:14px;padding-bottom:8px;border-bottom:1px solid var(--border)}
.sec-n{font-family:'Bebas Neue',sans-serif;font-size:11px;letter-spacing:3px;color:var(--gold)}
.sec-t{font-family:'Bebas Neue',sans-serif;font-size:20px;letter-spacing:1px}
.grid2{display:grid;grid-template-columns:1fr 1fr;gap:9px;margin-bottom:12px}
.ic{background:var(--card);border:1px solid var(--border);border-radius:8px;padding:14px}
.ic.gold{border-color:rgba(232,201,74,.3);background:rgba(232,201,74,.05)}
.ic-tag{font-size:10px;letter-spacing:1.5px;text-transform:uppercase;color:var(--muted);margin-bottom:6px}
.ic-val{font-family:'Bebas Neue',sans-serif;font-size:28px;color:var(--gold);line-height:1}
.ic-sub{font-size:12px;color:var(--muted);margin-top:3px}
.note{background:rgba(232,201,74,.06);border:1px solid rgba(232,201,74,.2);border-radius:8px;padding:14px 16px;font-size:13px;color:var(--txt)}
.note strong{color:var(--gold)}
.phase{background:var(--card);border:1px solid var(--border);border-radius:10px;margin-bottom:10px;overflow:hidden}
.ph{display:flex;align-items:center;gap:12px;padding:15px 16px;cursor:pointer;user-select:none}
.pn{font-family:'Bebas Neue',sans-serif;font-size:12px;letter-spacing:2px;color:var(--gold);background:rgba(232,201,74,.1);border:1px solid rgba(232,201,74,.2);padding:2px 10px;border-radius:4px;white-space:nowrap}
.pt{font-weight:600;flex:1;font-size:14px}.pd{font-size:12px;color:var(--muted)}.pa{color:var(--muted);font-size:11px;transition:transform .2s}
.phase.open .pa{transform:rotate(180deg)}.pb{display:none;padding:0 16px 16px;border-top:1px solid var(--border)}.phase.open .pb{display:block}
.tabs{display:flex;gap:6px;margin:14px 0 10px;overflow-x:auto;scrollbar-width:none;padding-bottom:2px}.tabs::-webkit-scrollbar{display:none}
.tab{font-size:12px;font-weight:600;padding:5px 14px;border-radius:4px;border:1px solid var(--border);background:transparent;color:var(--muted);cursor:pointer;white-space:nowrap;font-family:'DM Sans',sans-serif;transition:all .15s}
.tab.on{background:var(--gold);color:#0f0f0f;border-color:var(--gold)}.wc{display:none}.wc.on{display:block}
.day{background:var(--surf);border:1px solid var(--border);border-radius:8px;margin-bottom:10px;overflow:hidden}
.dh{display:flex;align-items:center;gap:10px;padding:9px 14px;border-bottom:1px solid var(--border)}
.db{font-family:'Bebas Neue',sans-serif;font-size:11px;letter-spacing:1px;padding:2px 10px;border-radius:3px;background:var(--red);color:#fff}
.dn{font-weight:600;font-size:14px}.df{font-size:12px;color:var(--muted)}
table{width:100%;border-collapse:collapse;font-size:13px}
th{text-align:left;padding:6px 14px;font-size:10px;letter-spacing:1.5px;text-transform:uppercase;color:var(--muted);font-weight:500}
td{padding:8px 14px;border-top:1px solid var(--border);vertical-align:top}
tr:hover td{background:rgba(255,255,255,.02)}
.en{font-weight:500}.et{font-size:11px;color:var(--muted);margin-top:2px}
.sr{font-family:'Bebas Neue',sans-serif;font-size:16px;color:var(--gold);white-space:nowrap}.rt{font-size:12px;color:var(--muted);white-space:nowrap}
.tl{list-style:none}.tl li{display:flex;gap:10px;padding:8px 0;border-bottom:1px solid var(--border);font-size:14px}.tl li:last-child{border-bottom:none}
.ti{color:var(--gold);flex-shrink:0;font-size:16px}
.timeline{display:flex;flex-direction:column;gap:0}.trow{display:flex;align-items:stretch;gap:0}
.tline{display:flex;flex-direction:column;align-items:center;width:32px;flex-shrink:0}
.tdot{width:12px;height:12px;border-radius:50%;background:var(--gold);flex-shrink:0;margin-top:4px}.tbar{flex:1;width:2px;background:var(--border)}
.trow:last-child .tbar{display:none}.tcont{flex:1;padding:0 0 20px 14px}
.tmonth{font-family:'Bebas Neue',sans-serif;font-size:18px;letter-spacing:1px;color:var(--gold);line-height:1}
.tdesc{font-size:13px;color:var(--muted);margin-top:4px}.tkg{font-size:13px;color:var(--txt);margin-top:2px}
.footer{text-align:center;padding:28px 18px;color:var(--muted);font-size:12px;border-top:1px solid var(--border)}
</style></head><body>

<!-- HERO : adapter TITRE, SOUS-TITRE, TAG -->
<div class="hero">
  <div class="hero-tag">■ {{TAG}}</div>
  <h1 class="hero-title">{{TITRE_LIGNE1}}<br>{{TITRE_LIGNE2_EM}}</h1>
  <p class="hero-sub">{{SOUS_TITRE_PROFIL}}</p>
</div>

<!-- STATS : 5 métriques clés du programme -->
<div class="stats">
  <div class="s"><span class="sv">{{S1_VAL}}</span><div class="sl">{{S1_LABEL}}</div></div>
  <div class="s"><span class="sv">{{S2_VAL}}</span><div class="sl">{{S2_LABEL}}</div></div>
  <div class="s"><span class="sv">{{S3_VAL}}</span><div class="sl">{{S3_LABEL}}</div></div>
  <div class="s"><span class="sv">{{S4_VAL}}</span><div class="sl">{{S4_LABEL}}</div></div>
  <div class="s"><span class="sv">{{S5_VAL}}</span><div class="sl">{{S5_LABEL}}</div></div>
</div>

<div class="wrap">
<!-- SECTIONS : reproduire le pattern sec-head + contenu adapté au programme -->
<!-- Phases avec .phase.open + accordéons toggle() + onglets switchTab() -->
<!-- Timeline mois par mois + règles d'or en liste .tl -->
</div>

<div class="footer">{{FOOTER_TEXT}}</div>

<script>
function toggle(id){document.getElementById(id).classList.toggle('open')}
function switchTab(phase,key,btn){
  document.querySelectorAll('#'+phase+' .wc').forEach(w=>w.classList.remove('on'));
  btn.parentElement.querySelectorAll('.tab').forEach(t=>t.classList.remove('on'));
  btn.classList.add('on');
  var t=document.getElementById(phase+'-'+key);if(t)t.classList.add('on');
}
window.addEventListener('load',function(){
  var dots=document.querySelectorAll('.tdot');
  dots.forEach((d,i)=>{d.style.opacity='0';d.style.transform='scale(0)';d.style.transition='opacity .3s,transform .3s';setTimeout(()=>{d.style.opacity='1';d.style.transform='scale(1)'},200+i*120)});
});
</script></body></html>

INSTRUCTIONS D'ADAPTATION :
- Remplacer tous les {{PLACEHOLDER}} par le contenu réel
- {{COULEUR_ACCENT}} : sport=#e8c94a | business=#4ae8b0 | santé=#e84a7a | mental=#7a8fe8 | général=#e8c94a
- Reproduire la structure complète : hero + stats + sections numérotées + phases accordéon + timeline + règles
- Chaque phase doit avoir ses onglets avec les détails complets (exercices, séries, repos)
- NE PAS simplifier — le programme complet, pas un résumé`;
}

async function executeSaveDocument(
  uid: string,
  args: { title: string; content: string; projectId?: string; taskId?: string; category?: string; documentId?: string; domainId?: string; subtitle?: string }
): Promise<string> {
  const id = args.documentId || uuidv4();
  const isUpdate = !!args.documentId;
  await db.collection(`users/${uid}/documents`).doc(id).set({
    id,
    title: args.title,
    content: args.content,
    projectId: args.projectId || null,
    taskId: args.taskId || null,
    category: args.category || "notes",
    domainId: args.domainId || null,
    subtitle: args.subtitle || null,
    type: "html",
    ...(isUpdate ? { updatedAt: FieldValue.serverTimestamp() } : { createdAt: FieldValue.serverTimestamp() }),
  }, { merge: true });
  return `✅ Document "${args.title}" ${isUpdate ? "mis à jour" : "sauvegardé"} (id: ${id}, category: ${args.category || "notes"}${args.taskId ? `, taskId: ${args.taskId}` : ""}).`;
}

async function executeGetDocuments(uid: string, projectId?: string, taskId?: string): Promise<string> {
  const snap = await db.collection(`users/${uid}/documents`).orderBy("createdAt", "desc").get();
  if (snap.empty) return "Aucun document sauvegardé.";

  const docs = snap.docs
    .map((d) => d.data())
    .filter((d) => !projectId || d.projectId === projectId)
    .filter((d) => !taskId || d.taskId === taskId)
    .map((d) => ({
      id: d.id,
      title: d.title,
      subtitle: d.subtitle || null,
      category: d.category || "notes",
      projectId: d.projectId || null,
      taskId: d.taskId || null,
      createdAt: d.createdAt?.toDate?.()?.toISOString?.() || null,
      updatedAt: d.updatedAt?.toDate?.()?.toISOString?.() || null,
      content: d.content,
    }));

  if (!docs.length) return taskId ? "Aucun document pour cette tâche." : "Aucun document pour ce projet.";
  return JSON.stringify(docs, null, 2);
}

// ── Liste de courses (artefact « menu de la semaine ») ───────────────────────
// La liste vit sur l'artefact weekly_menu (users/{uid}/artifacts) — la même
// que l'app affiche en chips cochables quand le contexte @courses est actif.

type ShoppingItemDoc = { label?: string; qty?: string; checked?: boolean };

function normLabel(s: string): string {
  return s.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").trim();
}

async function latestMenu(
  uid: string
): Promise<{ ref: FirebaseFirestore.DocumentReference; data: Record<string, unknown> } | null> {
  const snap = await db.collection(`users/${uid}/artifacts`).get();
  let best: { ref: FirebaseFirestore.DocumentReference; data: Record<string, unknown>; at: string } | null = null;
  for (const d of snap.docs) {
    const data = d.data() as Record<string, unknown>;
    if (data.kind !== "weekly_menu" || data.deleted === true) continue;
    const at = String(data.generatedAt ?? "");
    if (!best || at > best.at) best = { ref: d.ref, data, at };
  }
  return best ? { ref: best.ref, data: best.data } : null;
}

async function legacyMenuText(uid: string): Promise<string | null> {
  const menu = await latestMenu(uid);
  if (!menu) return null;
  const items = (menu.data.shoppingList as ShoppingItemDoc[] | undefined) ?? [];
  if (!items.length) return null;
  const at = String(menu.data.generatedAt ?? "").slice(0, 10);
  const lines = items.map((s) => {
    const qty = (s.qty ?? "").trim();
    return `${s.checked === true ? "☑" : "☐"} ${s.label ?? "?"}${qty ? ` ${qty}` : ""}`;
  });
  return `Ancienne liste du menu du ${at} :\n${lines.join("\n")}`;
}

async function groceriesState(uid: string): Promise<{
  items: Record<string, GroceryItemDoc>;
  memory: Record<string, GroceryMemoryDoc>;
  pantry: Record<string, PantryDoc>;
  aisles: string[];
  families: Record<string, string>;
}> {
  const snap = await db.doc(`users/${uid}/data/meta`).get();
  const g = (snap.data()?.groceries ?? {}) as {
    items?: Record<string, GroceryItemDoc>;
    memory?: Record<string, GroceryMemoryDoc>;
    pantry?: Record<string, PantryDoc>;
    aisles?: string[];
    families?: Record<string, string>;
  };
  return {
    items: g.items ?? {},
    memory: g.memory ?? {},
    pantry: g.pantry ?? {},
    aisles: g.aisles?.length ? g.aisles : DEFAULT_AISLES,
    families: g.families ?? {},
  };
}

async function executeGetShoppingList(uid: string): Promise<string> {
  const [{ items }, domainsSnap, projectsSnap, legacy] = await Promise.all([
    groceriesState(uid),
    db.collection(`users/${uid}/domains`).get(),
    db.collection(`users/${uid}/projects`).get(),
    legacyMenuText(uid),
  ]);
  const domains = new Map(domainsSnap.docs.map((d) => [d.id, String(d.data().name ?? "")]));
  const projects = new Map(projectsSnap.docs.map((d) => [d.id, String(d.data().title ?? "")]));
  const text = groceriesText(items, (id) => domains.get(id), (id) => projects.get(id));
  return legacy ? `${text}\n\n${legacy}` : text;
}

async function executeAddShoppingItem(
  uid: string,
  label: string,
  qty?: string,
  opts: { domain?: string; projectId?: string; store?: string; aisle?: string } = {}
): Promise<string> {
  const clean = (label ?? "").trim();
  if (!clean) return "❌ label vide.";
  const { items, memory, pantry, aisles } = await groceriesState(uid);
  const givenAisle = resolveAisle(opts.aisle, aisles);
  if (opts.aisle && !givenAisle) return `❌ Rayon inconnu : « ${opts.aisle} ». Rayons : ${aisles.join(", ")} (manage_aisles pour en ajouter un).`;
  const dup = existingItem(items, clean);
  if (dup) return `Déjà sur la liste : « ${dup[1].label} ».`;
  const domainsSnap = await db.collection(`users/${uid}/domains`).get();
  const domains = domainsSnap.docs.filter((d) => d.data().deleted !== true).map((d) => ({ id: d.id, name: String(d.data().name ?? "") }));
  const domainId = resolveDomain(opts.domain, domains);
  if (opts.domain && !domainId) {
    return `❌ Domaine introuvable : « ${opts.domain} ». Domaines : ${domains.map((d) => d.name).join(", ")}.`;
  }
  const item = newGroceryItem(
    { label: clean, qty, domainId, projectId: opts.projectId ?? null, store: opts.store ?? null, aisle: givenAisle ?? aisleFor(clean, memory, pantry) },
    memory,
  );
  const id = `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;
  const mem: GroceryMemoryDoc = { ...(memory[groceryKey(clean)] ?? {}) };
  if (item.domainId) mem.domainId = item.domainId;
  if (item.projectId) mem.projectId = item.projectId;
  if (item.store) mem.store = item.store;
  if (givenAisle) mem.aisle = givenAisle;
  await db.doc(`users/${uid}/data/meta`).set(
    { groceries: { items: { [id]: item }, memory: { [groceryKey(clean)]: mem } } },
    { merge: true },
  );
  const dom = item.domainId ? domains.find((d) => d.id === item.domainId)?.name : undefined;
  const left = Object.values(items).filter((x) => x.inBasket !== true).length + 1;
  return `✅ Ajouté à la liste de courses : ${clean}${item.qty ? ` ${item.qty}` : ""} · ${[item.aisle, dom ?? "sans domaine", item.store].filter(Boolean).join(" · ")} (${left} à prendre).` +
    (item.domainId ? "" : " Précise un domaine de vie (paramètre domain) pour que la dépense soit rangée au passage en caisse.");
}

async function executeCheckShoppingItem(
  uid: string,
  label: string,
  checked: boolean
): Promise<string> {
  const needle = (label ?? "").trim();
  if (!needle) return "❌ label vide.";
  const { items } = await groceriesState(uid);
  const found = findItems(items, needle);
  if (found.length > 1) {
    return `❓ Plusieurs articles correspondent à « ${label} » — précise :\n` + found.map(([, x]) => `• ${x.label}`).join("\n");
  }
  if (found.length === 1) {
    const [id, x] = found[0];
    await db.doc(`users/${uid}/data/meta`).set(
      { groceries: { items: { [id]: { ...x, inBasket: checked } } } },
      { merge: true },
    );
    const left = Object.entries(items).filter(([k, y]) => (k === id ? !checked : y.inBasket !== true)).length;
    return `✅ ${x.label} ${checked ? "dans le panier" : "remis à prendre"} — ${left} à prendre.`;
  }
  // Repli : l'ancienne liste du menu (artefact weekly_menu).
  const menu = await latestMenu(uid);
  if (!menu) return `❌ Introuvable sur la liste : « ${label} ». (Les ingrédients du menu se cochent dans l'app.)`;
  const legacy = ((menu.data.shoppingList as ShoppingItemDoc[] | undefined) ?? []).slice();
  const n = normLabel(needle);
  const exact = legacy.filter((s) => normLabel(String(s.label ?? "")) === n);
  const partial = exact.length ? exact : legacy.filter((s) => normLabel(String(s.label ?? "")).includes(n));
  if (!partial.length) return `❌ Introuvable sur la liste : « ${label} ».`;
  if (partial.length > 1) {
    return `❓ Plusieurs articles correspondent à « ${label} » — précise :\n` + partial.map((s) => `• ${s.label}`).join("\n");
  }
  partial[0].checked = checked;
  await menu.ref.update({ shoppingList: legacy });
  return `✅ ${partial[0].label} ${checked ? "coché" : "décoché"} (ancienne liste du menu).`;
}

/**
 * record_receipt : un ticket de caisse lu par Claude (photo) → une dépense par
 * domaine de vie (et projet) dans Finances, avec les vrais prix ; chaque mot
 * retient son prix exact ; les articles de la liste couverts quittent la liste.
 * `apply:false` (défaut) = la répartition proposée, rien n'est écrit.
 */
async function executeRecordReceipt(
  uid: string,
  args: {
    lines?: ReceiptLineInput[];
    total?: number;
    store?: string;
    place?: string;
    ref?: string;
    time?: string;
    date?: string;
    envelope?: string;
    apply?: boolean;
  },
): Promise<string> {
  const lines = (args.lines ?? []).filter((l) => l && String(l.label ?? "").trim() && Number(l.price) > 0);
  if (!lines.length) return "❌ Aucune ligne lisible (label + price en euros).";
  const metaRef = db.doc(`users/${uid}/data/meta`);
  const [metaSnap, domainsSnap, projectsSnap] = await Promise.all([
    metaRef.get(),
    db.collection(`users/${uid}/domains`).get(),
    db.collection(`users/${uid}/projects`).get(),
  ]);
  const meta = (metaSnap.data() ?? {}) as Record<string, any>;
  const dayStartMin = typeof meta.dayStartMin === "number" ? meta.dayStartMin : 300;
  const today = todayParis(new Date(Date.now() - dayStartMin * 60000));
  const ymd = args.date && /^\d{4}-\d{2}-\d{2}$/.test(args.date) ? args.date : today;
  if (ymd > today) return `❌ Date dans le futur : ${ymd}.`;
  const domains = domainsSnap.docs.filter((d) => d.data().deleted !== true).map((d) => ({ id: d.id, name: String(d.data().name ?? "") }));
  const projects = new Map(projectsSnap.docs.map((d) => [d.id, String(d.data().title ?? "")]));
  const g = (meta.groceries ?? {}) as {
    items?: Record<string, GroceryItemDoc>;
    memory?: Record<string, GroceryMemoryDoc>;
    pantry?: Record<string, PantryDoc>;
    aisles?: string[];
  };
  const aisles = g.aisles?.length ? g.aisles : DEFAULT_AISLES;
  const unknownAisles = new Set<string>();
  const aisleOf = (label: string, given?: string) => {
    if (given) {
      const r = resolveAisle(given, aisles);
      if (r) return r;
      unknownAisles.add(given);
    }
    return aisleFor(label, g.memory ?? {}, g.pantry ?? {});
  };
  const plan = planReceipt(lines, args.total, { domains, memory: g.memory ?? {}, items: g.items ?? {}, aisleOf });
  if (unknownAisles.size) plan.warnings.push(`Rayon(s) inconnu(s) : ${[...unknownAisles].join(", ")} — rangé(s) selon le mot. Crée-les avec manage_aisles si l'utilisateur le veut.`);
  const envs = (meta.finances?.envelopes ?? []) as { id: string; name: string }[];
  const env = (args.envelope ? envs.find((e) => e.name?.toLowerCase() === args.envelope!.toLowerCase())?.id : undefined) ??
    envs.find((e) => e.id === "courses")?.id ?? envs[0]?.id ?? "courses";
  const dn = (id: string | null) => (id ? domains.find((d) => d.id === id)?.name ?? "domaine retiré" : "Sans domaine");
  const eur = (c: number) => `${(c / 100).toFixed(2).replace(".", ",")} €`;
  const summary = [
    `Ticket${args.store ? ` ${args.store}` : ""}${args.place ? ` (${args.place})` : ""} du ${ymd}${args.time ? ` à ${args.time}` : ""}${args.ref ? ` · n° ${args.ref}` : ""} · ${eur(plan.total)} · ${lines.length} ligne${lines.length > 1 ? "s" : ""}`,
    ...plan.shares.map((s) => `• ${dn(s.domainId)}${s.projectId ? ` · ${projects.get(s.projectId) ?? "projet"}` : ""} : ${eur(s.amount)} (${s.labels.join(", ")})`),
    ...(() => {
      const by: Record<string, number> = {};
      for (const s of plan.shares) for (const [a, c] of Object.entries(s.byAisle)) by[a] = (by[a] ?? 0) + c;
      const list = Object.entries(by).sort((a, b) => b[1] - a[1]);
      return list.length ? [`Par rayon : ${list.map(([a, c]) => `${a} ${eur(c)}`).join(" · ")}`] : [];
    })(),
    ...(Object.keys(plan.bought).length ? [`Mes placards : ${Object.keys(plan.bought).length} produit(s) passent « j'en ai ».`] : []),
    ...(() => {
      const fam = lines.filter((l) => l.family && parseFamilies(l.family).length);
      return fam.length ? [`Familles retenues : ${fam.map((l) => `${String(l.name ?? "").trim() || l.label} → ${parseFamilies(l.family).map((f) => FAMILY_LABEL[f]).join(" + ")}`).join(" · ")}`] : [];
    })(),
    ...(plan.removeItemIds.length || plan.menuKeys.length ? [`Liste de courses : ${plan.removeItemIds.length + plan.menuKeys.length} article(s) couvert(s), retirés de la liste.`] : []),
    ...plan.warnings.map((w) => `⚠️ ${w}`),
  ].join("\n");
  if (args.apply !== true) {
    return `${summary}\n\nRien n'est enregistré : montre cette répartition à l'utilisateur, corrige les domaines s'il le demande, puis rappelle record_receipt avec apply:true.`;
  }
  const at = Date.now();
  const receiptId = `${at.toString(36)}t`;
  const expenses: Record<string, unknown> = {};
  plan.shares.forEach((s, i) => {
    if (s.amount <= 0) return;
    const id = `${receiptId}-${i}`;
    expenses[id] = {
      ymd,
      amount: s.amount,
      envelopeId: env,
      note: args.store ? `Courses · ${args.store}` : "Courses",
      ...(s.domainId ? { domainId: s.domainId } : {}),
      ...(s.projectId ? { projectId: s.projectId } : {}),
      items: s.labels,
      ...(Object.keys(s.byAisle).length ? { byAisle: s.byAisle } : {}),
      receiptId,
      at,
    };
  });
  const time = args.time && /^\d{1,2}:\d{2}$/.test(args.time.trim()) ? args.time.trim().padStart(5, "0") : undefined;
  const receipt = {
    ymd,
    ...(time ? { time } : {}),
    ...(args.store ? { store: args.store.trim() } : {}),
    ...(args.place ? { place: args.place.trim() } : {}),
    ...(args.ref ? { ref: String(args.ref).trim() } : {}),
    total: plan.total,
    envelopeId: env,
    lines: plan.lines,
    at,
  };
  const families: Record<string, string> = {};
  for (const l of lines) {
    const fams = l.family ? parseFamilies(l.family) : [];
    if (fams.length) families[groceryKey(String(l.name ?? "").trim() || String(l.label))] = fams.join(",");
  }
  const pantry: Record<string, PantryDoc> = {};
  for (const [k, b] of Object.entries(plan.bought)) {
    pantry[k] = { ...(g.pantry?.[k] ?? {}), label: g.pantry?.[k]?.label ?? b.label, aisle: b.aisle, state: "have", boughtAt: ymd };
  }
  const memory: Record<string, GroceryMemoryDoc> = {};
  for (const [k, v] of Object.entries(plan.prices)) memory[k] = { ...(g.memory?.[k] ?? {}), ...v };
  const items: Record<string, unknown> = {};
  for (const id of plan.removeItemIds) items[id] = FieldValue.delete();
  const nothing = ((meta.finances?.nothing ?? []) as string[]).filter((d) => d !== ymd);
  const patch: Record<string, unknown> = {
    finances: { expenses, receipts: { [receiptId]: receipt }, ...(nothing.length !== (meta.finances?.nothing ?? []).length ? { nothing } : {}) },
    groceries: {
      memory,
      ...(Object.keys(pantry).length ? { pantry } : {}),
      ...(Object.keys(families).length ? { families } : {}),
      ...(plan.removeItemIds.length ? { items } : {}),
      ...(plan.menuKeys.length ? { bought: { [mondayOfYmd(ymd)]: FieldValue.arrayUnion(...plan.menuKeys) } } : {}),
    },
  };
  await metaRef.set(patch, { merge: true });
  return `✅ Enregistré : ticket conservé (visible dans Finances) et ${Object.keys(expenses).length} dépense(s).\n${summary}`;
}

/** get_meal_options : composer un repas (Repas en 3 familles) — le créneau, le placard par famille, à finir, les derniers repas. */
async function executeGetMealOptions(uid: string, args: { date?: string; moment?: string } = {}): Promise<string> {
  const snap = await db.doc(`users/${uid}/data/meta`).get();
  const meta = (snap.data() ?? {}) as Record<string, any>;
  const dayStartMin = typeof meta.dayStartMin === "number" ? meta.dayStartMin : 300;
  const today = todayParis(new Date(Date.now() - dayStartMin * 60000));
  const ymd = args.date && /^\d{4}-\d{2}-\d{2}$/.test(args.date) ? args.date : today;
  const moment = args.moment ? parseMoment(args.moment) : null;
  if (args.moment && !moment) return "❌ moment : petit-dej · midi · soir.";
  const g = meta.groceries ?? {};
  return mealOptionsText({
    ymd,
    moment,
    meals: (meta.meals ?? {}) as MealsDoc,
    f: { families: g.families ?? {}, memory: g.memory ?? {}, pantry: g.pantry ?? {} },
  });
}

/** plan_meals : poser (ou vider) des repas composés ; apply:false = aperçu. */
async function executePlanMeals(uid: string, args: { meals?: PlanMealInput[]; apply?: boolean }): Promise<string> {
  const list = (args.meals ?? []).filter(Boolean);
  if (!list.length) return "❌ meals vide (au moins un {date, moment, components}).";
  if (list.length > 21) return "❌ 21 repas au plus par appel (une semaine).";
  const ref = db.doc(`users/${uid}/data/meta`);
  const snap = await ref.get();
  const meta = (snap.data() ?? {}) as Record<string, any>;
  const dayStartMin = typeof meta.dayStartMin === "number" ? meta.dayStartMin : 300;
  const today = todayParis(new Date(Date.now() - dayStartMin * 60000));
  const g = meta.groceries ?? {};
  const { writes, errors } = planMeals(list, (meta.meals ?? {}) as MealsDoc, { families: g.families ?? {}, memory: g.memory ?? {}, pantry: g.pantry ?? {} }, today);
  const body = [...writes.map((w) => w.text), ...errors.map((e) => `❌ ${e}`)].join("\n");
  if (args.apply !== true || !writes.length) {
    return `${body}\n\n${writes.length ? "Rien n'est enregistré : montre ces repas à l'utilisateur, puis rappelle plan_meals avec apply:true." : "Rien à enregistrer."}`;
  }
  const plans: Record<string, Record<string, unknown>> = {};
  for (const w of writes) (plans[w.monday] ??= {})[w.key] = w.value ?? FieldValue.delete();
  await ref.set({ meals: { plans } }, { merge: true });
  return `✅ ${writes.length} repas enregistré(s) — visibles dans la feuille Repas de l'app.\n${body}`;
}

/** get_pantry : ce que l'utilisateur a chez lui, par rayon. */
async function executeGetPantry(uid: string, args: { aisle?: string; state?: string } = {}): Promise<string> {
  const { pantry, aisles, families, memory } = await groceriesState(uid);
  const aisle = args.aisle ? resolveAisle(args.aisle, aisles) : null;
  if (args.aisle && !aisle) return `❌ Rayon inconnu : « ${args.aisle} ». Rayons : ${aisles.join(", ")}.`;
  const state = args.state ? parseState(args.state) : null;
  if (args.state && !state) return "❌ state : have (j'en ai) · low (bientôt fini) · out (plus rien).";
  const byFamily = !aisle && !state && Object.keys(pantry).length ? `\n\n${familiesText(pantry, families, memory)}` : "";
  return `Rayons : ${aisles.join(" · ")}\n\n${pantryText(pantry, aisles, { aisle, state })}${byFamily}`;
}

type PantryUpdateInput = { label: string; state?: string; aisle?: string; staple?: boolean; remove?: boolean; family?: string };

/** update_pantry : poser l'état, le rayon, « habituel », ou retirer des produits du placard. */
async function executeUpdatePantry(uid: string, args: { items?: PantryUpdateInput[] }): Promise<string> {
  const list = (args.items ?? []).filter((x) => x && String(x.label ?? "").trim());
  if (!list.length) return "❌ items vide (au moins un {label}).";
  if (list.length > 60) return "❌ 60 produits au plus par appel.";
  const { pantry, memory, aisles } = await groceriesState(uid);
  const patch: Record<string, unknown> = {};
  const mem: Record<string, GroceryMemoryDoc> = {};
  const fam: Record<string, unknown> = {};
  const done: string[] = [];
  const errors: string[] = [];
  for (const x of list) {
    const label = String(x.label).trim();
    const k = groceryKey(label);
    const old = pantry[k];
    if (x.remove === true) {
      if (!old) {
        errors.push(`« ${label} » n'est pas au placard.`);
        continue;
      }
      patch[k] = FieldValue.delete();
      done.push(`🗑 ${old.label} retiré`);
      continue;
    }
    const state = x.state != null ? parseState(x.state) : null;
    if (x.state != null && !state) {
      errors.push(`« ${label} » : état inconnu « ${x.state} » (have · low · out).`);
      continue;
    }
    const aisle = x.aisle ? resolveAisle(x.aisle, aisles) : null;
    if (x.aisle && !aisle) {
      errors.push(`« ${label} » : rayon inconnu « ${x.aisle} » (rayons : ${aisles.join(", ")} ; manage_aisles pour en ajouter).`);
      continue;
    }
    const fams = x.family != null ? parseFamilies(x.family) : null;
    if (x.family != null && x.family !== "" && !fams?.length) {
      errors.push(`« ${label} » : famille inconnue « ${x.family} » (proteines · feculents · fibres · accompagnement ; "" = automatique).`);
      continue;
    }
    if (fams) fam[k] = fams.length ? fams.join(",") : FieldValue.delete();
    const next: PantryDoc = {
      ...(old ?? {}),
      label: old?.label ?? label,
      aisle: aisle ?? old?.aisle ?? aisleFor(label, memory, pantry),
      state: state ?? old?.state ?? "have",
    };
    if (x.staple != null) next.staple = x.staple === true;
    patch[k] = next;
    if (aisle) mem[k] = { ...(memory[k] ?? {}), aisle };
    done.push(`${next.state === "have" ? "✓" : next.state === "low" ? "!" : "✕"} ${next.label} — ${STATE_LABEL[next.state]} · ${next.aisle}${next.staple ? " · habituel" : ""}${fams?.length ? ` · ${fams.map((f) => FAMILY_LABEL[f]).join(" + ")}` : ""}${old ? "" : " (nouveau)"}`);
  }
  if (Object.keys(patch).length) {
    await db.doc(`users/${uid}/data/meta`).set(
      { groceries: { pantry: patch, ...(Object.keys(mem).length ? { memory: mem } : {}), ...(Object.keys(fam).length ? { families: fam } : {}) } },
      { merge: true },
    );
  }
  return [
    done.length ? `✅ Placards mis à jour :\n${done.join("\n")}` : "Rien n'a changé.",
    ...(errors.length ? [`⚠️ ${errors.join("\n⚠️ ")}`] : []),
  ].join("\n");
}

/** manage_aisles : lister, ajouter, renommer ou retirer un rayon. */
async function executeManageAisles(uid: string, args: { action?: string; aisle?: string; newName?: string }): Promise<string> {
  const st = await groceriesState(uid);
  const action = args.action ?? "list";
  const count = (a: string) =>
    Object.values(st.pantry).filter((p) => p.aisle === a).length + Object.values(st.items).filter((x) => x.aisle === a && x.inBasket !== true).length;
  const listText = (aisles: string[]) => aisles.map((a) => `• ${a} (${count(a)})`).join("\n");
  if (action === "list") return `Rayons (produits au placard + à prendre) :\n${listText(st.aisles)}`;
  const ref = db.doc(`users/${uid}/data/meta`);
  if (action === "add") {
    const name = (args.aisle ?? "").trim();
    if (!name) return "❌ aisle : le nom du nouveau rayon.";
    const next = addAisle(st.aisles, name);
    if (next === st.aisles) return `Le rayon « ${resolveAisle(name, st.aisles) ?? name} » existe déjà.`;
    await ref.set({ groceries: { aisles: next } }, { merge: true });
    return `✅ Rayon ajouté : ${name}.\n${listText(next)}`;
  }
  const from = resolveAisle(args.aisle, st.aisles);
  if (!from) return `❌ Rayon inconnu : « ${args.aisle ?? ""} ». Rayons : ${st.aisles.join(", ")}.`;
  let next: AisleState = st;
  if (action === "rename") {
    const to = (args.newName ?? "").trim();
    if (!to) return "❌ newName : le nouveau nom.";
    const existing = resolveAisle(to, st.aisles);
    next = renameAisle(st, from, existing ?? to);
    if (next === st) return "Rien n'a changé.";
  } else if (action === "delete") {
    if (from === OTHER_AISLE) return "❌ « Autre » reste : il reçoit ce qu'aucun rayon ne reconnaît.";
    next = removeAisle(st, from);
  } else {
    return "❌ action : list · add · rename · delete.";
  }
  await ref.set({ groceries: { aisles: next.aisles, pantry: next.pantry, items: next.items, memory: next.memory } }, { merge: true });
  const verb = action === "rename" ? `renommé en « ${next.aisles.find((a) => foldWords(a) === foldWords(args.newName!)) ?? args.newName} »` : `retiré (${count(from)} produit(s) passent dans « ${OTHER_AISLE} »)`;
  return `✅ Rayon « ${from} » ${verb}.\n${listText(next.aisles)}`;
}

/** list_expenses : les dépenses d'une période, avec leur id (pour delete_expenses). */
async function executeListExpenses(uid: string, args: { from?: string; to?: string } = {}): Promise<string> {
  const ok = (d?: string) => !!d && /^\d{4}-\d{2}-\d{2}$/.test(d);
  const metaSnap = await db.doc(`users/${uid}/data/meta`).get();
  const meta = (metaSnap.data() ?? {}) as Record<string, any>;
  const dayStartMin = typeof meta.dayStartMin === "number" ? meta.dayStartMin : 300;
  const today = todayParis(new Date(Date.now() - dayStartMin * 60000));
  const to = ok(args.to) ? args.to! : today;
  const from = ok(args.from) ? args.from! : `${to.slice(0, 7)}-01`;
  if (from > to) return "❌ from après to.";
  const expenses = (meta.finances?.expenses ?? {}) as Record<string, ExpenseDoc>;
  const domainsSnap = await db.collection(`users/${uid}/domains`).get();
  const domains = new Map(domainsSnap.docs.map((d) => [d.id, String(d.data().name ?? "")]));
  const envs = new Map(((meta.finances?.envelopes ?? []) as { id: string; name: string }[]).map((e) => [e.id, e.name]));
  const list = expensesIn(expenses, from, to);
  if (!list.length) return `Aucune dépense du ${from} au ${to}.`;
  const total = list.reduce((s, [, x]) => s + (x.amount ?? 0), 0);
  return [
    `Dépenses du ${from} au ${to} : ${list.length} · ${(total / 100).toFixed(2).replace(".", ",")} €`,
    ...list.map(([id, x]) => expenseLine(id, x, { domain: (d) => domains.get(d), envelope: (e) => envs.get(e) })),
    "",
    "Pour en retirer : delete_expenses {expenseIds:[…]} (ou receiptIds pour un ticket entier), d'abord avec apply:false. Pour corriger : update_expense (une dépense) ou update_receipt (magasin, lieu, heure, n°, date d'un ticket).",
  ].join("\n");
}

/** delete_expenses : retirer des dépenses (ou un ticket entier). apply:false = ce qui partirait. */
async function executeDeleteExpenses(
  uid: string,
  args: { expenseIds?: string[]; receiptIds?: string[]; wholeReceipt?: boolean; apply?: boolean },
): Promise<string> {
  const ids = (args.expenseIds ?? []).map(String).filter(Boolean);
  const rids = (args.receiptIds ?? []).map(String).filter(Boolean);
  if (!ids.length && !rids.length) return "❌ expenseIds ou receiptIds (list_expenses donne les ids).";
  const ref = db.doc(`users/${uid}/data/meta`);
  const meta = ((await ref.get()).data() ?? {}) as Record<string, any>;
  const expenses = (meta.finances?.expenses ?? {}) as Record<string, ExpenseDoc>;
  const receipts = (meta.finances?.receipts ?? {}) as Record<string, unknown>;
  const plan = planDelete(expenses, receipts, ids, rids, args.wholeReceipt === true);
  const eur = (c: number) => `${(c / 100).toFixed(2).replace(".", ",")} €`;
  const lines = plan.expenseIds.map((id) => {
    const x = expenses[id];
    return `• [${id}] ${x.ymd} · ${eur(x.amount)} · ${x.note || "sans note"}${x.items?.length ? ` — ${x.items.slice(0, 4).join(", ")}` : ""}`;
  });
  const head = [
    `${plan.expenseIds.length} dépense(s) · ${eur(plan.total)}${plan.receiptIds.length ? ` · ${plan.receiptIds.length} ticket(s) conservé(s)` : ""}`,
    ...lines,
    ...(plan.missing.length ? [`⚠️ Introuvable(s) : ${plan.missing.join(", ")}`] : []),
  ].join("\n");
  if (!plan.expenseIds.length && !plan.receiptIds.length) return `Rien à retirer.\n${head}`;
  if (args.apply !== true) return `${head}\n\nRien n'est retiré : montre-le à l'utilisateur, puis rappelle delete_expenses avec apply:true.`;
  await ref.set(
    {
      finances: {
        expenses: Object.fromEntries(plan.expenseIds.map((id) => [id, FieldValue.delete()])),
        ...(plan.receiptIds.length ? { receipts: Object.fromEntries(plan.receiptIds.map((r) => [r, FieldValue.delete()])) } : {}),
      },
    },
    { merge: true },
  );
  return `✅ Retiré : ${head}`;
}

/** update_receipt : corriger magasin, lieu, heure, référence, date d'un ticket conservé. */
async function executeUpdateReceipt(uid: string, args: ReceiptPatch & { receiptId?: string }): Promise<string> {
  const rid = String(args.receiptId ?? "").trim();
  if (!rid) return "❌ receiptId requis (list_expenses donne « ticket … »).";
  const ref = db.doc(`users/${uid}/data/meta`);
  const meta = ((await ref.get()).data() ?? {}) as Record<string, any>;
  const expenses = (meta.finances?.expenses ?? {}) as Record<string, ExpenseDoc>;
  const receipt = meta.finances?.receipts?.[rid] as Record<string, unknown> | undefined;
  const plan = planReceiptUpdate(rid, receipt, expenses, args);
  if (plan.errors.length) return `❌ ${plan.errors.join(" ")}`;
  if (!plan.changes.length) return "Rien à changer : donne store, place, time, ref ou date.";
  const finances: Record<string, unknown> = {
    expenses: Object.fromEntries(Object.entries(plan.expenses).map(([id, p]) => [id, p])),
  };
  if (receipt) {
    finances.receipts = { [rid]: Object.fromEntries(Object.entries(plan.receipt).map(([k, v]) => [k, v === null ? FieldValue.delete() : v])) };
  }
  await ref.set({ finances }, { merge: true });
  const n = Object.keys(plan.expenses).length;
  return `✅ Ticket ${rid} corrigé : ${plan.changes.join(" · ")}${n ? ` (${n} dépense(s) mise(s) à jour)` : ""}.${receipt ? "" : "\n⚠️ Pas de ticket conservé : seules ses dépenses ont changé."}`;
}

/** update_expense : corriger une dépense (note, montant, enveloppe, domaine, projet, date). */
async function executeUpdateExpense(
  uid: string,
  args: { expenseId?: string; note?: string; amount?: number; envelope?: string; domain?: string; projectId?: string; date?: string },
): Promise<string> {
  const id = String(args.expenseId ?? "").trim();
  if (!id) return "❌ expenseId requis (list_expenses).";
  const ref = db.doc(`users/${uid}/data/meta`);
  const meta = ((await ref.get()).data() ?? {}) as Record<string, any>;
  const x = (meta.finances?.expenses ?? {})[id] as ExpenseDoc | undefined;
  let envelopeId: string | undefined;
  if (args.envelope !== undefined && args.envelope.trim()) {
    const envs = (meta.finances?.envelopes ?? []) as { id: string; name: string }[];
    const f = (t: string) => t.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();
    envelopeId = envs.find((e) => f(e.name ?? "") === f(args.envelope!) || e.id === args.envelope)?.id;
    if (!envelopeId) return `❌ Enveloppe « ${args.envelope} » inconnue (${envs.map((e) => e.name).join(", ")}).`;
  }
  let domainId: string | undefined = args.domain === undefined ? undefined : "";
  if (args.domain && args.domain.trim()) {
    const snap = await db.collection(`users/${uid}/domains`).get();
    const doms = snap.docs.filter((d) => d.data().deleted !== true).map((d) => ({ id: d.id, name: String(d.data().name ?? "") }));
    domainId = resolveDomain(args.domain, doms) ?? undefined;
    if (!domainId) return `❌ Domaine « ${args.domain} » inconnu (${doms.map((d) => d.name).join(", ")}).`;
  }
  const plan = planExpenseUpdate(x, {
    note: args.note,
    amount: args.amount === undefined ? undefined : Math.round(Number(args.amount) * 100),
    envelopeId,
    domainId,
    projectId: args.projectId,
    date: args.date,
  });
  if (plan.errors.length) return `❌ ${plan.errors.join(" ")}`;
  if (!plan.changes.length) return "Rien à changer.";
  await ref.set(
    { finances: { expenses: { [id]: { ...plan.set, ...Object.fromEntries(plan.remove.map((k) => [k, FieldValue.delete()])) } } } },
    { merge: true },
  );
  return `✅ Dépense ${id} corrigée : ${plan.changes.join(" · ")}.`;
}

async function executeGetArchives(uid: string): Promise<string> {
  const [domainsSnap, activitiesSnap] = await Promise.all([
    db.collection(`users/${uid}/domains`).where("deleted", "==", true).get(),
    db.collection(`users/${uid}/activities`).where("deleted", "==", true).get(),
  ]);

  const domains = domainsSnap.docs.map((d) => ({ id: d.id, name: d.data().name }));
  const activities = activitiesSnap.docs.map((d) => ({
    id: d.id, name: d.data().name, domainId: d.data().domainId ?? null,
  }));

  if (!domains.length && !activities.length)
    return "Aucun élément archivé — tout est propre.";

  return JSON.stringify({ domains, activities }, null, 2);
}

async function executeRestoreItem(
  uid: string,
  collection: string,
  itemId: string
): Promise<string> {
  const ref = db.collection(`users/${uid}/${collection}`).doc(itemId);
  const snap = await ref.get();
  if (!snap.exists) return `Élément introuvable : ${itemId}`;
  const label = snap.data()?.name ?? snap.data()?.title ?? itemId;
  await ref.update({ deleted: false });
  return `✅ "${label}" restauré dans ${collection}.`;
}


async function executeCreateDomain(
  uid: string,
  args: { name: string; goalMinDay?: number; autoGoal?: boolean; colorValue?: number }
): Promise<string> {
  const id = uuidv4();
  await db.collection(`users/${uid}/domains`).doc(id).set({
    id,
    name: args.name,
    goalMinDay: args.goalMinDay ?? null,
    autoGoal: args.autoGoal ?? true,
    colorValue: args.colorValue ?? null,
    createdAt: FieldValue.serverTimestamp(),
  });
  return `✅ Domaine "${args.name}" créé (id: ${id}). Il apparaîtra dans Productivitwo à la prochaine synchronisation.`;
}

async function executeUpdateDomain(
  uid: string,
  domainId: string,
  updates: { name?: string; goalMinDay?: number; autoGoal?: boolean; colorValue?: number }
): Promise<string> {
  const ref = db.collection(`users/${uid}/domains`).doc(domainId);
  const snap = await ref.get();
  if (!snap.exists || snap.data()?.deleted === true) return `Domaine introuvable : ${domainId}`;
  const patch: Record<string, unknown> = {};
  if (updates.name !== undefined) {
    const name = clampStr(updates.name, 80, "name").trim();
    if (!name) return "name vide.";
    patch.name = name;
  }
  if (updates.goalMinDay !== undefined) patch.goalMinDay = updates.goalMinDay > 0 ? updates.goalMinDay : null;
  if (updates.autoGoal !== undefined) patch.autoGoal = updates.autoGoal;
  if (updates.colorValue !== undefined) patch.colorValue = updates.colorValue;
  if (!Object.keys(patch).length) return "Rien à modifier (name, goalMinDay, autoGoal ou colorValue).";
  await ref.update(patch);
  const before = String(snap.data()?.name ?? domainId);
  const after = String(patch.name ?? before);
  return patch.name !== undefined && after !== before
    ? `✅ Domaine « ${before} » renommé « ${after} »${Object.keys(patch).length > 1 ? " (+ autres champs)" : ""}.`
    : `✅ Domaine « ${before} » mis à jour (${Object.keys(patch).join(", ")}).`;
}

async function executeDeleteDomain(uid: string, domainId: string): Promise<string> {
  const ref = db.collection(`users/${uid}/domains`).doc(domainId);
  const snap = await ref.get();
  if (!snap.exists) return `Domaine introuvable : ${domainId}`;
  const name = snap.data()?.name ?? domainId;

  await ref.update({ deleted: true });

  // Cascade : soft-delete toutes les activités du domaine
  const activitiesSnap = await db.collection(`users/${uid}/activities`)
    .where("domainId", "==", domainId)
    .get();

  let deletedActivities = 0;

  if (!activitiesSnap.empty) {
    const actBatch = db.batch();
    for (const doc of activitiesSnap.docs) actBatch.update(doc.ref, { deleted: true });
    await actBatch.commit();
    deletedActivities = activitiesSnap.size;

  }

  const details = [
    deletedActivities > 0 ? `${deletedActivities} activité(s)` : null,
  ].filter(Boolean).join(", ");

  return `✅ Domaine "${name}" supprimé${details ? ` (cascade : ${details})` : ""}.`;
}

async function executeDeleteActivity(uid: string, activityId: string): Promise<string> {
  const ref = db.collection(`users/${uid}/activities`).doc(activityId);
  const snap = await ref.get();
  if (!snap.exists) return `Activité introuvable : ${activityId}`;
  const name = snap.data()?.name ?? activityId;

  await ref.update({ deleted: true });

  return `✅ Activité "${name}" supprimée.`;
}

async function executeUpdateProject(
  uid: string,
  projectId: string,
  updates: {
    domainId?: string; title?: string; description?: string; status?: string; parentProjectId?: string | null;
    linkedActivityId?: string | null;
    phases?: Array<{ id: string; label?: string; color?: string; startDate?: string; endDate?: string }>;
  }
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${projectId}`;
  // Phases : retouche unitaire par id (libellé, couleur, dates) — jamais
  // d'ajout ni de suppression ici (push_gantt), les tâches ne bougent pas.
  let phasesPatch: Array<Record<string, unknown>> | undefined;
  let phasesNote = "";
  if (updates.phases !== undefined) {
    if (!Array.isArray(updates.phases) || !updates.phases.length) return `❌ phases : tableau non vide attendu.`;
    const current = ((snap.data()?.phases ?? []) as Array<Record<string, unknown>>).map((p) => ({ ...p }));
    const touched: string[] = [];
    for (const u of updates.phases) {
      const ph = current.find((p) => p.id === u.id);
      if (!ph) return `❌ Phase introuvable : ${u.id} (get_project → phases[].id).`;
      try {
        if (u.label !== undefined) ph.label = clampStr(u.label, 200, "phase.label");
        if (u.startDate !== undefined) { assertDate(u.startDate, "phase.startDate"); ph.startDate = u.startDate; }
        if (u.endDate !== undefined) { assertDate(u.endDate, "phase.endDate"); ph.endDate = u.endDate; }
        if (u.color !== undefined) ph.color = u.color;
      } catch (e) {
        return `❌ ${(e as Error).message}`;
      }
      if (String(ph.startDate) > String(ph.endDate)) return `❌ Phase « ${ph.label} » : début après la fin.`;
      touched.push(String(ph.label));
    }
    phasesPatch = current;
    phasesNote = ` · phase(s) retouchée(s) : ${touched.join(", ")}`;
  }
  // Parent (hiérarchie client / dossier) : existe, pas lui-même, pas un de
  // ses propres descendants (sinon boucle). "" ou null = détacher.
  if (updates.parentProjectId !== undefined) {
    const pid = updates.parentProjectId;
    if (pid) {
      if (pid === projectId) return `❌ Un projet ne peut pas être son propre parent.`;
      const all = (await db.collection(`users/${uid}/projects`).get()).docs
        .map((d) => ({ id: d.id, parent: d.data().parentProjectId as string | null | undefined }));
      if (!all.some((p) => p.id === pid)) return `❌ Projet parent introuvable : ${pid}`;
      let cur: string | null | undefined = pid;
      const seen = new Set<string>();
      while (cur && !seen.has(cur)) {
        if (cur === projectId) return `❌ ${pid} dépend déjà de ce projet : rattachement circulaire refusé.`;
        seen.add(cur);
        cur = all.find((p) => p.id === cur)?.parent ?? null;
      }
    }
  }
  // Activité-temps liée : doit exister, être une activité-temps vivante.
  let activityNote = "";
  if (updates.linkedActivityId !== undefined && updates.linkedActivityId) {
    const a = await db.doc(`users/${uid}/activities/${updates.linkedActivityId}`).get();
    const ad = a.data() as Record<string, unknown> | undefined;
    if (!a.exists || ad?.deleted === true) return `❌ Activité introuvable : ${updates.linkedActivityId}`;
    if (ad?.type === "habit") return `❌ « ${ad.name} » est une routine : un projet se lie à une activité-TEMPS.`;
    activityNote = ` · liée à « ${ad?.name} »`;
  }
  const title = updates.title ?? (snap.data()?.title ?? projectId);

  if (updates.status !== undefined && !PROJECT_STATUSES.has(updates.status))
    return `❌ status invalide : "${updates.status}". Valeurs acceptées : active, archived, done`;

  const patch: Record<string, unknown> = { updatedAt: FieldValue.serverTimestamp() };
  if (updates.domainId    !== undefined) patch.domainId    = updates.domainId;
  if (updates.title       !== undefined) patch.title       = clampStr(updates.title, 200, "title");
  if (updates.description !== undefined) patch.description = clampStr(updates.description, 5000, "description");
  if (updates.status      !== undefined) patch.status      = updates.status === "completed" ? "done" : updates.status;
  if (updates.parentProjectId !== undefined) patch.parentProjectId = updates.parentProjectId || null;
  if (updates.linkedActivityId !== undefined) patch.linkedActivityId = updates.linkedActivityId || null;
  if (phasesPatch !== undefined) patch.phases = phasesPatch;

  await ref.update(patch);
  return `✅ Projet "${title}" mis à jour${phasesNote}${activityNote}.`;
}

async function executeUpdateTaskStatus(
  uid: string,
  projectId: string,
  taskId: string,
  status: string
): Promise<string> {
  if (!TASK_STATUSES.has(status))
    return `❌ status invalide : "${status}". Valeurs acceptées : pending, done, skipped`;

  const ref = db.collection(`users/${uid}/projects`).doc(projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${projectId}`;

  const data = snap.data() as Record<string, unknown>;
  const tasks = (data.tasks || []) as Array<Record<string, unknown>>;
  const idx = tasks.findIndex((t) => t.id === taskId);
  if (idx === -1) return `Tâche introuvable : ${taskId}`;

  tasks[idx] = { ...tasks[idx], status };
  await ref.update({ tasks, updatedAt: FieldValue.serverTimestamp() });

  const taskTitle = tasks[idx].title ?? taskId;
  const emoji = status === "done" ? "✅" : status === "skipped" ? "⏭️" : "🔄";
  return `${emoji} Tâche "${taskTitle}" → ${status}.`;
}

async function executeDeleteTask(
  uid: string,
  projectId: string,
  taskId: string,
  force = false
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${projectId}`;
  const data = snap.data() as Record<string, unknown>;
  const tasks = (data.tasks || []) as Array<Record<string, unknown>>;
  const r = removeTask(tasks, taskId);
  if (!r.removed) return `Tâche introuvable : ${taskId}`;
  const title = String(r.removed.title ?? taskId);
  if (r.interventionRole && !force) {
    return `⚠️ « ${title} » est une tâche principale de séance (${r.interventionRole}). Rien n'a été supprimé. ` +
      "Pour retirer la séance : delete_intervention ; pour garder la séance sans cette tâche : update_task " +
      "{interventionId:\"\"} puis delete_task ; ou delete_task avec force:true.";
  }
  await ref.update({ tasks: r.remaining, updatedAt: FieldValue.serverTimestamp() });

  // Blocs à venir de la tâche : libérés (tombstone « deleted », comme le swipe de l'app).
  const metaSnap = await db.doc(`users/${uid}/data/meta`).get();
  const tzOffset = metaSnap.exists ? (metaSnap.data() as Record<string, unknown>).tzOffsetMin : null;
  const lived = userDayParts(typeof tzOffset === "number" ? tzOffset : null);
  const days = await db.collection(`users/${uid}/daily_schedules`)
    .where(admin.firestore.FieldPath.documentId(), ">=", lived.ymd).get();
  const freedDays: string[] = [];
  for (const d of days.docs) {
    const blocks = (d.data().blocks || []) as Array<Record<string, unknown>>;
    const f = freeTaskBlocks(blocks, projectId, taskId, {
      isToday: d.id === lived.ymd, nowMin: toMin(lived.hm),
    });
    if (!f.freed.length) continue;
    await d.ref.update({ blocks: f.blocks });
    for (const b of f.freed) freedDays.push(`${d.id} ${b.startTime ?? ""}`.trim());
  }

  const actions = Array.isArray(r.removed.actions) ? r.removed.actions.length : 0;
  return `🗑️ Tâche « ${title} » supprimée du projet « ${data.title ?? projectId} »` +
    (actions ? ` (avec ${actions} action${actions > 1 ? "s" : ""})` : "") + "." +
    (freedDays.length
      ? ` Bloc${freedDays.length > 1 ? "s" : ""} du programme libéré${freedDays.length > 1 ? "s" : ""} : ${freedDays.join(", ")}.`
      : "");
}

async function executeUpdateActivity(
  uid: string,
  activityId: string,
  updates: {
    name?: string;
    domainId?: string;
    goalMin?: number;
    unit?: string;
    habitFreq?: number;
    habitTarget?: number;
    finalTarget?: number;
    timeContext?: string;
    splitMoments?: unknown;
    momentShares?: unknown;
    pinGoal?: boolean;
    rolling?: unknown;
    minPerHit?: unknown;
    catchUp?: unknown;
    autoTarget?: unknown;
    linkedActivityId?: string;
  }
): Promise<string> {
  const ref = db.collection(`users/${uid}/activities`).doc(activityId);
  const snap = await ref.get();
  if (!snap.exists) return `Activité introuvable : ${activityId}`;
  const currentName = snap.data()?.name ?? activityId;

  const patch: Record<string, unknown> = {};
  if (updates.name !== undefined) patch.name = updates.name;
  if (updates.domainId !== undefined) patch.domainId = updates.domainId;
  if (updates.goalMin !== undefined) patch.goalMin = Math.max(0, Math.round(updates.goalMin));
  Object.assign(patch, goalPinPatch(updates.pinGoal));
  if (updates.unit !== undefined) patch.unit = updates.unit;
  if (updates.habitFreq !== undefined) patch.habitFreq = updates.habitFreq;
  if (updates.habitTarget !== undefined) patch.habitTarget = updates.habitTarget;
  if (updates.timeContext !== undefined) {
    // Fenêtre naturelle de la routine — chaîne vide = retour à l'auto.
    patch.timeContext = updates.timeContext.trim() === "" ? null : updates.timeContext.trim();
  }
  if (updates.finalTarget !== undefined) {
    // Cap de progression : habitTarget devient le palier courant. Nouveau cap
    // = nouveau départ — l'évaluation hebdo attend une semaine pleine.
    patch.finalTarget = updates.finalTarget > 0 ? updates.finalTarget : null;
    patch.stepUpdatedWeek = null;
  }

  // Routine répartie sur plusieurs moments : [] / un seul moment = retirer.
  let splitNote = "";
  if (updates.splitMoments !== undefined) {
    const { moments, unknown } = normalizeSplitMoments(updates.splitMoments);
    patch.splitMoments = moments;
    // Même règle que la fiche « Moments » : le contexte horaire = le premier moment.
    if (moments.length && updates.timeContext === undefined) patch.timeContext = moments[0];
    const data = snap.data() ?? {};
    const target = Number(updates.habitTarget ?? data.habitTarget ?? 1);
    const freq = Number(updates.habitFreq ?? data.habitFreq ?? 0);
    // Les parts réglées ne valent que pour les moments choisis : sans nouvelles parts, retour aux parts égales.
    const shares = normalizeMomentShares(updates.momentShares, moments);
    patch.momentShares = Object.keys(shares).length ? shares : FieldValue.delete();
    splitNote = moments.length
      ? ` Répartie : ${splitLabel(target, moments, shares)}.`
      : " Plus répartie : un seul moment (son contexte horaire).";
    if (moments.length && freq !== 0) splitNote += " ⚠️ La répartition ne s'applique qu'aux routines quotidiennes.";
    if (unknown.length) splitNote += ` Moments ignorés : ${unknown.join(", ")} (miracle · matin · midi · après-midi · soir).`;
  } else if (updates.momentShares !== undefined) {
    // Parts seules : sur les moments déjà choisis.
    const data = snap.data() ?? {};
    const moments = Array.isArray(data.splitMoments) ? (data.splitMoments as string[]) : [];
    if (moments.length < 2) {
      splitNote = " ⚠️ Parts ignorées : la routine n'est pas répartie (donne aussi splitMoments).";
    } else {
      const shares = normalizeMomentShares(updates.momentShares, moments);
      patch.momentShares = Object.keys(shares).length ? shares : FieldValue.delete();
      const target = Number(updates.habitTarget ?? data.habitTarget ?? 1);
      splitNote = ` Répartie : ${splitLabel(target, moments, shares)}.`;
    }
  }

  // Activité-temps liée à une routine (chrono, « le chrono coche ») : "" = délier.
  let rhythmNote = "";
  if (updates.linkedActivityId !== undefined) {
    const linkId = String(updates.linkedActivityId ?? "").trim();
    if (linkId === "") {
      patch.linkedActivityId = null;
      rhythmNote += " Plus d'activité liée.";
    } else {
      const linkSnap = await db.collection(`users/${uid}/activities`).doc(linkId).get();
      const link = linkSnap.data();
      if (!linkSnap.exists || link?.deleted === true || link?.type === "habit") {
        return `Activité liée introuvable ou pas une activité de temps : ${linkId}. Rien n'a été modifié.`;
      }
      patch.linkedActivityId = linkId;
      rhythmNote += ` Activité liée : "${link?.name ?? linkId}".`;
    }
  }
  {
    const data = snap.data() ?? {};
    const r = rhythmPatch(
      { rolling: updates.rolling, minPerHit: updates.minPerHit, catchUp: updates.catchUp, autoTarget: updates.autoTarget },
      {
        type: data.type,
        habitFreq: updates.habitFreq ?? data.habitFreq,
        finalTarget: updates.finalTarget ?? data.finalTarget,
        linkedActivityId: patch.linkedActivityId !== undefined ? patch.linkedActivityId : data.linkedActivityId,
      },
    );
    Object.assign(patch, r.patch);
    if (r.notes.length) rhythmNote += " " + r.notes.join(" ");
    // Cible changée ici sur une routine à cible automatique : l'app attend une semaine pleine avant de la juger.
    const autoOn = patch.autoTarget !== undefined ? patch.autoTarget === true : data.autoTarget === true;
    if (updates.habitTarget !== undefined && autoOn && data.type === "habit") patch.lastTuneAt = new Date().toISOString();
  }

  await ref.update(patch);
  if (updates.finalTarget !== undefined && updates.finalTarget > 0) {
    return `✅ Activité "${currentName}" mise à jour — progression vers ${updates.finalTarget}/j, palier courant ${updates.habitTarget ?? snap.data()?.habitTarget ?? 1}/j (évalué chaque lundi sur les hits réels).`;
  }
  return `✅ Activité "${currentName}" mise à jour.${splitNote}${rhythmNote}`;
}

async function executeDeleteRoutine(uid: string, routineId: string): Promise<string> {
  const ref = db.collection(`users/${uid}/activities`).doc(routineId);
  const snap = await ref.get();
  if (!snap.exists) return `Routine introuvable : ${routineId}`;
  const title = snap.data()?.name ?? routineId;
  // Soft-delete pour que le merge Flutter respecte la suppression
  await ref.update({ deleted: true });
  return `✅ Routine "${title}" supprimée.`;
}

async function executeArchiveProject(uid: string, projectId: string, restore: boolean): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${projectId}`;
  const title = snap.data()?.title ?? projectId;
  const newStatus = restore ? "active" : "archived";
  await ref.update({ status: newStatus, updatedAt: FieldValue.serverTimestamp() });
  if (restore) return `✅ Projet "${title}" réactivé — il apparaît à nouveau dans le focus.`;
  // B5 : archiver un projet qui porte encore des séances à venir n'est pas silencieux.
  const warn = await upcomingWarning(uid, projectId, snap.data() as AnyRec);
  return `✅ Projet "${title}" mis en veille — visible dans la section Archives du web app.${warn}`;
}

async function executeDeleteProject(
  uid: string,
  projectId: string,
  deleteObjective: boolean
): Promise<string> {
  const projectRef = db.collection(`users/${uid}/projects`).doc(projectId);
  const projectSnap = await projectRef.get();

  if (!projectSnap.exists) {
    return `Projet introuvable : ${projectId}`;
  }

  const projectData = projectSnap.data() as Record<string, unknown>;
  const title = projectData.title ?? projectId;
  const objId = projectData.strategicObjectiveId as string | undefined;

  await projectRef.delete();

  if (deleteObjective && objId) {
    // Soft-delete : l'objectif est archivé, jamais supprimé physiquement.
    await db.collection(`users/${uid}/strategic_objectives`).doc(objId)
      .set({ status: "archived", updatedAt: FieldValue.serverTimestamp() }, { merge: true });
    return `✅ Projet "${title}" supprimé et son objectif stratégique archivé.`;
  }

  return `✅ Projet "${title}" supprimé.`;
}

async function executeListProjects(uid: string): Promise<string> {
  const snap = await db.collection(`users/${uid}/projects`).get();
  if (snap.empty) return "Aucun projet trouvé dans Productivitwo.";

  // Statut visible sur chaque ligne, actifs d'abord (puis pause, brouillons,
  // archivés/terminés) — sans ça il fallait un get_project par projet.
  const rank = (d: Record<string, unknown>) => {
    const status = String(d.status ?? "active");
    if (status === "active") return d.paused === true ? 1 : 0;
    return status === "draft" ? 2 : 3;
  };
  const docs = [...snap.docs].sort((a, b) => rank(a.data()) - rank(b.data()));
  const lines = docs.map((doc) => {
    const d = doc.data();
    const taskCount = (d.tasks || []).length;
    const start = d.startDate || "?";
    const end   = d.endDate   || "?";
    const domain = d.domainId ? ` · domaine:${d.domainId}` : '';
    const status = String(d.status ?? "active");
    const badge = status !== "active"
      ? ` · ${{ archived: "ARCHIVÉ", draft: "BROUILLON",
                completed: "TERMINÉ", done: "TERMINÉ" }[status] ?? status.toUpperCase()}`
      : d.paused === true ? " · EN PAUSE" : "";
    return `• [${d.id}] ${d.title} (${start} → ${end}, ${taskCount} tâche(s)${domain}${badge})`;
  });

  return `Projets Productivitwo (${snap.size}) :\n${lines.join("\n")}`;
}

async function executeGetProject(uid: string, projectId: string): Promise<string> {
  const doc = await db.collection(`users/${uid}/projects`).doc(projectId).get();
  if (!doc.exists) return `Projet introuvable : ${projectId}`;

  const d = doc.data() as Record<string, unknown>;
  // Retourner le JSON complet pour que Claude puisse le modifier
  return JSON.stringify(d, null, 2);
}

async function executePushGantt(
  uid: string,
  input: PushGanttBody,
  // draftOnCreate : le cycle ORION autonome crée en brouillon (l'IA propose,
  // l'utilisateur dispose) ; le chemin MCP conversationnel crée ACTIF — le
  // user vient de le demander, un draft invisible dans activeProjects avait
  // été pris pour un bug (test connecteur 2026-09).
  opts?: { source?: string; originIdeas?: { text: string; date: string }[];
           draftOnCreate?: boolean }
): Promise<string> {
  const { project, strategicObjective } = input;

  let pickedProject: Record<string, unknown>;
  let pickedSO: Record<string, unknown> | undefined;
  try {
    pickedProject = pickProject(project);
    if (strategicObjective) pickedSO = pickStrategicObjective(strategicObjective);
  } catch (e) {
    return `❌ Payload invalide : ${e instanceof Error ? e.message : String(e)}`;
  }

  let strategicObjectiveId: string | undefined;
  if (strategicObjective && pickedSO) {
    const objId = strategicObjective.id || uuidv4();
    strategicObjectiveId = objId;
    await db.collection(`users/${uid}/strategic_objectives`).doc(objId).set(
      { ...pickedSO, id: objId, status: "active", updatedAt: FieldValue.serverTimestamp(), createdAt: FieldValue.serverTimestamp() },
      { merge: true }
    );
  }

  const projectId = project.id || uuidv4();
  await db.collection(`users/${uid}/projects`).doc(projectId).set(
    {
      ...pickedProject,
      id: projectId,
      createdBy: uid,
      sourceType: "claude_mcp",
      // source = origine fonctionnelle : "orion" pour les projets auto-créés depuis
      // les idées (style visuel distinct), sinon laissé tel quel (défaut UI = "user").
      ...(opts?.source ? { source: opts.source } : {}),
      ...(opts?.originIdeas && opts.originIdeas.length
        ? { originIdeas: FieldValue.arrayUnion(...opts.originIdeas) }
        : {}),
      // Création → actif (draft seulement si demandé) ; update → statut intact.
      ...(project.id ? {} : { status: opts?.draftOnCreate ? "draft" : "active" }),
      ...(strategicObjectiveId ? { strategicObjectiveId } : {}),
      updatedAt: FieldValue.serverTimestamp(),
      createdAt: FieldValue.serverTimestamp(),
    },
    { merge: true }
  );

  if (strategicObjectiveId) {
    await db.collection(`users/${uid}/strategic_objectives`).doc(strategicObjectiveId)
      .update({ projectIds: FieldValue.arrayUnion(projectId) });
  }

  const isUpdate = !!project.id;
  // B7 : à la création, signaler un projet actif au titre proche sur la même période.
  let dupWarning = "";
  if (!isUpdate) {
    try {
      const all = (await loadAuditProjects(uid)).filter((p) => p.status === "active" && !p.paused && p.id !== projectId);
      const me = toAuditProject(projectId, { ...pickedProject, status: "active" });
      const twins = similarProjects(me, all);
      if (twins.length) {
        dupWarning = `⚠️ Doublon possible : ${twins.map((t) => `« ${t.title} » (${t.id})`).join(", ")} couvre la même période avec un titre proche. ` +
          `Si c'est le même projet, fusionne (déplace les tâches puis archive_project) ou rattache l'un à l'autre (update_project parentProjectId).\n`;
      }
    } catch { /* la détection ne doit jamais bloquer la création */ }
  }
  const pickedPhaseIds = new Set(
    ((pickedProject.phases as Array<Record<string, unknown>>) ?? []).map((p) => String(p.id)));
  const unphased = ((pickedProject.tasks as Array<Record<string, unknown>>) ?? [])
    .filter((t) => pickedPhaseIds.size > 0 && !pickedPhaseIds.has(String(t.phaseId ?? "")));
  const phaseWarning = unphased.length
    ? `⚠️ ${unphased.length} tâche(s) sans phase (groupLabel ≠ libellé d'une phase) : ` +
      `${unphased.slice(0, 5).map((t) => `« ${t.title} »`).join(", ")}${unphased.length > 5 ? "…" : ""}. ` +
      `Reprends-les avec update_task {phaseId: <libellé ou id de phase>}.\n`
    : "";
  const descLen = (project.description ?? "").length;
  const verboseWarning = descLen > 600
    ? `⚠️ Description longue (${descLen} caractères) — la fiche la tronque à 4 lignes. ` +
      `Déplace le détail dans un document du projet (save_document, category 'notes').\n`
    : "";
  const statusLine = isUpdate
    ? ""
    : `• statut : ${opts?.draftOnCreate
        ? "brouillon (à valider dans l'app)" : "actif"}\n`;
  const styleAdvice = titleAdvice(
    ((pickedProject.tasks as Array<Record<string, unknown>>) ?? []).flatMap((t) => [
      { title: String(t.title ?? ""), kind: "task" as const, interventionRole: (t.interventionRole as string | undefined) ?? null },
      ...(((t.actions as Array<Record<string, unknown>>) ?? []).map((a) => ({ title: String(a.title ?? ""), kind: "action" as const }))),
    ]));
  return (
    `✅ Projet "${project.title}" ${isUpdate ? "mis à jour" : "créé"} dans Productivitwo !\n` +
    verboseWarning + phaseWarning + dupWarning +
    `• ${(project.tasks || []).length} tâche(s) · ${(project.phases || []).length} phase(s)\n` +
    statusLine +
    `• Voir sur : https://app.productivitwo.com\n` +
    `• projectId : ${projectId}` + styleAdvice
  );
}


async function executeAddTask(
  uid: string,
  projectId: string,
  task: ProjectTask
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${projectId}`;

  let newTask: Record<string, unknown>;
  try {
    newTask = pickTask(task as unknown as Record<string, unknown>);
  } catch (e) {
    return `❌ Tâche invalide : ${e instanceof Error ? e.message : String(e)}`;
  }
  // phaseId par libellé (ou groupLabel) : voir phase_resolve.ts.
  const phases = ((snap.data() as Record<string, unknown>).phases as Array<Record<string, unknown>>) ?? [];
  const res = resolvePhaseIds(phases, [newTask]);
  newTask = res.tasks[0];
  const phaseNote = res.unknown.length
    ? ` ⚠️ phaseId « ${res.unknown[0]} » inconnu — tâche sans phase (libellés : ${phases.map((p) => p.label).join(", ")}).`
    : phases.length > 0 && !newTask.phaseId ? " ⚠️ sans phase (passe phaseId = libellé ou id d'une phase)." : "";

  // arrayUnion est atomique et ne nécessite pas de lire/réécrire le tableau entier
  await ref.update({
    tasks: FieldValue.arrayUnion(newTask),
    updatedAt: FieldValue.serverTimestamp(),
  });
  const styleAdvice = titleAdvice([
    { title: String(newTask.title ?? ""), kind: "task", interventionRole: (newTask.interventionRole as string | undefined) ?? null },
    ...(((newTask.actions as Array<Record<string, unknown>>) ?? []).map((a) => ({ title: String(a.title ?? ""), kind: "action" as const }))),
  ]);
  return `✅ Tâche "${newTask.title}" ajoutée au projet (id: ${newTask.id}).${phaseNote}${styleAdvice}`;
}

async function executeUpdateTask(
  uid: string,
  projectId: string,
  taskId: string,
  updates: Partial<Omit<ProjectTask, "id">>
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${projectId}`;

  const data = snap.data() as Record<string, unknown>;
  // Sanitize Timestamps → ISO strings pour éviter les erreurs de re-sérialisation
  const rawTasks = (data.tasks || []) as Array<Record<string, unknown>>;
  let interventionNote = "";
  let tasks = rawTasks.map((t) => JSON.parse(JSON.stringify(t, (_k, v) =>
    v && typeof v === "object" && typeof v.toDate === "function"
      ? v.toDate().toISOString()
      : v
  )));
  const idx = tasks.findIndex((t) => t.id === taskId);
  if (idx === -1) return `Tâche introuvable : ${taskId}`;

  try {
    const patch: Record<string, unknown> = {};
    if (updates.title      !== undefined) patch.title      = clampStr(updates.title, 200, "title");
    if (updates.description !== undefined) {
      const d = clampStr(updates.description, 5000, "description");
      patch.description = d.trim() ? d : null;
    }
    if (updates.startDate  !== undefined) { assertDate(updates.startDate, "startDate"); patch.startDate = updates.startDate; }
    if (updates.endDate    !== undefined) { assertDate(updates.endDate,   "endDate");   patch.endDate   = updates.endDate; }
    if (updates.status     !== undefined) {
      if (!TASK_STATUSES.has(updates.status)) throw new Error(`status invalide : "${updates.status}"`);
      patch.status = updates.status;
    }
    if (updates.phaseId     !== undefined) {
      const phases = (data.phases as Array<Record<string, unknown>>) ?? [];
      const r = resolvePhaseIds(phases, [{ phaseId: updates.phaseId }]);
      if (r.unknown.length) {
        throw new Error(`phaseId inconnu : "${updates.phaseId}" (phases : ${phases.map((p) => `${p.label} = ${p.id}`).join(" · ") || "aucune"})`);
      }
      patch.phaseId = r.tasks[0].phaseId;
    }
    if (updates.groupLabel  !== undefined) patch.groupLabel = updates.groupLabel;
    if (updates.isMilestone !== undefined) patch.isMilestone = updates.isMilestone;
    if (updates.color       !== undefined) patch.color      = updates.color;
    if (updates.barLabel    !== undefined) patch.barLabel   = updates.barLabel;
    // null = effacer l'estimation (retour au défaut de l'app).
    if (updates.estimatedMin !== undefined) {
      patch.estimatedMin = estimatedMinOrUndefined(updates.estimatedMin) ?? null;
    }
    if (updates.actions     !== undefined) {
      // Remplace les sous-actions, mais préserve l'état done par match de titre
      // pour ne pas perdre la progression de l'utilisateur en cas de simple
      // renommage ou réordonnancement.
      const rawActions = Array.isArray(updates.actions) ? updates.actions : [];
      const oldActions = (tasks[idx].actions as Array<Record<string, unknown>>) ?? [];
      const oldByTitle: Record<string, {
        done: boolean; doneAt: string | null; id?: string;
        linkedActivityId: string | null; context: string | null;
        contexts: string[]; estimatedMin: number | null; dueDate: string | null; focusDate: string | null;
        focusSetAt: string | null;
        checklist: Array<Record<string, unknown>>;
      }> = {};
      for (const a of oldActions) {
        const t = (a.title as string) ?? "";
        if (t) {
          oldByTitle[t] = {
            done: (a.done as boolean) ?? false,
            doneAt: (a.doneAt as string) ?? null,
            id: a.id as string | undefined,
            linkedActivityId: (a.linkedActivityId as string) ?? null,
            context: (a.context as string) ?? null,
            contexts: Array.isArray(a.contexts) ? (a.contexts as string[]) : [],
            estimatedMin: estimatedMinOrUndefined(a.estimatedMin) ?? null,
            dueDate: typeof a.dueDate === "string" && a.dueDate ? a.dueDate : null,
            focusDate: typeof a.focusDate === "string" && a.focusDate ? a.focusDate : null,
            focusSetAt: typeof a.focusSetAt === "string" && a.focusSetAt ? a.focusSetAt : null,
            checklist: Array.isArray(a.checklist)
              ? (a.checklist as Array<Record<string, unknown>>) : [],
          };
        }
      }
      patch.actions = rawActions.map((a: unknown) => {
        const obj = typeof a === "object" && a !== null ? a as Record<string, unknown> : null;
        const title = typeof a === "string"
          ? a
          : (obj && "title" in obj ? String(obj.title) : "");
        const previous = oldByTitle[title];
        const focusDate = obj && "focusDate" in obj
          ? (actionDueDate(obj.focusDate, "action.focusDate") ?? null)
          : previous?.focusDate ?? null;
        // Parole tenue : l'heure à laquelle le jour visé a été posé.
        const focusSetAt = !focusDate ? null
          : focusDate === previous?.focusDate ? (previous?.focusSetAt ?? null) : new Date().toISOString();
        return withBothContexts({
          id: previous?.id ?? uuidv4(),
          title,
          done: previous?.done ?? false,
          doneAt: previous?.doneAt ?? null,
          createdAt: new Date().toISOString(),
          // Préserve le lien chrono et le contexte GTD d'une action conservée
          // (le payload peut aussi poser linkedActivityId/context explicites).
          linkedActivityId:
            (obj?.linkedActivityId as string | undefined) ??
            previous?.linkedActivityId ?? null,
          context: (obj?.context as string | undefined) ?? previous?.context ?? null,
          contexts: Array.isArray(obj?.contexts)
            ? (obj?.contexts as string[])
            : previous?.contexts ?? [],
          estimatedMin: estimatedMinOrUndefined(obj?.estimatedMin)
            ?? previous?.estimatedMin
            ?? defaultEstimateFor(title, Array.isArray(obj?.contexts) ? (obj!.contexts as unknown[]) : []),
          // Échéance propre fournie (null / "" = effacer) ; sinon celle conservée.
          dueDate: obj && "dueDate" in obj
            ? (actionDueDate(obj.dueDate, "action.dueDate") ?? null)
            : previous?.dueDate ?? null,
          // Jour visé fourni (null / "" = retirer) ; sinon celui conservé.
          focusDate,
          ...(focusSetAt ? { focusSetAt } : {}),
          // Checklist fournie → normalisée ; sinon celle de l'action conservée.
          checklist: Array.isArray(obj?.checklist)
            ? normalizeChecklist(obj!.checklist as unknown[])
            : previous?.checklist ?? [],
        });
      });
    }
    tasks[idx] = { ...tasks[idx], ...patch };
    // Rattachement à une intervention (spec 2026-10) : "" = détacher ; un rôle
    // principal déjà tenu = refus nommant la tâche en place ; dates intactes.
    const u = updates as Record<string, unknown>;
    if (u.interventionId !== undefined) {
      const r = attachTask(tasks, sanitizeTasks(data.interventions), taskId,
        String(u.interventionId ?? ""), u.interventionRole as string | undefined);
      tasks = r.tasks;
      interventionNote = ` · ${r.note}`;
    } else if (u.interventionRole !== undefined && tasks[idx].interventionId) {
      const r = attachTask(tasks, sanitizeTasks(data.interventions), taskId,
        String(tasks[idx].interventionId), u.interventionRole as string);
      tasks = r.tasks;
      interventionNote = ` · rôle ${u.interventionRole}`;
    }
  } catch (e) {
    return `❌ Mise à jour invalide : ${e instanceof Error ? e.message : String(e)}`;
  }

  await ref.update({ tasks, updatedAt: FieldValue.serverTimestamp() });
  const styleAdvice = titleAdvice([
    { title: String(tasks[idx].title ?? ""), kind: "task", interventionRole: (tasks[idx].interventionRole as string | undefined) ?? null },
    ...(((tasks[idx].actions as Array<Record<string, unknown>>) ?? []).map((a) => ({ title: String(a.title ?? ""), kind: "action" as const }))),
  ]);
  return `✅ Tâche "${tasks[idx].title}" mise à jour.${interventionNote}${styleAdvice}`;
}

async function executeMarkActionDone(
  uid: string,
  projectId: string,
  taskId: string,
  actionId: string,
  done: boolean
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${projectId}`;

  const data = snap.data() as Record<string, unknown>;
  // Sanitize Timestamps → ISO strings pour éviter les erreurs de re-sérialisation
  const rawTasks = (data.tasks || []) as Array<Record<string, unknown>>;
  const tasks = rawTasks.map((t) => JSON.parse(JSON.stringify(t, (_k, v) =>
    v && typeof v === "object" && typeof v.toDate === "function"
      ? v.toDate().toISOString()
      : v
  )));

  const taskIdx = tasks.findIndex((t) => t.id === taskId);
  if (taskIdx === -1) return `Tâche introuvable : ${taskId}`;

  const actions = ((tasks[taskIdx].actions as Array<Record<string, unknown>>) ?? []).slice();
  const actionIdx = actions.findIndex((a) => a.id === actionId);
  if (actionIdx === -1) return `Sous-action introuvable : ${actionId}`;

  const actionTitle = (actions[actionIdx].title as string) ?? actionId;
  const wasDone = actions[actionIdx].done === true;
  if (wasDone === done) {
    return `✅ Sous-action "${actionTitle}" déjà ${done ? "faite" : "ouverte"} — inchangée.`;
  }
  actions[actionIdx] = {
    ...actions[actionIdx],
    done,
    doneAt: done ? new Date().toISOString() : null,
  };
  tasks[taskIdx] = { ...tasks[taskIdx], actions };

  await ref.update({ tasks, updatedAt: FieldValue.serverTimestamp() });
  return `✅ Sous-action "${actionTitle}" ${done ? "marquée faite" : "rouverte"}.`;
}

// Coche/décoche un item de checklist. Règle d'achèvement : tous les items
// cochés → l'action passe faite ; décocher un item d'une action faite la rouvre.
async function executeMarkChecklistItem(
  uid: string,
  projectId: string,
  taskId: string,
  actionId: string,
  itemId: string,
  done: boolean
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${projectId}`;
  const data = snap.data() as Record<string, unknown>;
  const rawTasks = (data.tasks || []) as Array<Record<string, unknown>>;
  const tasks = rawTasks.map((t) => JSON.parse(JSON.stringify(t, (_k, v) =>
    v && typeof v === "object" && typeof v.toDate === "function"
      ? v.toDate().toISOString()
      : v
  )));
  const taskIdx = tasks.findIndex((t) => t.id === taskId);
  if (taskIdx === -1) return `Tâche introuvable : ${taskId}`;
  const actions = ((tasks[taskIdx].actions as Array<Record<string, unknown>>) ?? []).slice();
  const actionIdx = actions.findIndex((a) => a.id === actionId);
  if (actionIdx === -1) return `Sous-action introuvable : ${actionId}`;
  const items = (Array.isArray(actions[actionIdx].checklist)
    ? (actions[actionIdx].checklist as Array<Record<string, unknown>>) : []).slice();
  const itemIdx = items.findIndex((c) => c.id === itemId);
  if (itemIdx === -1) return `Item de checklist introuvable : ${itemId}`;
  const now = new Date().toISOString();
  items[itemIdx] = { ...items[itemIdx], done, doneAt: done ? now : null };
  const allDone = items.length > 0 && items.every((c) => c.done === true);
  const wasDone = actions[actionIdx].done === true;
  const action: Record<string, unknown> = { ...actions[actionIdx], checklist: items };
  let note = "";
  if (allDone && !wasDone) {
    action.done = true; action.doneAt = now;
    note = " · tous les items cochés → action marquée faite";
  } else if (!done && wasDone) {
    action.done = false; action.doneAt = null;
    note = " · action rouverte";
  }
  actions[actionIdx] = action;
  tasks[taskIdx] = { ...tasks[taskIdx], actions };
  await ref.update({ tasks, updatedAt: FieldValue.serverTimestamp() });
  const title = (items[itemIdx].title as string) ?? itemId;
  const n = items.filter((c) => c.done === true).length;
  return `✅ Item "${title}" ${done ? "coché" : "décoché"} (${n}/${items.length})${note}.`;
}

// Associe une sous-action de tâche (TaskAction) à une activité-temps : pose
// linkedActivityId → le chrono lancé depuis cette action est ciblé (la session
// pointe dessus). À proposer quand une action n'est pas déjà liée et qu'une
// activité-temps du même domaine existe.
async function executeLinkActionToActivity(
  uid: string,
  projectId: string,
  taskId: string,
  actionId: string,
  activityId: string
): Promise<string> {
  const actSnap = await db.collection(`users/${uid}/activities`).doc(activityId).get();
  if (!actSnap.exists) return `Activité introuvable : ${activityId}`;
  const actData = actSnap.data() as Record<string, unknown>;
  if (actData.deleted === true) return `Activité supprimée : ${activityId}`;
  if (actData.type !== "time") return `L'activité "${actData.name ?? activityId}" n'est pas une activité-temps — impossible de chronométrer une action dessus.`;

  const ref = db.collection(`users/${uid}/projects`).doc(projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${projectId}`;
  const data = snap.data() as Record<string, unknown>;
  const rawTasks = (data.tasks || []) as Array<Record<string, unknown>>;
  const tasks = rawTasks.map((t) => JSON.parse(JSON.stringify(t, (_k, v) =>
    v && typeof v === "object" && typeof v.toDate === "function" ? v.toDate().toISOString() : v
  )));

  const taskIdx = tasks.findIndex((t) => t.id === taskId);
  if (taskIdx === -1) return `Tâche introuvable : ${taskId}`;
  const actions = ((tasks[taskIdx].actions as Array<Record<string, unknown>>) ?? []).slice();
  const actionIdx = actions.findIndex((a) => a.id === actionId);
  if (actionIdx === -1) return `Sous-action introuvable : ${actionId}`;

  actions[actionIdx] = { ...actions[actionIdx], linkedActivityId: activityId };
  tasks[taskIdx] = { ...tasks[taskIdx], actions };
  await ref.update({ tasks, updatedAt: FieldValue.serverTimestamp() });

  const actionTitle = (actions[actionIdx].title as string) ?? actionId;
  return `🔗 Action "${actionTitle}" liée à l'activité "${actData.name ?? activityId}" — le chrono lancé dessus sera ciblé.`;
}

// ── Estimé vs réel : temps passé (chrono ciblé) et calibration ───────────────

type TimeInsights = {
  days: number;
  entries: TimeEntry[];
  measuredEntries: TimeEntry[];
  calibration: Calibration;
};

async function loadTimeInsights(uid: string, days: number): Promise<TimeInsights> {
  const sinceMs = Date.now() - days * 86400000;
  // Les sessions remontent 60 j avant la fenêtre : une action terminée dans la
  // période a pu être commencée avant.
  const sessionsSince = new Date(sinceMs - 60 * 86400000).toISOString();
  const [projSnap, actSnap, sessSnap] = await Promise.all([
    db.collection(`users/${uid}/projects`).get(),
    db.collection(`users/${uid}/activities`).get(),
    db.collection(`users/${uid}/sessions`).where("startAt", ">=", sessionsSince).get(),
  ]);
  const entries = timeEntries(
    projSnap.docs.map((d) => ({ ...d.data(), id: d.data().id ?? d.id })),
    actSnap.docs.map((d) => ({ ...d.data(), id: d.data().id ?? d.id })),
    liveSessionDocs(sessSnap).map((d) => d.data()),
  );
  const measuredEntries = measured(entries, sinceMs);
  return { days, entries, measuredEntries, calibration: calibrate(measuredEntries) };
}

function entryLine(e: TimeEntry, withRef: boolean): string {
  const est = e.estimatedMin === null ? "sans estimation" : `estimé ${fmtMinutes(e.estimatedMin)}`;
  const ratio = e.estimatedMin ? ` (${fmtFactor(Math.round((e.spentMin / e.estimatedMin) * 100) / 100)})` : "";
  const ctx = e.contexts.length ? ` · ${e.contexts.join(" ")}` : "";
  return `- « ${e.title} » (${e.holder}) : ${est} · réel ${fmtMinutes(e.spentMin)}${ratio}${ctx}` +
    (withRef ? ` [${refLabel(e.ref)}]` : "");
}

async function executeEstimateAccuracy(uid: string, args: { days?: number; limit?: number }): Promise<string> {
  const days = Math.min(365, Math.max(7, Math.round(args.days ?? 90)));
  const limit = Math.min(50, Math.max(1, Math.round(args.limit ?? 15)));
  const ti = await loadTimeInsights(uid, days);
  const c = ti.calibration;
  const recent = [...ti.measuredEntries]
    .sort((a, b) => (b.doneAt ?? "").localeCompare(a.doneAt ?? ""))
    .slice(0, limit);
  const over = overBudget(ti.entries).slice(0, limit);
  const unest = workedUnestimated(ti.entries).slice(0, limit);
  const doneTasks = ti.entries.filter((e) =>
    e.ref.kind === "task" && e.done && e.estimatedMin !== null && e.spentMin > 0);
  const lines = [
    `⏱️ ESTIMÉ vs RÉEL — ${days} derniers jours`,
    `Temps réel = chrono ciblé sur l'action (sessions). Les blocs cochés sans chrono ne comptent pas.`,
    ``,
    calibrationHeadline(c),
    `→ ${adviceLine(c)}`,
  ];
  if (c.byContext.length) {
    lines.push(`Par contexte (≥ 3 mesures) : ${c.byContext.map((x) => `${x.context} ${fmtFactor(x.factor)} (${x.n})`).join(" · ")}`);
  }
  if (c.byHolder.length) {
    lines.push(`Par projet/activité (≥ 3 mesures) : ${c.byHolder.map((x) => `${x.holder} ${fmtFactor(x.factor)} (${x.n})`).join(" · ")}`);
  }
  if (doneTasks.length) {
    lines.push(``, `Tâches terminées (estimation de tâche vs temps chronométré sur la tâche) :`, ...doneTasks.slice(0, limit).map((e) => entryLine(e, false)));
  }
  lines.push(``, `Mesures récentes :`, ...(recent.length ? recent.map((e) => entryLine(e, false)) : ["- (aucune)"]));
  if (over.length) {
    lines.push(``, `En cours, déjà au-delà de l'estimation (réestimer le reste via update_action) :`, ...over.map((e) => entryLine(e, true)));
  }
  if (unest.length) {
    lines.push(``, `Travaillées sans estimation (poser estimatedMin via update_action) :`, ...unest.map((e) => entryLine(e, true)));
  }
  return lines.join("\n");
}

/** Bloc compact pour plan_day : facteur + consignes d'estimation. */
async function planDayTimeBlock(uid: string): Promise<string[]> {
  try {
    const ti = await loadTimeInsights(uid, 90);
    const c = ti.calibration;
    const over = overBudget(ti.entries).slice(0, 5);
    const unest = workedUnestimated(ti.entries).slice(0, 5);
    return [
      ``,
      `── ESTIMÉ vs RÉEL (90 j, chrono ciblé) ──`,
      calibrationHeadline(c),
      `→ ${adviceLine(c)}`,
      ...(c.byContext.length
        ? [`Par contexte : ${c.byContext.map((x) => `${x.context} ${fmtFactor(x.factor)}`).join(" · ")}`]
        : []),
      ...(over.length ? [`Déjà au-delà de l'estimation :`, ...over.map((e) => entryLine(e, true))] : []),
      ...(unest.length ? [`Travaillées sans estimation :`, ...unest.map((e) => entryLine(e, true))] : []),
    ];
  } catch {
    return [];
  }
}

// ── Modifier / supprimer UNE action (projet ou activité) ─────────────────────

type UpdateActionArgs = {
  activityId?: string; projectId?: string; taskId?: string; actionId: string;
  title?: string; contexts?: string[]; addContexts?: string[]; removeContexts?: string[];
  estimatedMin?: number; clearEstimate?: boolean; dueDate?: string; clearDueDate?: boolean;
  focusDate?: string; clearFocusDate?: boolean;
  note?: string; clearNote?: boolean;
  linkedActivityId?: string;
  done?: boolean; delete?: boolean;
};

/** B4 : plusieurs retouches d'actions en UN appel (un seul tick de rate limit).
 *  Chaque entrée = les arguments d'update_action ; les erreurs n'arrêtent pas le lot. */
async function executeUpdateActions(uid: string, args: { updates?: UpdateActionArgs[] }): Promise<string> {
  const list = Array.isArray(args.updates) ? args.updates : [];
  if (!list.length) return "❌ updates[] requis (1 à 50 entrées, mêmes champs qu'update_action).";
  if (list.length > 50) return `❌ 50 entrées max par appel (${list.length} reçues) — découpe en plusieurs lots.`;
  const out: string[] = [];
  let ok = 0;
  for (const [i, u] of list.entries()) {
    try {
      const r = await executeUpdateAction(uid, u);
      if (r.startsWith("✏️") || r.startsWith("🗑") || r.includes("rien à changer")) ok++;
      out.push(`${i + 1}. ${r}`);
    } catch (e) {
      out.push(`${i + 1}. ❌ ${e instanceof Error ? e.message : String(e)}`);
    }
  }
  return `📦 Lot de ${list.length} retouche(s) — ${ok} appliquée(s) :\n${out.join("\n")}`;
}

async function executeUpdateAction(uid: string, args: UpdateActionArgs): Promise<string> {
  if (!args.actionId) return "actionId requis.";
  const own = !!args.activityId;
  if (!own && !(args.projectId && args.taskId)) {
    return "Cible requise : activityId (action propre) OU projectId + taskId (sous-action de projet).";
  }
  const patch: ActionPatch = {};
  if (args.title !== undefined) patch.title = args.title;
  if (args.contexts !== undefined) patch.contexts = args.contexts;
  if (args.addContexts !== undefined) patch.addContexts = args.addContexts;
  if (args.removeContexts !== undefined) patch.removeContexts = args.removeContexts;
  if (args.clearEstimate === true) patch.estimatedMin = null;
  else if (args.estimatedMin !== undefined) patch.estimatedMin = args.estimatedMin;
  if (args.clearDueDate === true) patch.dueDate = null;
  else if (args.dueDate !== undefined) patch.dueDate = args.dueDate;
  if (args.clearFocusDate === true) patch.focusDate = null;
  else if (args.focusDate !== undefined) patch.focusDate = args.focusDate;
  if (args.clearNote === true) patch.note = null;
  else if (args.note !== undefined) patch.note = args.note;
  if (args.done !== undefined) patch.done = args.done;
  if (args.linkedActivityId !== undefined) {
    if (own) return "linkedActivityId ne s'applique qu'aux sous-actions de projet (une action propre est déjà portée par son activité).";
    patch.linkedActivityId = args.linkedActivityId;
  }
  if (patch.linkedActivityId) {
    const actSnap = await db.collection(`users/${uid}/activities`).doc(patch.linkedActivityId).get();
    const actData = actSnap.exists ? (actSnap.data() as Record<string, unknown>) : null;
    if (!actData || actData.deleted === true) return `Activité introuvable : ${patch.linkedActivityId}`;
    if (actData.type !== "time") return `L'activité "${actData.name ?? patch.linkedActivityId}" n'est pas une activité-temps.`;
  }
  const sanitize = (v: unknown) => JSON.parse(JSON.stringify(v, (_k, x) =>
    x && typeof x === "object" && typeof x.toDate === "function" ? x.toDate().toISOString() : x));
  const summary = (title: string, changes: string[], holder: string) =>
    (changes.length
      ? `✏️ « ${title} » (${holder}) : ${changes.join(" · ")}.`
      : `« ${title} » (${holder}) : rien à changer.`) +
    (patch.title !== undefined ? titleAdvice([{ title: patch.title, kind: "action" }]) : "");

  if (own) {
    const ref = db.collection(`users/${uid}/activities`).doc(args.activityId as string);
    const snap = await ref.get();
    if (!snap.exists) return `Activité introuvable : ${args.activityId}`;
    const data = snap.data() as Record<string, unknown>;
    if (data.deleted === true) return `Activité supprimée : ${args.activityId}`;
    const list = sanitize(Array.isArray(data.ownActions) ? data.ownActions : []) as Array<Record<string, unknown>>;
    const idx = list.findIndex((a) => a.id === args.actionId);
    if (idx === -1) return `Action propre introuvable : ${args.actionId}`;
    const title = (list[idx].title as string) ?? args.actionId;
    const holder = `activité ${data.name ?? args.activityId}`;
    if (args.delete === true) {
      list.splice(idx, 1);
      await ref.update({ ownActions: list });
      return `🗑️ Action propre « ${title} » supprimée (${holder}).`;
    }
    const r = applyActionPatch(list[idx], patch);
    if (r.changes.length === 0) return summary(title, [], holder);
    list[idx] = r.action;
    await ref.update({ ownActions: list });
    return summary(title, r.changes, holder);
  }

  const ref = db.collection(`users/${uid}/projects`).doc(args.projectId as string);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${args.projectId}`;
  const data = snap.data() as Record<string, unknown>;
  const tasks = sanitize(Array.isArray(data.tasks) ? data.tasks : []) as Array<Record<string, unknown>>;
  const taskIdx = tasks.findIndex((t) => t.id === args.taskId);
  if (taskIdx === -1) return `Tâche introuvable : ${args.taskId}`;
  const actions = ((tasks[taskIdx].actions as Array<Record<string, unknown>>) ?? []).slice();
  const actionIdx = actions.findIndex((a) => a.id === args.actionId);
  if (actionIdx === -1) return `Sous-action introuvable : ${args.actionId}`;
  const title = (actions[actionIdx].title as string) ?? args.actionId;
  const holder = `${data.title ?? args.projectId} › ${tasks[taskIdx].title ?? args.taskId}`;
  if (args.delete === true) {
    actions.splice(actionIdx, 1);
    tasks[taskIdx] = { ...tasks[taskIdx], actions };
    await ref.update({ tasks, updatedAt: FieldValue.serverTimestamp() });
    return `🗑️ Sous-action « ${title} » supprimée (${holder}).`;
  }
  const r = applyActionPatch(actions[actionIdx], patch);
  if (r.changes.length === 0) return summary(title, [], holder);
  actions[actionIdx] = r.action;
  tasks[taskIdx] = { ...tasks[taskIdx], actions };
  await ref.update({ tasks, updatedAt: FieldValue.serverTimestamp() });
  return summary(title, r.changes, holder);
}

// ── Contextes GTD : list / add / rename / delete ─────────────────────────────

async function executeManageContexts(
  uid: string,
  args: { action: string; context?: string; newContext?: string; detach?: boolean }
): Promise<string> {
  const metaRef = db.doc(`users/${uid}/data/meta`);
  const metaSnap = await metaRef.get();
  const meta = (metaSnap.exists ? metaSnap.data() : {}) as Record<string, unknown>;
  const customs = (Array.isArray(meta.customContexts) ? meta.customContexts : [])
    .filter((c): c is string => typeof c === "string" && c.trim() !== "")
    .filter((c) => !DEFAULT_GTD_CONTEXTS.includes(c));
  const known = [...DEFAULT_GTD_CONTEXTS, ...customs];

  // Toutes les actions : projets (tâches) + activités (actions propres).
  const [projSnap, actSnap] = await Promise.all([
    db.collection(`users/${uid}/projects`).get(),
    db.collection(`users/${uid}/activities`).get(),
  ]);
  const projectDocs = projSnap.docs.map((d) => ({ ref: d.ref, data: d.data() as Record<string, unknown> }));
  const activityDocs = actSnap.docs
    .map((d) => ({ ref: d.ref, data: d.data() as Record<string, unknown> }))
    .filter((d) => d.data.deleted !== true);
  const tasksOf = (p: Record<string, unknown>) =>
    (Array.isArray(p.tasks) ? p.tasks : []) as Array<Record<string, unknown>>;
  const actionsOf = (t: Record<string, unknown>) =>
    (Array.isArray(t.actions) ? t.actions : []) as Array<Record<string, unknown>>;
  const ownOf = (a: Record<string, unknown>) =>
    (Array.isArray(a.ownActions) ? a.ownActions : []) as Array<Record<string, unknown>>;
  const plural = (n: number, s: string) => `${n} ${s}${n > 1 ? "s" : ""}`;

  if (args.action === "list") {
    const usage = new Map<string, ContextUsage>();
    for (const p of projectDocs) {
      if (p.data.status === "archived" || p.data.status === "deleted") continue;
      for (const t of tasksOf(p.data)) countContextUsage(actionsOf(t), usage);
    }
    for (const a of activityDocs) countContextUsage(ownOf(a.data), usage);
    const line = (c: string) => {
      const u = usage.get(c) ?? { open: 0, done: 0 };
      return `- ${c} — ${plural(u.open, "ouverte")}, ${plural(u.done, "faite")}`;
    };
    const orphans = [...usage.keys()].filter((c) => !known.includes(c)).sort();
    return [
      `🏷️ CONTEXTES GTD (${known.length})`,
      ``,
      `Par défaut (fixes) :`,
      ...DEFAULT_GTD_CONTEXTS.map(line),
      ``,
      `Personnalisés (${customs.length}) :`,
      ...(customs.length ? customs.map(line) : ["- (aucun)"]),
      ...(orphans.length
        ? [``, `Orphelins (portés par des actions mais absents de la liste — add pour les réintégrer, rename pour les fusionner) :`, ...orphans.map(line)]
        : []),
    ].join("\n");
  }

  const ctx = normalizeContext(args.context);
  if (!ctx) return "Contexte requis (ex. @atelier).";

  if (args.action === "add") {
    if (known.includes(ctx)) return `Le contexte ${ctx} existe déjà.`;
    await metaRef.set({ customContexts: FieldValue.arrayUnion(ctx) }, { merge: true });
    return `✅ Contexte ${ctx} créé. Il apparaît dans « Je suis… » et sur les actions dès la prochaine synchro.`;
  }

  if (DEFAULT_GTD_CONTEXTS.includes(ctx)) {
    return `${ctx} est un contexte par défaut : il ne se renomme ni ne se supprime.`;
  }

  // Propagation sur toutes les actions (projets + activités), un write par doc touché.
  const propagate = async (
    fn: (actions: Array<Record<string, unknown>>) => { actions: Array<Record<string, unknown>>; changed: number },
  ) => {
    let changedActions = 0;
    let changedDocs = 0;
    const batch = db.batch();
    for (const p of projectDocs) {
      let touched = 0;
      const tasks = tasksOf(p.data).map((t) => {
        const r = fn(actionsOf(t));
        if (r.changed === 0) return t;
        touched += r.changed;
        return { ...t, actions: r.actions };
      });
      if (touched > 0) {
        batch.update(p.ref, { tasks, updatedAt: FieldValue.serverTimestamp() });
        changedActions += touched;
        changedDocs++;
      }
    }
    for (const a of activityDocs) {
      const r = fn(ownOf(a.data));
      if (r.changed === 0) continue;
      batch.update(a.ref, { ownActions: r.actions });
      changedActions += r.changed;
      changedDocs++;
    }
    if (changedDocs > 0) await batch.commit();
    return { changedActions, changedDocs };
  };

  if (args.action === "rename") {
    const to = normalizeContext(args.newContext);
    if (!to) return "Nouveau nom requis (newContext).";
    if (to === ctx) return "Même nom : rien à faire.";
    const isCustom = customs.includes(ctx);
    const nextCustoms = [...new Set(customs.map((c) => (c === ctx ? to : c)))]
      .filter((c) => !DEFAULT_GTD_CONTEXTS.includes(c));
    if (!isCustom && !known.includes(to) && !nextCustoms.includes(to)) nextCustoms.push(to); // orphelin réintégré
    await metaRef.set({ customContexts: nextCustoms }, { merge: true });
    const r = await propagate((actions) => renameContextInActions(actions, ctx, to));
    const merged = known.includes(to) ? " (fusionné avec le contexte existant)" : "";
    return `✏️ ${ctx} → ${to}${merged} · ${plural(r.changedActions, "action")} mise(s) à jour dans ${r.changedDocs} projet(s)/activité(s).`;
  }

  if (args.action === "delete") {
    if (!customs.includes(ctx)) return `Contexte personnalisé introuvable : ${ctx} (action list pour voir la liste).`;
    await metaRef.set({ customContexts: FieldValue.arrayRemove(ctx) }, { merge: true });
    if (args.detach === true) {
      const r = await propagate((actions) => removeContextFromActions(actions, ctx));
      return `🗑️ ${ctx} supprimé et retiré de ${plural(r.changedActions, "action")}.`;
    }
    const usage = new Map<string, ContextUsage>();
    for (const p of projectDocs) for (const t of tasksOf(p.data)) countContextUsage(actionsOf(t), usage);
    for (const a of activityDocs) countContextUsage(ownOf(a.data), usage);
    const u = usage.get(ctx);
    const left = u ? u.open + u.done : 0;
    return `🗑️ ${ctx} retiré de la liste.${left > 0 ? ` ${plural(left, "action")} le garde(nt) comme simple tag (delete avec detach=true pour l'enlever aussi).` : ""}`;
  }

  return `Action inconnue : ${args.action} (list | add | rename | delete).`;
}

// Crée une action PROPRE sur une activité (Activity.ownActions) : une TaskAction
// qui appartient directement à l'activité, sans tâche/projet. Réutilisable ensuite
// dans schedule_day (activityId + actionId) pour la programmer.
async function executeAddActivityAction(
  uid: string,
  activityId: string,
  title: string,
  context?: string | null,
  contexts?: string[] | null,
  estimatedMin?: number | null,
  dueDate?: string | null,
  note?: string | null,
  focusDate?: string | null
): Promise<string> {
  if (!title?.trim()) return "Titre de l'action requis.";
  const due = actionDueDate(dueDate, "dueDate");
  const focus = actionDueDate(focusDate, "focusDate");
  const cleanNote = noteOrUndefined(note);
  const ref = db.collection(`users/${uid}/activities`).doc(activityId);
  const snap = await ref.get();
  if (!snap.exists) return `Activité introuvable : ${activityId}`;
  const data = snap.data() as Record<string, unknown>;
  if (data.deleted === true) return `Activité supprimée : ${activityId}`;

  const own = Array.isArray(data.ownActions)
    ? (data.ownActions as Array<Record<string, unknown>>).slice()
    : [];
  const action = withBothContexts({
    id: uuidv4(),
    title: title.trim(),
    done: false,
    doneAt: null,
    createdAt: new Date().toISOString(),
    linkedActivityId: activityId,
    context: context?.trim() || null, // contexte GTD (@maison…)
    contexts: Array.isArray(contexts) ? contexts : [],
    ...(() => {
      const est = estimatedMinOrUndefined(estimatedMin)
        ?? defaultEstimateFor(title, [...(Array.isArray(contexts) ? contexts : []), context ?? ""]);
      return est !== undefined && est !== null ? { estimatedMin: est } : {};
    })(),
    ...(due !== undefined ? { dueDate: due } : {}),
    ...(focus !== undefined ? { focusDate: focus } : {}),
    ...(focus ? { focusSetAt: new Date().toISOString() } : {}),
    ...(cleanNote ? { note: cleanNote } : {}),
  });
  own.push(action);
  await ref.update({ ownActions: own });

  const estNote = estimatedMinOrUndefined(estimatedMin) === undefined && typeof action.estimatedMin === "number"
    ? ` Estimation par défaut : ${action.estimatedMin} min (${defaultEstimateLabel(title, Array.isArray(contexts) ? contexts : [])}).`
    : "";
  return `✅ Action propre "${action.title}" créée sur "${data.name ?? activityId}" (id: ${action.id}).${estNote} Tu peux la programmer via schedule_day (activityId: ${activityId}, actionId: ${action.id}).${titleAdvice([{ title: action.title as string, kind: "action" }])}`;
}

/** Le deck de badges, depuis l'instantané déposé par l'app. */
async function executeListBadges(uid: string): Promise<string> {
  const [snap, meta] = await Promise.all([db.doc(`users/${uid}/data/badges`).get(), db.doc(`users/${uid}/data/meta`).get()]);
  const hunts = parseHunts(meta.exists ? (meta.data() as Record<string, unknown>).badgeHunts : []);
  return formatBadgeList(snap.exists ? parseSnapshot(snap.data()) : null, hunts);
}

/** Chasse aux badges : viser un palier (set) ou retirer une chasse (remove). */
async function executeHuntBadge(
  uid: string,
  p: { action: string; badgeId: string; tier?: number; targetDate?: string }
): Promise<string> {
  if (!p.badgeId) return "badgeId requis (list_badges).";
  const metaRef = db.doc(`users/${uid}/data/meta`);
  const [snapDoc, meta] = await Promise.all([db.doc(`users/${uid}/data/badges`).get(), metaRef.get()]);
  const hunts = parseHunts(meta.exists ? (meta.data() as Record<string, unknown>).badgeHunts : []);
  const snap = snapDoc.exists ? parseSnapshot(snapDoc.data()) : null;
  if (p.action === "remove") {
    const rest = hunts.filter((h) => h.badgeId !== p.badgeId);
    if (rest.length === hunts.length) return `Aucune chasse sur « ${p.badgeId} ».`;
    await metaRef.set({ badgeHunts: rest }, { merge: true });
    return `✓ Chasse retirée. Reste : ${rest.length ? huntLines(snap, rest).join(" · ") : "aucune"}.`;
  }
  if (p.action !== "set") return "action : set ou remove.";
  const v = validateHunt(snap, hunts, p.badgeId, p.tier, p.targetDate);
  if (!v.ok) return v.error;
  const next = [...hunts.filter((h) => h.badgeId !== p.badgeId), v.hunt];
  await metaRef.set({ badgeHunts: next }, { merge: true });
  return `🎯 ${huntLines(snap, [v.hunt])[0]} — visible dans le deck (« En chasse ») et dans Aujourd'hui → Objectifs (« Badges visés »).`;
}

/** Pointage d'état (lot 2) : écrit un MoodMark comme le ferait l'app. */
async function executeLogMood(
  uid: string,
  p: { kind: string; value: number; moment?: string; blockId?: string; date?: string }
): Promise<string> {
  const kind = p.kind as MoodKind;
  if (kind !== "elan" && kind !== "effort" && kind !== "mood") return "kind doit valoir elan, effort ou mood.";
  const value = Number(p.value);
  if (!validMoodValue(kind, value)) {
    return kind === "elan" ? "value : 1 (Flemme) à 5 (Lancé)." : "value : 0 (" + (kind === "effort" ? "Facile" : "Bas") + ") à 2 (" + (kind === "effort" ? "Dur" : "Bon") + ").";
  }
  const metaSnap = await db.doc(`users/${uid}/data/meta`).get();
  const meta = metaSnap.exists ? (metaSnap.data() as Record<string, unknown>) : {};
  const tz = typeof meta.tzOffsetMin === "number" ? (meta.tzOffsetMin as number) : null;
  const dayStart = typeof meta.dayStartMin === "number" ? (meta.dayStartMin as number) : DEFAULT_DAY_START_MIN;
  const now = new Date();
  const lived = livedParts(now, tz, dayStart);
  const ymd = p.date && /^\d{4}-\d{2}-\d{2}$/.test(p.date) ? p.date : lived.ymd;
  const moment = kind === "elan" ? (p.moment === "matin" || p.moment === "aprem" || p.moment === "soir" ? p.moment : elanBucket(lived.min)) : undefined;
  let block: Record<string, unknown> | null = null;
  if (p.blockId) {
    const day = await db.doc(`users/${uid}/daily_schedules/${ymd}`).get();
    const blocks = day.exists ? ((day.data()?.blocks || []) as Array<Record<string, unknown>>) : [];
    block = blocks.find((b) => b.id === p.blockId) ?? null;
    if (!block) return `Bloc ${p.blockId} introuvable dans le programme du ${ymd}.`;
  }
  const id = uuidv4();
  const doc: Record<string, unknown> = { id, at: now.toISOString(), ymd, kind, value };
  if (moment) doc.moment = moment;
  if (block) {
    doc.blockId = block.id;
    for (const k of ["activityId", "projectId", "taskId", "actionId"]) if (block[k]) doc[k] = block[k];
  }
  await db.collection(`users/${uid}/mood_marks`).doc(id).set(doc);
  const label = kind === "elan" ? ELAN_LABELS[value] : kind === "effort" ? EFFORT_LABELS[value] : MOOD_LABELS[value];
  const what = kind === "elan" ? `Élan « ${label} » (${moment})` : kind === "effort" ? `Effort « ${label} »${block ? " · " + String(block.title) : ""}` : `Humeur « ${label} »`;
  return `✓ ${what} pointé pour le ${ymd}.`;
}

/** Mode lu dans le JSON de get_user_context (plan_day) ; normal si absent. */
/// Domaines en veille (Modes et coups lot 3) : nommés explicitement dans le workflow de plan_day.
function restLines(userContext: string): string[] {
  try {
    const rest = (JSON.parse(userContext) as { mode?: { restDomains?: { name?: string; until?: string }[] } }).mode?.restDomains ?? [];
    if (rest.length === 0) return [];
    const list = rest.map((r) => `${r.name ?? "?"} (jusqu'au ${r.until ?? "?"})`).join(", ");
    return [`   → EN VEILLE : ${list} — aucun bloc sur ces domaines (sauf routines « toute la journée »).`];
  } catch {
    return [];
  }
}

function budgetFromContext(userContext: string): number {
  try {
    return parseBudgetWindowDays((JSON.parse(userContext) as { mode?: { budgetWindowDays?: number } }).mode?.budgetWindowDays);
  } catch {
    return 7;
  }
}

function modeFromContext(userContext: string): DayMode {
  try {
    const m = (JSON.parse(userContext) as { mode?: { current?: string } }).mode?.current;
    return m === "low" || m === "high" ? m : "normal";
  } catch {
    return "normal";
  }
}

/** set_mode : un pointage d'élan 2 / 3 / 4 sur le créneau courant (modes et coups, lot 0). */
async function executeSetMode(uid: string, kind: string): Promise<string> {
  if (!MODE_KINDS.includes(kind as DayMode)) return "kind doit valoir low (Flemme), normal ou high (En forme).";
  const mode = kind as DayMode;
  const res = await executeLogMood(uid, { kind: "elan", value: modeElanValue(mode) });
  return `✓ Mode « ${MODE_LABELS[mode]} » posé. ${res}`;
}

/** « Monter de rang » : la règle du jour, la stratégie enregistrée et le temps posé au programme. */
async function loadRankPlan(uid: string): Promise<{ rule: DayRule; saved: RankGoal | null; goal: RankGoal; chosen: boolean; posted: Record<string, number>; frozen: boolean }> {
  const now = new Date();
  const since = new Date(now.getTime() - 10 * 86_400_000).toISOString();
  const [metaSnap, sessionsSnap, actsSnap, domsSnap] = await Promise.all([
    db.doc(`users/${uid}/data/meta`).get(),
    db.collection(`users/${uid}/sessions`).where("startAt", ">=", since).get(),
    db.collection(`users/${uid}/activities`).get(),
    db.collection(`users/${uid}/domains`).get(),
  ]);
  const meta = (metaSnap.data() ?? {}) as Record<string, unknown>;
  const offsetMin = typeof meta.tzOffsetMin === "number" ? meta.tzOffsetMin : null;
  const dayStartMin = typeof meta.dayStartMin === "number" ? meta.dayStartMin : DEFAULT_DAY_START_MIN;
  const activities = actsSnap.docs.map((d) => ({ ...d.data(), id: d.id }) as PlanActivity);
  const leisure = leisureIds(domsSnap.docs.map((d) => ({ ...d.data(), id: d.id }) as PlanDomain), activities, meta.lifeNatures);
  const rule = dayRule({
    sessions: liveSessionDocs(sessionsSnap).map((d) => d.data() as PlanSession), activities, leisure, now, offsetMin, dayStartMin,
  });
  const saved = parseRankGoal(meta.rankGoal);
  const { goal, chosen } = goalOf(rule, saved);
  const names = new Map(activities.map((a) => [a.id, a.name]));
  // Aujourd'hui : seulement ce qui reste à venir, le fait est déjà compté par les chronos.
  const nowMin = Math.floor((wallNow(now, offsetMin) - Date.parse(`${rule.today}T00:00:00Z`)) / 60_000);
  const progs = await db.collection(`users/${uid}/daily_schedules`)
    .where(admin.firestore.FieldPath.documentId(), ">=", rule.today)
    .where(admin.firestore.FieldPath.documentId(), "<=", goal.sunday).get();
  const posted: Record<string, number> = {};
  for (const d of progs.docs) {
    posted[d.id] = postedActiveMin((d.data().blocks ?? []) as PlanBlock[], names, leisure, d.id === rule.today ? nowMin : 0);
  }
  const periods = Array.isArray(meta.minimumPeriods) ? (meta.minimumPeriods as Array<{ from?: string; to?: string | null }>) : [];
  const frozen = periods.some((p) => typeof p?.from === "string" && p.from <= rule.today && (!p.to || p.to >= rule.today));
  return { rule, saved, goal, chosen, posted, frozen };
}

/** get_rank_plan : lecture ; `goal` = simulation, rien n'est écrit. */
async function executeGetRankPlan(uid: string, goal?: number): Promise<string> {
  if (goal !== undefined && !(Number.isInteger(goal) && goal >= 1 && goal <= RANK_MAX)) return `goal : un rang entier de 1 à ${RANK_MAX}.`;
  const p = await loadRankPlan(uid);
  if (goal === undefined || goal === p.goal.goal) return rankPlanText(p);
  return rankPlanText({ ...p, goal: { ...p.goal, goal, edits: {} }, preview: true });
}

/** set_rank_goal : le rang visé et les jours réglés, comme « Monter de rang » dans l'app. */
async function executeSetRankGoal(uid: string, change: GoalChange): Promise<string> {
  const p = await loadRankPlan(uid);
  if (p.frozen) return rankPlanText(p);
  const next = planGoalChange(p.rule, p.saved, change);
  if ("error" in next) return next.error;
  const ref = db.doc(`users/${uid}/data/meta`);
  // Le champ est remplacé en entier : une fusion garderait les jours effacés.
  if ((await ref.get()).exists) await ref.update({ rankGoal: next });
  else await ref.set({ rankGoal: next });
  return `✓ Stratégie enregistrée, visible dans l'app.\n\n${rankPlanText({ ...p, goal: next, chosen: true })}`;
}

/** rest_domain : veille d'un domaine jusqu'à une date incluse, ou levée. */
async function executeRestDomain(uid: string, p: { domainId: string; until?: string; clear?: boolean }): Promise<string> {
  if (!p.domainId) return "domainId requis.";
  const dom = await db.doc(`users/${uid}/domains/${p.domainId}`).get();
  if (!dom.exists || (dom.data() as Record<string, unknown>).deleted === true) return `Domaine ${p.domainId} introuvable.`;
  const name = String((dom.data() as Record<string, unknown>).name ?? p.domainId);
  const metaRef = db.doc(`users/${uid}/data/meta`);
  const today = todayInParis();
  if (p.clear) {
    await db.runTransaction(async (tx) => {
      const periods = parseRestPeriods((await tx.get(metaRef)).data()?.restPeriods);
      tx.set(metaRef, { restDomains: { [p.domainId]: admin.firestore.FieldValue.delete() }, restPeriods: withRestLifted(periods, p.domainId, today) }, { merge: true });
    });
    return `✓ Veille levée sur « ${name} ».`;
  }
  const until = p.until ?? "";
  if (!/^\d{4}-\d{2}-\d{2}$/.test(until)) return "until : YYYY-MM-DD requis (ou clear:true).";
  const days = Math.round((new Date(`${until}T12:00:00Z`).getTime() - new Date(`${today}T12:00:00Z`).getTime()) / 86_400_000);
  if (days < 0) return `until ${until} est passé (aujourd'hui ${today}).`;
  if (days > 30) return "Une veille ne dépasse pas 30 jours : au-delà, mets le projet en pause ou archive.";
  await db.runTransaction(async (tx) => {
    const periods = parseRestPeriods((await tx.get(metaRef)).data()?.restPeriods);
    tx.set(metaRef, { restDomains: { [p.domainId]: until }, restPeriods: withRestSet(periods, p.domainId, today, until) }, { merge: true });
  });
  return `✓ « ${name} » en veille jusqu'au ${until} inclus : plus de minimum compté, plus de relance, rien de programmé dessus ; ses séries de routine sont gelées.`;
}

async function executeLogRoutineHit(uid: string, activityId: string, delta = 1): Promise<string> {
  if (!activityId) return "activityId requis.";
  const dec = delta < 0;
  const ymd = todayInParis().replace(/-/g, "");
  const hpCol = db.collection(`users/${uid}/habitProgress`);
  // Compteur du jour (clé logique activityId + yyyymmdd, doc id = uuid).
  const existing = await hpCol
    .where("activityId", "==", activityId)
    .where("yyyymmdd", "==", ymd)
    .limit(1)
    .get();
  if (!existing.empty) {
    const doc = existing.docs[0];
    const cur = (doc.data().value as number) ?? 0;
    await doc.ref.update({ value: Math.max(0, cur + (dec ? -1 : 1)) });
  } else if (!dec) {
    const id = uuidv4();
    await hpCol.doc(id).set({ id, activityId, yyyymmdd: ymd, value: 1 });
  }
  const hitsCol = db.collection(`users/${uid}/habitHits`);
  if (dec) {
    // Retire le hit le plus récent du jour pour cette routine.
    // Requête à égalité seule (pas d'index composite) + tri en mémoire.
    const dayPrefix = todayInParis();
    const todayHits = (await hitsCol.where("habitId", "==", activityId).get()).docs
      .filter((doc) => String((doc.data().ts as string) ?? "").startsWith(dayPrefix))
      .sort((a, b) => String(b.data().ts).localeCompare(String(a.data().ts)));
    if (todayHits.length) await todayHits[0].ref.delete();
    return "↩️ Routine décrémentée pour aujourd'hui.";
  }
  // Trace du hit (historique des incréments).
  const hitId = uuidv4();
  await hitsCol.doc(hitId).set({
    id: hitId,
    habitId: activityId,
    ts: new Date().toISOString(),
    contextActivityId: null,
  });
  return "✅ Routine incrémentée pour aujourd'hui.";
}

async function executeMarkBlockDone(
  uid: string,
  date: string,
  blockId: string,
  done: boolean
): Promise<string> {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return `Date invalide : ${date}. Format attendu : YYYY-MM-DD`;
  const ref = db.doc(`users/${uid}/daily_schedules/${date}`);
  const snap = await ref.get();
  if (!snap.exists) return `Aucun programme pour le ${date}.`;

  const data = snap.data() as Record<string, unknown>;
  const blocks = ((data.blocks || []) as Array<Record<string, unknown>>).slice();
  const idx = blocks.findIndex((b) => b.id === blockId);
  if (idx === -1) return `Bloc introuvable : ${blockId}`;

  const title = (blocks[idx].title as string) ?? blockId;
  blocks[idx] = {
    ...blocks[idx],
    status: done ? "done" : "pending",
    doneAt: done ? new Date().toISOString() : null,
  };
  await ref.update({ blocks });
  return `✅ Bloc "${title}" ${done ? "marqué fait" : "remis à faire"}.`;
}

/** Sessions de chrono du jour (heure murale de l'app), pour reconnaître un
 *  bloc sur lequel un chrono réel a tourné (`blockHasSession`). */
async function readDaySessions(uid: string, date: string): Promise<DaySession[]> {
  const snap = await db.collection(`users/${uid}/sessions`)
    .where("startAt", ">=", `${date}T00:00:00`)
    .where("startAt", "<=", `${date}T23:59:59.999`)
    .get();
  const out: DaySession[] = [];
  for (const doc of liveSessionDocs(snap)) {
    const v = doc.data() as Record<string, unknown>;
    if (typeof v.startAt !== "string") continue;
    const sMs = wallMs(v.startAt);
    const eMs = typeof v.endAt === "string" ? wallMs(v.endAt) : wallMs(toWallIso(Date.now()));
    const d0 = wallMs(`${date}T00:00:00`);
    const startMin = Math.max(0, Math.floor((sMs - d0) / 60000));
    const endMin = Math.min(24 * 60, Math.ceil((eMs - d0) / 60000));
    if (endMin <= startMin) continue;
    out.push({
      startMin, endMin,
      taskId: typeof v.taskId === "string" ? v.taskId : null,
      activityId: typeof v.activityId === "string" ? v.activityId : null,
    });
  }
  return out;
}

const BLOCK_CATEGORIES = new Set(["project", "routine", "personal", "break"]);
const BLOCK_STATUSES = new Set(["pending", "done", "skipped", "deleted"]);

/** Retouche unitaire d'un bloc du programme : seuls les champs fournis
 *  changent ("" sur un lien = le retirer). Le reste du doc est intact. */
async function executeUpdateBlock(
  uid: string,
  date: string,
  blockId: string,
  updates: {
    title?: string; startTime?: string; durationMin?: number; category?: string; status?: string;
    skipReason?: string; delete?: boolean;
    moveTo?: { date: string; startTime: string };
    projectId?: string; taskId?: string; activityId?: string; actionId?: string;
    extraTargets?: unknown;
  }
): Promise<string> {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return `Date invalide : ${date}. Format attendu : YYYY-MM-DD`;
  if (updates.extraTargets !== undefined && !Array.isArray(updates.extraTargets)) {
    return "extraTargets : liste attendue ([{projectId, taskId?, actionId?}], [] = retirer les cibles suivantes).";
  }
  if (updates.delete === true) updates = { ...updates, status: "deleted" };
  const ref = db.doc(`users/${uid}/daily_schedules/${date}`);
  const snap = await ref.get();
  if (!snap.exists) return `Aucun programme pour le ${date}.`;
  const data = snap.data() as Record<string, unknown>;
  const blocks = ((data.blocks || []) as Array<Record<string, unknown>>).slice();
  const idx = blocks.findIndex((b) => b.id === blockId);
  if (idx === -1) return `Bloc introuvable : ${blockId}`;

  // Un miroir Google Agenda ne se saute ni ne se déplace ici : l'agenda est sa
  // source de vérité, il se déplace DANS l'agenda (la resync suit).
  const isMirror = blocks[idx].gcalEventId != null;
  if (isMirror && (updates.moveTo || updates.status === "skipped" || updates.status === "deleted")) {
    return `📅 « ${blocks[idx].title} » est un rendez-vous Google Agenda : il ne se saute pas et ne se déplace pas ` +
      `depuis Productivitwo. Déplace-le ou supprime-le dans l'agenda, le programme suivra à la prochaine synchronisation.`;
  }

  // B12 — déplacement ATOMIQUE : copie à destination (statut pending, lien
  // vers l'origine) + origine marquée « déplacée » (skipped/reporte + movedTo).
  // Un seul appel au lieu de skip ici + fill là-bas.
  if (updates.moveTo) {
    const mv = updates.moveTo;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(String(mv.date))) return `moveTo.date : format YYYY-MM-DD attendu, reçu "${mv.date}"`;
    if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(String(mv.startTime))) return `moveTo.startTime : format HH:mm attendu, reçu "${mv.startTime}"`;
    const origin = blocks[idx];
    if (origin.status === "done") return `« ${origin.title} » est déjà fait : rien à déplacer.`;
    const destRef = db.doc(`users/${uid}/daily_schedules/${mv.date}`);
    const destSnap = mv.date === date ? null : await destRef.get();
    const destBlocks = mv.date === date
      ? blocks.filter((b) => b.id !== blockId)
      : (((destSnap?.data()?.blocks as Array<Record<string, unknown>>) ?? []).slice());
    const copy: Record<string, unknown> = {
      ...origin,
      id: uuidv4(),
      startTime: mv.startTime,
      status: "pending",
      doneAt: null,
      skipReason: null,
      reportReason: null,
      movedTo: null,
      carriedFromDate: `${date}:${blockId}`,
      movedFrom: { date, blockId, startTime: origin.startTime },
    };
    const { conflicts } = fillAgainstExisting([copy], destBlocks);
    if (conflicts.length) {
      const by = conflicts[0].by;
      const found = nextFreeSlot(copy, destBlocks, toMin(mv.startTime));
      const hint = found.slot
        ? `prochain créneau libre : ${found.slot}`
        : `aucun créneau de ${copy.durationMin} min libre avant ${found.until ? `« ${found.until.title} » ${found.until.startTime}` : "minuit"}`;
      return `⛔ ${mv.date} ${mv.startTime} est occupé par « ${by.title} » (${by.startTime}, ${by.durationMin} min, ${by.status}, id:${by.id}) — ${hint}.`;
    }
    const movedOrigin = {
      ...origin,
      status: "skipped",
      skipReason: "reporte",
      movedTo: { date: mv.date, startTime: mv.startTime, blockId: copy.id },
    };
    if (mv.date === date) {
      blocks[idx] = movedOrigin;
      blocks.push(copy);
      await ref.update({ blocks });
    } else {
      blocks[idx] = movedOrigin;
      const destData = destSnap?.exists ? (destSnap.data() as Record<string, unknown>) : {};
      await Promise.all([
        ref.update({ blocks }),
        destRef.set({
          date: mv.date,
          generatedBy: destData.generatedBy ?? "claude",
          generatedAt: destData.generatedAt ?? FieldValue.serverTimestamp(),
          blocks: [...destBlocks, copy],
        }, { merge: true }),
      ]);
    }
    return `↪ « ${origin.title} » déplacé : ${date} ${origin.startTime} → ${mv.date} ${mv.startTime} (nouvel id ${copy.id}). ` +
      `L'origine reste tracée (déplacée), hors de la vue du programme.`;
  }

  const patch: Record<string, unknown> = {};
  if (updates.title !== undefined) {
    const t = clampStr(updates.title, 300, "title").trim();
    if (!t) return "title vide.";
    patch.title = t;
  }
  if (updates.startTime !== undefined) {
    if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(updates.startTime)) return `startTime : format HH:mm attendu, reçu "${updates.startTime}"`;
    patch.startTime = updates.startTime;
  }
  if (updates.durationMin !== undefined) {
    if (!Number.isFinite(updates.durationMin) || updates.durationMin < 5 || updates.durationMin > 24 * 60) {
      return "durationMin : entre 5 et 1440.";
    }
    patch.durationMin = Math.round(updates.durationMin);
  }
  if (updates.category !== undefined) {
    if (!BLOCK_CATEGORIES.has(updates.category)) return `category invalide : "${updates.category}"`;
    patch.category = updates.category;
  }
  if (updates.status !== undefined) {
    if (!BLOCK_STATUSES.has(updates.status)) return `status invalide : "${updates.status}"`;
    patch.status = updates.status;
    if (updates.status === "done") patch.doneAt = new Date().toISOString();
    else if (updates.status === "pending") patch.doneAt = null;
  }
  if (updates.skipReason !== undefined) {
    patch.skipReason = updates.skipReason.trim() ? clampStr(updates.skipReason, 300, "skipReason") : null;
  }
  if (updates.status === "skipped" && updates.skipReason === undefined && !blocks[idx].skipReason) {
    patch.skipReason = "saute";
  }
  for (const k of ["projectId", "taskId", "activityId", "actionId"] as const) {
    if (updates[k] !== undefined) patch[k] = updates[k] ? updates[k] : null;
  }
  const targets = patchBlockTargets(blocks[idx], updates);
  if (targets) {
    const { ignored: _ignored, ...links } = targets;
    Object.assign(patch, links);
  }
  if (!Object.keys(patch).length) return "Rien à modifier.";

  const before = String(blocks[idx].title ?? blockId);
  blocks[idx] = { ...blocks[idx], ...patch };
  // Comme l'app : le champ n'existe que s'il porte des cibles.
  if (targets && !targets.extraTargets.length) delete blocks[idx].extraTargets;
  await ref.update({ blocks });
  const targetsNote = targets
    ? ` Cibles du bloc : ${[
        ...(targets.projectId
          ? [`projet:${targets.projectId}${targets.taskId ? ` tâche:${targets.taskId}` : ""}${targets.actionId ? ` action:${targets.actionId}` : ""}`]
          : []),
        ...extraTargetLinks(targets.extraTargets),
      ].join(" · ") || "aucune"}.` +
      (targets.ignored
        ? ` ⚠️ ${targets.ignored} cible(s) écartée(s) : en double, sans projectId, ou au-delà de ${MAX_BLOCK_TARGETS} au total.`
        : "")
    : "";
  const after = String(blocks[idx].title);
  const what = Object.keys(patch).filter((k) => k !== "doneAt").join(", ");
  return before !== after
    ? `✅ Bloc « ${before} » → « ${after} » (${what}).${targetsNote}`
    : `✅ Bloc « ${before} » mis à jour (${what}).${targetsNote}`;
}

async function executeGetAssistantMessages(uid: string): Promise<string> {
  const [pendingSnap, shownSnap] = await Promise.all([
    db.collection(`users/${uid}/assistant_messages`)
      .where("status", "==", "pending")
      .get(),
    db.collection(`users/${uid}/assistant_messages`)
      .where("status", "==", "shown")
      .limit(10)
      .get(),
  ]);

  const pending = pendingSnap.docs
    .map((d) => {
      const v = d.data();
      return {
        id: v.id,
        targetDate: v.targetDate as string,
        condition: v.condition,
        text: v.text,
        characterName: v.characterName ?? "ORION",
        action: v.action ?? null,
        expiresAfterDays: v.expiresAfterDays ?? 2,
        createdAt: v.createdAt?.toDate?.()?.toISOString?.() ?? null,
      };
    })
    .sort((a, b) => a.targetDate.localeCompare(b.targetDate));

  const recentShown = shownSnap.docs
    .map((d) => {
      const v = d.data();
      return {
        id: v.id,
        targetDate: v.targetDate as string,
        text: v.text,
        shownAt: v.shownAt?.toDate?.()?.toISOString?.() ?? null,
      };
    })
    .sort((a, b) => (b.shownAt ?? "").localeCompare(a.shownAt ?? ""))
    .slice(0, 10);

  if (!pending.length && !recentShown.length) {
    return "Aucun message ORION programmé ou récent.";
  }

  return JSON.stringify({ pending, recentShown }, null, 2);
}

async function executeDeleteAssistantMessage(uid: string, messageId: string): Promise<string> {
  const ref = db.collection(`users/${uid}/assistant_messages`).doc(messageId);
  const snap = await ref.get();
  if (!snap.exists) return `Message introuvable : ${messageId}`;
  const text = (snap.data()?.text as string ?? "").slice(0, 50);
  await ref.update({ status: "expired" });
  return `✅ Message ORION supprimé : "${text}${text.length >= 50 ? "…" : ""}".`;
}

// ── Contexte allégé pour ORION (sans coachingRules, sans détails sessions) ────

async function executeGetOrionContext(uid: string): Promise<string> {
  const now = new Date();
  const today = todayInParis(now);
  const sevenDaysAgo = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);

  const [domainsSnap, activitiesSnap,
         habitHitsSnap, sessionsSnap, projectsSnap, objectivesSnap] = await Promise.all([
    db.collection(`users/${uid}/domains`).get(),
    db.collection(`users/${uid}/activities`).get(),
    // ts = chaîne ISO (voir get_user_context) — jamais un Timestamp.
    db.collection(`users/${uid}/habitHits`).where("ts", ">=", sevenDaysAgo.toISOString()).get(),
    db.collection(`users/${uid}/sessions`).where("startAt", ">=", sevenDaysAgo.toISOString()).get(),
    db.collection(`users/${uid}/projects`).where("status", "==", "active").get(),
    db.collection(`users/${uid}/strategic_objectives`).get(),
  ]);

  const domains = domainsSnap.docs
    .map((d) => d.data()).filter((v) => !v.deleted)
    .map((v) => ({ id: v.id, name: v.name }));

  const activityMap = new Map<string, string>();
  activitiesSnap.docs.forEach((d) => { const v = d.data(); activityMap.set(v.id, v.name); });

  const activities = activitiesSnap.docs.map((d) => d.data()).filter((v) => !v.deleted)
    .map((v) => ({ id: v.id, name: v.name, type: v.type, domainId: v.domainId, goalMin: v.goalMin ?? null, targetSource: v.targetSource ?? "default" }));

  // Habitudes : hits 7j par activité
  const hitsByHabit = new Map<string, number>();
  habitHitsSnap.docs.forEach((d) => { const v = d.data(); hitsByHabit.set(v.habitId, (hitsByHabit.get(v.habitId) || 0) + 1); });
  const habitStats = Array.from(hitsByHabit.entries())
    .map(([id, count]) => ({ name: activityMap.get(id) ?? id, hits7d: count }));

  // Sessions : temps 7j par activité
  const minByActivity = new Map<string, number>();
  liveSessionDocs(sessionsSnap).forEach((d) => {
    const v = d.data();
    if (!v.endAt) return;
    const mins = Math.round((new Date(v.endAt).getTime() - new Date(v.startAt).getTime()) / 60000);
    if (mins > 0) minByActivity.set(v.activityId, (minByActivity.get(v.activityId) || 0) + mins);
  });
  const timeStats = Array.from(minByActivity.entries())
    .map(([id, mins]) => ({ name: activityMap.get(id) ?? id, hours7d: Math.round(mins / 6) / 10 }));

  // Projets actifs — résumé + tâches urgentes seulement
  const in30days = todayInParis(new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000));
  const projects = projectsSnap.docs
    .filter((d) => d.data().paused !== true) // en pause = hors radar ORION
    .map((d) => {
    const p = d.data();
    const tasks = (p.tasks || []) as Array<{ id: string; title: string; status: string; startDate: string; endDate?: string }>;
    const activeTasks = tasks.filter((t) => t.status !== "done" && t.status !== "skipped");
    const urgentTasks = activeTasks.filter((t) => t.endDate && t.endDate <= in30days)
      .map((t) => ({ id: t.id, title: t.title, endDate: t.endDate, overdue: t.endDate! < today }));
    return {
      id: p.id, title: p.title, domainId: p.domainId ?? null,
      endDate: p.endDate ?? null,
      activeTasks: activeTasks.length,
      urgentTasks,
    };
  });

  // Objectifs stratégiques actifs + progression hebdo (résumé compact)
  const objectivesRaw = objectivesSnap.docs
    .map((d): Record<string, unknown> => ({ ...d.data(), id: d.data().id ?? d.id }))
    .filter((v) => String(v.status ?? "active") === "active")
    .slice(0, 10);
  const objectives = objectivesRaw.length > 0
    ? summarizeObjectives(
        objectivesRaw,
        activitiesSnap.docs.map((d) => d.data()),
        liveSessionDocs(sessionsSnap).map((d) => d.data()),
        habitHitsSnap.docs.map((d) => d.data()),
        today
      )
    : null;

  return JSON.stringify({ today, domains, activities, objectives, habitStats, timeStats, projects }, null, 2);
}

async function executeGetOrionQueue(uid: string): Promise<string> {
  const snap = await db.collection(`users/${uid}/orion_queue`)
    .orderBy("createdAt", "asc")
    .limit(10)
    .get();
  if (snap.empty) return "Aucune instruction en file.";
  const items = snap.docs.map((d) => {
    const v = d.data();
    return {
      id: v.id ?? d.id,
      instruction: v.instruction as string,
      context: (v.context as string) ?? null,
      createdAt: v.createdAt?.toDate?.()?.toISOString?.() ?? null,
    };
  });
  return JSON.stringify(items, null, 2);
}

async function executeDeleteOrionQueueItem(uid: string, itemId: string): Promise<string> {
  await db.collection(`users/${uid}/orion_queue`).doc(itemId).delete();
  return `✅ Instruction traitée et retirée de la file.`;
}

async function executeGetInbox(uid: string): Promise<string> {
  // Sans orderBy (évite l'index composite status+createdAt) → tri en mémoire.
  const snap = await db.collection(`users/${uid}/captures`)
    .where("status", "==", "pending")
    .get();
  if (snap.empty) return "Aucune idée en attente dans l'inbox.";
  const sorted = snap.docs.slice().sort((a, b) =>
    ((a.data().createdAt?.toMillis?.() as number) ?? 0) -
    ((b.data().createdAt?.toMillis?.() as number) ?? 0)
  );
  const items = sorted.map((d) => {
    const v = d.data();
    return { id: v.id, text: v.text, createdAt: v.createdAt?.toDate?.()?.toISOString?.() ?? null };
  });
  return JSON.stringify(items, null, 2);
}

async function executeProcessInboxItem(uid: string, itemId: string, note: string): Promise<string> {
  const ref = db.collection(`users/${uid}/captures`).doc(itemId);
  const snap = await ref.get();
  if (!snap.exists) return `Item inbox introuvable : ${itemId}`;
  const text = snap.data()?.text as string ?? "";
  await ref.delete();
  return `✅ Idée traitée et retirée de l'inbox : "${text}" → ${note}`;
}

// ── Propositions ORION (« À valider ») ───────────────────────────────────────
// ORION autonome ne modifie plus les projets directement : il enregistre une
// PROPOSITION que l'utilisateur accepte/refuse/redirige côté app. L'acceptation
// applique la mutation côté client (déterministe, sans LLM). Si la proposition
// vient d'une idée inbox, la capture passe en "proposed" → disparaît de l'inbox
// (executeGetInbox ne lit que status=="pending") et n'est pas re-proposée.
async function executeProposeChange(
  uid: string,
  args: {
    kind: string;
    title: string;
    rationale?: string;
    sourceCaptureId?: string;
    /** Toutes les idées regroupées (l'app les consomme toutes à l'acceptation). */
    sourceCaptureIds?: string[];
    payload?: Record<string, unknown>;
  }
): Promise<string> {
  const valid = ["new_project", "attach_idea_as_task", "create_subproject", "archive_project", "add_phase", "attach_action_to_task", "add_own_action", "restructure_project"];
  if (!valid.includes(args.kind)) {
    return `❌ kind invalide : ${args.kind} (attendu : ${valid.join(", ")})`;
  }
  const captureIds = [...new Set([args.sourceCaptureId, ...(args.sourceCaptureIds ?? [])].filter((x): x is string => typeof x === "string" && x.length > 0))];
  const id = db.collection(`users/${uid}/orion_proposals`).doc().id;
  await db.collection(`users/${uid}/orion_proposals`).doc(id).set({
    id,
    kind: args.kind,
    title: args.title,
    rationale: args.rationale ?? "",
    sourceCaptureId: args.sourceCaptureId ?? null,
    sourceCaptureIds: captureIds,
    payload: args.payload ?? {},
    status: "pending",
    createdBy: "orion",
    createdAt: FieldValue.serverTimestamp(),
  });
  await Promise.all(captureIds.map((cid) =>
    db.collection(`users/${uid}/captures`).doc(cid).set({ status: "proposed" }, { merge: true })));
  return `✅ Proposition enregistrée (« ${args.title} ») — en attente de validation par l'utilisateur.`;
}

// ── Programme horaire journalier ─────────────────────────────────────────────

async function executePlanDay(
  uid: string,
  args: { date?: string; startHour?: number; endHour?: number; syncToCalendar?: boolean }
): Promise<string> {
  const today = todayInParis();
  const date = args.date ?? today;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return `Date invalide : ${date}`;
  // Défauts = journée active réglée dans l'app (Cette semaine → Journée active),
  // sinon 7 h – 20 h ; un lève-tôt qui a mis 4 h → 20 h est planifié dès 4 h.
  const dayWindow = await readDayWindowHours(uid);
  const startHour = args.startHour ?? dayWindow?.startHour ?? 7;
  const endHour = args.endHour ?? dayWindow?.endHour ?? 20;
  // Défaut SANS écriture dans Google Calendar : l'app synchronise déjà le
  // programme (sync native) et les rendez-vous arrivent en miroirs ; une
  // 2ᵉ écriture par le connecteur Claude créait des doublons des deux côtés.
  const syncToCalendar = args.syncToCalendar === true && !(await nativeGcalSync(uid));

  // Planifier AUJOURD'HUI ne doit jamais créer de blocs déjà passés : le
  // départ effectif est calé sur le prochain quart d'heure (s'il est 15h12 et
  // que startHour=7, on planifie à partir de 15h15 — les blocs passés du
  // programme existant restent intacts).
  const isToday = date === today;
  const floorHm = isToday ? nextQuarterHour() : null;
  const startLabel = floorHm && floorHm > `${String(startHour).padStart(2, "0")}:00`
    ? floorHm
    : `${String(startHour).padStart(2, "0")}h`;

  const [userContext, existingSchedule, autoPlanEnabled, timeBlock, rankLines] = await Promise.all([
    executeGetUserContext(uid),
    executeGetDaySchedule(uid, date),
    readAutoPlan(uid),
    planDayTimeBlock(uid),
    loadRankPlan(uid).then((p) => rankDayLines(p, date), () => [] as string[]),
  ]);

  const projectsSnap = await db.collection(`users/${uid}/projects`)
    .where("status", "==", "active").get();
  const projectDetails: string[] = [];
  for (const doc of projectsSnap.docs) {
    if (doc.data().paused === true) continue; // en pause = pas planifié
    projectDetails.push(await executeGetProject(uid, doc.id));
  }

  // Activités-temps programmables : un bloc peut porter UNIQUEMENT activityId
  // (sans projet/tâche) → le ▶ de l'app lance un chrono ciblé sur l'activité.
  const actsSnap = await db.collection(`users/${uid}/activities`).get();
  const timeActivitiesRaw = actsSnap.docs
    .map((d) => d.data() as Record<string, unknown>)
    .filter((a) => a.deleted !== true && a.type !== "habit")
    .map((a) => ({
      id: String(a.id),
      line: `  · "${a.name}" (activityId: ${a.id}${a.goalMin ? ` — objectif ${a.goalMin} min/j` : ""})`,
    }));
  // Charge par activité : ce que la file du bloc proposera dans l'app.
  const projectDatas = projectsSnap.docs.map((d) => ({ id: d.id, ...(d.data() as Record<string, unknown>) }));
  // Jour visé : les actions que l'utilisateur veut sous la main ce jour-là.
  const focusedToday = focusedActions(projectDatas, date);
  const timeActivities = timeActivitiesRaw.map(({ line, id }) => {
    const label = activityLoadLabel(activityLoad(id, projectDatas, date));
    return label ? `${line} — ${label}` : line;
  });

  const calendarSync = syncToCalendar
    ? [
        ``,
        `📅 SYNC GOOGLE CALENDAR (après schedule_day) :`,
        `1. list_calendars() → trouver le calendrier "Productivitwo"`,
        `2. list_events(calendarId, "${date}T00:00:00Z", "${date}T23:59:59Z") → events existants`,
        `3. Supprimer les events dont description contient "source: productivitwo"`,
        `4. create_event() pour chaque bloc SAUF les miroirs 📅 (déjà dans l'agenda)`,
        `   description format : "source: productivitwo | category: [project|routine|break|personal]"`,
        `   colorId : routine=2, project=7, break=5, personal=4`,
      ]
    : [];

  return [
    `══════════════════════════════════════════`,
    `📋 CONTEXTE PLANIFICATION — ${date} (${startLabel}-${endHour}h)`,
    `══════════════════════════════════════════`,
    ...autoPlanBanner(autoPlanEnabled, date),
    ...(isToday
      ? [
          ``,
          `⏰ Il est ${nowInParis().hm} — ne planifie AUCUN bloc avant ${floorHm}.`,
          `   Les blocs déjà passés du programme existant restent tels quels`,
          `   (ne pas les recréer, ne pas les décaler).`,
        ]
      : []),
    ``,
    `── CONTEXTE UTILISATEUR ──`,
    userContext,
    ``,
    `── PROGRAMME EXISTANT ──`,
    existingSchedule,
    ...rankLines,
    ``,
    `── PROJETS ACTIFS (${projectDetails.length}) ──`,
    projectDetails.length > 0 ? projectDetails.join("\n\n---\n\n") : "Aucun projet actif.",
    ``,
    `── ACTIONS VISÉES POUR CE JOUR (${focusedToday.length}) ──`,
    `Jour visé (focusDate) = l'intention de l'utilisateur, pas un bloc : elles passent en tête de la file`,
    `des blocs d'activité. Dimensionne les blocs d'activité avec ; ne crée JAMAIS un bloc par action.`,
    focusedToday.length > 0 ? focusedToday.join("\n") : "  Aucune.",
    ``,
    `── ACTIVITÉS-TEMPS PROGRAMMABLES (${timeActivities.length}) ──`,
    `Un bloc d'ACTIVITÉ porte UNIQUEMENT activityId (sans projet/tâche/action), titre = le nom de`,
    `l'activité : au ▶, l'app propose la prochaine action de chaque projet lié (en retard d'abord).`,
    `C'est LA façon de programmer le travail de fond — un bloc par activité, pas un bloc par action :`,
    timeActivities.length > 0 ? timeActivities.join("\n") : "  Aucune.",
    ...timeBlock,
    ``,
    `══════════════════════════════════════════`,
    `WORKFLOW :`,
    `1. Les rendez-vous Google Agenda sont DÉJÀ dans le programme existant (blocs 📅) :`,
    `   planifie AUTOUR, ne les recrée jamais dans schedule_day (ils seraient écartés).`,
    `   list_events() ne sert qu'à voir des rendez-vous pas encore importés.`,
    `2. Générer les blocs (${startLabel}-${endHour}h) : tâches Gantt + routines + activités-temps + pauses`,
    `   → Tâche la plus proche de la deadline en premier`,
    `   → Arbitre selon objectives[] du contexte : les engagements en retard (onTrack:false) passent en premier`,
    `   → BATCHING GTD : les actions portent un champ "context" (@maison, @bureau, @courses…) —`,
    `     regroupe en séquences ADJACENTES les blocs dont les actions partagent le même contexte`,
    `     (toutes les courses ensemble, tout l'@ordinateur d'affilée…) pour éviter les allers-retours`,
    `   → Ne pas recréer les blocs marqués [supprimé par l'utilisateur]`,
    `   → DATES : le JOUR VISÉ d'une action (focusDate) dit quand l'utilisateur veut la faire — c'est la date par`,
    `     défaut ; pour reporter une action à un autre jour → update_action {focusDate}, jamais un bloc. L'échéance`,
    `     (dueDate, ou la date de la tâche) n'est qu'une vraie date butoir : programme d'abord ce qui échoit le plus tôt.`,
    `   → BLOCS : 30 min minimum pour un bloc de travail. Le travail de fond = blocs d'ACTIVITÉ`,
    `     (activityId seul, titre = nom de l'activité, durée d'après la charge ci-dessus) — JAMAIS un`,
    `     bloc par action ni une action recopiée : la file des prochaines actions se calcule dans l'app.`,
    `     Un bloc de tâche (projectId + taskId) seulement pour le DATÉ : séance, jalon, rendez-vous.`,
    `     Routines, pauses, prep et rendez-vous gardent leur durée.`,
    `   → TITRES de bloc : verbe + objet, ≤ 8 mots, sans code ni parenthèse (le bloc est lié par`,
    `     taskId / actionId, l'app affiche le reste).`,
    ...modeRules(modeFromContext(userContext)),
    ...restLines(userContext),
    ...budgetRules(budgetFromContext(userContext)),
    `   → DURÉES : chaque action/tâche programmée SANS estimatedMin → estime-la en appliquant le`,
    `     facteur « estimé vs réel » ci-dessus, et POSE-LA (update_action pour une action,`,
    `     update_task pour une tâche) ; la durée du bloc = cette estimation. Une action déjà`,
    `     au-delà de son estimation : prévois le reste, pas l'estimation entière.`,
    `3. schedule_day("${date}", blocks[])`,
    `4. PRÉPARATION LA VEILLE : pour tout bloc matinal (avant 9h30) qui exige du`,
    `   matériel ou de la logistique (sport, déplacement, cuisine), ajoute via`,
    `   add_prep_block un bloc de préparation de 5 min la veille au soir (défaut`,
    `   21:45), lié via prepForDate + prepForBlockId au bloc matinal. Le user`,
    `   coche la prep en un tap → le lendemain « les affaires sont prêtes depuis hier ».`,
    ...calendarSync,
    `══════════════════════════════════════════`,
  ].join("\n");
}

async function executePlanWeek(
  uid: string,
  args: { startDate?: string; syncToCalendar?: boolean }
): Promise<string> {
  const today = todayInParis();
  let startDate = args.startDate;
  if (!startDate) {
    const d = new Date(today);
    const day = d.getDay();
    const daysToMonday = day === 1 ? 0 : day === 0 ? 1 : 8 - day;
    d.setDate(d.getDate() + daysToMonday);
    startDate = todayInParis(d);
  }
  if (!/^\d{4}-\d{2}-\d{2}$/.test(startDate)) return `Date invalide : ${startDate}`;

  const weekDates: string[] = [];
  const start = new Date(startDate);
  for (let i = 0; weekDates.length < 5; i++) {
    const d = new Date(start);
    d.setDate(start.getDate() + i);
    const day = d.getDay();
    if (day !== 0 && day !== 6) weekDates.push(todayInParis(d));
  }

  const [userContext] = await Promise.all([executeGetUserContext(uid)]);

  const projectsSnap = await db.collection(`users/${uid}/projects`)
    .where("status", "==", "active").get();
  const projectDetails: string[] = [];
  for (const doc of projectsSnap.docs) {
    if (doc.data().paused === true) continue; // en pause = pas planifié
    projectDetails.push(await executeGetProject(uid, doc.id));
  }

  const schedules: string[] = [];
  for (const d of weekDates) {
    const s = await executeGetDaySchedule(uid, d);
    schedules.push(`${d} : ${s}`);
  }

  const syncNote = args.syncToCalendar === true && !(await nativeGcalSync(uid))
    ? `\n📅 SYNC GOOGLE CALENDAR : après chaque schedule_day(), créer les events dans le calendrier "Productivitwo" (colorId: routine=2, project=7, break=5, personal=4) — jamais les miroirs 📅.`
    : `\n📅 Les rendez-vous Google Agenda (blocs 📅) sont déjà dans les programmes : planifie autour, ne les recrée pas.`;

  return [
    `══════════════════════════════════════════`,
    `📋 CONTEXTE PLANIFICATION SEMAINE`,
    `${weekDates[0]} → ${weekDates[4]}`,
    `══════════════════════════════════════════`,
    ...(weekDates.includes(today)
      ? [
          ``,
          `⏰ Il est ${nowInParis().hm} — pour AUJOURD'HUI (${today}), ne planifie`,
          `   aucun bloc avant ${nextQuarterHour()} (jamais d'heures déjà passées).`,
        ]
      : []),
    ``,
    `── CONTEXTE UTILISATEUR ──`,
    userContext,
    ``,
    `── PROGRAMMES EXISTANTS ──`,
    schedules.join("\n"),
    ``,
    `── PROJETS ACTIFS (${projectDetails.length}) ──`,
    projectDetails.length > 0 ? projectDetails.join("\n\n---\n\n") : "Aucun projet actif.",
    ``,
    `══════════════════════════════════════════`,
    `WORKFLOW :`,
    `0. Revue des orphelins : appelle weekly_review() et soumets ses points à l'utilisateur AVANT de planifier`,
    `   (jalons passés non cochés, clôtures en retard, projets à mettre en veille, doublons) — rien n'est modifié sans son accord.`,
    `1. Répartir les tâches Gantt sur les 5 jours (deadline proche = premier)`,
    `2. Max ~6h de travail projet par jour · inclure routines matin/soir`,
    `   → BATCHING GTD : regroupe en séquences adjacentes les blocs dont les actions partagent le même "context" (@maison, @courses…)`,
    `3. Pour chaque jour, schedule_day("YYYY-MM-DD", blocks[])`,
    syncNote,
    `4. Afficher un résumé semaine`,
    `══════════════════════════════════════════`,
  ].join("\n");
}

async function executeSyncCalendar(uid: string, date?: string): Promise<string> {
  const today = todayInParis();
  const targetDate = date ?? today;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(targetDate)) return `Date invalide : ${targetDate}`;
  if (await nativeGcalSync(uid)) {
    return `🗓️ Google Agenda est connecté dans l'app : le programme du ${targetDate} y est synchronisé automatiquement. ` +
      `N'appelle PAS create_event / delete_event — rien d'autre à faire.`;
  }

  const snap = await db.doc(`users/${uid}/daily_schedules/${targetDate}`).get();
  if (!snap.exists) {
    return `Aucun programme Productivitwo pour le ${targetDate}. Appelle plan_day("${targetDate}") pour en créer un.`;
  }

  const data = snap.data() as Record<string, unknown>;
  const blocks = (data.blocks as Array<Record<string, unknown>>) ?? [];
  // Les miroirs (gcalEventId) sont des rendez-vous qui existent déjà dans
  // l'agenda : les renvoyer les dupliquerait.
  const activeBlocks = blocks.filter((b) => b.status !== "deleted" && b.gcalEventId == null);

  const colorMap: Record<string, number> = { routine: 2, project: 7, break: 5, personal: 4 };

  const eventLines = activeBlocks.map((b) => {
    const [sh, sm] = (b.startTime as string).split(":").map(Number);
    const endMin = sh * 60 + sm + (b.durationMin as number);
    const eh = Math.floor(endMin / 60);
    const em = endMin % 60;
    const pad = (n: number) => String(n).padStart(2, "0");
    const start = `${targetDate}T${pad(sh)}:${pad(sm)}:00`;
    const end   = `${targetDate}T${pad(eh)}:${pad(em)}:00`;
    const colorId = colorMap[b.category as string] ?? 7;
    const desc = `source: productivitwo | category: ${b.category}${b.projectId ? ` | projectId: ${b.projectId}` : ""}`;
    return `  • "${b.title}" ${pad(sh)}:${pad(sm)}-${pad(eh)}:${pad(em)} colorId=${colorId}\n    description="${desc}"\n    startTime="${start}" endTime="${end}"`;
  });

  return [
    `📅 SYNC GOOGLE CALENDAR — ${targetDate}`,
    `Programme Productivitwo : ${activeBlocks.length} bloc(s) à synchroniser`,
    ``,
    `ÉTAPES :`,
    `1. list_calendars() → trouver le calendarId du calendrier "Productivitwo"`,
    `2. list_events(calendarId, "${targetDate}T00:00:00Z", "${targetDate}T23:59:59Z")`,
    `3. Supprimer les events dont description contient "source: productivitwo"`,
    `4. Créer les events suivants :`,
    ...eventLines,
    ``,
    `Note : ne pas dupliquer les events déjà présents dans le calendrier principal.`,
    `Les rendez-vous importés de l'agenda (blocs 📅) ne sont volontairement pas listés.`,
  ].join("\n");
}

async function executeGetDaySchedule(uid: string, date: string): Promise<string> {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return `Date invalide : ${date}. Format attendu : YYYY-MM-DD`;
  const snap = await db.doc(`users/${uid}/daily_schedules/${date}`).get();
  if (!snap.exists) return `Aucun programme pour le ${date}.`;
  const data = snap.data() as Record<string, unknown>;
  // Ordre chronologique garanti — le tableau Firestore est en ordre
  // d'insertion (même correctif que todaySchedule dans get_user_context).
  const blocks = ((data.blocks as Array<Record<string, unknown>>) ?? [])
    .slice()
    .sort((a, b) => String(a.startTime).localeCompare(String(b.startTime)));
  const statusIcon = (s: string) =>
    s === "done" ? "✅" : s === "skipped" ? "⏭" : s === "deleted" ? "❌" : "⬜";
  const lines = blocks.map((b) => {
    const icon = statusIcon(b.status as string);
    const mt = b.movedTo as { date?: string; startTime?: string } | null | undefined;
    const deletedNote = b.status === "deleted"
      ? " [supprimé par l'utilisateur — ne pas recréer]"
      : b.status === "skipped"
        ? (mt ? ` [déplacé → ${mt.date} ${mt.startTime} — hors de la vue, ne pas recréer]`
              : ` [sauté${b.skipReason ? ` — ${b.skipReason}` : ""} — hors de la vue]`)
        : "";
    // Miroir d'un rendez-vous Google Agenda : il est DÉJÀ dans le programme et
    // dans l'agenda — Claude ne doit ni le recréer dans schedule_day ni le
    // renvoyer vers Google Calendar.
    const mirrorNote = b.gcalEventId != null && b.status !== "deleted"
      ? " 📅 [rendez-vous Google Agenda — déjà dans le programme : ne pas recréer, ne pas synchroniser]"
      : "";
    // id indispensable (mark_block_done le demande) + rattachements pour
    // savoir quel projet/tâche/activité le bloc sert (constaté au test du
    // connecteur : impossible de valider un bloc sans son id).
    const links = [
      `id:${b.id}`,
      ...(b.projectId ? [`projet:${b.projectId}`] : []),
      ...(b.taskId ? [`tâche:${b.taskId}`] : []),
      ...(b.activityId ? [`activité:${b.activityId}`] : []),
      ...(b.actionId ? [`action:${b.actionId}`] : []),
      ...extraTargetLinks((b as Record<string, unknown>).extraTargets),
    ].join(" · ");
    return `${icon} ${b.startTime} (${b.durationMin}min) — ${b.title} [${b.category}] (${links})${mirrorNote}${deletedNote}`;
  });
  // L'intention du jour (onglet Objectifs) fait partie du contexte : le
  // programme généré/ajusté doit la servir.
  const intention = typeof data.intention === "string" && data.intention.trim() !== ""
    ? `🎯 Intention du jour : « ${data.intention} »\n`
    : "";
  return `${intention}Programme du ${date} (généré par ${data.generatedBy}) :\n${lines.join("\n")}`;
}

// ── Déroulés réutilisables (session_templates) ────────────────────────────────
// La playlist ordonnée d'une séance sur UNE activité-temps : le chrono trace
// le temps sur l'activité, le player de Maintenant égrène les étapes.

type SessionStepArg = { title: string; routineId?: string; checklist?: string[] };

async function normalizeSessionSteps(
  uid: string,
  steps: SessionStepArg[]
): Promise<{ steps: Array<Record<string, unknown>>; error?: string }> {
  const actsSnap = await db.collection(`users/${uid}/activities`).get();
  const routines = new Map(
    actsSnap.docs
      .map((d) => d.data() as Record<string, unknown>)
      .filter((a) => a.type === "habit" && a.deleted !== true)
      .map((a) => [a.id as string, a.name as string])
  );
  const out: Array<Record<string, unknown>> = [];
  for (const s of steps) {
    const title = (s.title ?? "").trim();
    if (!title) continue;
    if (s.routineId != null && !routines.has(s.routineId)) {
      return { steps: [], error: `Routine introuvable : ${s.routineId} (étape « ${title} »). Vérifie les ids via get_user_context.` };
    }
    out.push({
      id: uuidv4(),
      title,
      kind: s.routineId != null ? "routine" : "check",
      routineId: s.routineId ?? null,
      checklist: (s.checklist ?? []).map((c) => String(c).trim()).filter((c) => c !== ""),
    });
  }
  if (!out.length) return { steps: [], error: "Aucune étape valide fournie." };
  return { steps: out };
}

async function executeListSessionTemplates(uid: string): Promise<string> {
  const snap = await db.collection(`users/${uid}/session_templates`).get();
  const tpls = snap.docs
    .map((d) => d.data() as Record<string, unknown>)
    .filter((t) => t.archived !== true);
  if (!tpls.length) {
    return "Aucun déroulé — crée une séance avec create_session_template.";
  }
  const actsSnap = await db.collection(`users/${uid}/activities`).get();
  const names = new Map(
    actsSnap.docs.map((d) => [d.data().id as string, d.data().name as string])
  );
  return tpls
    .map((t) => {
      const steps = ((t.steps as Array<Record<string, unknown>>) ?? [])
        .map((s, i) =>
          `  ${i + 1}. ${s.title}${s.kind === "routine" ? " · routine" : ""}` +
          `${((s.checklist as unknown[]) ?? []).length > 0 ? ` · checklist ×${(s.checklist as unknown[]).length}` : ""}`)
        .join("\n");
      return `• « ${t.title} » (id: ${t.id}) — activité : ${names.get(t.activityId as string) ?? t.activityId}\n${steps}`;
    })
    .join("\n");
}

async function executeCreateSessionTemplate(
  uid: string,
  args: { activityId: string; title: string; steps: SessionStepArg[] }
): Promise<string> {
  const actSnap = await db.collection(`users/${uid}/activities`).doc(args.activityId).get();
  const act = actSnap.data() as Record<string, unknown> | undefined;
  if (!actSnap.exists || act?.deleted === true) {
    return `Activité introuvable : ${args.activityId}`;
  }
  if (act?.type !== "time") {
    return `« ${act?.name ?? args.activityId} » n'est pas une activité-temps — un déroulé trace son temps sur une activité-temps (la routine est une ÉTAPE, pas le contenant).`;
  }
  const title = (args.title ?? "").trim();
  if (!title) return "Titre requis.";
  const norm = await normalizeSessionSteps(uid, args.steps ?? []);
  if (norm.error) return `❌ ${norm.error}`;
  const id = uuidv4();
  await db.collection(`users/${uid}/session_templates`).doc(id).set({
    id,
    title,
    activityId: args.activityId,
    steps: norm.steps,
    archived: false,
    createdAt: new Date().toISOString(),
  });
  return `✅ Déroulé « ${title} » créé (id: ${id}) sur « ${act?.name} » — ${norm.steps.length} étape(s). Il apparaît dans la fiche de l'activité ; programmable via schedule_day (sessionTemplateId + activityId).`;
}

async function executeUpdateSessionTemplate(
  uid: string,
  args: { templateId: string; title?: string; steps?: SessionStepArg[]; archived?: boolean }
): Promise<string> {
  const ref = db.collection(`users/${uid}/session_templates`).doc(args.templateId);
  const snap = await ref.get();
  if (!snap.exists) return `Déroulé introuvable : ${args.templateId}`;
  const patch: Record<string, unknown> = {};
  if (typeof args.title === "string" && args.title.trim() !== "") {
    patch.title = args.title.trim();
  }
  if (args.steps != null) {
    const norm = await normalizeSessionSteps(uid, args.steps);
    if (norm.error) return `❌ ${norm.error}`;
    patch.steps = norm.steps;
  }
  if (typeof args.archived === "boolean") patch.archived = args.archived;
  if (!Object.keys(patch).length) return "Rien à modifier (title, steps ou archived).";
  await ref.set(patch, { merge: true });
  const t = (snap.data() as Record<string, unknown>).title;
  return args.archived === true
    ? `✅ Déroulé « ${t} » archivé.`
    : `✅ Déroulé « ${patch.title ?? t} » mis à jour${patch.steps ? ` — ${(patch.steps as unknown[]).length} étape(s)` : ""}.`;
}

async function executeScheduleDay(
  uid: string,
  date: string,
  blocks: Array<{
    startTime: string;
    durationMin: number;
    title: string;
    category: string;
    projectId?: string;
    taskId?: string;
    activityId?: string;
    actionId?: string;
    kind?: string;
    prepForDate?: string;
    prepForBlockId?: string;
    domainId?: string;
    skipReason?: string;
    reportReason?: string;
    sessionTemplateId?: string;
    timeBlock?: string;
    extraTargets?: unknown;
  }>,
  opts: { mode?: string; generatedBy?: string } = {}
): Promise<string> {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return `Date invalide : ${date}. Format attendu : YYYY-MM-DD`;
  if (!blocks?.length) return `Aucun bloc fourni — le programme n'a pas été enregistré.`;
  // mode "fill" (programmation automatique) : le programme existant est gardé
  // tel quel, les entrants ne remplissent que les trous. Défaut "replace".
  const fill = opts.mode === "fill";
  const generatedBy = opts.generatedBy === "auto" ? "auto" : "claude";

  const normalizedBlocks = blocks.map((b) => ({
    id: uuidv4(),
    startTime: b.startTime,
    durationMin: b.durationMin,
    title: b.title,
    category: b.category,
    projectId: b.projectId ?? null,
    taskId: b.taskId ?? null,
    activityId: b.activityId ?? null,
    actionId: b.actionId ?? null, // action ciblée (propre à une activité OU action de projet)
    status: "pending",
    doneAt: null,
    kind: b.kind ?? "normal", // "normal" | "prep" | "bilan" | "session"
    prepForDate: b.prepForDate ?? null,
    prepForBlockId: b.prepForBlockId ?? null,
    domainId: b.domainId ?? null, // domaine ciblé (kind:"session")
    skipReason: b.skipReason ?? null, // pourquoi l'engagement a sauté (check-in)
    reportReason: b.reportReason ?? null, // raison donnée au moment du report
    sessionTemplateId: b.sessionTemplateId ?? null, // séance (déroulé) → ▶ = player
    // Bloc de TEMPS (2026-10-31) : "deep" | "small" | "buffer", sans source.
    // "morning" = Miracle morning : le bloc réserve le moment Miracle Morning (le Sniper déroule ses routines).
    // "leisure" (2026-11-18) = Détente : du temps pour souffler, qui ne pèse sur rien.
    ...(b.timeBlock === "deep" || b.timeBlock === "small" || b.timeBlock === "morning" || b.timeBlock === "leisure" || b.timeBlock === "buffer"
      ? { timeBlock: b.timeBlock }
      : {}),
    // Plusieurs cibles (2026-11-16) : les suivantes, la principale reste projectId / taskId.
    ...((extra) => (extra.length ? { extraTargets: extra } : {}))(normalizeExtraTargets(b.extraTargets, b)),
  }));

  // Remplacer les blocs ne doit pas effacer les faits trackés au niveau du
  // doc (dayReason du check-in, plannedAt/plannedSameDay du rattrapage).
  const ref = db.doc(`users/${uid}/daily_schedules/${date}`);
  const prev = await ref.get();
  const prevData = prev.exists ? (prev.data() as Record<string, unknown>) : {};
  // Les blocs posés par d'autres flux survivent au remplacement : preps du
  // soir (add_prep_block), bilans d'essai (renégociation 12c, posés à J+14),
  // sessions de définition de domaine (onboarding 18b) — et les MIROIRS
  // d'événements Google Agenda (tous statuts : un remplacement de programme
  // ne peut pas effacer un rendez-vous, ni ressusciter un miroir swipé).
  const prevBlocks = (prevData.blocks as Array<Record<string, unknown>>) ?? [];
  // Le vécu est immuable (B10) : un remplacement ne touche jamais un bloc
  // FAIT ni un bloc sur lequel un chrono réel a tourné ; un bloc passé non
  // fait a sauté, il se remplace comme un bloc futur (non relisté = retiré).
  // Un entrant qui chevauche un bloc vécu est écarté comme en mode compléter.
  const daySessions: DaySession[] = fill ? [] : await readDaySessions(uid, date);
  const settledCtx = { sessions: daySessions };
  const settled = fill ? [] : prevBlocks.filter((b) => isSettledBlock(b, settledCtx));
  const preserved = fill ? prevBlocks : prevBlocks
    .filter((b) =>
      isSettledBlock(b, settledCtx) ||
      b.gcalEventId != null ||
      // Défi programmé 🔥 = engagement pris (alarme locale armée côté app) —
      // un remplacement de programme ne l'efface jamais en silence.
      (b.challenge === true && b.status !== "deleted") ||
      ((b.kind === "prep" || b.kind === "bilan" || b.kind === "session") &&
        b.status !== "deleted"));
  // Un bloc entrant qui doublonne un miroir agenda (même début + même titre
  // ou durée) n'est PAS recréé : le rendez-vous est déjà là (doublons
  // constatés dans Aujourd'hui, 2026-10-02).
  const { kept: afterMirrors, dropped } = splitAgainstMirrors(normalizedBlocks, preserved);
  // En mode compléter, un entrant qui chevauche un bloc existant (fait, manuel,
  // reporté…) est écarté : on ne touche pas à ce qui est déjà posé.
  const { kept: newBlocks, conflicts } = fill
    ? fillAgainstExisting(afterMirrors, preserved)
    : fillAgainstExisting(afterMirrors, settled);
  // B12 — un bloc passé non fait et NON relisté a sauté : il sort de la vue
  // mais reste tracé (status skipped, cause « replanifie ») pour le check-in
  // du soir et estimate_accuracy. Relisté (même titre) = simplement re-posé,
  // pas de trace.
  const traces = fill ? [] : traceUnlisted(prevBlocks, preserved, newBlocks);

  await ref.set({
    date,
    generatedBy,
    generatedAt: FieldValue.serverTimestamp(),
    blocks: [...preserved, ...traces, ...newBlocks],
    dayReason: prevData.dayReason ?? null,
    plannedAt: prevData.plannedAt ?? null,
    plannedSameDay: prevData.plannedSameDay ?? false,
    dayMode: prevData.dayMode ?? "normal", // mode soirée réversible (23c)
    dayModeActivatedAt: prevData.dayModeActivatedAt ?? null,
    unavailableUntil: prevData.unavailableUntil ?? null, // « je suis le flow »
    unavailableReason: prevData.unavailableReason ?? null,
    reviewedAt: prevData.reviewedAt ?? null, // « point fait » — jamais effacé
    energyState: prevData.energyState ?? null, // état déclaré (24a) — un fait
    recoverySequence: prevData.recoverySequence ?? null, // remontée (25) — idem
    intention: prevData.intention ?? null, // intention du jour (onglet Objectifs)
  });

  const lines = newBlocks.map((b) => `• ${b.startTime} (${b.durationMin}min) — ${b.title}`);
  const skipped = dropped.length
    ? `\n📅 ${dropped.length} bloc(s) non recréé(s) — déjà présents comme rendez-vous Google Agenda : ${dropped.map((b) => `${b.startTime} ${b.title}`).join(", ")}`
    : "";
  // B9 : un bloc écarté n'est pas perdu en silence — on indique le créneau
  // libre le plus proche (dans la journée active) pour le reposer.
  let clashed = "";
  if (conflicts.length) {
    // B11 : suggestion vers l'avant seulement — à partir de maintenant (heure
    // vécue, si c'est aujourd'hui) ou de l'heure demandée, jamais depuis 00:00.
    const metaSnap = await db.doc(`users/${uid}/data/meta`).get();
    const tzOffset = metaSnap.exists ? (metaSnap.data() as Record<string, unknown>).tzOffsetMin : null;
    const lived = userDayParts(typeof tzOffset === "number" ? tzOffset : null);
    const nowMin = lived.ymd === date ? toMin(lived.hm) : 0;
    const busy = [...preserved, ...newBlocks];
    const hints = conflicts.map(({ block: b, by }) => {
      const found = nextFreeSlot(b, busy, Math.max(nowMin, toMin(b.startTime)));
      const byLabel = `occupé par « ${by.title} » (${by.startTime}, ${by.durationMin} min, ${by.status}, id:${by.id})`;
      const slot = found.slot
        ? ` → prochain créneau libre : ${found.slot}`
        : ` → aucun créneau de ${b.durationMin} min libre avant ${found.until ? `« ${found.until.title} » ${found.until.startTime}` : "minuit"}`;
      return `${b.startTime} ${b.title} — ${byLabel}${slot}`;
    });
    clashed = `\n⛔ ${conflicts.length} bloc(s) écarté(s) : ${hints.join(" · ")}` +
      `\n   Repose-les avec schedule_day(mode:"fill") à l'heure indiquée, ou libère le créneau avec ` +
      `update_block(status:"skipped" | delete:true) si le bloc occupant a sauté.`;
  }
  const livedNote = (settled.length
    ? ` · ${settled.length} bloc(s) vécu(s) conservé(s) (faits, chrono rattaché, sautés / retirés)`
    : "") + (traces.length
    ? ` · ${traces.length} bloc(s) non relisté(s) tracé(s) comme sautés (hors de la vue)`
    : "");
  const head = fill
    ? `✅ Programme du ${date} complété — ${newBlocks.length} bloc(s) ajouté(s), ${prevBlocks.length} existant(s) conservé(s)`
    : `✅ Programme du ${date} enregistré — ${newBlocks.length} bloc(s)${livedNote}`;
  const hashed = blockAdvice(newBlocks as unknown as Parameters<typeof blockAdvice>[0]);
  return `${head}\n${lines.join("\n")}${skipped}${clashed}${hashed}`;
}


// ── Interventions (brief 2026-10, § 2.2) ─────────────────────────────────────
// Objet natif porté par le projet (`interventions[]`) + trois tâches taguées.
// Logique pure dans interventions.ts ; ici : lecture/écriture Firestore.

type AnyRec = Record<string, unknown>;

const sanitizeTasks = (raw: unknown): AnyRec[] =>
  ((raw as AnyRec[]) ?? []).map((t) => JSON.parse(JSON.stringify(t, (_k, v) =>
    v && typeof v === "object" && typeof v.toDate === "function" ? v.toDate().toISOString() : v)));

function pickTemplateAction(raw: unknown): TemplateAction {
  if (typeof raw === "string") return { title: clampStr(raw, 200, "action") };
  const o = (raw ?? {}) as AnyRec;
  return {
    title: clampStr(o.title, 200, "action.title"),
    ...(Array.isArray(o.contexts) ? { contexts: o.contexts.filter((c): c is string => typeof c === "string") }
      : typeof o.context === "string" ? { contexts: [o.context] } : {}),
    ...(typeof o.estimatedMin === "number" ? { estimatedMin: o.estimatedMin } : {}),
  };
}

/** Normalise un modèle (stocké ou reçu) ; les parties absentes prennent le défaut. */
function pickTemplate(raw: AnyRec, fallbackId?: string): InterventionTemplate {
  const prep = (raw.prep ?? {}) as AnyRec;
  const closure = (raw.closure ?? {}) as AnyRec;
  const num = (v: unknown, d: number) => (typeof v === "number" && v >= 0 ? Math.round(v) : d);
  return {
    id: typeof raw.id === "string" && raw.id ? raw.id : fallbackId ?? uuidv4(),
    name: clampStr(raw.name ?? "Modèle", 100, "template.name"),
    ...(typeof raw.startTime === "string" ? { startTime: raw.startTime } : {}),
    ...(typeof raw.endTime === "string" ? { endTime: raw.endTime } : {}),
    ...(typeof raw.place === "string" ? { place: raw.place } : {}),
    ...(typeof raw.sessionContext === "string" ? { sessionContext: raw.sessionContext } : {}),
    prep: {
      daysBefore: num(prep.daysBefore, DEFAULT_TEMPLATE.prep.daysBefore),
      endDaysBefore: num(prep.endDaysBefore, DEFAULT_TEMPLATE.prep.endDaysBefore),
      actions: Array.isArray(prep.actions) ? prep.actions.map(pickTemplateAction) : DEFAULT_TEMPLATE.prep.actions,
    },
    closure: {
      daysAfter: num(closure.daysAfter, DEFAULT_TEMPLATE.closure.daysAfter),
      actions: Array.isArray(closure.actions) ? closure.actions.map(pickTemplateAction) : DEFAULT_TEMPLATE.closure.actions,
    },
  };
}

async function loadTemplates(uid: string): Promise<InterventionTemplate[]> {
  const snap = await db.doc(`users/${uid}/data/meta`).get();
  const raw = snap.exists ? (snap.data() as AnyRec).interventionTemplates : null;
  return Array.isArray(raw) ? raw.map((r) => pickTemplate(r as AnyRec)) : [];
}

function fmtTemplate(t: InterventionTemplate): string {
  const acts = (as: TemplateAction[]) => as.map((a) => `${a.title}${a.estimatedMin ? ` (${a.estimatedMin} min)` : ""}`).join(" · ");
  return `• [${t.id}] ${t.name}` +
    (t.startTime && t.endTime ? ` · ${hmFr(t.startTime)}–${hmFr(t.endTime)}` : "") +
    (t.place ? ` · ${t.place}` : "") + (t.sessionContext ? ` · ${t.sessionContext}` : "") +
    `\n    prépa J-${t.prep.daysBefore} → J-${t.prep.endDaysBefore} : ${acts(t.prep.actions)}` +
    `\n    clôture J → J+${t.closure.daysAfter} : ${acts(t.closure.actions)}`;
}

async function executeManageInterventionTemplates(
  uid: string,
  args: { action: string; templateId?: string; template?: AnyRec }
): Promise<string> {
  const metaRef = db.doc(`users/${uid}/data/meta`);
  const templates = await loadTemplates(uid);
  const list = () => [
    `Modèles d'intervention (${templates.length}) — « default » = modèle intégré, toujours disponible :`,
    fmtTemplate(DEFAULT_TEMPLATE),
    ...templates.map(fmtTemplate),
  ].join("\n");
  switch (args.action) {
    case "list":
      return list();
    case "add": {
      if (!args.template) return "❌ template requis.";
      let t: InterventionTemplate;
      try { t = pickTemplate(args.template); } catch (e) { return `❌ ${e instanceof Error ? e.message : e}`; }
      if (templates.some((x) => x.id === t.id)) return `❌ Un modèle porte déjà l'id ${t.id}.`;
      await metaRef.set({ interventionTemplates: [...templates, t] }, { merge: true });
      return `✅ Modèle créé.\n${fmtTemplate(t)}\n→ add_intervention(projectId, title, date, templateId: "${t.id}")`;
    }
    case "update": {
      const idx = templates.findIndex((x) => x.id === args.templateId);
      if (idx < 0) return `❌ Modèle introuvable : ${args.templateId}`;
      let t: InterventionTemplate;
      try { t = pickTemplate({ ...templates[idx], ...(args.template ?? {}), id: templates[idx].id }); }
      catch (e) { return `❌ ${e instanceof Error ? e.message : e}`; }
      const next = templates.slice(); next[idx] = t;
      await metaRef.set({ interventionTemplates: next }, { merge: true });
      return `✅ Modèle mis à jour.\n${fmtTemplate(t)}`;
    }
    case "delete": {
      if (!templates.some((x) => x.id === args.templateId)) return `❌ Modèle introuvable : ${args.templateId}`;
      await metaRef.set({ interventionTemplates: templates.filter((x) => x.id !== args.templateId) }, { merge: true });
      return `✅ Modèle ${args.templateId} supprimé (les interventions créées avec restent intactes).`;
    }
    default:
      return `❌ action inconnue : ${args.action} (list | add | update | delete)`;
  }
}

async function executeAddIntervention(
  uid: string,
  args: {
    projectId: string; title: string; date: string; startTime?: string; endTime?: string; place?: string;
    templateId?: string; docUrl?: string; steps?: string[]; prepActions?: unknown[]; closureActions?: unknown[];
  }
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(args.projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${args.projectId}`;
  const data = snap.data() as AnyRec;
  const templates = await loadTemplates(uid);
  const tpl = args.templateId && args.templateId !== "default"
    ? templates.find((t) => t.id === args.templateId) : DEFAULT_TEMPLATE;
  if (!tpl) return `❌ Modèle introuvable : ${args.templateId} (manage_intervention_templates list)`;
  const input = {
    title: args.title, date: args.date,
    startTime: args.startTime ?? tpl.startTime ?? "", endTime: args.endTime ?? tpl.endTime ?? "",
    place: args.place ?? tpl.place, templateId: tpl.id === "default" ? undefined : tpl.id, docUrl: args.docUrl,
  };
  const err = validateInput(input);
  if (err) return `❌ ${err}${!input.startTime ? " — passe startTime/endTime ou un modèle qui les fixe" : ""}.`;
  let prepActions: TemplateAction[] | undefined, closureActions: TemplateAction[] | undefined;
  try {
    prepActions = Array.isArray(args.prepActions) ? args.prepActions.map(pickTemplateAction) : undefined;
    closureActions = Array.isArray(args.closureActions) ? args.closureActions.map(pickTemplateAction) : undefined;
  } catch (e) { return `❌ ${e instanceof Error ? e.message : e}`; }
  const intervention = buildIntervention(input);
  const { prep, session, closure } = buildInterventionTasks(intervention, tpl, {
    phases: (data.phases as AnyRec[]) ?? [],
    steps: Array.isArray(args.steps) ? args.steps.map(String) : [],
    prepActions, closureActions,
  });
  await ref.update({
    interventions: FieldValue.arrayUnion(intervention),
    tasks: FieldValue.arrayUnion(prep, session, closure),
    updatedAt: FieldValue.serverTimestamp(),
  });
  return [
    `✅ Intervention « ${intervention.title} » créée — ${dayLabelFr(args.date)} ${hmFr(input.startTime)}–${hmFr(input.endTime)}` +
      (input.place ? ` · ${input.place}` : "") + ` (modèle : ${tpl.name})`,
    `• interventionId : ${intervention.id}`,
    `• 📝 Préparer (${prep.startDate} → ${prep.endDate}, ${(prep.actions as AnyRec[]).length} actions) : ${prep.id}`,
    `• 🎯 Séance (jalon, ${(session.actions as AnyRec[])[0] && ((session.actions as AnyRec[])[0].checklist as AnyRec[]).length} étapes) : ${session.id}`,
    `• ✅ Clôturer (${closure.startDate} → ${closure.endDate}, ${(closure.actions as AnyRec[]).length} actions) : ${closure.id}`,
    prep.phaseId ? `• phase : ${prep.phaseId}` : `⚠️ aucune phase ne couvre le ${args.date} — tâches sans phase (update_task {phaseId} si besoin)`,
  ].join("\n");
}

async function executeUpdateIntervention(
  uid: string,
  args: {
    projectId: string; interventionId: string; title?: string; date?: string; startTime?: string; endTime?: string;
    place?: string | null; docUrl?: string | null; status?: string; debriefText?: string; carryOver?: string[];
    mergeFrom?: string;
  }
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(args.projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${args.projectId}`;
  const data = snap.data() as AnyRec;
  let interventions = sanitizeTasks(data.interventions);
  let tasks = sanitizeTasks(data.tasks);
  const notes: string[] = [];
  if (args.mergeFrom) {
    try {
      const r = mergeInterventions(tasks, interventions, args.interventionId, args.mergeFrom);
      tasks = r.tasks; interventions = r.interventions;
      for (const m of r.moved) {
        notes.push(`fusion : « ${m.task.title} » → ${m.role}${m.demoted ? " (rôle principal déjà tenu → extra)" : ""}`);
      }
      notes.push(`intervention ${args.mergeFrom} retirée`);
    } catch (e) { return `❌ ${e instanceof Error ? e.message : e}`; }
  }
  const idx = interventions.findIndex((i) => i.id === args.interventionId);
  if (idx < 0) return `Intervention introuvable : ${args.interventionId} (voir get_project → interventions)`;
  const before = interventions[idx];
  const after: AnyRec = { ...before };

  if (args.title !== undefined) after.title = clampStr(args.title, 200, "title");
  if (args.date !== undefined) { assertDate(args.date, "date"); after.date = args.date; }
  if (args.startTime !== undefined) after.startTime = args.startTime;
  if (args.endTime !== undefined) after.endTime = args.endTime;
  if (args.place !== undefined) after.place = args.place;
  if (args.docUrl !== undefined) after.docUrl = args.docUrl;
  const err = validateInput(after as never);
  if (err) return `❌ ${err}`;

  if (after.date !== before.date) {
    tasks = shiftTasks(tasks, String(after.id), String(before.date), String(after.date));
    notes.push(`tâches décalées du ${before.date} au ${after.date}`);
  }
  if (after.title !== before.title || after.date !== before.date) tasks = retitleTasks(tasks, after);
  if (after.startTime !== before.startTime || after.endTime !== before.endTime) {
    tasks = tasks.map((t) => {
      if (t.interventionId !== after.id || t.interventionRole !== "session") return t;
      const acts = ((t.actions as AnyRec[]) ?? []).map((a, i) => i === 0
        ? { ...a, title: `Dérouler la séance (${hmFr(String(after.startTime))}–${hmFr(String(after.endTime))})`,
            estimatedMin: netSlotMin({ startTime: String(after.startTime), endTime: String(after.endTime), breaks: (after.breaks as Array<{ start: string; end: string }> | undefined) ?? [] }) }
        : a);
      return { ...t, actions: acts };
    });
    notes.push("créneau mis à jour");
  }
  if (args.status !== undefined) {
    if (!["planned", "done", "cancelled"].includes(args.status)) return `❌ status invalide : ${args.status}`;
    after.status = args.status;
    if (args.status === "cancelled") {
      tasks = tasks.map((t) => t.interventionId === after.id && t.status !== "done" ? { ...t, status: "skipped" } : t);
      notes.push("séance annulée : tâches restantes passées en skipped");
    }
    if (args.status === "done") {
      tasks = tasks.map((t) => t.interventionId === after.id && t.interventionRole === "session" ? { ...t, status: "done" } : t);
    }
  }
  if (args.debriefText !== undefined) after.debriefText = clampStr(args.debriefText, 5000, "debriefText");
  if (args.carryOver !== undefined) {
    const items = args.carryOver.map((s) => String(s).trim()).filter(Boolean);
    after.carryOver = items.map((title) => ({ id: uuidv4(), title, done: false, doneAt: null }));
    const r = applyCarryOver(tasks, interventions.map((i, k) => (k === idx ? after : i)), String(after.id), items);
    tasks = r.tasks;
    notes.push(r.nextId
      ? `${items.length} point(s) à reprendre poussés dans la prépa de la séance suivante`
      : `${items.length} point(s) à reprendre notés (pas de séance suivante planifiée : ils seront repris à la création de la prochaine)`);
  }
  if (args.debriefText !== undefined || args.carryOver !== undefined) after.debriefAt = new Date().toISOString();

  const next = interventions.slice(); next[idx] = after;
  await ref.update({ interventions: next, tasks, updatedAt: FieldValue.serverTimestamp() });
  return `✅ Intervention « ${after.title} » mise à jour — ${dayLabelFr(String(after.date))} ${hmFr(String(after.startTime))}–${hmFr(String(after.endTime))}` +
    (notes.length ? `\n• ${notes.join("\n• ")}` : "");
}

async function executeDeleteIntervention(
  uid: string,
  args: { projectId: string; interventionId: string; tasks?: string }
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(args.projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${args.projectId}`;
  const data = snap.data() as AnyRec;
  const interventions = sanitizeTasks(data.interventions);
  const target = interventions.find((i) => i.id === args.interventionId);
  if (!target) return `Intervention introuvable : ${args.interventionId}`;
  const mode = args.tasks ?? "detach";
  if (!["detach", "cancel", "delete"].includes(mode)) return `❌ tasks invalide : ${mode} (detach | cancel | delete)`;
  let tasks = sanitizeTasks(data.tasks);
  const lines: string[] = [];
  if (mode === "detach") {
    const r = detachAll(tasks, String(target.id));
    tasks = r.tasks;
    for (const t of r.touched) lines.push(`• « ${t.title} » (${t.id}) : détachée, inchangée${t.isMilestone ? " (redevient un jalon simple)" : ""}`);
  } else if (mode === "cancel") {
    for (const t of tasks) if (t.interventionId === target.id) lines.push(`• « ${t.title} » (${t.id}) : ${t.status === "done" ? "déjà faite, conservée" : "passée en skipped"}`);
    tasks = tasks.map((t) => t.interventionId === target.id && t.status !== "done" ? { ...t, status: "skipped" } : t);
  } else {
    for (const t of tasks) if (t.interventionId === target.id) lines.push(`• « ${t.title} » (${t.id}) : supprimée`);
    tasks = tasks.filter((t) => t.interventionId !== target.id);
  }
  await ref.update({
    interventions: interventions.filter((i) => i.id !== target.id),
    tasks,
    updatedAt: FieldValue.serverTimestamp(),
  });
  return `✅ Intervention « ${target.title} » (${dayLabelFr(String(target.date))}) supprimée — tâches : ${mode}\n` +
    (lines.length ? lines.join("\n") : "• aucune tâche liée");
}

// « Planifier la prépa » (§ 2.3) : les actions ouvertes de la 📝 d'une
// intervention → trous du programme (veille au soir d'abord, impression sur
// place collée au début de la séance). apply:false (défaut) = proposition ;
// apply:true = écriture via schedule_day(mode:"fill"), jour par jour.
async function executePlanPrep(
  uid: string,
  args: { projectId: string; interventionId: string; apply?: boolean; eveningFrom?: string }
): Promise<string> {
  const ref = db.collection(`users/${uid}/projects`).doc(args.projectId);
  const snap = await ref.get();
  if (!snap.exists) return `Projet introuvable : ${args.projectId}`;
  const data = snap.data() as AnyRec;
  const interventions = sanitizeTasks(data.interventions);
  const i = interventions.find((x) => x.id === args.interventionId);
  if (!i) return `Intervention introuvable : ${args.interventionId} (get_project → interventions[])`;
  const tasks = sanitizeTasks(data.tasks);
  const prep = tasks.find((t) => t.interventionId === i.id && t.interventionRole === "prep");
  if (!prep) return `❌ « ${i.title} » n'a pas de tâche 📝 Préparer rattachée (update_task {interventionId, interventionRole:"prep"}).`;
  const open = ((prep.actions as AnyRec[]) ?? []).filter((a) => a.done !== true).map((a) => ({
    id: String(a.id), title: String(a.title ?? ""),
    estimatedMin: estimatedMinOrUndefined(a.estimatedMin) ?? null,
    contexts: contextsOf(a),
  }));
  if (!open.length) return `✅ Rien à planifier : toutes les actions de « ${prep.title} » sont faites.`;

  // Journée active + heure locale de l'utilisateur.
  const metaSnap = await db.doc(`users/${uid}/data/meta`).get();
  const meta = metaSnap.exists ? (metaSnap.data() as AnyRec) : {};
  const dw = (meta.dayWindow ?? {}) as { startMin?: unknown; endMin?: unknown };
  const window = {
    startMin: typeof dw.startMin === "number" ? dw.startMin : 8 * 60,
    endMin: typeof dw.endMin === "number" ? dw.endMin : 22 * 60,
  };
  const tz = typeof meta.tzOffsetMin === "number" ? meta.tzOffsetMin : 120;
  const local = new Date(Date.now() + tz * 60_000);
  const today = local.toISOString().slice(0, 10);
  const nowMin = local.getUTCHours() * 60 + local.getUTCMinutes();
  const D = String(i.date);
  if (D < today) return `❌ La séance « ${i.title} » est passée (${D}).`;

  const earliest = String(prep.startDate ?? "").slice(0, 10) || undefined;
  const firstDay = [addDaysYmd(D, -7), earliest ?? today, today].sort().pop()!;
  const existing: Record<string, AnyRec[]> = {};
  for (let d = firstDay; d <= D; d = addDaysYmd(d, 1)) {
    const s = await db.doc(`users/${uid}/daily_schedules/${d}`).get();
    existing[d] = s.exists ? (((s.data() as AnyRec).blocks as AnyRec[]) ?? []) : [];
  }
  const eveningFromMin = args.eveningFrom ? toMin(args.eveningFrom) : undefined;
  const plan = planPrep({
    intervention: { date: D, startTime: String(i.startTime), title: String(i.title) },
    actions: open, existing, window, today, nowMin, earliest,
    ...(eveningFromMin ? { eveningFromMin } : {}),
  });

  const lines = plan.placements.map((p) =>
    `• ${p.date} ${hmFr(p.startTime)} (${p.durationMin} min) — ${p.title} · ${p.why}`);
  const missing = plan.unplaced.map((u) =>
    `⚠️ « ${u.title} » (${u.durationMin} min) : aucun trou` +
    (u.alternatives.length
      ? ` — repli possible : ${u.alternatives.map((a) => `${a.date} ${hmFr(a.startTime)}`).join(" ou ")}`
      : " — libère un créneau ou réduis l'estimation"));
  const head = `📝 Prépa de « ${i.title} » (${dayLabelFr(D)} ${hmFr(String(i.startTime))}) — ${open.length} action(s) ouverte(s), journée active ${hmFr(fromMinHm(window.startMin))}–${hmFr(fromMinHm(window.endMin))}`;

  if (args.apply !== true) {
    return [
      head,
      ...(lines.length ? ["Proposition (rien n'est écrit) :", ...lines] : ["Aucun créneau trouvé."]),
      ...missing,
      lines.length ? `→ Pour poser ces blocs : plan_prep(projectId, interventionId, apply:true). Pour un autre soir de début : eveningFrom:"19:00".` : "",
    ].filter(Boolean).join("\n");
  }

  const byDate = new Map<string, typeof plan.placements>();
  for (const p of plan.placements) byDate.set(p.date, [...(byDate.get(p.date) ?? []), p]);
  const out: string[] = [head, `✅ ${plan.placements.length} bloc(s) posé(s) :`];
  for (const [date, ps] of byDate) {
    const res = await executeScheduleDay(uid, date, ps.map((p) => ({
      startTime: p.startTime, durationMin: p.durationMin, title: p.title, category: "project",
      projectId: args.projectId, taskId: String(prep.id), actionId: p.actionId,
    })), { mode: "fill", generatedBy: "claude" });
    out.push(res);
  }
  out.push(...missing);
  return out.join("\n");
}

const fromMinHm = (m: number) => `${String(Math.floor(m / 60)).padStart(2, "0")}:${String(m % 60).padStart(2, "0")}`;

// ── Revue hebdo des orphelins (§ 2.5 + B5 + B7) ──────────────────────────────

function toAuditProject(id: string, d: AnyRec): AuditProject {
  return {
    id,
    title: String(d.title ?? id),
    status: String(d.status ?? "active"),
    paused: d.paused === true,
    startDate: typeof d.startDate === "string" ? d.startDate : undefined,
    endDate: typeof d.endDate === "string" ? d.endDate : undefined,
    parentProjectId: typeof d.parentProjectId === "string" ? d.parentProjectId : null,
    phases: sanitizeTasks(d.phases),
    tasks: sanitizeTasks(d.tasks),
    interventions: sanitizeTasks(d.interventions),
  };
}

async function loadAuditProjects(uid: string): Promise<AuditProject[]> {
  const snap = await db.collection(`users/${uid}/projects`).get();
  return snap.docs.map((doc) => toAuditProject(doc.id, doc.data() as AnyRec));
}

/** Revue à valider : tâches sans phase / hors phase, jalons passés, clôtures
 *  non faites, projets inactifs avec séances à venir, projets sans séance à
 *  14 jours, doublons, triplets non migrés. Ne modifie rien. */
async function executeWeeklyReview(uid: string, args: { horizonDays?: number } = {}): Promise<string> {
  const today = todayInParis();
  const [projects, objSnap] = await Promise.all([
    loadAuditProjects(uid),
    db.collection(`users/${uid}/strategic_objectives`).get(),
  ]);
  const findings = auditProjects(projects, today, { horizonDays: args.horizonDays });
  const due = objSnap.docs
    .map((d): Record<string, unknown> => ({ ...d.data(), id: d.data().id ?? d.id }))
    .filter((o) => isReadingDue(o, objectiveStartYmd(o, today, ymdOrNull), today))
    .map((o) => {
      const m = parseMetric(o.metric)!;
      const last = latestReading(parseReadings(o.readings));
      return {
        title: String(o.title ?? ""), id: String(o.id), label: m.label, unit: m.unit ?? null,
        daysSince: last ? Math.round((new Date(`${today}T12:00:00Z`).getTime() - new Date(`${last.date}T12:00:00Z`).getTime()) / 86400000) : null,
        every: Math.max(1, Math.round(Number(o.checkInEvery) || 7)),
      };
    });
  const txt = formatFindings(findings, today);
  const dueTxt = formatReadingsDue(due);
  return dueTxt ? `${txt}\n\n${dueTxt}` : txt;
}

/** B5 : séances à venir d'un projet qu'on archive — à signaler, pas à taire. */
async function upcomingWarning(uid: string, projectId: string, data: AnyRec): Promise<string> {
  const up = upcomingSessions(toAuditProject(projectId, data), todayInParis());
  if (!up.length) return "";
  return `\n⚠️ ${up.length} séance(s) à venir dans ce projet : ${up.slice(0, 4).map((u) => `${u.date} « ${u.title} »`).join(" · ")}${up.length > 4 ? "…" : ""}. ` +
    `Annule-les (update_intervention status:"cancelled" / update_task_status skipped) ou réactive le projet si elles ont lieu — la revue hebdo (weekly_review) le rappellera.`;
}

/** Jour visé (2026-10-30) : `dueDate` → `focusDate` pour les actions ouvertes
 *  des tâches qui ne sont pas des tâches de séance, et les actions propres des
 *  activités. dryRun (défaut true) liste ce qui bougerait. */
async function executeMigrateFocusDates(
  uid: string,
  args: { projectId?: string; dryRun?: boolean; includeActivities?: boolean }
): Promise<string> {
  const dryRun = args.dryRun !== false;
  const col = db.collection(`users/${uid}/projects`);
  const docs = args.projectId
    ? [await col.doc(args.projectId).get()].filter((d) => d.exists)
    : (await col.where("status", "==", "active").get()).docs;
  const out: string[] = [dryRun
    ? "🔎 Simulation (dryRun) — rien n'est écrit. Relance avec dryRun:false pour appliquer."
    : "✅ Migration appliquée."];
  let moved = 0, kept = 0;
  const batch = db.batch();
  for (const d of docs) {
    const data = d.data() as Record<string, unknown>;
    const tasks = Array.isArray(data.tasks) ? (data.tasks as Array<Record<string, unknown>>) : [];
    const m = migrateTaskFocusDates(tasks, String(data.title ?? d.id));
    moved += m.moved;
    kept += m.skippedIntervention;
    out.push(...m.lines);
    if (!dryRun && m.moved > 0) batch.update(d.ref, { tasks: m.tasks, updatedAt: FieldValue.serverTimestamp() });
  }
  if (args.includeActivities !== false && !args.projectId) {
    const acts = await db.collection(`users/${uid}/activities`).get();
    for (const d of acts.docs) {
      const data = d.data() as Record<string, unknown>;
      if (data.deleted === true || !Array.isArray(data.ownActions)) continue;
      const m = migrateOwnFocusDates(data.ownActions as Array<Record<string, unknown>>, String(data.name ?? d.id));
      moved += m.moved;
      out.push(...m.lines);
      if (!dryRun && m.moved > 0) batch.update(d.ref, { ownActions: m.own });
    }
  }
  if (!dryRun && moved > 0) await batch.commit();
  out.push(`— ${moved} action(s) ${dryRun ? "à déplacer" : "déplacée(s)"} vers un jour visé · ${kept} échéance(s) de séance conservée(s).`);
  return out.join("\n");
}

async function executeMigrateInterventions(
  uid: string,
  args: { projectId?: string; dryRun?: boolean; defaultStart?: string; defaultEnd?: string; includeOrphans?: boolean }
): Promise<string> {
  const dryRun = args.dryRun !== false;
  const col = db.collection(`users/${uid}/projects`);
  const docs = args.projectId
    ? [await col.doc(args.projectId).get()].filter((d) => d.exists)
    : (await col.where("status", "==", "active").get()).docs;
  if (!docs.length) return args.projectId ? `Projet introuvable : ${args.projectId}` : "Aucun projet actif.";
  const out: string[] = [dryRun
    ? "🔎 Simulation (dryRun) — rien n'est écrit. Relance avec dryRun:false pour appliquer."
    : "✅ Migration appliquée."];
  let total = 0;
  for (const d of docs) {
    const data = d.data() as AnyRec;
    let tasks = sanitizeTasks(data.tasks);
    const { triplets: found, warnings } = detectTriplets(tasks, {
      description: typeof data.description === "string" ? data.description : "",
      defaultStart: args.defaultStart, defaultEnd: args.defaultEnd, includeOrphans: args.includeOrphans === true,
    });
    if (!found.length && !warnings.length) continue;
    total += found.length;
    out.push(`\n${data.title} (${d.id}) — ${found.length} intervention(s) :`);
    const created: AnyRec[] = [];
    for (const t of found) {
      const flag = t.timeSource === "default" ? " ⚠️ créneau par défaut (passe defaultStart/defaultEnd ou corrige après avec update_intervention)" : "";
      const pauses = t.breaks.length ? ` (pause ${t.breaks.map((b) => `${hmFr(b.start)}–${hmFr(b.end)}`).join(", ")})` : "";
      const extras = t.extras.length ? ` · +${t.extras.length} 🏁 le même jour (extra)` : "";
      const orphan = t.orphan ? " · orphelin (ni 📝 ni ✅)" : "";
      out.push(`• ${t.date} ${hmFr(t.startTime)}–${hmFr(t.endTime)}${pauses} « ${t.groupLabel} » — 📝 ${t.prep ? "oui" : "—"} · ✅ ${t.closure ? "oui" : "—"}${extras}${orphan}${flag}`);
      if (!dryRun) {
        const r = applyTriplet(tasks, t);
        tasks = r.tasks;
        created.push(r.intervention);
      }
    }
    for (const w of warnings) out.push(`⚠️ ${w.text}`);
    if (!dryRun && created.length) {
      await col.doc(d.id).update({
        interventions: FieldValue.arrayUnion(...created),
        tasks,
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
  }
  if (!total) out.push("Aucun triplet 📝 / 🎯 / ✅ non migré trouvé (jalons seuls ignorés : includeOrphans:true pour les migrer).");
  return out.join("\n");
}

// Ajoute un bloc de préparation la veille (kind:"prep") au programme existant
// SANS le remplacer. Idempotent sur (prepForDate, prepForBlockId).
async function executeAddPrepBlock(
  uid: string,
  args: {
    date: string;
    startTime: string;
    durationMin?: number;
    title: string;
    prepForDate: string;
    prepForBlockId: string;
  }
): Promise<string> {
  const { date, startTime, title, prepForDate, prepForBlockId } = args;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return `Date invalide : ${date}. Format attendu : YYYY-MM-DD`;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(prepForDate)) return `prepForDate invalide : ${prepForDate}. Format attendu : YYYY-MM-DD`;
  if (!startTime || !title || !prepForBlockId) return `startTime, title et prepForBlockId sont requis.`;

  const ref = db.doc(`users/${uid}/daily_schedules/${date}`);
  const snap = await ref.get();

  const prepBlock = {
    id: uuidv4(),
    startTime,
    durationMin: args.durationMin ?? 5,
    title,
    category: "personal",
    projectId: null,
    taskId: null,
    activityId: null,
    actionId: null,
    status: "pending",
    doneAt: null,
    kind: "prep",
    prepForDate,
    prepForBlockId,
  };

  if (!snap.exists) {
    await ref.set({
      date,
      generatedBy: "claude",
      generatedAt: FieldValue.serverTimestamp(),
      blocks: [prepBlock],
    });
    return `✅ Bloc de préparation ajouté le ${date} à ${startTime} — « ${title} » (pour le bloc du ${prepForDate}).`;
  }

  const data = snap.data() as Record<string, unknown>;
  const blocks = (data.blocks as Array<Record<string, unknown>>) ?? [];

  // Idempotence : une prep non supprimée pointant déjà vers ce (prepForDate, prepForBlockId) suffit.
  const exists = blocks.some(
    (b) =>
      b.kind === "prep" &&
      b.status !== "deleted" &&
      b.prepForDate === prepForDate &&
      b.prepForBlockId === prepForBlockId
  );
  if (exists) {
    return `ℹ️ Un bloc de préparation pour ce créneau existe déjà le ${date} — rien ajouté (idempotent).`;
  }

  blocks.push(prepBlock);
  await ref.update({ blocks });
  return `✅ Bloc de préparation ajouté le ${date} à ${startTime} — « ${title} » (pour le bloc du ${prepForDate}).`;
}

// ── Événement daté : « J'accompagne maman le 12 à son RDV à 14h » — un bloc
// posé DIRECTEMENT dans le programme du jour concerné. La durée est un fait
// utilisateur : sans durationMin, l'outil REFUSE et demande de la demander
// (jamais de durée inventée). Retourne aussi les instructions Google Calendar
// (connecteur GCal côté conversation, en attendant l'API native).
async function executeAddEvent(
  uid: string,
  args: {
    date: string;
    startTime: string;
    title: string;
    durationMin?: number;
    syncToCalendar?: boolean;
  }
): Promise<string> {
  const { date, startTime, title } = args;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date ?? "")) {
    return `Date invalide : ${date}. Format attendu : YYYY-MM-DD`;
  }
  if (!/^\d{2}:\d{2}$/.test(startTime ?? "")) {
    return `Heure invalide : ${startTime}. Format attendu : HH:mm`;
  }
  if (!title?.trim()) return "title est requis.";
  if (!args.durationMin || args.durationMin <= 0) {
    return (
      "⛔ Durée manquante — ne l'invente pas. Demande à l'utilisateur : " +
      `« Combien de temps estimes-tu pour “${title}” ? » puis rappelle ` +
      "add_event avec durationMin."
    );
  }
  const durationMin = Math.min(720, Math.round(args.durationMin));

  const ref = db.doc(`users/${uid}/daily_schedules/${date}`);
  const snap = await ref.get();
  const block = {
    id: uuidv4(),
    startTime,
    durationMin,
    title: title.trim(),
    category: "personal",
    projectId: null,
    taskId: null,
    activityId: null,
    actionId: null,
    status: "pending",
    doneAt: null,
    subtitle: "événement",
  };

  if (!snap.exists) {
    await ref.set({
      date,
      generatedBy: "claude",
      generatedAt: FieldValue.serverTimestamp(),
      blocks: [block],
    });
  } else {
    const data = snap.data() as Record<string, unknown>;
    const blocks = (data.blocks as Array<Record<string, unknown>>) ?? [];
    // Idempotence : même titre non supprimé à la même heure le même jour.
    const exists = blocks.some(
      (b) =>
        b.status !== "deleted" &&
        b.startTime === startTime &&
        String(b.title ?? "").trim().toLowerCase() === title.trim().toLowerCase()
    );
    if (exists) {
      return `ℹ️ « ${title} » existe déjà le ${date} à ${startTime} — rien ajouté (idempotent).`;
    }
    blocks.push(block);
    await ref.update({ blocks });
  }

  const endMin =
    parseInt(startTime.slice(0, 2), 10) * 60 +
    parseInt(startTime.slice(3, 5), 10) +
    durationMin;
  const endTime = `${String(Math.floor((endMin % 1440) / 60)).padStart(2, "0")}:${String(endMin % 60).padStart(2, "0")}`;

  let out = `✅ « ${title} » posé le ${date} à ${startTime} (${durationMin} min) dans le programme.`;
  if (args.syncToCalendar !== false) {
    // Agenda natif connecté : le trigger Firestore synchronise ce bloc tout
    // seul — aucune instruction connecteur à donner.
    if (await nativeGcalSync(uid)) {
      out += `\n\n🗓️ Google Agenda : synchronisé automatiquement (agenda connecté dans l'app) — rien d'autre à faire.`;
    } else {
      out +=
        `\n\n📅 Google Calendar (si le connecteur est disponible) : ` +
        `create_event { summary: "${title.trim()}", start: "${date}T${startTime}:00", ` +
        `end: "${date}T${endTime}:00", description: "source: productivitwo" }. ` +
        `Sans connecteur : dis-le simplement, le bloc programme suffit. ` +
        `(L'utilisateur peut aussi connecter Google Agenda dans Paramètres → l'app synchronisera toute seule.)`;
    }
  }
  return out;
}

// ── Session de définition : écrit la fiche domaine (intention/vital/modalités)
// sur la collection domains EXISTANTE. Appelé à chaque élément validé.
async function executeSaveDomainDefinition(
  uid: string,
  args: {
    domainId?: string;
    name: string;
    intention?: string;
    vitalMinimum?: Array<{ label: string; metric?: string; target?: number; period?: string }>;
    modalities?: string[];
    wantedArtifacts?: string[];
    tracking?: string;
    protectedSlots?: string[];
    finalize?: boolean;
  }
): Promise<string> {
  if (!args.name?.trim()) return "name requis.";
  const col = db.collection(`users/${uid}/domains`);

  // Upsert : id connu → doc ; sinon match par nom (insensible à la casse,
  // domaines non supprimés) ; sinon création en draft.
  let docId = args.domainId;
  let existing: Record<string, unknown> | null = null;
  if (docId) {
    const snap = await col.doc(docId).get();
    if (snap.exists) existing = snap.data() as Record<string, unknown>;
    else docId = undefined;
  }
  if (!docId) {
    const all = await col.get();
    const match = all.docs.find((d) => {
      const v = d.data();
      return v.deleted !== true &&
        String(v.name ?? "").trim().toLowerCase() === args.name.trim().toLowerCase();
    });
    if (match) {
      docId = match.id;
      existing = match.data() as Record<string, unknown>;
    }
  }
  if (!docId) docId = uuidv4();

  const update: Record<string, unknown> = {
    id: docId,
    name: existing?.name ?? args.name.trim(),
    deleted: existing?.deleted ?? false,
  };
  if (args.intention !== undefined) update.intention = args.intention;
  if (args.vitalMinimum !== undefined) {
    update.vitalMinimum = args.vitalMinimum.map((v) => ({
      label: v.label,
      metric: v.metric ?? "",
      target: v.target ?? 0,
      period: v.period ?? "week",
    }));
  }
  if (args.modalities !== undefined) {
    update.modalities = args.modalities.map((m) => ({ label: m }));
  }
  if (args.wantedArtifacts !== undefined) update.wantedArtifacts = args.wantedArtifacts;
  // Suivi déclaré + territoire défendu (session « sans données », tour 20).
  if (args.tracking === "timed" || args.tracking === "declared") {
    update.tracking = args.tracking;
  }
  if (args.protectedSlots !== undefined) {
    update.protectedSlots = args.protectedSlots.filter((s) =>
      /^(mon|tue|wed|thu|fri|sat|sun)_(morning|afternoon|evening|day)$/.test(s));
  }

  const currentStatus = String(existing?.definitionStatus ?? "none");
  if (args.finalize === true) {
    update.definitionStatus = "active";
    if (!existing?.definedAt) update.definedAt = new Date().toISOString();
  } else if (currentStatus === "none") {
    update.definitionStatus = "draft"; // session en cours — reprise gratuite
  }

  await col.doc(docId).set(update, { merge: true });

  const parts: string[] = [`✅ Domaine « ${update.name} » (id: ${docId})`];
  if (args.intention) parts.push(`intention posée`);
  if (args.vitalMinimum?.length) parts.push(`${args.vitalMinimum.length} vital(aux)`);
  if (args.modalities?.length) parts.push(`${args.modalities.length} modalité(s)`);
  if (args.wantedArtifacts?.length) parts.push(`${args.wantedArtifacts.length} artefact(s) voulu(s)`);
  if (args.tracking === "declared") parts.push(`suivi déclaré (pas de chrono, pas de blocs, pas de score)`);
  if (args.protectedSlots?.length) parts.push(`territoire défendu : ${args.protectedSlots.join(", ")}`);
  if (args.finalize) parts.push(`FINALISÉ — je m'en servirai chaque jour`);
  return parts.join(" · ");
}

/** YYYY-MM-DD (Paris) d'un Timestamp / Date / ISO, sinon null. */
function ymdOrNull(v: unknown): string | null {
  try {
    const d = v instanceof Date ? v
      : typeof v === "string" ? new Date(v)
      : v && typeof (v as { toDate?: () => Date }).toDate === "function" ? (v as { toDate: () => Date }).toDate()
      : null;
    if (!d || isNaN(d.getTime())) return null;
    return todayInParis(d);
  } catch { return null; }
}

/** Minutes vivantes par activité depuis `sinceIso` (sessions tronquées au début). */
function minutesByActivitySince(docs: Array<{ data: () => Record<string, unknown> }>, sinceMs: number, nowMs: number): Map<string, number> {
  const out = new Map<string, number>();
  for (const d of docs) {
    const v = d.data();
    const start = new Date(String(v.startAt)).getTime();
    const end = v.endAt ? new Date(String(v.endAt)).getTime() : nowMs;
    if (!Number.isFinite(start) || !Number.isFinite(end)) continue;
    const from = Math.max(start, sinceMs);
    const to = Math.min(end, nowMs);
    const mins = Math.round((to - from) / 60000);
    if (mins <= 0) continue;
    const id = String(v.activityId ?? "");
    out.set(id, (out.get(id) || 0) + mins);
  }
  return out;
}

async function executeListObjectives(uid: string): Promise<string> {
  const now = new Date();
  const todayStr = todayInParis(now);
  const sevenDaysAgo = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);

  const [objectivesSnap, activitiesSnap, habitHitsSnap] = await Promise.all([
    db.collection(`users/${uid}/strategic_objectives`).get(),
    db.collection(`users/${uid}/activities`).get(),
    // ts = chaîne ISO (voir get_user_context) — jamais un Timestamp.
    db.collection(`users/${uid}/habitHits`)
      .where("ts", ">=", sevenDaysAgo.toISOString()).get(),
  ]);

  const active = objectivesSnap.docs
    .map((d): Record<string, unknown> => ({ ...d.data(), id: d.data().id ?? d.id }))
    .filter((v) => String(v.status ?? "active") === "active");
  if (active.length === 0) {
    return "Aucun objectif stratégique actif. Propose une session de définition (prompt definir-objectif) ou save_objective directement.";
  }

  // Sessions depuis le début le plus ancien (borné à 1 an) : la trajectoire
  // des moyens cumule depuis le début de chaque objectif, pas depuis lundi.
  const starts = new Map(active.map((o) => [String(o.id), objectiveStartYmd(o, todayStr, ymdOrNull)]));
  const yearAgo = todayInParis(new Date(now.getTime() - 365 * 24 * 60 * 60 * 1000));
  const earliest = [...starts.values(), todayStr].reduce((a, b) => (a < b ? a : b));
  const sinceYmd = earliest < yearAgo ? yearAgo : earliest;
  const sessionsSnap = await db.collection(`users/${uid}/sessions`)
    .where("startAt", ">=", `${sinceYmd}T00:00:00.000Z`).get();
  const live = liveSessionDocs(sessionsSnap);

  const summaries = summarizeObjectives(
    active,
    activitiesSnap.docs.map((d) => d.data()),
    live.map((d) => d.data()),
    habitHitsSnap.docs.map((d) => d.data()),
    todayStr
  );

  // Détail complet (description, dates, projets) + progression compacte + trajectoire
  const byId = new Map(active.map((o) => [String(o.id), o]));
  const result = summaries.map((s) => {
    const raw = byId.get(s.id) ?? {};
    const startYmd = starts.get(s.id) ?? todayStr;
    const startMs = new Date(`${startYmd}T00:00:00+02:00`).getTime();
    const trajectory = summarizeTrajectory(raw, startYmd, minutesByActivitySince(live, startMs, now.getTime()), todayStr);
    const readings = parseReadings(raw.readings);
    return {
      ...s,
      description: raw.description ?? null,
      domainId: raw.domainId ?? null,
      startDate: raw.startDate ?? null,
      projectIds: Array.isArray(raw.projectIds) ? raw.projectIds : [],
      trajectory,
      readings: readings.slice(-12),
    };
  });
  const due = result.filter((r) => r.trajectory.readingDue);
  const coups = result.filter((r) => r.horizon === "tactical");
  const strategic = result.filter((r) => r.horizon !== "tactical");
  return JSON.stringify({
    today: todayStr,
    _hint: due.length
      ? `${due.length} relevé(s) de métrique attendu(s) : demande la valeur du jour et appelle log_objective_reading.`
      : "trajectory.means = minutes engagées cumulées vs attendues ; trajectory.result = dernier relevé vs valeur attendue aujourd'hui.",
    ...(coups.length > 0 ? { coups } : {}),
    objectives: strategic,
  }, null, 2);
}

async function executeLogObjectiveReading(
  uid: string,
  args: { objectiveId: string; value: number; date?: string; note?: string }
): Promise<string> {
  const id = String(args.objectiveId ?? "").trim();
  if (!id) return "objectiveId requis.";
  const value = Number(args.value);
  if (!Number.isFinite(value)) return "value requis (nombre).";
  const todayStr = todayInParis();
  const date = args.date ?? todayStr;
  try { assertDate(date, "date"); } catch (e) { return `❌ ${(e as Error).message}`; }
  if (date > todayStr) return `❌ date dans le futur (${date}) : un relevé se note le jour même ou après coup.`;
  const note = args.note !== undefined ? clampStr(args.note, 300, "note") : undefined;

  const ref = db.collection(`users/${uid}/strategic_objectives`).doc(id);
  const snap = await ref.get();
  if (!snap.exists) return `❌ Objectif introuvable : ${id} (ids via list_objectives).`;
  const o = { ...snap.data(), id } as Record<string, unknown>;
  const metric = parseMetric(o.metric);
  if (!metric) {
    return `❌ « ${o.title} » n'a pas de métrique chiffrée. Pose-la d'abord : save_objective(objectiveId:"${id}", title:"${o.title}", metric:{label, unit?, startValue, targetValue}).`;
  }
  const readings = upsertReading(parseReadings(o.readings), {
    id: uuidv4(), date, value, note: note ?? null, createdAt: new Date().toISOString(),
  });
  await ref.set({ readings, updatedAt: FieldValue.serverTimestamp() }, { merge: true });

  const startYmd = objectiveStartYmd(o, todayStr, ymdOrNull);
  const t = summarizeTrajectory({ ...o, readings }, startYmd, new Map(), todayStr);
  const r = t.result!;
  const unit = metric.unit ? ` ${metric.unit}` : "";
  const status = r.status === "ahead" ? "en avance" : r.status === "onTrack" ? "sur la trajectoire" : r.status === "behind" ? "en retard" : "—";
  const parts = [
    `✅ Relevé noté : « ${o.title} » — ${metric.label} = ${value}${unit} le ${date}`,
    `attendu aujourd'hui ${r.expectedValue}${unit} (cible ${metric.targetValue}${unit}${t.end ? ` au ${t.end}` : ""})`,
    `${status}${r.delta ? ` (${r.delta > 0 ? "+" : ""}${r.delta}${unit})` : ""}`,
    `${readings.length} relevé(s) au total`,
  ];
  return parts.join(" · ");
}

async function executeSaveObjective(
  uid: string,
  args: StrategicObjectivePayload & { objectiveId?: string; projectIds?: string[] }
): Promise<string> {
  if (!args.title?.trim()) return "title requis.";
  const col = db.collection(`users/${uid}/strategic_objectives`);

  let picked: Record<string, unknown>;
  try {
    picked = pickStrategicObjective(args);
  } catch (e) {
    return `❌ ${(e as Error).message}`;
  }

  // Les engagements doivent référencer des activités existantes du bon type.
  const hasCommitments =
    (args.timeCommitments?.length ?? 0) > 0 || (args.routineCommitments?.length ?? 0) > 0;
  if (hasCommitments) {
    const actsSnap = await db.collection(`users/${uid}/activities`).get();
    const actById = new Map<string, Record<string, unknown>>();
    actsSnap.docs.forEach((d) => {
      const v = d.data();
      if (!v.deleted) actById.set(String(v.id ?? d.id), v);
    });
    const problems: string[] = [];
    for (const c of args.timeCommitments ?? []) {
      const a = actById.get(c.activityId);
      if (!a) problems.push(`timeCommitment : activité introuvable ${c.activityId}`);
      else if (a.type !== "time") problems.push(`timeCommitment : "${a.name}" n'est pas une activité-temps (type=${a.type})`);
    }
    for (const c of args.routineCommitments ?? []) {
      const a = actById.get(c.activityId);
      if (!a) problems.push(`routineCommitment : activité introuvable ${c.activityId}`);
      else if (a.type !== "habit" && a.type !== "action") problems.push(`routineCommitment : "${a.name}" n'est pas une routine (type=${a.type})`);
    }
    if (problems.length > 0) {
      return `❌ Engagements invalides :\n- ${problems.join("\n- ")}\nRécupère les ids via get_user_context et réessaie.`;
    }
  }

  // Upsert : id connu → doc ; sinon match par titre (insensible à la casse,
  // objectifs non archivés) ; sinon création.
  let docId = args.objectiveId;
  let exists = false;
  if (docId) {
    const snap = await col.doc(docId).get();
    if (snap.exists) exists = true;
    else docId = undefined;
  }
  if (!docId) {
    const all = await col.get();
    const match = all.docs.find((d) => {
      const v = d.data();
      return String(v.status ?? "active") !== "archived" &&
        String(v.title ?? "").trim().toLowerCase() === args.title.trim().toLowerCase();
    });
    if (match) {
      docId = match.id;
      exists = true;
    }
  }
  if (!docId) docId = uuidv4();

  const update: Record<string, unknown> = {
    ...picked,
    id: docId,
    updatedAt: FieldValue.serverTimestamp(),
  };
  if (!exists) {
    update.createdAt = FieldValue.serverTimestamp();
    if (update.status === undefined) update.status = "active";
  }
  if (args.projectIds !== undefined && args.projectIds.length > 0) {
    update.projectIds = FieldValue.arrayUnion(...args.projectIds.map(String));
  }
  await col.doc(docId).set(update, { merge: true });

  const parts: string[] = [
    `✅ Objectif « ${args.title.trim()} » ${exists ? "mis à jour" : "créé"} (id: ${docId})`,
  ];
  if (args.kpiTarget) parts.push(`KPI : ${args.kpiTarget}`);
  if (args.metric) parts.push(`métrique : ${args.metric.label} ${args.metric.startValue ?? 0} → ${args.metric.targetValue}${args.metric.unit ? ` ${args.metric.unit}` : ""} (relevé tous les ${args.checkInEvery ?? 7} j via log_objective_reading)`);
  else if (args.metric === null) parts.push(`métrique retirée`);
  if (args.endDate || args.horizonLabel) parts.push(`échéance : ${args.endDate ?? args.horizonLabel}`);
  if (args.timeCommitments?.length) parts.push(`${args.timeCommitments.length} engagement(s) temps`);
  if (args.routineCommitments?.length) parts.push(`${args.routineCommitments.length} routine(s) suivie(s)`);
  if (args.projectIds?.length) parts.push(`${args.projectIds.length} projet(s) lié(s)`);
  if (args.status === "archived") parts.push(`ARCHIVÉ`);
  if (args.status === "done") parts.push(`🎉 ATTEINT`);
  return parts.join(" · ");
}

async function executeComputeTimeBudget(uid: string): Promise<string> {
  const now = new Date();
  const today = todayInParis(now);
  const twelveWeeksAgo = new Date(now.getTime() - 84 * 24 * 60 * 60 * 1000);

  const [sessionsSnap, activitiesSnap] = await Promise.all([
    db.collection(`users/${uid}/sessions`)
      .where("startAt", ">=", twelveWeeksAgo.toISOString())
      .get(),
    db.collection(`users/${uid}/activities`).get(),
  ]);

  const activities = activitiesSnap.docs
    .map((d) => d.data())
    .filter((v) => !v.deleted && v.type === "time");

  // Indexer les sessions par activité ET par jour (jours actifs = jours où l'activité a été loggée).
  // La cible = p90 des minutes des JOURS ACTIFS — pas une moyenne diluée sur 84 jours (qui écrase
  // les activités faites par à-coups à ~1 min). Cohérent avec la réf p90 du score de productivité.
  const dailyMinByActivity = new Map<string, Map<string, number>>();
  for (const doc of liveSessionDocs(sessionsSnap)) {
    const v = doc.data();
    if (!v.endAt) continue;
    const mins = Math.round(
      (new Date(v.endAt).getTime() - new Date(v.startAt).getTime()) / 60000
    );
    if (mins <= 0) continue;
    const dayKey = todayInParis(new Date(v.startAt as string));
    if (!dailyMinByActivity.has(v.activityId)) dailyMinByActivity.set(v.activityId, new Map());
    const days = dailyMinByActivity.get(v.activityId)!;
    days.set(dayKey, (days.get(dayKey) || 0) + mins);
  }

  const MIN_ACTIVE_DAYS = 3;       // minimum pour calculer une cible
  const P90_MIN_DAYS = 30;         // sous ce seuil, p90 ≈ max → on prend la médiane
  const FLOOR_MIN = 5;             // une cible de jauge sous 5 min n'a pas de sens
  const SLEEP_FLOOR_MIN = 360;     // plancher sommeil 6h : minimum santé quasi-universel
                                   // (objectif à atteindre si on dort moins), pas une norme imposée

  const percentile = (vals: number[], p: number): number => {
    if (vals.length === 0) return 0;
    const sorted = [...vals].sort((a, b) => a - b);
    const idx = Math.min(sorted.length - 1, Math.floor(p * sorted.length));
    return sorted[idx];
  };

  const budgets = activities.map((a) => {
    const dailyTotals = Array.from(dailyMinByActivity.get(a.id as string)?.values() ?? []);
    const activeDays = dailyTotals.length;
    const isSleep = /sommeil|sleep/i.test(a.name as string);
    const hasEnoughData = activeDays >= MIN_ACTIVE_DAYS;

    // Cible adaptative : sous 30 jours loggués, le p90 colle au MAX (échantillon
    // trop petit, floor(0.9·n) = dernier point) → on prend la MÉDIANE (jour typique,
    // robuste). À ≥30 jours, le p90 devient un vrai « top 10% » aspirationnel.
    const usesP90 = activeDays >= P90_MIN_DAYS;
    const stat = hasEnoughData
      ? Math.round(percentile(dailyTotals, usesP90 ? 0.90 : 0.50))
      : 0;

    let recommendedGoalMin: number | null;
    if (isSleep) {
      // Plancher 6h pour le sommeil : minimum santé quasi-universel. Si tu dors
      // plus, c'est ta médiane/p90 qui est prise ; le plancher ne mord que si tu
      // logges réellement moins de 6h (et devient alors un objectif à atteindre).
      recommendedGoalMin = Math.max(SLEEP_FLOOR_MIN, stat);
    } else {
      recommendedGoalMin = hasEnoughData ? Math.max(FLOOR_MIN, stat) : null;
    }

    return {
      id: a.id as string,
      name: a.name as string,
      currentGoalMin: (a.goalMin as number) ?? null,
      targetSource: (a.targetSource as string) ?? "default",
      activeDays,
      statMinActiveDay: stat,
      statBasis: hasEnoughData ? (usesP90 ? "p90" : "median") : "none",
      hasEnoughData,
      isSleep,
      recommendedGoalMin,
    };
  });

  const calibrated = budgets.filter((b) => b.recommendedGoalMin !== null);
  const uncalibrated = budgets.filter((b) => b.recommendedGoalMin === null);
  const hasSleep = budgets.some((b) => b.isSleep);

  return JSON.stringify({
    analysedPeriod: `${todayInParis(twelveWeeksAgo)} → ${today}`,
    method: "p90 des minutes sur les jours actifs (jours où l'activité a été loggée). Sommeil découplé (8h par défaut), plus de budget résiduel 24h.",
    calibratedActivities: calibrated.length,
    uncalibratedActivities: uncalibrated.length,
    activities: budgets,
    workflow: [
      hasSleep
        ? ""
        : "0. Optionnel : si tu veux suivre le sommeil → create_activity(name='Sommeil', type='time', domainId=<domaine Santé>) puis cible 480 min (8h) par défaut.",
      "1. set_activity_targets(targets:[{activityId, goalMin=recommendedGoalMin}, …]) pour toutes les activités avec recommendedGoalMin non-null, EN UN SEUL appel (les cibles targetSource='user' sont préservées automatiquement).",
      uncalibrated.length > 0
        ? `2. Pour les ${uncalibrated.length} activité(s) sans assez de sessions (recommendedGoalMin=null) ET targetSource='default' : pose une intention de DÉPART réaliste et conservatrice depuis le nom/domaine (ex: Méditation 10-15, Lecture 20-30, Deep Work 60-90, Sport 30-45) via le MÊME appel set_activity_targets — ne les laisse PAS à 30 min arbitraire.`
        : "",
      "3. push_assistant_message : 1 résumé concis des cibles posées (ex: 'Sport 30→42 · Vaisselle 5→15 · Sommeil 8h'). Mentionne brièvement que ce sont des intentions ajustables à la main.",
    ].filter(Boolean),
  }, null, 2);
}

async function executeUpdateScheduleBlock(
  uid: string,
  date: string,
  blockTitle: string,
  status: "done" | "skipped" | "deleted" | "pending"
): Promise<string> {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return `Date invalide : ${date}`;
  const ref = db.doc(`users/${uid}/daily_schedules/${date}`);
  const snap = await ref.get();
  if (!snap.exists) return `Aucun programme pour le ${date}.`;

  const data = snap.data() as Record<string, unknown>;
  const blocks = (data.blocks as Array<Record<string, unknown>>) ?? [];
  const idx = blocks.findIndex(
    (b) => (b.title as string).toLowerCase().includes(blockTitle.toLowerCase())
  );
  if (idx === -1) return `Bloc "${blockTitle}" introuvable dans le programme du ${date}.`;

  blocks[idx] = { ...blocks[idx], status, ...(status === "done" ? { doneAt: new Date().toISOString() } : {}) };
  await ref.update({ blocks });
  return `✅ Bloc "${blocks[idx].title}" → ${status}`;
}

// ── generate_weekly_report ────────────────────────────────────────────────────

/** (Ré)génère le rapport hebdo d'une semaine — même garde de coût que
 * l'endpoint weeklyReportNow (3 générations/jour, le doc existant se relit). */
async function executeGenerateWeeklyReport(
  uid: string, apiKey: string, weekStart?: string,
): Promise<string> {
  if (weekStart !== undefined && !/^\d{4}-\d{2}-\d{2}$/.test(weekStart)) {
    return "❌ weekStart invalide — format attendu YYYY-MM-DD.";
  }
  if (!apiKey) return "❌ ANTHROPIC_API_KEY manquante côté serveur.";
  const start = mondayOf(weekStart ?? todayInParis());
  const today = todayInParis();
  const limitRef = db.doc(`users/${uid}/rate_limits/weekly_report`);
  const limitSnap = await limitRef.get();
  const limitData = limitSnap.data() as { ymd?: string; count?: number } | undefined;
  const count = limitData?.ymd === today ? (limitData.count ?? 0) : 0;
  if (count >= 3) return "❌ Limite atteinte : 3 rapports générés aujourd'hui — réessaie demain.";
  await limitRef.set({ ymd: today, count: count + 1 }, { merge: true });
  const id = await generateWeeklyReport(uid, apiKey, start);
  return `✅ Rapport hebdo régénéré pour la semaine du ${id} (lundi → dimanche). ` +
    "Il remplace le doc existant et est visible immédiatement dans l'app (écran Rapport / carte du dimanche).";
}

// ── Sessions de temps : audit et correction (list_sessions / delete_sessions / update_session) ──
// Suppression DOUCE (deleted:true + deletedAt) : l'app retire la session de son état local au
// prochain pull puis hard-delete le doc (réconciliation de FirestoreSync). Une correction
// d'heures = tombstone de l'ancienne + nouvelle session (nouvel id), pour que la copie locale
// de l'app ne réécrive pas l'ancienne version (merge « local gagne » sur les sessions).

async function userNowWallMs(uid: string): Promise<number> {
  const snap = await db.doc(`users/${uid}/data/meta`).get();
  const v = snap.data()?.tzOffsetMin;
  const off = typeof v === "number" && isFinite(v) ? v : 0;
  return Date.now() + off * 60000;
}

async function executeListSessions(
  uid: string,
  args: { from: string; to?: string; activityId?: string; anomaliesOnly?: boolean },
): Promise<string> {
  const ymd = /^\d{4}-\d{2}-\d{2}$/;
  if (!args.from || !ymd.test(args.from)) return "❌ from requis au format YYYY-MM-DD.";
  const to = args.to ?? args.from;
  if (!ymd.test(to) || to < args.from) return "❌ to invalide (YYYY-MM-DD, ≥ from).";
  const spanDays = (wallMs(`${to}T00:00:00`) - wallMs(`${args.from}T00:00:00`)) / 86400000 + 1;
  if (spanDays > 62) return "❌ Période limitée à 62 jours.";

  // Les sessions démarrées jusqu'à 3 j avant la période peuvent encore la toucher.
  const since = toWallIso(wallMs(`${args.from}T00:00:00`) - 3 * 86400000).slice(0, 10);
  const [sessionsSnap, activitiesSnap, nowMs] = await Promise.all([
    db.collection(`users/${uid}/sessions`).where("startAt", ">=", since).get(),
    db.collection(`users/${uid}/activities`).get(),
    userNowWallMs(uid),
  ]);
  const names: Record<string, string> = {};
  activitiesSnap.docs.forEach((d) => { names[d.id] = (d.data().name as string) ?? d.id; });

  let sessions = liveSessionDocs(sessionsSnap).map((d) => ({ ...(d.data() as RawSession), id: d.id }));
  if (args.activityId) sessions = sessions.filter((s) => s.activityId === args.activityId);

  const res = auditSessions(sessions, names, args.from, to, nowMs);
  return formatAudit(res, args.from, to, args.anomaliesOnly ?? false);
}

async function executeDeleteSessions(uid: string, args: { sessionIds: string[] }): Promise<string> {
  const ids = Array.from(new Set((args.sessionIds ?? []).filter((x) => typeof x === "string" && x)));
  if (ids.length === 0) return "❌ sessionIds requis (liste non vide).";
  if (ids.length > 200) return "❌ 200 sessions maximum par appel.";
  const col = db.collection(`users/${uid}/sessions`);
  const snaps = await Promise.all(ids.map((id) => col.doc(id).get()));
  const missing: string[] = [];
  const batch = db.batch();
  const deletedAt = new Date().toISOString();
  let n = 0;
  snaps.forEach((snap, i) => {
    if (!snap.exists || snap.data()?.deleted === true) { missing.push(ids[i]); return; }
    batch.set(snap.ref, { deleted: true, deletedAt }, { merge: true });
    n++;
  });
  if (n > 0) await batch.commit();
  const lines = [`✅ ${n} session(s) supprimée(s) (suppression douce, retirées des stats).`];
  if (missing.length) lines.push(`Introuvables ou déjà supprimées : ${missing.join(", ")}`);
  lines.push("L'app les retire de son état local à sa prochaine synchro.");
  return lines.join("\n");
}

async function executeUpdateSession(
  uid: string,
  args: { sessionId: string; startAt?: string; endAt?: string; activityId?: string; taskId?: string; actionId?: string },
): Promise<string> {
  if (!args.sessionId) return "❌ sessionId requis.";
  if (!args.startAt && !args.endAt && !args.activityId && args.taskId === undefined && args.actionId === undefined) {
    return "❌ Rien à modifier (startAt, endAt, activityId, taskId ou actionId).";
  }
  const col = db.collection(`users/${uid}/sessions`);
  const snap = await col.doc(args.sessionId).get();
  if (!snap.exists || snap.data()?.deleted === true) return `❌ Session ${args.sessionId} introuvable.`;
  const old = snap.data() as RawSession;

  const norm = (v: string | undefined, fallback: string | null | undefined): string | null => {
    if (v === undefined) return fallback ?? null;
    const ms = wallMs(v.length === 16 ? `${v}:00` : v);
    if (Number.isNaN(ms)) throw new Error(`Date invalide : ${v}`);
    return toWallIso(ms);
  };
  let startAt: string | null;
  let endAt: string | null;
  try {
    startAt = norm(args.startAt, old.startAt);
    endAt = norm(args.endAt, old.endAt);
  } catch (e) {
    return `❌ ${(e as Error).message} (format attendu YYYY-MM-DDTHH:mm, heure locale de l'utilisateur).`;
  }
  if (!startAt) return "❌ startAt manquant.";
  if (endAt && wallMs(endAt) <= wallMs(startAt)) return "❌ La fin doit être après le début.";

  let activityId = old.activityId;
  if (args.activityId) {
    const act = await db.doc(`users/${uid}/activities/${args.activityId}`).get();
    if (!act.exists || act.data()?.deleted) return `❌ Activité ${args.activityId} introuvable.`;
    activityId = args.activityId;
  }

  // Rattachement après coup à une tâche / action ("" = détacher) : le temps
  // de la session compte alors pour le bloc qui vise cette tâche.
  const taskId = args.taskId === undefined ? old.taskId ?? null : (args.taskId || null);
  const actionId = args.actionId === undefined
    ? (args.taskId !== undefined && !args.taskId ? null : old.actionId ?? null)
    : (args.actionId || null);
  const newId = uuidv4();
  const batch = db.batch();
  batch.set(col.doc(newId), {
    id: newId, activityId, startAt, endAt,
    taskId, actionId,
  });
  batch.set(snap.ref, { deleted: true, deletedAt: new Date().toISOString(), replacedBy: newId }, { merge: true });
  await batch.commit();
  const dur = endAt ? Math.round((wallMs(endAt) - wallMs(startAt)) / 60000) : null;
  return `✅ Session corrigée : ${startAt.slice(0, 16)} → ${endAt ? endAt.slice(0, 16) : "en cours"}` +
    (dur !== null ? ` (${dur} min)` : "") + `. Nouvel id ${newId} (l'ancienne ${args.sessionId} est supprimée).`;
}

export {
  executeSetMode,
  executeRestDomain,
  withBothContexts,
  executeAddIntervention,
  executeUpdateIntervention,
  executeDeleteIntervention,
  executePlanPrep,
  executeWeeklyReview,
  executeUpdateActions,
  executeManageInterventionTemplates,
  executeMigrateInterventions,
  executeMigrateFocusDates,
  executeListSessions,
  executeDeleteSessions,
  executeUpdateSession,
  executeManageContexts,
  executeEstimateAccuracy,
  executeUpdateAction,
  executePushAssistantMessage,
  validateToken,
  executeGetUserContext,
  executeGetOrionContext,
  executeUpdateActivityGoal,
  executeSetActivityTargets,
  executeCreateRoutine,
  executeGetDayBlocks,
  executeCreateActivity,
  executeGetDocumentTemplate,
  executeSaveDocument,
  executeGetDocuments,
  executeGetArchives,
  executeGetShoppingList, executeRecordReceipt, executeGetMealOptions, executePlanMeals, executeGetPantry, executeUpdatePantry, executeManageAisles, executeListExpenses, executeDeleteExpenses, executeUpdateReceipt, executeUpdateExpense,
  executeAddShoppingItem,
  executeCheckShoppingItem,
  executeRestoreItem,
  executeCreateDomain,
  executeUpdateDomain,
  executeDeleteDomain,
  executeDeleteActivity,
  executeUpdateProject,
  executeUpdateTaskStatus,
  executeDeleteTask,
  executeUpdateActivity,
  executeDeleteRoutine,
  executeArchiveProject,
  executeDeleteProject,
  executeListProjects,
  executeGetProject,
  executePushGantt,
  executeAddTask,
  executeUpdateTask,
  executeMarkActionDone,
  executeMarkChecklistItem,
  executeLinkActionToActivity,
  executeAddActivityAction,
  executeLogRoutineHit,
  executeLogMood,
  executeGetRankPlan,
  executeSetRankGoal,
  executeListBadges,
  executeHuntBadge,
  executeMarkBlockDone,
  executeUpdateBlock,
  executeGetAssistantMessages,
  executeDeleteAssistantMessage,
  executeGetOrionQueue,
  executeDeleteOrionQueueItem,
  executeGetInbox,
  executeProcessInboxItem,
  executeProposeChange,
  executeGenerateWeeklyReport,
  executeListSessionTemplates,
  executeCreateSessionTemplate,
  executeUpdateSessionTemplate,
  executeGetDaySchedule,
  executeScheduleDay,
  executeAddPrepBlock,
  executeAddEvent,
  executeSaveDomainDefinition,
  executeListObjectives,
  executeSaveObjective,
  executeLogObjectiveReading,
  executeUpdateScheduleBlock,
  executeComputeTimeBudget,
  executePlanDay,
  executePlanWeek,
  executeSyncCalendar,
  pickProject,
  pickStrategicObjective,
  checkRateLimit,
  todayInParis,
  userDayParts,
  nowInParis,
};