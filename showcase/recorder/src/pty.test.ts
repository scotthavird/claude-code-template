/** Run with `pnpm --dir showcase test`. Drives a shell instead of `claude`: no API calls. */
import assert from "node:assert/strict";
import { test } from "node:test";
import type { Step } from "../../schema/feature.js";
import { runScenario } from "./pty.js";

const run = async (script: string, steps: Step[], mayExit = false) =>
  (
    await runScenario(steps, {
      command: "/bin/sh",
      args: ["-c", script],
      cwd: "/",
      env: { PATH: process.env.PATH ?? "" },
      cols: 80,
      rows: 24,
      seed: 1,
      mayExit,
    })
  ).failures;

test("an early exit fails the take instead of skipping the rest", async () => {
  const failures = await run("echo hi; exit 3", [
    { sleep: 0.5 },
    { expect: "never shown" },
  ]);
  assert.equal(failures.length, 1);
  assert.match(failures[0], /exited \(code 3\) before step/);
});

test("a scenario that runs to its end passes", async () => {
  assert.deepEqual(
    await run("echo hi; sleep 5", [{ wait: "hi" }, { expect: "hi" }]),
    [],
  );
});

test("headless: a clean exit still runs the remaining checks", async () => {
  const steps: Step[] = [{ sleep: 0.5 }, { wait: "hi" }, { expect: "bye" }];
  assert.deepEqual(await run("echo hi; echo bye", steps, true), []);
  assert.equal((await run("echo hi", steps, true)).length, 1);
  assert.equal((await run("echo hi; echo bye; exit 1", steps, true)).length, 1);
});
