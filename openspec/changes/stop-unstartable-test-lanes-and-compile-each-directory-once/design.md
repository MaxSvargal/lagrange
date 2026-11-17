## Context

See proposal.md, Why. `Gatehouse.Tests.Lanes.run_lanes/3` starts one
`Task` per lane. Each task waits for its predecessor in its directory
and rank (`take_after/3`), asks the slot pool `:gatehouse_lane_slots` for
a slot, waits for `{:slot, cases}`, and only then reads the stop flag
(`:atomics`, set by the first failed lane unless `GATEHOUSE_KEEP_GOING=1`).
The pool admits one waiting lane per settle check (30 s window, 2 s
rechecks), so a lane that will not run still costs about 24 s of
admission (`testing/FR-1242`). `compile_lane_dirs/3` runs one
`mix compile` per directory in `Enum.flat_map`, and `run/3` recurses with
`compile: false` for the held-back rerun but leaves `compile_lanes` true.

## Evidence

MEASURED 2026-11-17 on the Mac, land/1117c: step wall 3292 s; drain of
67 held-back items 1638 s; second setup 53 s; held-back items run for
real 1084 s; first setup 224 s. Sources: `gate_step` events in
`.git/gatehouse/events.jsonl` and the lane logs of
`/tmp/gl-24101-33349` and `/tmp/gl-24101-12876`.

## Goals / Non-Goals

**Goals:** a stopped run reports its held-back lanes at once; no
directory is compiled twice on one tree in one run; independent
directories compile together.

**Non-Goals:** changing which lanes run, the slot pool's admission rule
for lanes that will run, or lane boot time.

## Decisions

- **D1. The waiter leaves through the pool, by the message it already
  has.** The pool already answers `{:withdraw, lane, ref}` by dropping the
  lane from its queue and sending `{ref, :withdrawn}`. A lane task
  registers its pid in a run-scoped waiter set before it waits. The task
  that fails first sets the stop flag and then sends `{:withdraw, pid,
  :lane_stop}` for every registered waiter. A waiting task accepts
  `{:lane_stop, :withdrawn}` next to `{:slot, cases}` and returns
  `:not_started`. *Alternative:* a new `{:stop, run}` pool message with
  run ids on every take. Rejected: it widens the take protocol that every
  caller uses, for the same effect.
- **D2. Two races, both closed.** A lane admitted just before the stop
  reads the flag after its slot, as today, and gives the slot back. A
  lane whose take reaches the pool after the failing task's withdraw (a
  take is sent from the main process while the plan is still being
  started) is withdrawn by a final sweep that the main process runs once
  all tasks exist. A lane in `take_after/3` reads the flag when its
  predecessor ends and does not ask for a slot.
- **D3. The pool is shared, so a withdraw names pids.** Another run's
  lanes in the same pool keep their places; only the pids of the stopped
  run are withdrawn.
- **D4. The rerun skips compiles with `compile_lanes: :built`.**
  `run/3` passes `compile_lanes: :built` next to `compile: false` in the
  held-back rerun. The lane directories were compiled by the first pass
  on this tree, so the rerun compiles nothing up front, and its lanes keep
  `--no-deps-check` so they cannot race on the build directory
  (`testing/FR-1229`, SCR-001). *Check:* the rerun is on the same tree,
  seconds later, in the same run, so the build is fresh. If a lane of the
  first pass changed a lane directory's sources, the lane's own
  `mix test` compiles as it would without the lane runner.
- **D5. Parallel compile groups by build path.** Directories compile
  together only when their build paths differ. Directories that share a
  build path (`MIX_BUILD_PATH` or the same `_build`) compile one after
  another in one group, so two compiles never write one build
  (`testing/FR-1229`). The cap is `GATEHOUSE_COMPILE_JOBS`, 4 by default.
  Results are taken in directory order and the failures are reported in
  that order, so the message does not depend on which compile ends
  first. *Alternative:* the slot pool for compile slots. Rejected: a
  compile runs before any lane exists, and the pool's admission waits
  (30 s settle) are the cost P1 removes.
- **D6. A failing directory does not stop the compiles in flight.** They
  end and their results are kept, so the failure message names every
  directory that failed, not only the first. No lane starts, as
  `testing/FR-1229` requires.

## Risks / Trade-offs

- Four compiles at once raise peak memory during setup. The cap is a
  setting, and the compile phase ends before any lane starts.
- A withdraw message to a pid that no longer waits is harmless: the pool
  drops nothing and the stale reply is ignored by a task that already
  holds its slot.
