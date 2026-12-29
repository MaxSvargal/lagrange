## Why

A change whose loop ended `stalled` is never started again by the watch.
`Watch.decide/2` puts every change in `ctx.ran` into waiting with "its loop
X ended stalled at T; the watch does not start it again"
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:439-444`), and
`ran/2` takes a change out of `ran` only while all its loops were orphaned,
up to `unit_retries` for a unit (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:725-789`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1312-1313`).
`restart-a-loop-that-crashed-on-the-platform` (approved) restarts platform
crashes and leaves stalled loops out on purpose
(`openspec/changes/archive/2026-12-29-restart-a-loop-that-crashed-on-the-platform/proposal.md:62`).

On 2026-11-16 the dev1 watch held 26 changes this way. Many stalled on
2026-11-14 on causes fixed since (a shard consolidation race, host
overload), about 80 more waited on them through `depends_on` chains
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:776-778` names the stalled blocker), and only 2 of 8 turn slots
ran. Each of those stalls needs a person to run the change by hand, so the
loop is not autonomous for the most common way a run ends without
converging.

## What Changes

- **A stalled change is started again when its base moves**
  (`coding-loop/FR-476`). The stall records the base commit its branch
  held and the tree of the change's directory there. Once the watch's base
  contains that commit and differs from it, or the change's directory
  differs, and `stall_cooldown_minutes` (default 30) have passed, the watch
  starts the change again from the stalled loop's branch, under the usual
  limits, locks, claims and holds, up to `stall_retries` (default 2) times
  for one task and finding.
- **The retry knows why the last run stalled** (`coding-loop/FR-477`): the
  first coder turn on the stalled task carries the stalled loop's id, the
  task, the finding and the base move.
- **A repeated stall asks a person once** (`coding-loop/FR-478`): a stall
  with the same task and finding after `stall_retries` retries is final;
  one inbox item addressed to the person names the change, the task, the
  count, the finding and `mix lagrange.loop run CHANGE --from RUN`, through
  the existing `Inbox.alert/3` path (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:50`). A stall on another
  task or with another finding is progress and starts a new count.
- **The wait line says which case holds** (`coding-loop/FR-479`), in the
  change's own line and in its dependants' lines: "stalled; retries when
  main moves past SHORT (retry 1 of 2)", "stalled; retries at TIME (retry 1
  of 2)", "stalled 2 of 2; asks a person".
- Both settings sit in `loop: [health:]` next to `unit_retries`
  (`packages/lagrange_loop/lib/lagrange/loop/config.ex:104-111`).

## Non-Goals

- Retrying a loop that ended `failed`, `refused` or `orphaned`; those keep
  `coding-loop/FR-273`, `coding-loop/FR-312`,
  `restart-a-loop-that-crashed-on-the-platform` and
  `resume-a-loop-a-watch-restart-orphaned`.
- Deciding from the finding's text whether the base move fixed the cause.
  A move is the trigger; the bounded retry count is the guard.
- Parking a task inside a live loop, or the stall verdict itself (the
  runner's `stall/4`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2329-2344`); only what the watch does
  after the loop ended changes.
- A new inbox kind of addressee, a new ask path or a new command.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-476` to `coding-loop/FR-479`.

## Impact

`packages/lagrange_loop` (app `lagrange_loop`): `Lagrange.Loop.Watch`
(`ran/2`, `ended/3`, `decide/2`, `blocker/4`), a new
`Lagrange.Loop.Stalls` beside `Lagrange.Loop.Refusals`, `Lagrange.Loop.Git`
(the change-tree and ancestry reads `Refusals` keeps private today),
`Lagrange.Loop.Runner` (`stall/4` records the base; the start passes the
finding), `Lagrange.Loop.Prompt` (`first/1`) and `Lagrange.Loop.Config`
(`@health`). No resource changes: the base and tree go into the stall
verdict's `data`, the retry's number into the start event's `data`.

## Consumers

- RESHER (its `mix.exs` pin of Lagrange): the 26 changes held on dev1 on
  2026-11-16 and the ones waiting on them start again on the next base move
  instead of waiting for a person.
  Cost: up to two extra loops per stalled task and finding, each within
  the machine's limits and the change's spend hold (`coding-loop/FR-282`).
  Escape hatch: `stall_retries: 0` keeps a stall final and asks at once;
  `mix lagrange.loop run CHANGE --from RUN` runs it by hand as today.
- Reelsberry, Axonn: the same through their pin.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.
