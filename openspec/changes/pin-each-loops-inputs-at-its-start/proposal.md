## Why

A loop reads its base by name at every check. When `main` moves during
a run, the gate's `--base` (`main`), the plan check's merge-base, the
handoff, the finish prompt, the stable revert, the staging grade and the
finish rehearsal each see a different tree. On the server a stale local
base made one plan check report 1350 files that were never the change's
and storm the planner. The same drift hits the dependencies (a moved
`mix.lock` fails a check on fetch, not on the change) and the settings
(an answer runs gates the loop never started with). The rehearsal reuse
of the finish gate commits whatever is dirty in the worktree as
"CHANGE: rehearsal" before grading, so a stray file lands in the
change. Every loop unit also compiles in the root checkout, so units
queue on one `_build` lock and a unit inherits the watch's `MIX_ENV`
into the coder's and the gate's shells.

## What Changes

- **A loop pins its inputs at start** (`coding-loop/FR-298`): the base
  commit, the `mix.lock` hash and the `.gatehouse.exs` hash at that
  commit, stored on `Loop`. The watch passes the commit it read; `run`
  reads it once.
- **Every check reads the pin**, never the base's name: the gate's
  `--base` gets the pinned commit or the fork point with it, and so do
  the plan check, handoff, finish, stable revert, staging grade and
  rehearsal. Answer and resume load settings from the pinned tree.
- **The pin moves only on record**: a runner merge of a newer base
  records `base_merged`; a worktree lock that differs from the pin is
  fetched first and recorded as `lock_moved`.
- **The rehearsal commits only its own files**; any other dirty file is
  kept under the run's ref and named in `rehearsed`.
- **Units run pinned code they never build** (`coding-loop/FR-299`): one
  built checkout per content key (the git tree hashes of the loop's code
  and its path dependencies, the lock, the toolchain and `MIX_ENV`),
  built in its own unit, never in the watch's tick, into a temporary
  directory that is renamed into place and made read-only. Units do
  not compile and share no `_build` lock. The coder's and the gate's
  environment drop the unit's `MIX_ENV`. `gc` collects unused
  checkouts and abandoned builds.
- **The torn-`_build` incident** (49 false reds) gets its rule here:
  content key, atomic publish, read-only. The loop follows it; the lane
  tools where it happened are named with their owner.

## Non-Goals

- A per-run `_build` for the run's own worktree: worktrees already build
  apart (`prepare-a-worktree-once-per-lock`), and gate queueing belongs
  to `queue-heavy-gate-runs` (`testing/FR-1181`).
- A machine-wide build share: `budget-each-loops-machine-share` (frozen).
- Editing the lane tools: the gate worker's shadow `_build` and
  `mix gatehouse.lane.new`'s `_build` clone take the same rule in
  `resolve-a-cloned-builds-links` or a gates change after it (design D7).
- Following a moved upstream base: `follow-the-loop-base-upstream`. This
  change records the pin it moves.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-298` and `coding-loop/FR-299`.

## Impact

- `lagrange_loop`:
  - store: `Loop` gains `lock`, `config` and `code`, and the `rebase` and
    `relock` actions; its `start` accepts them. A migration adds the
    columns, nullable: a running loop without a pin pins at its next
    check.
  - code: `watch.ex` (pin at launch, the code checkout, `unit/4`'s
    environment and directory), `service_unit.ex`, `gate.ex`,
    `worktree.ex`, `git.ex` (`start_point`), `plan_check.ex`,
    `plan_run.ex`, `handoff.ex`, `finish.ex`, `staging.ex`, `gc.ex`, and
    the runner's `Base` and `Turn` modules from
    `split-the-runner-by-responsibility`, where the rehearsal reuse
    `regraded/3` of `bound-every-loop-spend` lives.
  - tests: `simulation_test.exs` gains the stale-base, build-lock and
    torn-build scenarios, with `truncate_build` in `test/support/world.ex`;
    new `pinned_inputs_test.exs` and `pinned_code_test.exs`.
- Depends on `simulate-the-loop-with-a-fake-agent` (its world) and
  `split-the-runner-by-responsibility` (its modules). Lands after
  `bound-every-loop-spend`, whose `Git.fork_point` (`coding-loop/FR-290`)
  it reuses and whose gate `--base` it corrects.
- `Loop`'s store file is edited by `keep-one-live-loop-per-change` and
  `queue-answers-for-the-supervised-loop` too: disjoint attributes and
  actions, one migration each.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, run by the Lagrange server loop: its checks stop following a moved `main`.
  Cost: one compiled checkout per content key on disk, built in its own unit.
  Escape hatch: the runner's base merge moves the pin on record.
- The RESHER loop.
  Cost: as above.
  Escape hatch: `gc` frees old checkouts.
