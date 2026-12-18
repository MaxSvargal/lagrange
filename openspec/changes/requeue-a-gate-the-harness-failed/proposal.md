## Why

On the RESHER loop (gate@178, 2026-12-18) change 17-build-ledger-engine
parked at its finish gate for no fault of its diff. The gate exited 75, class
`harness`, cause `admission`; its log
`/home/gate/loops/_loop/gates/2c80f291-precommit-6607c96.log` ends with one
"a _build link of DEP points at a file that is missing; run: mix
gatehouse.worktree.warm SLOT --from SIBLING" per dependency. The runner
recorded `finish_gate passed:false failing:[] findings:[]` and
`finish_parked` "the finish gate failed: ; log: ...", an item no person can
act on (`packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `finish_red`). Earlier, task 7.4's coder could run no mix command: `File.CopyError`
on `deps/phoenix/priv/templates/phx.gen.live/core_components.ex.eex`,
permission denied, because the shared deps and builds were written 0644 by
one loop account and runs use others. See design.md, Evidence. Owner, 2026-12-18: checks must never
slow us down.

## What Changes

- A gate verdict the harness caused (exit 75, a named environment, or a red
  naming no failing step and no finding) is never a red of the change. At the
  finish gate the run heals the slot (`gatehouse.worktree.warm --from` the
  repository's checkout when a build link dangles) and grades once more; one
  that stays the harness's requeues the change with the watch's host backoff
  and raises one `harness:` item for the orchestrator, never `finish_parked`.
  A task gate's harness retry heals the slot the same way first
  (`coding-loop/FR-10177`).
- The watch starts a requeued change again after its backoff, and on each tick
  requeues the changes a finish gate parked on such a verdict before this
  rule, closing their question (`coding-loop/FR-10178`).
- Loop units and the runs the watch starts write with umask 0002, and a seed
  is shared with the loop group (group read and write, set-group-ID
  directories) before a slot is seeded from it, through the seeding code and
  the loop_host role (`coding-loop/FR-10179`).

## Impact

`packages/lagrange_loop` (runner, watch, warm, a new
`Lagrange.Loop.HarnessVerdict`) and the loop_host role's loop unit drop-in.
A task gate's second harness red still parks as a machine park, which
`Lagrange.Loop.MachineParks` retries.
