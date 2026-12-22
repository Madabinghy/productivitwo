"use strict";
// Plusieurs cibles dans un même bloc (2026-11-16) : `projectId` / `taskId` /
// `actionId` restent la cible principale ; les suivantes vivent dans
// `extraTargets`, dans l'ordre. Aligné sur `BlockTarget` de l'app
// (`lib/models/schedule.dart`, `lib/utils/block_stack.dart`).
Object.defineProperty(exports, "__esModule", { value: true });
exports.MAX_BLOCK_TARGETS = void 0;
exports.normalizeExtraTargets = normalizeExtraTargets;
exports.patchBlockTargets = patchBlockTargets;
exports.extraTargetLinks = extraTargetLinks;
/** Au-delà de 6 cibles (principale comprise), l'app n'en accepte plus. */
exports.MAX_BLOCK_TARGETS = 6;
const str = (v) => (typeof v === "string" && v.trim() ? v.trim() : undefined);
/**
 * Les cibles suivantes d'un bloc, nettoyées : sans projet principal il n'y en
 * a pas ; une cible déjà portée (même projet et même tâche) n'est gardée
 * qu'une fois ; jamais plus de MAX_BLOCK_TARGETS avec la principale.
 */
function normalizeExtraTargets(input, primary) {
    var _a;
    if (!primary.projectId || !Array.isArray(input))
        return [];
    const seen = new Set([`${primary.projectId}|${(_a = primary.taskId) !== null && _a !== void 0 ? _a : ""}`]);
    const out = [];
    for (const raw of input) {
        if (out.length >= exports.MAX_BLOCK_TARGETS - 1)
            break;
        if (!raw || typeof raw !== "object")
            continue;
        const r = raw;
        const projectId = str(r.projectId);
        if (!projectId)
            continue;
        const taskId = str(r.taskId);
        const actionId = taskId ? str(r.actionId) : undefined;
        const key = `${projectId}|${taskId !== null && taskId !== void 0 ? taskId : ""}`;
        if (seen.has(key))
            continue;
        seen.add(key);
        out.push(Object.assign(Object.assign({ projectId }, (taskId ? { taskId } : {})), (actionId ? { actionId } : {})));
    }
    return out;
}
/**
 * Les cibles d'un bloc existant après une retouche (`update_block`), ou null
 * quand elle ne les concerne pas (bloc à une cible retouché comme avant).
 * `extraTargets` fourni = remplace les cibles suivantes ([] = les retirer) ;
 * absent = elles restent. Sans projet principal, la première cible suivante
 * le devient, comme dans l'app (`BlockLayers.withoutTargetAt`).
 */
function patchBlockTargets(block, updates) {
    var _a, _b;
    const given = Array.isArray(updates.extraTargets) ? updates.extraTargets : null;
    const linkTouched = [updates.projectId, updates.taskId, updates.actionId].some((v) => v !== undefined);
    // Sans projet principal, l'app ignore les cibles suivantes : elles ne comptent pas.
    const current = str(block.projectId) && Array.isArray(block.extraTargets) ? block.extraTargets : [];
    const stale = Array.isArray(block.extraTargets) && block.extraTargets.length > 0;
    if (!given && !(linkTouched && stale))
        return null;
    const pick = (k) => { var _a; return (_a = str(updates[k] !== undefined ? updates[k] : block[k])) !== null && _a !== void 0 ? _a : null; };
    let primary = { projectId: pick("projectId"), taskId: pick("taskId"), actionId: pick("actionId") };
    let rest = given !== null && given !== void 0 ? given : current;
    if (!primary.projectId) {
        // Action propre d'une activité, demandée sans projet : elle remplace les cibles.
        if (!given && str(updates.actionId))
            return Object.assign(Object.assign({}, primary), { extraTargets: [], ignored: 0 });
        const i = rest.findIndex((t) => !!t && typeof t === "object" && !!str(t.projectId));
        if (i === -1)
            return Object.assign(Object.assign({}, primary), { extraTargets: [], ignored: rest.length });
        const first = rest[i];
        const taskId = (_a = str(first.taskId)) !== null && _a !== void 0 ? _a : null;
        primary = { projectId: str(first.projectId), taskId, actionId: taskId ? (_b = str(first.actionId)) !== null && _b !== void 0 ? _b : null : null };
        rest = rest.filter((_, j) => j !== i);
    }
    const extraTargets = normalizeExtraTargets(rest, primary);
    return Object.assign(Object.assign({}, primary), { extraTargets, ignored: rest.length - extraTargets.length });
}
/** « aussi projet:p2 tâche:t9 » pour la ligne d'un bloc lu par Claude. */
function extraTargetLinks(extra) {
    if (!Array.isArray(extra))
        return [];
    return extra
        .filter((t) => !!t && typeof t === "object" && typeof t.projectId === "string")
        .map((t) => `aussi projet:${t.projectId}${t.taskId ? ` tâche:${t.taskId}` : ""}${t.actionId ? ` action:${t.actionId}` : ""}`);
}
//# sourceMappingURL=block_targets.js.map