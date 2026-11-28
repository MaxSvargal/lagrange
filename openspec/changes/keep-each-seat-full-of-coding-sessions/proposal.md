## Why

On 2026-11-19 the owner asked for development by agents that never stops:
5 to 7 local sessions on the Mac and every server slot coding, never
parked on a gate, a question or a broken state, with automation and
monitoring for it. Standing permission 14 (2026-11-18) already allows
local loops beside the server's when the Mac has free cores.

The pieces exist but nothing holds a seat at a count. A host profile sets
`lanes` as a ceiling (`coding-loop/FR-140`,
`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:38`); the watch
starts the change the most work waits on (`coding-loop/FR-492`); a new turn
waits while the load is over a bound (`coding-loop/FR-523`,
`packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:33`); the
steward acts by a policy (`coding-loop/FR-365`). The approved
`notice-a-loop-host-idle-behind-asks` covers one cause, a host idle behind
asks.

What is missing: a target the watch keeps, a lower bound it may shrink to
under load and widen back from, a measure of how much of the seat codes and
why the rest does not, a pass that refills the seat from what the steward
may do, and one alert when nothing it may do refills it.

## What Changes

- **A seat keeps its lanes coding** (`coding-loop/FR-561`). `lanes` becomes
  the target the watch keeps while work is startable. A new profile key
  `lanes_min` is the floor under load: the watch lowers its target by one
  per tick while the load is over the bound and raises it back after 10
  calm minutes. The local Mac's profile sets `lanes: 7, lanes_min: 5`; the
  server's sets `lanes` to its slots. A change claimed by another seat is
  never started.
- **The seat's coding share is measured** (`coding-loop/FR-562`). `metrics`
  shows per seat the share of target slot-minutes spent coding and the
  idle slot-minutes by one cause each: `no_work`, `load`, `hold`,
  `gate_wait`, `land_wait`, `ask`, `dependency`, `claim`, `limit`.
- **The steward refills a seat** (`coding-loop/FR-563`). After 10 minutes
  below target with cause `no_work`, `ask` or `dependency`, the steward runs
  the refill entries its policy lists, in order, each one decision-log row.
- **One item when nothing refills it** (`coding-loop/FR-564`). After 30
  minutes below target with no applicable entry, one inbox item per seat
  names the top cause and the one decision that fills the most slots. It
  closes itself at target.

## Non-Goals

- New refill actions. The refill pass runs the steward's policy entries;
  `check-a-draft-against-the-spec-graph-before-approval` adds approval of a
  clean draft and a split, and `keep-coding-while-the-train-proves` makes a
  dependent of a queued change startable. Each is its own change.
- Moving work between seats, or a shared ledger across seats; a change runs
  on the seat that claimed it.
- The load bound itself (`coding-loop/FR-412`, `FR-523`).
- Push notifications beyond the one item: the item goes through the inbox's
  existing notify.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-561` to `coding-loop/FR-564` (added).

## Metric

- Coding share per seat per day (`coding-loop/FR-562`). Baseline: the 7
  days before task 1.1 lands, counted by task 4.1 from the loop's events,
  `MEASURED <date>`. Target: 80% on the server and on the Mac while a
  local loop runs, falsified by a week under it with `no_work` the top
  cause and an applicable refill entry unused.
- Idle slot-minutes under `ask` per day. Target: half the baseline.

## Impact

- `lagrange_loop`: `Lagrange.Loop.HostProfile` (`lanes_min`),
  `Lagrange.Loop.Watch` (the target and its narrowing),
  `Lagrange.Loop.Status` and the `metrics` task (the share and causes),
  `Lagrange.Loop.Steward` (the refill pass), `Lagrange.Loop.Inbox` (the
  seat item).
- Host profiles on the loop host and the Mac: `lanes`, `lanes_min`.
- Depends on `run-the-loop-the-same-on-every-host` (`coding-loop/FR-140`),
  `steward-the-loop-host-by-a-written-policy` (`coding-loop/FR-365` to
  `FR-368`). Related, not a dependency:
  `notice-a-loop-host-idle-behind-asks` (design.md, Open Questions).
