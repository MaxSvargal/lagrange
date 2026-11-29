## Context

`Spend.same_ask/2` reads `waiting` runs with an ask, groups them by
change and ask shape, alerts once per group of 3 or more and holds the
change; `Spend.resume/3` is the only lift. A failed loop marks its
change as run, and the watch starts it again only on `resume --change`
or the approved retry paths.

## Goals / Non-Goals

**Goals:** a hold and a host failure end when their cause ends, with no
command.

**Non-Goals:** person holds; stream holds; merits failures.

## Decisions

- **D1. Re-read by shape, not by stored ids.** The hold's key carries
  the change and the ask shape (`same-ask:<change>:<hash>`); the tick
  counts the runs that wait on that shape now. *Alternative:* store the
  run ids. Rejected: a new run of the same ask must keep the hold.
- **D2. Health, not time.** The restart waits for a green steward host
  check, so it never restarts into the fault it failed on. A time cap
  stays: a host unhealthy for `failed_max_age_days` parks the loop with
  an item.
- **D3. One restart per healthy transition.** A restart that fails again
  on the same class waits for the next unhealthy-to-healthy change.

## Risks / Trade-offs

- [A flapping host restarts loops often] -> bounded by `failed_retries`
  and D3.
- [A lifted same-ask hold re-forms] -> the same item is reused by its
  key; the hold returns only if 3 runs wait again.

## Migration Plan

At the first tick after landing, active same-ask holds are re-read and
lifted where fewer than 3 runs wait; failed host-class loops of the last
`failed_max_age_days` are queued for the next healthy pass. Rollback:
revert.

## Open Questions

- Should the restart also need the base to have moved? Recommended: no;
  a host fault is not fixed by the base.

## Reuse record

- `Spend.shape/1`, `Spend.resume/3`, `Inbox.alert/3` keys, the class
  reader of `coding-loop/FR-570`, the rehearsal's agent CLI check
  (`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:376`).

## Forward review

### Related changes

- `run-a-task-after-the-tasks-it-builds-on`: required, `coding-loop/FR-468`.
- `give-every-failed-loop-a-retry-or-a-question`: the classes and
  `failed_retries`.
- `probe-a-held-stream-and-skip-host-faults`: the host classes.

### Options

Two-way door: no new setting.

### Load and time budget

One read of waiting runs per active same-ask hold per tick; one host
check per steward pass, which the steward runs already.

### Complexity

O(active holds + failed loops) per tick.

### Resource bounds

Restarts bounded by `failed_retries` per change and class.

### Recursion and re-entry

A restart that fails is classed again; D3 bounds it.

### Failure and degraded mode

If the host check cannot run, no restart happens and the loop keeps its
wait line.

### Security and tenancy

n/a.

### Public interface

`lifted_by: watch` on a hold, wait-line words. Compatible.

### Observability

`status` names each lift and each restart with the values read.

### Second and third step

Once `coding-loop/FR-570` lands, its time backoff reads this health gate.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/spend.ex:40-100`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:117`.
