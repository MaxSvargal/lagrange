## Context

`Watch.ticked/3` reads the machine limit, counts what is in flight on the host, starts this root's due deliveries out of the free room (capped by the profile's `answers`, `coding-loop/FR-733`), and hands what is left to `decide/2`, which starts loops in the order of `coding-loop/FR-934`. Deliveries run in transient `lagrange-answer-<run8>` units (`coding-loop/FR-1976`), one per loop at a time (`coding-loop/FR-293`). The loop database serves every repository of the host and its connection limit counts each watching repository's `answers` (`size-the-loop-database-by-its-run-units`); `Delivery.recorded/1` reads the open decided `ask:` items of one root.

## Decisions

### D1. Count every delivery unit on the host once

`in_flight/2` keeps the `lagrange-answer-*` units it rejects today, as kind `delivery`, minus this root's live deliveries, which `deliveries/4` returns and the tick adds to `in_flight` already. Another root's delivery so counts once, and this root's once.

### D2. Due answers hold room that starts may not take

After `deliveries/4`, the tick counts the answers still due: this root's ready deliveries it did not start for the share, and, through `Delivery.due_elsewhere(root, roots)`, the decided answers of each other root whose repository row names the same host, whose run still waits and whose loop has no live delivery. The room `decide/2` hands to starts becomes the room left after the deliveries less that count, floored at 0. The held room stays free; the next tick's deliveries take it as shares free, in this root or the other.

### D3. Name the held start

A start D2 cuts carries the reason `answers_first` with the count on the decision event, and the summary prints `waiting: N decided answers take the free slots first`, like the other wait lines of `decide/2`.

## Risks / Trade-offs

- Room held for answers past the share stays idle until a share frees. A host that wants it used raises `answers` in its profile, which the database role sizes for.
- A repository whose watch is down holds room for answers nobody delivers. `alert-an-undelivered-answer-and-a-slow-watch-tick` raises an item when a decided answer has no delivery for 15 minutes and names the missing watch; until then starts on that host wait.

## Migration Plan

None.

## Open Questions

None.

## Forward review

### Related changes

- `hand-an-answer-back-to-the-watch`: the delivery pass this draft ranks against starts.
- `size-the-loop-database-by-its-run-units` (`coding-loop/FR-733`): the `answers` share, unchanged.
- `alert-an-undelivered-answer-and-a-slow-watch-tick`: alerts the case where held room is not used.
- `answer-a-stalled-run-by-starting-it-again`: an answered stalled run restarts as a loop.
- `stabilize-the-watch-schedule`: tick timing; independent.

### Options

Two-way door: deliveries past the share take a start's room: rejected, it passes the database bound of `coding-loop/FR-733` and contradicts its approved scenario. One host-wide delivery queue served by any watch: rejected, a delivery needs its own root's config and checkout.

### Load and time budget

One more query per tick over open decided `ask:` items of the host's other roots; no extra `systemctl` call, D1 reuses the unit list the tick reads.

### Complexity

O(decided answers of the host) per tick.

### Resource bounds

Deliveries at once stay within each root's `answers`; units at once stay within the machine limit.

### Recursion and re-entry

None.

### Failure and degraded mode

When the due query fails, the tick holds no room for other roots and logs the error, so starts go on as today.

### Security and tenancy

Reads repository rows and items of the host's own roots only.

### Public interface

A new wait reason `answers_first` in the summary and the decision event.

### Observability

The wait line and the `answers_first` reason on the decision event.

### Second and third step

Rank due deliveries across repositories by decision time, so the oldest answer on the host goes first.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/watch.ex:254`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:883`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:3290`,
`packages/lagrange_loop/lib/lagrange/loop/delivery.ex:243`.
