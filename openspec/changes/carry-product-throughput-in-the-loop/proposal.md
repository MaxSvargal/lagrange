## Why

The owner, 2026-12-07: "I approve everything, carry it out" (translated). Product work goes back into the loops, and lanes stay only for fixes; the goal is 200 RESHER tasks a day. That day the RESHER loop on 178 closed almost nothing: RESHER main got one task tick. design.md, `## Evidence`, gives the hour-by-hour figures from the loop unit's journal. Three platform defects did the damage:

- From 11:00, when the watch restarted on the code of `hold-only-the-tasks-a-dependency-touches`, a watch tick took 539 to 685 s instead of 64 to 95 s, and `Lagrange.Loop.Inbox.withdraw/3` took 80 to 90% of it. `Lagrange.Loop.Tasks.pick/3` now calls `Gatehouse.OpenSpec.Ready.held/2` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex`), which builds the whole tree's roadmap, and the withdraw of `coding-loop/FR-248` picks once per waiting run. So every tick built the roadmap once per waiting run, although the watch had already built it.
- Up to 1.5 MB of text per waiting change went into each tick's journal. The line of `coding-loop/FR-271` spells a dependency's whole chain again under every sibling that waits on it, so the text grows exponentially in the depth of the graph. RESHER's graph is 18 changes deep, with shared roots.
- 11 changes ended the day on "waits on its ask: the run waits with no recorded ask". So did change 08, and 115 of the 183 waiting changes wait behind it. The run is not asking anything: a blocked note held it on a wait that lifts by itself (`coding-loop/FR-779`). The watch reads every waiting run as an ask, so the person and the dependency chain see a question that does not exist, and the hold's target is never named.

## What Changes

- **`coding-loop/FR-2233`: a withdraw builds the roadmap at most once.** `Inbox.withdraw/3` takes the tick's roadmap and passes it through `Tasks.pick/3` to `Ready.held/3`. Without one, it builds the roadmap once for all of its runs.
- **`coding-loop/FR-2234`: a wait line spells each change's own wait once.** The second time a line reaches a change whose chain it already spelled, it names the change and goes no further.
- **`coding-loop/FR-2235`: a held run names its hold.** When a blocked note holds a change's waiting run, its line reads `its run R holds on HOLD, which lifts by itself`, and dependents read `whose run R holds on HOLD`. A change with both an asking run and a held run names the ask.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2233`, `coding-loop/FR-2234` and `coding-loop/FR-2235` (added). They narrow how `coding-loop/FR-248`, `coding-loop/FR-271` and `coding-loop/FR-1945` read and say a wait.

## Non-Goals

- More concurrent runs. Measured, at most 4 changes ran at once and 0 or 1 for most of the day, with 181 to 183 waiting. Nothing was startable, so more seats buy nothing until the roots below move.
- Path-lock granularity. At its peak (12:00) 9 changes waited on a path lock and 4 on the migration lock. The widest claims, `path:lib` and `path:test/support` of RESHER change 191, come from that change's own task paths, not from the platform.
- The staging hold. It stood all day, and it keeps the staging grade out of the tick (draft `grade-staging-outside-the-watch-tick`). The tick's phase timings show no cost from it.
- Restarting a failed loop by itself (91 and 151: 105 and 61 changes behind them). `coding-loop/FR-271` and `coding-loop/FR-665` decide when a failed loop retries. This is a policy question for the owner, listed in design.md, `## Open`.
- The watch unit down 04:58 to 06:35 and 10:26 to 10:39 on `mix.lock` and dependency faults. That is a host build fault for the orchestrator, design.md, `## Host`.

## Consumers

- RESHER: its loop watch on 178 (`packages/lagrange_loop/lib/lagrange/loop/watch.ex`), the measured product. There is no call change. The tick gets shorter and the wait lines change: a held run reads `holds on HOLD`, and a repeated dependency is named without its chain.
  Cost: none past the pin bump.
  Escape hatch: `mix lagrange.loop status` lists every hold, as before (`Lagrange.Loop.Blocked.lines/1`).
- Axonn: its loop watch, the same lines. There is no call change.
  Cost: a script that greps a wait line for `waits on its ask` to find a held run now greps `holds on`.
  Escape hatch: the same `status` listing.

## Metric

- The watch's tick on RESHER (`tick=` in the unit's journal): 539 to 685 s from 11:00 to 16:00 on 2026-12-07. Expected back under 100 s.
- The longest wait line of a tick: 1,539,689 bytes on 2026-12-07. Expected under 10 kB.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Ready.held/3` takes a roadmap.
- `packages/lagrange_loop`: `Lagrange.Loop.Tasks.pick/3` (`:roadmap`), `Lagrange.Loop.Inbox.withdraw/3` (`:roadmap`), and `Lagrange.Loop.Watch`: the withdraw call, the wait line and the line of a held run.
