## Context

`Gatehouse.OpenSpec.Chains` already walks unmet change dependencies and reports the longest chain
(`verification/FR-1295`). `Lagrange.Loop.Schedule` builds each change's task order. `Gatehouse.HeavyRun.Queue` orders
heavy tickets by enqueue time with a hotfix lane.

## Decisions

- **D1. Priority is chain length in tasks.** Not tokens: estimates are missing on many tasks and the count is exact
  from the cards. Summed `{tokens:}` of the chain breaks a tie when every task has one.
- **D2. Across changes.** `CHANGE#ID` edges join the per-change graphs into one graph per repository, built at each
  watch tick from the base; a cycle is an error of `mix openspec.check` (`verification/FR-9125`), so the walk never meets one.
- **D3. The queue orders, the room rule admits.** Keeping the two apart lets `start-work-by-server-load-only` stay
  the one figure for "how much" and this change the one rule for "what first".
- **D4. Ageing, fixed.** One point per ten minutes waiting, so a leaf task waits at most the chain's head start; no
  setting (the owner's rule of 2026-11-29: no knobs).
- **D5. A gate run inherits its task's priority**, a lane start its top task's, anything else 0.

## Risks / Trade-offs

- [A long chain of tiny tasks outranks one large blocking task] -> the token tie-break and the cards' size bound
  keep tasks comparable.
- [Gatehouse must not name the loop] -> the queue takes a `priority:` callback module from its settings.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206): RESHER 79% of task time waiting on a
dependency, longest chain 18; gate time on 2026-12-05 77% not green, `red_agent` 13.7 hours.

MEASURED 2026-12-06 by lane lgconveyor-1206 in this repository at `baca39ef6`: `openspec/specs/coding-loop/spec.md`
`coding-loop/FR-492` orders changes by priority, then by the count of changes waiting on each, then by id;
`coding-loop/FR-348` orders a change's tasks by affinity within its dependency order.

## Forward review

### Related changes

- Builds on `write-each-task-as-a-card` and `start-work-by-server-load-only` (`coding-loop/FR-1922`). Refines the order
  of `coding-loop/FR-492` and `coding-loop/FR-348`. Lanes lgtaskpar-1206, lgasyncgate-1206 and lgprepfast-1206 are not
  duplicated: they add edges, move the gate off the turn and drop the build lock.

### Options

Two-way door: with every priority equal the order is today's.

### Load and time budget

One graph walk per watch tick over the open tasks: about 3500 tasks here, well under 1 s.

### Complexity

O(tasks + edges) per tick.

### Resource bounds

One queue per host, bounded by the entries waiting.

### Recursion and re-entry

An admitted entry leaves the queue; a requeued one enters with its age reset.

### Failure and degraded mode

When the priority cannot be computed (a tasks file does not parse) the entry gets 0 and waits by age.

### Security and tenancy

The queue is per host and per repository; entries carry no secret.

### Public interface

`priority:` callback setting of the heavy queue; status columns for priority and chain.

### Observability

`mix lagrange.loop status` prints priorities and chains; `mix gatehouse.heavy status` lists the queue.

### Second and third step

Weight the chain by measured task time once estimates are measured.
