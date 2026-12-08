## Why

On 2026-11-06 the host's data volume fell to 121 MiB free of 926 GiB
while lanes ran in parallel (MEASURED 2026-11-06, `df`). Three effects
followed, and the third is the one that cost people time:

- **A false red verdict.** A hand-back recorded a failure whose cause was
  `no space left on device`, and the lane was sent back for code that was
  fine. `mix prepush` failed the same way.
- **A broken neighbour.** Docker Desktop's VM disk went read-only and
  needed a manual restart; every container test on the machine failed
  until then.
- **A failure nobody can tell from a test failure.** Nothing in a gate
  run says "the machine, not the code". `Gatehouse.Result` has `failed`,
  `warned`, `skipped`, `blocked` and no word for it, so the catch ledger
  counts the run as a catch and the loop (`Lagrange.Loop.Gate.parse/2`)
  hands "the gate failed (exit 1)" to a coder.

The causes are plain arithmetic. About 120 lane worktrees stood under
`lagrange-wt`, each with its own `_build` and `deps`. A cloned `_build`
costs nothing until compiled, then diverges: a clone recompiled in
123 s and took 374 MiB. A trial-merge hand-back recompiles the whole
umbrella in a fresh tree, and a `mix prepush` leaves up to 4.8 GiB in a
lane (the design's measurements). Removing the clean worktrees of lanes
already merged into `main` freed about 45 GiB; nothing does that by
itself, and the orchestrator's landing step removes only the lane it
just landed (`lagrange-reviewer/references/landing.md`, step 6).

## What Changes

- **A free-space floor before a heavy run.** `Gatehouse.Budget` reads the
  free bytes of the volumes under `_build` and the temp directory. A
  `precommit`, `prepush` or hand-back below its floor starts no step,
  says `environment:` with the numbers and the way out, and exits 75. The
  floor defaults come from the measured footprints and can be set with
  `GATEHOUSE_DISK_FLOOR` or `budget: [disk_floor_mb:]`. `plan/2` gains a
  disk bound, so a prepush with room for two lanes runs two. `mix
  gatehouse.disk` lets an orchestrator ask the same question before it
  starts a lane.
- **An `environment` outcome.** A step whose output holds a full-disk,
  read-only or Docker-down signature, and whose cause a probe confirms,
  ends `environment`. The prepush table prints it as `ENVIRONMENT`, the
  run exits 75, and no verdict, ledger pass, catch row or memory row is
  written for it. A hand-back that meets it removes its throwaway
  worktree and records nothing, so the next run is not blocked by a red
  that was never the code's. The loop does not send it to a coder.
- **`mix gatehouse.lanes.prune`.** It removes a lane worktree whose work
  the base holds and that is clean, with `git worktree remove`, never
  `--force`, then `git branch -d`. `--dry-run` lists first. The
  orchestrator skill runs it after each merge and `mix gatehouse.disk`
  before it starts a lane.
- **No aborted-fetch garbage in a seat or loop checkout** (incident
  2026-12-08, design "Measurements, host 178"). The daily seat prune
  removes `tmp_pack_*`, `tmp_idx_*` and `tmp_obj_*` files older than 6
  hours and runs `git gc --auto` in every registered checkout, the role
  now registering every lane-gate seat clone (`testing/FR-2067`). Every
  fetch of `lagrange-lane-gate` into a seat clone goes through
  `lagrange-seat-fetch`: one fetch per clone under a lock, the same sweep
  first, a 600 s bound in place of the seat report's 5 s one, and its own
  leftovers removed when it fails (`deployment/FR-2301`). The health pass
  alerts on a seat directory over 20 GB or with over 1 GB of garbage
  (`coding-loop/FR-2242`).

## Non-Goals

- Making a lane's `_build` smaller or shared between worktrees. The
  measurements show where the bytes are (package builds and `tmp/`);
  `docs/agents/testing-runs.md` already says why each worktree keeps its
  own `_build`. Whether a lane should build only the packages it touches
  is its own change.
- Cleaning Docker's volumes and images, or the host outside lane
  worktrees. The floor names Docker as a kind of environment failure; it
  does not prune it.
- Deleting a worktree with work in it. A worktree the base does not hold
  or that is unclean is reported and kept, however full the disk is.
- Running gates in the background or the hand-back itself.
  `hand-back-a-lane-after-a-trial-merge` owns the command; this change
  adds its precondition and its environment end.
- A new gate step. The floor is a precondition of a run, so
  `run-fewer-quieter-gates-within-a-budget`'s step budget does not count
  it.

## Metric

- Hand-back or gate verdicts recorded for a full disk: 1 in the incident;
  target 0, since a run below the floor records none.
- Docker VM disk restarts caused by lane work: 1 in the incident; target
  0.
- Merged-and-clean lane worktrees standing after a merge: about 120
  worktrees at the incident, 42 at the measurement; target 0 after each
  merge.
- Gate runs that start below the floor: not counted today; target 0.
- Aborted-fetch garbage in a seat clone: 270.56 GiB in 3650 files on
  2026-12-08; target none older than 6 hours, and an alert past 1 GB.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1057` to `testing/FR-1061` and `testing/FR-2067`.
- `deployment`: adds `deployment/FR-2301`.
- `coding-loop`: adds `coding-loop/FR-2242`.

## Impact

- `packages/gatehouse`: `Gatehouse.Budget` (disk input, floor, bound), a
  new `Gatehouse.Disk`, `Gatehouse.Environment` and `Gatehouse.Worktrees`,
  `Gatehouse.Gates` and `Gatehouse.Result` (the `environment` status, the
  precondition, exit 75), `Gatehouse.Catches` and `Gatehouse.Memory` (skip
  it), `mix gatehouse.disk`, `mix gatehouse.lanes.prune`, and the disk
  step of `mix gatehouse.handback` once `hand-back-a-lane-after-a-trial-merge`
  has written it.
- `packages/lagrange_loop`: `Lagrange.Loop.Gate` and the runner's reading
  of a check.
- `packages/gatehouse_openspec/priv/claude_plugin/`: `scripts/precommit.sh`
  and the orchestrator and reviewer skills' references.
- `docs/agents/gates.md` (a paragraph on the environment outcome) and
  `docs/agents/measurements.md` (a pointer to this design's record).

## Consumers

- Axonn, Reelsberry, RESHER: a gate run can now exit 75. Anything that
  treats a non-zero exit as red keeps doing so; a caller that wants to
  wait on a full disk reads the 75 or the `environment` status. The floor
  applies to their runs. Cost: a run below the floor refuses where it
  would have failed late. Escape hatch: `GATEHOUSE_DISK_FLOOR=0` turns
  the check off for a run.
