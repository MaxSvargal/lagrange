## Context

`StreamCost` counts every run ended by a verdict or a harness fault in
the last `cost_window` runs of a stream. The approved cause records of
`coding-loop/FR-442` and `FR-499` are not implemented yet; this change
uses them as soon as they land and reads host load itself for the
overload case they leave out.

## Goals / Non-Goals

**Goals:** a stream is held only for its own agents' parks; every other
park lands on the owner who can act on it.

**Non-Goals:** the probe and cool-off; the cost ceiling.

## Decisions

- **D1. Load at park time is host evidence.** The runner
  records the 5-minute load per core with each park; a park read over
  `load_per_core` is `host`/`load`. *Alternative:* wait for a verdict row.
  Rejected: gate reds on an overloaded host often write none.
- **D2. `park_min` before a share.** A window of two parks of which one
  is own reads 0.5; three own parks is the least that says anything.
- **D3. One host item per host and class.** Keyed so repeats update it;
  closed by the steward's healthy read, not by hand.

## Risks / Trade-offs

- [An agent fault during overload is excused] -> it stays in the run's
  record; the next own park on a calm host counts.
- [A stream that parks only on a person never trips] -> intended; its
  asks are the person's.

## Migration Plan

At the first tick after landing, every active `stream:` hold is re-read
under the new rule and lifted where it no longer breaches. Rollback:
`park_min: 0` and revert.

## Open Questions

- Default `park_min`? Recommended 3.

## Reuse record

- `Lagrange.Loop.StreamCost.held/2`, the load the runner reads (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1934`), the
  keyed items of `Lagrange.Loop.Inbox`.

## Forward review

### Related changes

- `hold-work-only-for-its-own-cause-and-say-so`, `probe-a-held-stream-and-skip-host-faults`: required.
- `wait-for-a-prerequisite-on-the-base-without-a-turn`: the withdrawals.

### Options

Two-way door: a setting and an item kind.

### Load and time budget

One load reading recorded per park.

### Complexity

O(window) per stream per tick.

### Resource bounds

None new.

### Recursion and re-entry

A lift re-reads the window; a later own park may hold again.

### Failure and degraded mode

With no load sample, a park keeps the cause its record names.

### Security and tenancy

n/a.

### Public interface

Setting `park_min`, item kind `host`. Compatible.

### Observability

`status` shows own and non-own parks per held stream; `metrics` counts host items.

### Second and third step

Per-account utilization (`measure-busy-turns-against-each-accounts-capacity`) reads the same causes.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex:1-30,107`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:48,140`.
