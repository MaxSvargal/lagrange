## Why

On 2026-11-12 the Lagrange watch on the dev server (unit
`lagrange-loop-lagrange`, `~/loops/lagrange`) started the plan run of
`close-four-landing-holes` 105 times between 09:20 and 13:36 UTC, over 20
base commits, and each start was refused by the preflight with
`close-four-landing-holes fails openspec validate --strict: Unknown item`.
In the same hours it started the code loops of
`tolerate-an-unreachable-apt-source` 20 times and `say-why-the-loop-stalls`
9 times, once per base commit, each refused with the same reason. The
tree of each change was the same at every one of those commits
(`git rev-parse <commit>:openspec/changes/close-four-landing-holes` gave
`33513e524` at both ends). The refusal itself came from the server
checkout: it was a detached HEAD at `350d4f77f` of 2026-11-11, older
than the changes, and the preflight validates the checkout's working
tree (`preflight.ex:76`, `cd: root`), not the commit the run starts
from. Once the checkout moved to `eebbcd6da` at 13:38 UTC all three
changes started and converged. That instance is resolved by hand; on
`main` the preflight still reads the checkout, and an identical refusal
is retried with no memory and no backoff:

- a refused code loop is held only at the same base commit
  (`watch.ex:527`, `l.commit == commit`), so every base move, often
  minutes apart, starts it again;
- a refused plan run is held by `coding-loop/FR-281` until the change
  text changes, which never happens for a refusal caused by the
  environment, so on `main` it would wait forever instead of retrying.

The inbox listed the same "overflow: choose continue, split or rewrite
for task plan" ask 12 to 14 times for each of
`budget-each-loops-machine-share`, `route-turns-by-measured-results`,
`add-a-person-to-the-host` and `send-each-person-a-daily-digest`. These
were separate plan runs, not a listing duplicate: 52 plan runs of the
four changes, each with one opus coder turn that halted at a start
context of about 224k tokens over the 220k budget. The watch then ran
code without `coding-loop/FR-279` and `coding-loop/FR-280`, which now
park such a run `blocked` and stop planning the change again. What stays
on `main`: `Inbox.entries/2` lists each waiting run on its own line
(`inbox.ex:115`), and `coding-loop/FR-286` tells the reader to "answer
one" (`spend.ex:66`), but an answer to one leaves its copies waiting and
listed.

`mix lagrange.loop metrics --days 7` for RESHER printed idle 0.0h, red
0.0h and failed units 0 on every day, though the store holds 13
`refused_start` and 3 `crashed` events for `~/loops/resher` that week.
`Status.health_metrics/3` reads only `base_red`, `base_green`,
`orphaned`, `intervention` and `finish_parked` events
(`status.ex:75`), so refusals and crashes never count, and a day with
them still reads `unattended`.

On the same server the Lagrange loop checkout's local `main` was 68
commits ahead of `origin/main` (kept as branch `backup/loop-main-1112`).
Plan runs replanned approved changes with ticked tasks, because the
watch plans any approved change `Roadmap.planned?/3` does not count as
planned (`watch.ex:309`, `roadmap.ex:313`, which needs `design.md`).
When the reviewer blocked a plan, `PlanRun.draft/4` wrote `status:
draft` (`plan_run.ex:363`) and landed it (`plan_run.ex:174`); with push
off, `Land.publish/5` swaps the local base (`land.ex:120`). The watch
saw the divergence only as a printed "kept local" (`git.ex:103`).

The RESHER watch crash-looped 44 times from 17:45 UTC. The tick
fast-forwarded its checkout (`git.ex:113`) to a base whose `mix.lock`
pins a newer Lagrange and whose `.gatehouse.exs` adds `staging:
[deploy: ...]`, then read those settings (`watch.ex:61`) with the old
pin's code, whose `Config.staging!/1` raised "unknown keys [:deploy]"
(`config.ex:111` of that pin). Each restart ran the same old deps.

## What Changes

- A refused start, of a code loop or a plan run, is remembered by its
  change, kind, change tree and reason shape. The watch does not start
  the same change and kind again before a backoff of 15 minutes that
  doubles with each identical refusal, up to 4 hours. A changed change
  tree or another reason starts it at once. From the second identical
  refusal one inbox item tells the orchestrator (`coding-loop/FR-312`).
- The waiting runs of one change and task whose asks share a shape are
  one inbox entry with their count, and an answer to any of them
  withdraws the others (`coding-loop/FR-313`).
- `metrics` counts refused starts and crashed loops per day, in the
  text and JSON output, and a day with either is not `unattended`
  (`coding-loop/FR-314`).
- The preflight validates each change in an extract of the `openspec/`
  tree of the commit the run starts from, so a checkout that lags or
  leads the base neither refuses nor admits a change wrongly
  (`coding-loop/FR-315`).
- A plan run never lowers a status and never plans a change past
  `approved`, with a ticked task, or approved with `tasks.md`; a blocked
  plan stays on its branch with one question (`coding-loop/FR-316`).
- Plan output reaches the base only as the landing's merge
  (`coding-loop/FR-317`).
- A local base that diverged from its remote is one inbox item and one
  `status` line until it ends (`coding-loop/FR-318`).
- The watch reads a product's settings only with the code its lock pins:
  a new Lagrange pin stops starts, keeps one item, fetches deps and
  restarts the watch by the exit of `coding-loop/FR-310`
  (`restart-the-watch-on-new-code`); unreadable settings are a reason,
  not a crash (`coding-loop/FR-319`).

## Non-Goals

- Moving the loop checkout. Whoever moves it still does; the preflight
  only stops depending on it.
- Removing the waiting runs the old code left. They are answered or
  withdrawn once by the orchestrator; `coding-loop/FR-313` makes that one
  answer per group.
- Idle hours. Their source, the stall items of `coding-loop/FR-275`, is
  unchanged here.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-312` to `coding-loop/FR-319`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Watch` (`ran/3`, `unlanded/2`
  and `decide/2`'s waiting reasons) reads refusals through a new
  `Lagrange.Loop.Refusals` (key, backoff, inbox item);
  `Lagrange.Loop.Inbox.entries/2` groups asks;
  `Lagrange.Loop.Runner.answer/4` withdraws the group's other runs;
  `Lagrange.Loop.Status.health_metrics/3` and the `metrics` command add
  two columns; `Lagrange.Loop.Preflight` validates over an extract of
  the start commit. The ask shape of `Spend.same_ask/2` moves to one public
  function both use.
- No store migration: refusals are read from `Loop` rows with outcome
  `refused` and their `refused_start` events.
- `Lagrange.Loop.PlanRun` loses `draft/4`; `Lagrange.Loop.Git.fetch_base/2`
  returns the divergence; `Watch.tick/2` checks the pin before
  `Config.load/1`.
- Ids `coding-loop/FR-312` to `FR-319` come from `mix
  gatehouse.openspec.id_next coding-loop --peek` after
  `restart-the-watch-on-new-code`'s `FR-310` and `FR-311`, and are not
  reserved; the orchestrator confirms or renumbers them.

## Consumers

- RESHER: through `packages/lagrange_loop/lib/lagrange/loop/watch.ex`,
  a refused change costs one start per backoff step instead of one per
  base move, the orchestrator hears of it on the second refusal,
  and `metrics` shows the week's refusals and crashes.
  Cost: one extra read of refused loops per tick, over rows the tick
  already reads.
  Escape hatch: a commit to the change, or a new reason, starts it at
  once; `mix lagrange.loop run CHANGE` runs it by hand.
- Reelsberry, Axonn: the same.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.
