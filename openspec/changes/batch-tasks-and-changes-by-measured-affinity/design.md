## Context

See proposal.md, Why, for the measured gap. The rules as they stand:

- `Lagrange.Loop.Batch.refusal/5` refuses a task at the cap
  `batch_tasks` (default 6), on another model entry, in another line, or
  when `overlaps?/2` is false: no shared path and the task's apps not a
  subset of the batch's apps. A task with an empty write set joins. The
  moduledoc says the runner never reorders tasks to grow a batch.
- `Lagrange.Loop.Runner.run_tasks/3` walks the flat list
  `Tasks.pick/2` returns, in `tasks.md` order; `session_for/3` calls
  `Batch.refusal/5` and `Batch.over_budget/3` and starts a new session
  on a refusal. `arm/2` gives `one` or `config` when `batch_rotate:
  true` (`coding-loop/FR-254`) and `session_cap/2` turns `one` into cap 1.
- `Lagrange.Loop.Plan.batches/3` folds the same refusal over the open
  tasks for `--dry-run`.
- `Lagrange.Loop.Watch.lines/4` seeds a line with a startable change and
  adds every other startable change whose `apps` equal the seed's, within
  `line_tasks` (default 12); `join/4` adds a waiting dependent whose open
  dependencies are all in the line and whose `apps` equal the first
  change's. A change with no apps runs alone. `run_order/1` sorts the
  line, dependencies first.
- `Lagrange.Loop.Status.rules/1` names "batching does not pay" from the
  one-task and multi-task figures `kind_figures/2` computes; `arms/1`
  groups `closed` events by `arm`.
- `Gatehouse.OpenSpec.Tasks` parses any `{key: value}` marker on a task
  line, so `{after: 1.2}` needs no parser change.
- `coding-loop/FR-038` lives in `start-a-loop-when-a-change-is-approved`,
  approved and not archived; its line task 1.3 is ticked and the code
  above runs it. This change adds `coding-loop/FR-349` beside it and
  does not depend on its archive.

## Goals / Non-Goals

**Goals:**
- More tasks run in a warm session, with no task run before work it
  needs.
- The new rule is measured against the old one inside one run, and one
  setting brings the old rule back.

**Non-Goals:**
- A cost model per task. The affinity is a proxy for shared context; the
  arm measures whether the proxy pays.
- Reading file contents or the call graph to find dependencies.

## Decisions

### D1. The keys of a write set: apps and directory prefixes, by full path

A task's keys are `{:app, name}` for each app its contract names and
each app its paths lie under (`packages/NAME/` or `apps/NAME/`), and
`{:dir, path}` for each directory between that app's root and each path,
by its path from the repository root. A path outside any app adds each
of its directories except the root. Full paths keep `lib/` of two
packages apart. The app key makes lib and test of one package related
(2 keys of 6 for `lib/lagrange/loop/batch.ex` and `lib/mix/tasks/x.ex`),
and the directory keys rank a neighbour in the same directory above one
across the package.

Considered: file names alone (today's overlap; misses neighbours) and the
directory of each path alone (misses `loop/` against `loop/agent/`).

### D2. Affinity is the best match to one batch member, not to the union

`affinity(task, batch) = max over u in batch of J(keys(task), keys(u))`.
Against the union of the batch's keys the index falls as the batch grows,
so a sixth task would need more in common with the batch than a second.
The best single match is stable in the batch's size and costs at most
`batch_tasks` comparisons.

### D3. `:affinity` joins whatever `:overlap` joins

The join test under `:affinity` is the overlap test or the threshold.
No pair that batches today stops batching, which `coding-loop/FR-347/S5`
checks over every pair from a fixed universe of write sets.

### D4. The default threshold 0.2

0.2 admits a task that shares its app and one directory level with a
batch member in a 6-key union (0.33) and refuses a task that shares only
its app across 3 directory levels on each side (1 of 7, 0.14). The
figure is an assumption until task 1.1 measures, over the `tasks.md` of
the open and archived changes of this repository, the affinity of each
consecutive pair of tasks and the share of pairs above 0.1, 0.2 and 0.3,
and records it here as `MEASURED`. When the figures put the knee
elsewhere, task 1.1 stops and files an SCR for the default; the rule is
unchanged.

MEASURED 2026-11-13, a throwaway script over the write sets
`Lagrange.Loop.Tasks.all/2` gives, keys by D1 and the Jaccard index of
D2 for one member: 435 changes (open and archived) with a `tasks.md`,
2611 consecutive pairs of numbered tasks in one change. Share of pairs
at or above 0.1: 40.9%, 0.2: 34.3%, 0.3: 29.1% (above 0: 44.4%; 0.15:
36.8%, 0.25: 31.5%, 0.5: 22.5%, 1.0: 7.9%). 55.6% of pairs have an
affinity of 0, mostly a task with no path. The curve falls by about 2.5
points per 0.05 from 0.15 to 0.5 with no knee, so nothing puts the
default away from 0.2, and it stands. On the same pairs the overlap
test joins 56.7% and the overlap test or affinity 0.2 joins 62.0%.

### D5. The schedule: greedy list scheduling over a dependency graph

`Lagrange.Loop.Schedule` builds, per change, the edges of
`coding-loop/FR-348`: `{after: ...}` and the task numbers its text names
(a word `N.M` equal to an earlier task's id), a shared path, and an empty
write set on either side. At a task boundary the ready set is the open
tasks whose predecessors are closed or skipped; the pick is the ready
task that joins the open batch with the highest affinity, the earlier in
`tasks.md` on a tie; with none, the session ends and the next one starts
from the first ready task in `tasks.md` order. `Runner.run_tasks/3` asks
the schedule for the next task instead of taking the head of the list,
and `Plan.batches/3` folds the same schedule, so `--dry-run` and the
runner agree. Changes keep their line order: the schedule only looks
inside the session's change, and moves to the next change of the line
when its change has no ready task.

A skipped task (attended, waiting on a change to land) does not hold its
successors, as today: under `:overlap` they run past it too.

Considered: `:digraph` with `:digraph_utils.topsort/1`
(`Gatehouse.Graph.Ranks` uses `:digraph`). A full topological sort fixes
the order up front; the pick depends on the batch open at each boundary,
so the ready set is recomputed instead. The graph is at most a few dozen
tasks.

Considered: no implicit edges, only `{after: ...}`. Plans written before
this change carry no marker, so a later task that uses an earlier task's
function in another directory would run first. The text-number edge and
the planner's prompt (task 2.3) cover the common case.

### D6. Lines by app-set Jaccard against the line's first change

`lines/4` and `join/4` replace `t.apps == r.apps` with `J(t.apps,
r.apps) >= line_affinity`. Comparing with the first change, as today,
keeps the line from drifting one hop at a time. `line_affinity: 1.0` is
exactly the equal-set rule for non-empty sets; empty sets keep their own
line.

### D7. The rule arm reuses the batch-size arm

`arm/2` gains `arm(:rule, n)`: `overlap` for even `n`, `affinity` for
odd. The session holds its rule; `session_for/3` and the schedule read it
in place of `batch_rule`. `Status.arms/1` groups the sessions of
`kind_figures/2` by arm, so the per-arm sessions, tokens, ramp-up and
first-pass share come from the code that prints the one-task and
multi-task lines.

### D8. N = 6 sessions per arm before the removal rule speaks

The rule needs 6 sessions and 10 closed tasks in each arm. 10 closed
tasks is the threshold `coding-loop/FR-254` calls meaningful. At cap 6,
an affinity arm reaches 10 closed tasks in two sessions, so a session
count is needed as well, or one long session decides; 6 is one more than
the 5 sessions per kind the "batching does not pay" rule asks, and at
the measured 13 one-task sessions in a day it is reached within a day of
rotation. The rule names the setting and does not change it: a person or
the orchestrator sets `batch_rule: :overlap`.

## Reuse record

- `Batch.refusal/5`, `Batch.new/3`, `Batch.add/3`: kept; the rule and the
  threshold become arguments.
- `Runner.arm/2`, `session_cap/2`, the `arm` field of the `turn` and
  `closed` events (`coding-loop/FR-254`): reused for the rule arm.
- `Status.kind_figures/2`, `arms/1`, `share/2`, `mean/1`, `rules/1`:
  reused for the per-arm figures and the new rule.
- `Gatehouse.OpenSpec.Tasks` marker parsing: reused for `{after: ...}`.
- `Watch.run_order/1` and `visit/4`: the change-level topological order,
  kept; the task schedule is separate because it picks by the open batch.
- `:digraph` as in `Gatehouse.Graph.Ranks`: considered, not used (D5).
- `Lagrange.Loop.Config` `@defaults` and its refusal helpers: reused for
  the three new keys.

## Enforcement

- `coding-loop/FR-347`: `packages/lagrange_loop/test/lagrange/loop/batch_affinity_test.exs`,
  S5 as an exhaustive loop over every pair from a fixed universe of
  write sets (`lagrange_loop` has no StreamData dependency).
- `coding-loop/FR-348`: `packages/lagrange_loop/test/lagrange/loop/schedule_test.exs`,
  with a scripted agent; the order is read from the request sessions and
  the `turn` events.
- `coding-loop/FR-349`: `packages/lagrange_loop/test/lagrange/loop/line_affinity_test.exs`
  over `Watch` decisions on a fixture tree.
- `coding-loop/FR-350`: `packages/lagrange_loop/test/lagrange/loop/batch_rule_arms_test.exs`.
- Config refusals are raised by `Lagrange.Loop.Config.load/1`, so no turn
  runs on a bad value.

## Risks / Trade-offs

- [A hidden dependency: a later task needs an earlier task's code in
  another directory and names neither it nor a shared path] The planner's
  prompt asks for `{after: ...}` (task 2.3); the `turn` event names the
  tasks a task ran ahead of, so a failed first check after a reorder is
  visible in `log`; the rule arm counts the first-pass share, and a worse
  affinity arm trips the removal rule.
- [Larger batches fill the session sooner] The budget rotation of
  `coding-loop/FR-052` is unchanged and still ends a session at a task
  boundary.
- [Wider lines hold more changes behind one park] `coding-loop/FR-038`
  holds only the parked change and its dependents; `line_tasks` still
  caps a line.
- [The arm halves the affinity rule's share while rotation is on]
  `batch_rotate` is off by default; a host turns `:rule` on to measure and
  off when the figures are in.
- [Default flip on upgrade for Axonn, Reelsberry and RESHER] the old
  behaviour is two settings away (`batch_rule: :overlap`,
  `line_affinity: 1.0`), and the proposal says so.

## Migration Plan

None for data. Old `closed` events carry `one` or `config` or no arm;
the rule figures read only `overlap` and `affinity`. Rollback is
`batch_rule: :overlap` and `line_affinity: 1.0` in `.gatehouse.exs`.

## Open Questions

None.
