## Why

The owner, 2026-12-06 (translated): "all of the orchestrator's routine goes into the platform or into the steward". The open change backlog is kept by hand: someone notices a change whose tasks are all ticked and archives it, someone notices two drafts of one topic. `limit-open-changes-and-reserve-a-hardening-share` (approved) counts open, untouched and fully ticked changes (`verification/FR-1151`) and holds new feature starts above a ceiling (`coding-loop/FR-210`); it neither archives the ticked ones, nor names duplicates, nor slows the drafting that grows the pile. The archive check exists (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.archive_ready.ex:1`) and nothing calls it for a change no loop runs; see `## Evidence`.

## Evidence

- Measured by the orchestrator on 2026-12-06: Lagrange holds 852 open changes (750 approved, 60 draft, 42 in progress), 813 with open tasks and 28 with every task ticked and not archived; 21 archive commits landed in the last 24 hours.
- Near-duplicates are open side by side, for example `bound-every-gate-wait` and `bound-every-gate-wait-and-say-why`.
- `mix gatehouse.openspec.archive_ready CHANGE` (`verification/FR-1073`, `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.archive_ready.ex:1`) and the loop's archive (`Lagrange.Loop.Finish.archive/3`, `packages/lagrange_loop/lib/lagrange/loop/finish.ex:63`) exist; nothing runs them for a change no loop is running.

## What Changes

One mechanism: a daily backlog pass of the steward, with three outputs.

- **A report of duplicate and stale open changes (`verification/FR-9123`).** `mix gatehouse.openspec.backlog --hygiene` prints each pair of open changes whose names share a prefix of three words or more, or whose `mix gatehouse.openspec.related` score of one against the other's proposal is above the pair threshold, and each open change with no commit to its directory and no loop run in 30 days. The steward runs it once a day and folds its rows into one digest item.
- **A fully ticked change is archived by rule (`verification/FR-9124`).** The same pass archives, through the loop's archive commit, each open change on main whose every task is ticked, that no loop runs, and for which `archive_ready` names no reason; a change with a reason is listed in the report with it.
- **Agents' new drafts are capped while the backlog is over its ceiling (`verification/FR-9125`).** While open changes exceed the ceiling of `verification/FR-1151`, a commit that adds a change directory with `origin: agent` beyond 10 such directories on main that UTC day is refused, naming the related open changes to extend instead. A person's draft (`origin: person`) is never refused.

## Non-Goals

- Merging or closing duplicates by rule; the report names them, a person or a lane folds them.
- Archiving a change with open tasks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-9123` to `verification/FR-9125`.

## Metric

- Open changes with every task ticked: 28 on 2026-12-06. Target 0 a day after the pass runs.
- Open changes: 852 on 2026-12-06. Target: falling week over week.

## Impact

- `gatehouse_openspec`: the `--hygiene` report of `mix gatehouse.openspec.backlog`, the draft cap check.
- `lagrange_loop`: the steward's daily backlog pass and its use of `Lagrange.Loop.Finish.archive/3`.
