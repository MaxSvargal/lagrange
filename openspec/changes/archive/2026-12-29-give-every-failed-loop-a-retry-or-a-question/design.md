## Context

`Lagrange.Loop.Watch` reads ended loops each tick (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1010-1110`): an
orphaned, platform-crashed or stopped loop is resumable; every other
`failed` or `stalled` loop marks its change as run, and `ran_reason/2`
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:683`) writes "the watch does not start it again". The runner
ends a loop `failed` after a harness fault with no fresh prompt left
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1853-1856`), after a crash (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:2015`), and after an
orphaned unit (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1514`). `Lagrange.Loop.Crashes` already tells a
platform crash from a change crash.

## Goals / Non-Goals

**Goals:** one rule that leaves no failed loop silent; reuse the classes
the platform already records.

**Non-Goals:** new failure detection; changing the four existing retry
paths; a retry of a loop a person stopped or withdrew.

## Decisions

- **D1. The triage is the fallback, not a fifth path.** The watch runs the
  existing paths first. A failed loop none of them resumed or parked goes
  through the triage. *Alternative:* fold all four paths into one triage.
  Rejected: four approved changes own those rules and their counts; a
  merge belongs in a later refactor once they land.
- **D2. Two classes from recorded evidence.** `transient` reads the
  events the loop already writes: `crashed` with class `platform`,
  `orphaned` with result `oom-kill` or `signal`, `harness_fault`, a gate
  event with an environment kind or a load verdict, a preflight exit 75,
  and the host cause of `coding-loop/FR-499` once it lands. Everything
  else is `merits`. No new probe.
- **D3. Backoff in the store, not in a timer.** The retry time is the
  failed loop's end plus the backoff; the tick compares it with now, as
  `coding-loop/FR-325` does. A watch restart loses nothing.
- **D4. The parked item is the inbox's.** One item keyed
  `failed:<change>:<class>`, closed when a loop of the change starts or
  the change is withdrawn.

## Risks / Trade-offs

- [A `merits` crash misread as `transient` burns two retries] -> bounded
  by `failed_retries` and the backoff; the item still comes.
- [A real defect looks transient (a test that times out)] -> after two
  retries it is parked with the same evidence a person reads today.

## Migration Plan

Old failed loops are triaged at the first tick after the change lands;
those older than `failed_max_age_days` (default 7) are parked at once
with an item rather than retried. Rollback: set `failed_retries: 0`,
which parks every failed loop with an item until its base moves.

## Open Questions

- Should old failed loops be retried once instead of parked? Recommended:
  park, so a deploy of this change does not start a burst of week-old
  work; the item's command restarts each one.

## Reuse record

- `Lagrange.Loop.Crashes.platform?/1` and the `crashed` event's class.
- The `orphaned` event's unit result.
- `Lagrange.Loop.Inbox.alert/3` and keyed items.
- The resume-from-branch path of `coding-loop/FR-325`.
- Considered and not used: `end-and-repair-parked-runs` (`coding-loop/FR-505`
  expires parked runs, not failed loops).

## Forward review

### Related changes

- `restart-a-loop-that-crashed-on-the-platform`, `hold-a-loop-through-a-sign-in-loss`,
  `retry-a-stalled-change-when-its-base-moves`: the paths this one falls
  back from; none is required.
- `probe-a-held-stream-and-skip-host-faults`: its host cause feeds D2 when
  it lands.
- `raise-an-unseen-item-past-its-age`: carries the parked item to a person
  when it waits unseen.

### Options

Two-way door: a setting and one inbox item kind; `failed_retries: 0`
returns a retry only on a moved base, with an item added.

### Load and time budget

One read of a failed loop's events per tick while it is failed; a handful
of rows. No new process.

### Complexity

O(failed loops) per tick; today 3 on the RESHER watch.

### Resource bounds

At most `failed_retries` extra loop starts per change and class; each
under the existing limits.

### Recursion and re-entry

A retry that fails again is triaged again with its count; the count bounds
it.

### Failure and degraded mode

If the class cannot be read (no events), the loop is `merits` and parked
with an item. Nothing is silent.

### Security and tenancy

n/a: loop bookkeeping only.

### Public interface

Setting `health: [failed_retries:]`, item kind `failed`, new wait-line
words, `metrics` columns. Compatible.

### Observability

`metrics` untriaged failures (target 0) and retries by class; `status`
warning line.

### Second and third step

Once the four paths land, one triage table can replace them.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/watch.ex:683,1010-1110,1359,1746`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1838-1856`.
