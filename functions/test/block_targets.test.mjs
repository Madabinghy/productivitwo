import test from "node:test";
import assert from "node:assert/strict";
import { normalizeExtraTargets, extraTargetLinks, patchBlockTargets, MAX_BLOCK_TARGETS } from "../lib/block_targets.js";

test("sans projet principal, pas de cible suivante", () => {
  assert.deepEqual(normalizeExtraTargets([{ projectId: "p2" }], {}), []);
  assert.deepEqual(normalizeExtraTargets(undefined, { projectId: "p1" }), []);
});

test("cibles nettoyées, sans doublon de la principale ni entre elles", () => {
  const out = normalizeExtraTargets(
    [
      { projectId: "p1", taskId: "t1" },
      { projectId: "p1", taskId: "t2", actionId: "a2" },
      { projectId: "p1", taskId: "t2" },
      { projectId: "p2", actionId: "sans-tâche" },
      { taskId: "orphelin" },
      "n'importe quoi",
    ],
    { projectId: "p1", taskId: "t1" }
  );
  assert.deepEqual(out, [{ projectId: "p1", taskId: "t2", actionId: "a2" }, { projectId: "p2" }]);
});

test("jamais plus de MAX_BLOCK_TARGETS avec la principale", () => {
  const many = Array.from({ length: 12 }, (_, i) => ({ projectId: "p", taskId: `t${i}` }));
  assert.equal(normalizeExtraTargets(many, { projectId: "p", taskId: "principale" }).length, MAX_BLOCK_TARGETS - 1);
});

test("liens lisibles pour get_day_schedule", () => {
  assert.deepEqual(extraTargetLinks([{ projectId: "p2", taskId: "t9", actionId: "a1" }, { projectId: "p3" }]), [
    "aussi projet:p2 tâche:t9 action:a1",
    "aussi projet:p3",
  ]);
  assert.deepEqual(extraTargetLinks(undefined), []);
});

const three = {
  projectId: "p1", taskId: "t1", actionId: "a1",
  extraTargets: [{ projectId: "p2", taskId: "t2", actionId: "a2" }, { projectId: "p3" }],
};

test("retouche : un appel d'avant sur un bloc à une cible ne passe pas par ici", () => {
  assert.equal(patchBlockTargets({ projectId: "p1" }, { projectId: "p9" }), null);
  assert.equal(patchBlockTargets({ projectId: "p1", taskId: "t1" }, { projectId: "", taskId: "" }), null);
  assert.equal(patchBlockTargets(three, {}), null);
});

test("retouche : changer la principale seule garde les suivantes", () => {
  assert.deepEqual(patchBlockTargets(three, { projectId: "p9", taskId: "t9", actionId: "" }), {
    projectId: "p9", taskId: "t9", actionId: null, extraTargets: three.extraTargets, ignored: 0,
  });
});

test("retouche : extraTargets remplace la liste, [] la vide, la principale reste", () => {
  const r = patchBlockTargets(three, { extraTargets: [{ projectId: "p3", taskId: "t3" }, { projectId: "p4" }, { projectId: "p5" }] });
  assert.deepEqual(r, {
    projectId: "p1", taskId: "t1", actionId: "a1", ignored: 0,
    extraTargets: [{ projectId: "p3", taskId: "t3" }, { projectId: "p4" }, { projectId: "p5" }],
  });
  assert.deepEqual(patchBlockTargets(three, { extraTargets: [] }), {
    projectId: "p1", taskId: "t1", actionId: "a1", extraTargets: [], ignored: 0,
  });
});

test("retouche : principale et suivantes changées dans le même appel", () => {
  assert.deepEqual(
    patchBlockTargets(three, { projectId: "p2", taskId: "t2", actionId: "", extraTargets: [{ projectId: "p1", taskId: "t1" }] }),
    { projectId: "p2", taskId: "t2", actionId: null, extraTargets: [{ projectId: "p1", taskId: "t1" }], ignored: 0 }
  );
});

test("retouche : principale retirée, la suivante prend sa place avec sa tâche et son action", () => {
  assert.deepEqual(patchBlockTargets(three, { projectId: "" }), {
    projectId: "p2", taskId: "t2", actionId: "a2", extraTargets: [{ projectId: "p3" }], ignored: 0,
  });
  assert.deepEqual(patchBlockTargets(three, { projectId: "", taskId: "", actionId: "", extraTargets: [] }), {
    projectId: null, taskId: null, actionId: null, extraTargets: [], ignored: 0,
  });
});

test("retouche : passer à l'action propre d'une activité lâche les cibles", () => {
  assert.deepEqual(patchBlockTargets(three, { projectId: "", taskId: "", actionId: "propre" }), {
    projectId: null, taskId: null, actionId: "propre", extraTargets: [], ignored: 0,
  });
});

test("retouche : un bloc sans projet reçoit ses cibles, la première devient la principale", () => {
  assert.deepEqual(patchBlockTargets({ activityId: "act" }, { extraTargets: [{ projectId: "p1" }, { projectId: "p2" }] }), {
    projectId: "p1", taskId: null, actionId: null, extraTargets: [{ projectId: "p2" }], ignored: 0,
  });
});

test("retouche : doublons, cibles vides et dépassement sont comptés", () => {
  const dup = patchBlockTargets(three, { projectId: "p2", taskId: "t2" });
  assert.deepEqual([dup.extraTargets, dup.ignored], [[{ projectId: "p3" }], 1]);
  const many = Array.from({ length: 7 }, (_, i) => ({ projectId: `x${i}` }));
  const r = patchBlockTargets(three, { extraTargets: [{ taskId: "orphelin" }, ...many] });
  assert.equal(r.extraTargets.length, MAX_BLOCK_TARGETS - 1);
  assert.equal(r.ignored, 3);
});

test("retouche : des cibles fantômes (bloc sans projet) ne reviennent pas", () => {
  assert.deepEqual(patchBlockTargets({ extraTargets: [{ projectId: "vieux" }] }, { projectId: "p1" }), {
    projectId: "p1", taskId: null, actionId: null, extraTargets: [], ignored: 0,
  });
});
