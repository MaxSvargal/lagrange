## Context

See proposal.md, Why. A seat is one host profile running one watch
(`Lagrange.Loop.HostProfile`, `Lagrange.Loop.Watch`). `lanes` caps the loops
the watch runs; the watch ranks startable changes (`coding-loop/FR-492`)
and starts up to the cap. `Lagrange.Loop.LoadAdmission` makes a new turn
wait while the load net of steal is over `load_per_core` times the cores.
The loop records an event per turn, check, park and wait, which `metrics`
already reads for asks and wake cost (`coding-loop/FR-369`). The approved `notice-a-loop-host-idle-behind-asks` adds a host-idle
item and its minutes for the cause `ask`. The steward runs policy entries
on triggers from the verdict stream (`Lagrange.Loop.Steward`).

## Goals / Non-Goals

**Goals:** a seat at its target whenever work exists; a number that shows
the gap and its cause; the steward closes the gaps it may close; a person
hears only about the gaps it may not.

**Non-Goals:** a scheduler across seats; preempting a running loop.

## Decisions

- **D1. `lanes` is the target, `lanes_min` the floor.** No new target key:
  `lanes` already is the most a seat runs, and the owner's "5 to 7" is a
  floor and a ceiling. The watch keeps `target` in its state, starting at
  `lanes`. Over the bound it steps down one per tick to `lanes_min`; after
  10 minutes under, one up per tick. *Alternative:* a `coding_target` key
  beside `lanes`. Rejected: two numbers for one ceiling drift apart.
- **D2. Narrow at the start, not in the turn.** `LoadAdmission` already
  holds a new turn; the target stops new loops so they do not start only to
  wait on load. Running loops are never stopped.
- **D3. One cause per idle slot-minute.** The watch records each tick's
  idle lanes with the first cause that applies, in the order of
  `coding-loop/FR-562`. `metrics` sums the tick records; a loop's own
  `gate_run`, `turn_waiting`, `limit_hold` and park events give the causes
  of lanes that hold a loop that is not coding.
- **D4. Refill is a trigger, the policy is the actions.** The watch writes
  a `seat_below_target` row to the verdict stream after `refill_after`
  minutes; the steward's pass reads it as a trigger like any red verdict,
  and the policy's entries with `on: :seat_below_target` run in order. The
  first entry is the steward's existing `answer` verb on a listed ask; other
  changes add theirs. *Alternative:* the watch acts itself. Rejected: the
  watch has no identity, budget or audit, and the deny list lives in the
  steward.
- **D5. The item is the inbox's.** One item keyed `seat-idle:<seat>`;
  `Inbox.close/3` closes it at target. The decision that fills most is the
  draft or ask with the most ready changes behind it, from the same count
  `coding-loop/FR-492` ranks by. For the cause `ask` see Open Questions.

## Risks / Trade-offs

- [The Mac slows the owner's other sessions] -> `lanes_min` and the load
  bound narrow it; standing permission 14 asks to stop the local loop when
  it slows them, which `mix lagrange.loop pause` already does.
- [The target is met with sessions that only wait] -> the share counts
  coding minutes, not running loops, so a seat full of waiting loops shows
  a low share with its cause.
- [Refill approves work too eagerly] -> the refill entries are the
  steward's policy, inside its deny list and budget.

## Migration Plan

Set `lanes_min` on the Mac's profile; the server keeps `lanes`. The
target is `lanes` without the key, so a profile without it is unchanged
except for the figures. Rollback: drop the refill entries from the policy.

## Open Questions

- Two items for one idle host: the seat item here and the host-idle item of
  `notice-a-loop-host-idle-behind-asks` both fire when asks idle a seat.
  Recommended: whichever lands second keys its item to the other's, so the
  host has one open item; until both land each item stands alone. This
  changes no requirement of either change.

## Reuse record

- `Lagrange.Loop.HostProfile` `lanes` and the budget keys: `lanes_min`
  joins them.
- `Lagrange.Loop.LoadAdmission`: its bound decides the narrowing.
- `Lagrange.Loop.Watch` ranking of `coding-loop/FR-492`: the count of ready
  changes behind a decision.
- `Lagrange.Loop.Steward` triggers, policy, budget and audit: the refill
  pass is one trigger kind.
- `Lagrange.Loop.Inbox` keyed items and `close/3`: the seat item.
- The `metrics` task and `Lagrange.Loop.Status`: the share and causes.
- Considered and not used: `share-one-capacity-ledger-across-a-hosts-loops`,
  which divides a machine between products; a seat's target is inside one
  product's loop.

## Forward review

### Related changes

- Builds on `run-the-loop-the-same-on-every-host` and
  `steward-the-loop-host-by-a-written-policy`.
- Overlaps `notice-a-loop-host-idle-behind-asks` on the cause `ask` (Open
  Questions); not a dependency, so this change can start now.
- `keep-coding-while-the-train-proves` frees the slots this refills;
  `check-a-draft-against-the-spec-graph-before-approval` adds refill
  entries. Neither is required.
- Related, unchanged: `share-one-capacity-ledger-across-a-hosts-loops`,
  `route-heavy-runs-to-the-seat-that-finishes-first` (heavy runs, not
  coding lanes).

### Options

Two-way door: `lanes_min` is optional and the refill is policy entries;
removing both returns the watch of today.

### Load and time budget

One tick record per watch tick (every few seconds), a few bytes; the share
query reads one day of tick records, under 1 s for 30000 rows, to be
`MEASURED` in task 2.1.

### Complexity

O(lanes) per tick; O(ticks) per `metrics` day.

### Resource bounds

No process; one inbox item per seat; the tick records follow the loop's
event retention.

### Recursion and re-entry

A refill act starts work through the watch's next tick, which may end the
trigger; the steward does not act twice on one trigger (its done keys).

### Failure and degraded mode

A held or failing steward leaves the seat below target and the item
opens after `alert_after`. A missing profile key keeps today's behaviour.

### Security and tenancy

n/a: no secret or tenant data; the steward's own identity acts.

### Public interface

New profile key `lanes_min`, loop settings `refill_after` and
`alert_after`, stream row `seat_below_target`, inbox item `seat-idle:<seat>`,
`metrics` columns. Compatible: no existing key changes meaning.

### Observability

`metrics` coding share and idle by cause per seat; `status` the target and
the running count. Alarm: the seat item.

### Second and third step

A third seat is one profile. A shared view across seats in the
orchestrator's opening picture reads the same figures.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/host_profile.ex` (`lanes`,
`load_per_core`), `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex`.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206),
RESHER: 79% of task time waits on a dependency and the longest chain is 18;
of the gate time of 2026-12-05, 77% ended not green. The owner's question
the same day (translated): "the best parallelism and load levelling? an
endless coding conveyor with no stops?" This change pulls the next
approved change into a free slot (`coding-loop/FR-561`) and alerts a seat
below target (`coding-loop/FR-564`); the busy-share alert is the draft
`alert-a-seat-under-ninety-percent-busy` (`coding-loop/FR-2132`), and new
work when approved work runs low is the draft
`draft-from-gaps-when-approved-work-runs-low` (`coding-loop/FR-2131`).
