## Why

The first product run on the loop host 217.194.148.240 (Axonn,
`take-the-sidebar-by-day-from-the-kit` task 3.3, loops 4b12452c and
d0e2bd6f, 2026-11-20) converged its task and then needed the orchestrator
four times before it could archive, and still did not. Observed by the
orchestrator from the loop ledger, the gate logs and the slot worktrees;
the ledger rows are cited by number.

1. The coder's commit `df32a813` carried test byproducts: a fixture's
   `_build/` (11 binaries) and a probe test file a test writes under the
   app. The task check passed; only the finish gate's `lint.comments` saw
   the probe file, and nothing looked at the binaries.
2. The finish gate went red on that one agent-owned finding (rows 118,
   119) and the loop ended `waiting` (row 120) with no inbox item and no
   repair turn (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:606`), though the gate named the file and its fix.
3. `run CHANGE --from 4b12452c`, every task ticked, took the arrived path
   (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:674`): it archived with no finish gate
   (rows 123, 124 and nothing after).
4. The archive commit's pre-commit hook ran in a slot prepared cold
   (`deps.get`, `compile`, `gatehouse.githooks`) whose assets were never
   built, failed `assets.stale`, and `Git.run!` raised out of
   `packages/lagrange_loop/lib/lagrange/loop/finish.ex:78`: a `RuntimeError` ended the runner
   with the archive staged and no verdict.
5. The same hook reported eight scenarios of the change's spec deltas
   (`studio/FR-1072/S1` to `S6`, `studio/FR-1073/S1`, `S2`) with no test
   keyed by them. No check before the archive reads that, so the loop
   learned it after every task was ticked.
6. An earlier `run --from 3dcd7651`, a loop that never made its branch,
   ended in `CaseClauseError` from `fatal: invalid reference:
   loop/take-the-sidebar-by-day-from-the-kit/3dcd7651`; `Runner.from/3`
   (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:480`) names the
   branch without checking it.

## What Changes

- **`--from` checks its branch first (`coding-loop/FR-610`).** A `--from`
  whose loop has no branch for a named change is refused before any loop
  row, naming the loop, the missing branch and the command without
  `--from`.
- **An arrived change takes the finish gate (`coding-loop/FR-640`).** A
  change whose tasks are all ticked when the run starts is graded by the
  finish gate before its archive, as one whose last task converged in the
  run.
- **A red finish gate repairs or asks (`coding-loop/FR-641`).** Failing
  steps owned by the agent get a repair turn, up to `repairs`; otherwise,
  or once those are spent, the run parks with an ask that names the
  failing steps and the log, so the inbox shows it.
- **A refused archive parks (`coding-loop/FR-642`).** When the archive
  commit is refused, the archive is undone, an `archive_refused` row
  records the tail of the output, and the run parks with an ask. The
  runner does not raise.
- **Build output is a finding (`coding-loop/FR-643`).** The task check and
  the archive report a path the commit adds under `_build/`, `deps/` or
  `node_modules/` at any depth, or ending `.beam`, as an agent-owned
  finding naming the paths.
- **Unkeyed scenarios surface at the last task (`coding-loop/FR-644`).**
  When the last open task of a change is checked, the check reports each
  scenario of the change's spec deltas that no test is keyed by, as an
  agent-owned finding.
- **A product declares extra preparation (`coding-loop/FR-645`).** The
  loop config's `prepare:` lists mix commands a slot runs after its
  `compile`; they enter the slot's preparation key, so a changed list
  re-prepares.

## Impact

- `packages/lagrange_loop`: `Runner` (`from/3`, `arrived/2`,
  `finish_change/3`), `Finish.archive/3`, the task check, `Worktree`
  preparation and `Config`.
- Axonn sets `prepare:` to build its assets in its own change; this change
  adds the option only.

## Non-Goals

- The old Lagrange pin of a product (Gc that keeps a parked loop's slot,
  `release` on a detached HEAD): fixed on main by `coding-loop/FR-586`,
  `FR-587` and `release --force`; a product takes them by upgrading its
  pin.
- Re-fetching deps after a base merge moves `mix.lock`:
  `keep-a-product-loop-moving-in-task-order` covers it.
- The coder's 30-minute test runs on two schedulers: not measured yet.
