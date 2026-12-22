// Plusieurs cibles dans un même bloc (2026-11-16) : `projectId` / `taskId` /
// `actionId` restent la cible principale ; les suivantes vivent dans
// `extraTargets`, dans l'ordre. Aligné sur `BlockTarget` de l'app
// (`lib/models/schedule.dart`, `lib/utils/block_stack.dart`).

export type BlockTarget = { projectId: string; taskId?: string; actionId?: string };

/** Au-delà de 6 cibles (principale comprise), l'app n'en accepte plus. */
export const MAX_BLOCK_TARGETS = 6;

const str = (v: unknown): string | undefined => (typeof v === "string" && v.trim() ? v.trim() : undefined);

/**
 * Les cibles suivantes d'un bloc, nettoyées : sans projet principal il n'y en
 * a pas ; une cible déjà portée (même projet et même tâche) n'est gardée
 * qu'une fois ; jamais plus de MAX_BLOCK_TARGETS avec la principale.
 */
export function normalizeExtraTargets(
  input: unknown,
  primary: { projectId?: string | null; taskId?: string | null }
): BlockTarget[] {
  if (!primary.projectId || !Array.isArray(input)) return [];
  const seen = new Set([`${primary.projectId}|${primary.taskId ?? ""}`]);
  const out: BlockTarget[] = [];
  for (const raw of input) {
    if (out.length >= MAX_BLOCK_TARGETS - 1) break;
    if (!raw || typeof raw !== "object") continue;
    const r = raw as Record<string, unknown>;
    const projectId = str(r.projectId);
    if (!projectId) continue;
    const taskId = str(r.taskId);
    const actionId = taskId ? str(r.actionId) : undefined;
    const key = `${projectId}|${taskId ?? ""}`;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push({ projectId, ...(taskId ? { taskId } : {}), ...(actionId ? { actionId } : {}) });
  }
  return out;
}

type Links = { projectId?: unknown; taskId?: unknown; actionId?: unknown; extraTargets?: unknown };

/**
 * Les cibles d'un bloc existant après une retouche (`update_block`), ou null
 * quand elle ne les concerne pas (bloc à une cible retouché comme avant).
 * `extraTargets` fourni = remplace les cibles suivantes ([] = les retirer) ;
 * absent = elles restent. Sans projet principal, la première cible suivante
 * le devient, comme dans l'app (`BlockLayers.withoutTargetAt`).
 */
export function patchBlockTargets(
  block: Links,
  updates: Links
): { projectId: string | null; taskId: string | null; actionId: string | null; extraTargets: BlockTarget[]; ignored: number } | null {
  const given = Array.isArray(updates.extraTargets) ? (updates.extraTargets as unknown[]) : null;
  const linkTouched = [updates.projectId, updates.taskId, updates.actionId].some((v) => v !== undefined);
  // Sans projet principal, l'app ignore les cibles suivantes : elles ne comptent pas.
  const current = str(block.projectId) && Array.isArray(block.extraTargets) ? (block.extraTargets as unknown[]) : [];
  const stale = Array.isArray(block.extraTargets) && block.extraTargets.length > 0;
  if (!given && !(linkTouched && stale)) return null;

  const pick = (k: "projectId" | "taskId" | "actionId") => str(updates[k] !== undefined ? updates[k] : block[k]) ?? null;
  let primary = { projectId: pick("projectId"), taskId: pick("taskId"), actionId: pick("actionId") };
  let rest = given ?? current;
  if (!primary.projectId) {
    // Action propre d'une activité, demandée sans projet : elle remplace les cibles.
    if (!given && str(updates.actionId)) return { ...primary, extraTargets: [], ignored: 0 };
    const i = rest.findIndex((t) => !!t && typeof t === "object" && !!str((t as Links).projectId));
    if (i === -1) return { ...primary, extraTargets: [], ignored: rest.length };
    const first = rest[i] as Links;
    const taskId = str(first.taskId) ?? null;
    primary = { projectId: str(first.projectId)!, taskId, actionId: taskId ? str(first.actionId) ?? null : null };
    rest = rest.filter((_, j) => j !== i);
  }
  const extraTargets = normalizeExtraTargets(rest, primary);
  return { ...primary, extraTargets, ignored: rest.length - extraTargets.length };
}

/** « aussi projet:p2 tâche:t9 » pour la ligne d'un bloc lu par Claude. */
export function extraTargetLinks(extra: unknown): string[] {
  if (!Array.isArray(extra)) return [];
  return extra
    .filter((t): t is Record<string, unknown> => !!t && typeof t === "object" && typeof (t as Record<string, unknown>).projectId === "string")
    .map((t) => `aussi projet:${t.projectId}${t.taskId ? ` tâche:${t.taskId}` : ""}${t.actionId ? ` action:${t.actionId}` : ""}`);
}
