import { test } from "node:test";
import assert from "node:assert/strict";
import mod from "../lib/account_deletion.js";

const { runAccountDeletion } = mod;

const recorder = (over = {}) => {
  const calls = [];
  const step = (name) => async (...args) => { calls.push([name, ...args]); };
  return {
    calls,
    steps: {
      isActiveCoach: async () => false,
      revokeCoaching: step("coaching"),
      disconnectCalendar: step("calendar"),
      deleteRootDocs: step("root"),
      deleteUserData: step("data"),
      deleteAuth: step("auth"),
      ...over,
    },
  };
};

test("tout est supprimé dans l'ordre, le compte de connexion en dernier", async () => {
  const { calls, steps } = recorder();
  assert.equal(await runAccountDeletion("u1", " Lea@Exemple.FR ", steps), "deleted");
  assert.deepEqual(calls, [
    ["coaching", "u1", "lea@exemple.fr"],
    ["calendar", "u1"],
    ["root", "u1", "lea@exemple.fr"],
    ["data", "u1"],
    ["auth", "u1"],
  ]);
});

test("un coach actif n'est pas supprimé : ses fiches clients en dépendent", async () => {
  const { calls, steps } = recorder({ isActiveCoach: async () => true });
  assert.equal(await runAccountDeletion("c1", "", steps), "active_coach");
  assert.deepEqual(calls, []);
});

test("un échec en route garde le compte de connexion, pour pouvoir relancer", async () => {
  const { calls, steps } = recorder({ deleteUserData: async () => { throw new Error("réseau"); } });
  await assert.rejects(runAccountDeletion("u1", "", steps), /réseau/);
  assert.equal(calls.some(([n]) => n === "auth"), false);
});
