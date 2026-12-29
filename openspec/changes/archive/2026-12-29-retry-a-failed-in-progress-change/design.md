# Design

The in-progress path (`in_progress/4` of `Lagrange.Loop.Watch`) already
takes a change that is not in `ran` as a candidate, and names a waiting
head's line through `ended`; feeding the in-progress ids to
`Failures.held/4` is the whole change in the watch. The class reader gains
one clause for a failed preparation.

## Evidence

- `mix lagrange.loop log 3b4a955a` on the 217 Axonn checkout, 2026-12-07:
  `prepared ... source=seed status=failed`, then `loop_ended exit=20
  outcome=failed`; the change `green-the-suites-on-the-placement-pin` was
  in progress with no live run and no retry.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex` passed only the
  approved ids to `Failures.held/4`.

## Forward review

### Related changes

- `give-every-failed-loop-a-retry-or-a-question`: the retry rules this one
  extends to in-progress changes.

### Options

Two-way door: one status added to a list and one class clause.

### Load and time budget

The failure heads of the in-progress changes are read in the same query
as the approved ones; no new read per tick.

### Complexity

O(failed loops) per tick, as before.

### Resource bounds

At most `failed_retries:` extra starts per change and class, under the
existing limits.

### Recursion and re-entry

None: the tick reads heads and starts loops as before.

### Failure and degraded mode

A change past its retries keeps the item of `coding-loop/FR-570`, as an
approved one does.

### Security and tenancy

None: loop records of one repository.

### Public interface

None.

### Observability

The wait line and the `failed:` items of `coding-loop/FR-571` cover the
in-progress changes too.

### Second and third step

None planned.
