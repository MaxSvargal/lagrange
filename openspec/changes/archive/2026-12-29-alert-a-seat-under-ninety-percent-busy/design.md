## Context

`coding-loop/FR-562` records idle slot-minutes per seat by one cause each (`no_work`, `load`, `hold`, `gate_wait`,
`land_wait`, `ask`, `dependency`, `claim`, `limit`). `coding-loop/FR-564` keys its item `seat-idle:SEAT`.

## Decisions

- **D1. 90% and 60 minutes, fixed.** The owner's figure for the check hosts (2026-11-29: fill CI to 90%) applied to
  coding seats; a 60-minute window keeps a single gate wait from opening an item. No setting.
- **D2. Work must be waiting.** A minute under `no_work` is not a fault of the seat; any such minute in the window
  holds the item back.
- **D3. Its own key.** `seat-busy:SEAT` beside `seat-idle:SEAT`, so the two causes never close each other.

## Risks / Trade-offs

- [Noise while gates are red] -> one item per seat, kept open while the cause lasts; its top cause names the gate
  wait, which is the information the orchestrator needs.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206): RESHER 79% of task time waiting on a
dependency; gate time on 2026-12-05 77% not green, `red_agent` 13.7 hours. MEASURED 2026-12-06 by lane
lgconveyor-1206 at `baca39ef6`: `openspec/changes/keep-each-seat-full-of-coding-sessions/specs/coding-loop/spec.md`
alerts only below target (`coding-loop/FR-564`).

## Forward review

### Related changes

- Builds on `keep-each-seat-full-of-coding-sessions` (`coding-loop/FR-562`, `coding-loop/FR-564`). The steward's acts
  on the causes it names are lane lgroutine-1206's.

### Options

Two-way door: removing the item leaves the metrics unchanged.

### Load and time budget

One 60-minute sum of the tick records per tick and seat.

### Complexity

O(ticks in 60 minutes) per seat.

### Resource bounds

One item per seat.

### Recursion and re-entry

The item is keyed by seat; a second open is a no-op.

### Failure and degraded mode

With no tick records the share is unknown and no item opens.

### Security and tenancy

n/a.

### Public interface

Inbox item key `seat-busy:SEAT`.

### Observability

The item names share and causes; `metrics` shows the same figures.

### Second and third step

A daily digest line of seat-hours under 90%.
