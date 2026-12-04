## Why

On 2026-11-26 the landing queue of Lagrange held 24 to 30 entries all
day (`waiting=30` on the 03:42Z train, `waiting=23` on the 08:59Z one,
`~/orch/trainq/events.log` of the orchestrator's `dev2`). A train carries
at most 3 lanes there (`max_lanes=3`, DAEMON line of 06:30:13Z) and takes
about 70 minutes, so draining 30 entries takes about 12 hours of
trains in a row. Entries that touch the same loop files also conflict one
by one: train40, train41, train45 and train46 each logged CONFLICT or
SPEC-CONFLICT lines, and train45 held `mergewave2b` and `testoff3`. The
orchestrator bridges the gap by hand with merge lanes (`mergewave2`,
`mergewave2b`, `mergewave3`, `mergewave4`): one wave branch merged from
many lanes, one train. That is the right shape, and it is a manual job
that no loop code does.

What the approved changes leave open, read on `origin/main` at `c3635b754`:

- `keep-one-train-in-flight` forms a train from "every queued entry that
  is not held" and holds an entry whose merge conflicts
  (`openspec/changes/keep-one-train-in-flight/design.md:90`, `coding-loop/FR-849`, `coding-loop/FR-850`).
  A held entry returns only with a new head, so a conflict between two
  queued lanes costs one of them a hand repair; nothing resolves it.
- It says "the owner's rule puts every queued lane on the next train",
  and K of `coding-loop/FR-457` is only the bisection half; a queue of 30
  is one 30-lane prepush with no plan for the conflicts inside it.
- `supersede-queued-ancestors-and-lift-holds-when-their-cause-lands`
  (`coding-loop/FR-953`, `FR-954`) drops redundant entries and lifts
  holds; it does not combine independent ones.
- `Lagrange.Loop.Land.queued/5` lands one branch at a time
  (`packages/lagrange_loop/lib/lagrange/loop/land.ex:78`), and
  `Gatehouse.OpenSpec.Land.enqueue/3` looks at no other entry
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:43`).
- The conflict forecast of `land-a-batch-in-one-command`
  (`coding-loop/FR-357`) packs conflicting lanes into different batches.
  With a long queue that makes more trains, not fewer; the wave keeps them
  together and resolves the pair once.

## What Changes

- **A wave forms from a long queue (`coding-loop/FR-957`).** When the
  queue holds more than `wave_over` entries (default 2: the owner's rule of 2026-11-24, one train for every
  green lane of a wave),
  the lander forms a wave instead of a train: it trial-merges every
  queued, unheld entry onto `main` oldest first with
  `git merge-tree --write-tree`, takes the ones that merge clean into the
  wave branch, and sets aside each entry that conflicts with the wave so
  far, naming the paths and the entry it conflicts with.
- **Waiting hotfixes form a hotfix wave (`coding-loop/FR-957`).** Two or
  more waiting hotfixes are trial-merged the same way, checked once, land
  as one move of `main` and are proved once, so a busy hour no longer
  rechecks each hotfix after every other one lands.
- **Conflicting pairs go to one merge session (`coding-loop/FR-958`).**
  Each set-aside entry becomes a merge task for the loop's own runner,
  with the task lists of both sides (the entry's own change tasks and the
  tasks of the entries it conflicts with), the conflicting paths and the
  two heads. One session per conflict cluster resolves it on the wave
  branch and commits; a session that fails or leaves a conflict marker
  holds only its cluster, and the wave goes on without it.
- **One train carries the wave (`coding-loop/FR-959`).** The wave lands as
  one train: the union of the entries' `--approve` and `--rehearse`
  changes, once each, then one prepush; on red the bisection of
  `coding-loop/FR-456` halves the wave by entry and holds the culprit
  cluster, as it does a train today.
- **The queue's cost is measured (`coding-loop/FR-960`).** The lander
  prints and logs queue wait minutes per landed lane, trains per landed
  lane, and hand supersedes per day, so the change's targets are read from
  the land log, not argued.

## Non-Goals

- The flight, settle window, holds and approvals of one train:
  `keep-one-train-in-flight`. A queue of `wave_over` or fewer entries
  forms a train as there.
- Superseding ancestors and lifting holds: `supersede-queued-ancestors-and-lift-holds-when-their-cause-lands`.
  The wave runs after it and sees a queue it already cleaned.
- Retiring the bridge. Until the loop's own land path replaces it, the
  tracked train queue `lagrange-trainq` (installed by
  `land-every-branch-through-a-platform-train-queue`) is the live path: task
  1.0 forms the waves of `coding-loop/FR-957` there first, with the same
  trial merge, and the bridge retires with that change.
- A faster prepush: `shorten-the-writer-chain-before-the-suites` and
  `seed-each-train-checkout-from-a-warm-build-of-mains-lock`
  (`origin/lane/gatespeed2-1126`) shorten one train; the wave needs fewer
  trains.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-957` to `coding-loop/FR-960` (added); they extend `coding-loop/FR-849` and `coding-loop/FR-850`.

## Evidence

- 2026-11-30, the 12 hours to 04:35Z on the orchestrator's `dev2`
  `~/orch/trainq/events.log`: 162 `HOTFIX-CHECK` lines and 127
  `HOTFIX-RECHECK` lines for 7 `HOTFIX-GREEN` and 1 train `LANDED`.
  About 15 hotfixes were in flight at once; each landing moved main and
  every hotfix whose files overlapped the move ran its whole
  `step:affected` again (`tk-seed3-1129` 13 checks, `tk-objstore-1129`
  12, `tk-checkkit-1129` 11, `lgtails-1129` 11, `lgfollow-1129` 11).
  The cost grows with the square of the queue: N hotfixes in flight
  cost about N checks per landing. One wave of the ready hotfixes,
  checked once as one merged tree and bisected only on red, would have
  cost one check per wave.
- The same window on the check host 178 (64 cores): six heavy runs at
  once (`GATEHOUSE_HEAVY_RUNS=6`) and 4 to 15 waiting, while the load
  average went from 107 to 36. A step that waits behind rechecks of
  trees that main has already moved past holds the queue long, and the
  fixed run count, not the load, decides when the next one starts.
- MEASURED 2026-12-04 on 217 (review `docs/harvest/async-checks-review-2026-12-04.md`, W7 to W9): 0 changes landed in 24 h, 2 archived, 1 land_red; `green` (`4e546820f`) is 1,607 commits behind main (`03d420fc3`); the `red_base` item names the base red at `104cd987` since 2026-11-29. 11 finish prepushes held loop slots for 42,049 s; the gate logs hold 1,573 "mix prepush is waiting for mix prepush" lines. A wave proved once and bisected on red is the train the owner's rule of 2026-12-04 needs ("checks ... must not interfere with each other", translated).
