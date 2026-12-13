## Why

The owner decided three times that the full proof never holds a landing:

- 2026-12-10, translated from the owner's Russian: "Prepush must not affect the landing of tasks in any way; it is a fully asynchronous check."
- 2026-12-12, accepted rules: the full proof is `mix check`, run by the host on every main move and nightly; it coalesces (one run at a time on the newest main tip), a pass moves the green pointer, a red bisects only the batch and the failing tests and files a fix-forward task to the culprit; no revert; nightly runs all tiers.
- 2026-12-13, translated from the owner's Russian: "There is no prepush any more. Now it is an asynchronous `mix check`."

Main `04ffe4b3e3` still runs the full proof inside the loop (`packages/lagrange_loop/lib/lagrange/loop/config.ex:131`), and nothing named `mix check` exists. See `## Evidence`.

## Evidence

- The loop's finish gate is the full proof by default: `packages/lagrange_loop/lib/lagrange/loop/config.ex:131` `finish_gate: "prepush"`; the runner moves green from the loop when it is (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1485`, `:main_and_green`) and keeps every suite lane going for it (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3199`, `coding-loop/FR-1980`).
- The pin bump lands on the full proof when no finish gate is set: `packages/lagrange_loop/lib/lagrange/loop/pin_bump.ex:198`.
- Staging grades a head on the full proof before it deploys: `packages/lagrange_loop/lib/lagrange/loop/staging.ex:46` `@gate "prepush"`, run in a scratch worktree when no verdict exists (`coding-loop/FR-045/S4`).
- The nightly dependency lane runs `mix prepush` before its push: `packages/lagrange_loop/lib/lagrange/loop/deps_drift.ex:145`.
- The steward's `land` needs a green `prepush` row: `packages/lagrange_loop/lib/lagrange/loop/steward.ex:625` and `:1154`.
- RESHER main's .gatehouse.exs (line 43, in the RESHER repository) sets `finish_gate: "prepush"`, and its loop ran the full proof at the end of a change on 2026-12-13 (`gates/abedd222-prepush-6fa3169.log`, red on `test_integrity`).
- The only asynchronous proof of main was `lagrange-green-full.timer`, which `stop-the-nightly-whole-proof-and-the-lock-refresh` (approved) turned off because it ran four hours on stale bases and never moved green (green of resher last moved 2026-12-07, of lagrange 2026-12-04). The draft `prove-main-whole-at-least-daily-on-a-busy-check-host` (`lane/lgland12-1213`, `a88e91f221`) proposed a filler floor proof (`deployment/FR-2791`) as the replacement.
- The root `./mix.exs:69` alias `prepush` runs `gatehouse.run prepush`; the generated app's preset holds the same alias (`verification/FR-066`).

## What Changes

- **`mix check` replaces `mix prepush` (`verification/FR-066` modified).** The root `mix.exs` and the generated app's `mix.exs.eex` define `check`, which runs the same `gatehouse.run prepush` steps on the same lanes; the `prepush` alias goes, with no alias kept. The gate's key in `.gatehouse.exs` stays `prepush`, so `testing/FR-072`, `FR-073`, `FR-074`, `FR-1345`, `FR-1642` and `gates/FR-026` keep their meaning for `mix check`, and `gates/FR-1580` still refuses it to a lane or an agent (`Gatehouse.PrepushGrant` is keyed on the gate). `testing/FR-1112` already keeps the push hook off the full proof and does not change.
- **The host proves main asynchronously on each move (`deployment/FR-295` removed, `deployment/FR-9340` added).** A push that moves `main` of a repository marked prepush writes `lagrange-check-request` in the mirror; the prepush account's `lagrange-check.path` starts `lagrange-check.service`, which runs `lagrange-green` for each such repository. `lagrange-green` coalesces: one run per mirror at a time under its lock, always on the newest `main` tip, and after each proof it proves the newer tip a push left. A pass moves `green`. The nightly `lagrange-green-full.timer` (default `*-*-* 03:00:00` again) runs the same `lagrange-green --all-tiers`, which also runs `mix test.tiers`, through the same lock and on the newest tip. `lagrange-prepush` runs `mix check` where the tree's `mix.exs` defines it, else `mix prepush`, so a product that has not landed the alias yet keeps its proofs. A pass writes `lagrange-deploy-request` for a tree that names `deploy:`, so the deploy after a landing (`deployment/FR-1496`) follows the proof instead of being skipped before it.
- **A red check bisects its batch and names the culprit (`deployment/FR-9181` added).** The batch is the first-parent commits after `green` up to the red tip. With more than one, `lagrange-green` runs only the failing steps and test files of the red log on the batch's commits, by halves, through `lagrange-check-probe`, and writes `lagrange-green-culprit` with the red tip, the culprit commit and the changes its `Change:` trailers name. Nothing is reverted.
- **The repair of a red main goes to the culprit (`coding-loop/FR-10023` added).** `Lagrange.Loop.MainRepair` reads `lagrange-green-culprit` for the red sha and names the culprit commit and change in its `main-repair:SHA` item and in the generated fix-forward change.
- **The loop never waits on the full proof.** The default `finish_gate` is `precommit`; the runner no longer moves green (`:main_and_green` goes; green moves only on a host check) and `coding-loop/FR-1980` is removed. The pin bump lands on `precommit` when no finish gate is set. The dependency lane runs `mix precommit` only. The steward's `land` takes a green `precommit` or `prepush` row.
- **Staging deploys the green pointer (`coding-loop/FR-045` modified).** The watch deploys `origin/green` under the same stability rule and never grades a head itself; a verdict-row deploy (`coding-loop/FR-361`) keeps staging the commit of a green check row of the base, the commit the check moves green to.
- **The green alert reads the mirrors (`coding-loop/FR-1648` modified, folded from `prove-main-whole-at-least-daily-on-a-busy-check-host`).** `lagrange-health.service` passes `--mirrors` over the mirrors of `lagrange_loop_repos`, so `green:behind:REPO` fires when no check moved green for 24 hours while `main` moved.
- **RESHER** drops `finish_gate: "prepush"` from `.gatehouse.exs` and renames its `prepush` alias to `check`, in one commit of its own repository; its `contract.yaml` is untouched.

## Reconciled changes

- `stop-the-nightly-whole-proof-and-the-lock-refresh` (approved, `deployment/FR-295`): its lock-refresh removal stays. Its timer removal is reversed by this change's `deployment/FR-295`: the owner rule asks for a nightly all-tier run, and the cause the timer was stopped for (a separate proof of a stale base, uncoalesced with any other proof) is gone, because the nightly run is one more trigger of the coalescing runner on the newest tip. This change depends on it and its delta of `deployment/FR-295` replaces that one.
- `prove-main-whole-at-least-daily-on-a-busy-check-host` (draft, `lane/lgland12-1213`): withdrawn into this change. Its filler floor proof (`deployment/FR-2791`) is a second mechanism for what the per-move check does, so it is not added; its alert wiring of `coding-loop/FR-1648` is kept here.
- `fill-a-check-hosts-idle-capacity-at-low-weight` (`deployment/FR-1589`, `deployment/FR-1590`): its idle `prove` job runs the same `lagrange-green` and so the same coalescing runner; a tip the check proved is not proved again. Unchanged.
- `coding-loop/FR-729` (the loop's prepush takes the fastest seat) keeps its text but has no loop caller left: staging, the finish and the landing no longer run the full proof. `coding-loop/FR-238` (status shows a red main the mirror records) reads the same `lagrange-green-failed` marker, unchanged. `coding-loop/FR-600` (draft `land-green-lanes-in-host-trains`, a landing moves green on a prepush of the exact tree) conflicts with the owner rule and should be withdrawn by its owner.
- `deployment/FR-294`, `FR-256`, `FR-259`, `FR-261`, `FR-317` and `FR-393` (the prepush slice, start, seats, cancel, seat bound and one run per branch of `lagrange-prepush`) are the machinery the check runs on and keep their text; the proof they run is now `mix check`.

## Non-Goals

- Renaming the gate key `prepush`, the `lagrange-prepush` helper, its units and its verdict rows: a whole-tree rename with its own change; this change only removes the command and every loop wait on it.
- The orchestrator's host train (`lagrange-trainq`) and its landing prepush: an orchestrator tool outside the loop, with its own change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-295` (removed), `deployment/FR-9340` and `deployment/FR-9181` (added).
- `loop-host`: `deployment/FR-349` (removed: staging runs no prepush), `deployment/FR-9339` (added: the slice and its run units, as before).
- `coding-loop`: `coding-loop/FR-10023` (added), `coding-loop/FR-1648` (modified), `coding-loop/FR-1980` (removed).
- `staging-deploy`: `coding-loop/FR-045` (modified), `coding-loop/FR-320` (removed).
- `verification`: `verification/FR-066` (modified).

## Metric

- Minutes a loop change's finish or a landing waits on a full proof: the length of a prepush run today, 0 after. Age of green behind a moved main on 178: 6 and 9 days on 2026-12-13; target under 24 h.

## Impact

- `mix.exs`; `packages/lagrange_gen/priv/base/mix.exs.eex`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/`: `files/lagrange-green`, `files/lagrange-prepush`, new `files/lagrange-check-probe`, `templates/post-receive.j2`, new `templates/lagrange-check.path.j2` and `lagrange-check.service.j2`, `templates/lagrange-green-full.service.j2`, `templates/lagrange-health.service.j2`, `tasks/green_full.yml`, `tasks/checkouts.yml`, `defaults/main.yml`.
- `packages/lagrange_loop`: `config.ex`, `runner.ex`, `pin_bump.ex`, `staging.ex`, `deps_drift.ex`, `steward.ex`, `main_repair.ex`, `priv/steward.example.exs`.
- RESHER: `.gatehouse.exs`, `mix.exs`.
