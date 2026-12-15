## Context

See proposal.md, Why. The handed events (`land_queued`, `land_returned`, `land_red`, `landed`) already say where each change's landing stands; `Train.waiting/1` reads the newest per change.

## Decisions

- **D1. Newest handed event decides.** A change returned and queued again is not returned; one returned after a queue is. One query serves `waiting/1` and `returned/1`.
- **D2. Sort key, not a reserved slot.** Returned changes go first in the existing sort; they take a slot when one frees and still respect locks, the target and the machine's limit. *Alternative:* a slot kept free for repairs. Rejected: an idle slot when nothing is returned, and a second admission rule.

## Forward review

### Related changes

- `start-a-loop-when-a-change-is-approved` (`coding-loop/FR-016`, `coding-loop/FR-492` order): its SCR-002 puts returned changes first.
- `land-every-lane-through-one-queue`: the handed events this change reads.

### Options

Two-way door: one sort key.

### Load and time budget

The handed-events query `Train.waiting/1` already runs, shared by `returned/1`; one more call per tick.

### Complexity

One public function in `Lagrange.Loop.Train`, one context key and one sort key in `Lagrange.Loop.Watch`.

### Resource bounds

Bounded by the handed events of the repository, as `waiting/1`.

### Recursion and re-entry

None: a resumed change lands or is returned again; each return is one event.

### Failure and degraded mode

A context without `returned` sorts as before.

### Security and tenancy

None.

### Public interface

`Train.returned/1`.

### Observability

The watch's start order; the change's next loop row after its `land_returned` event.

### Second and third step

Count hours from `land_returned` to the next start in the daily review figures.
