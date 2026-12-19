## Context

A coder turn costs a session whatever it finds. Three kinds of turn find nothing to do: a task whose prerequisite is still open (`waits_on_task`, `waits_on_change`), a task whose own check already passes, and a stop the runner answers with a canned line after a person round trip. The runner already holds a waiting run on its wait (`coding-loop/FR-779`, `coding-loop/FR-10234`), runs a `gate` task's commands with no turn (`coding-loop/FR-2158`) and classifies process asks in `Lagrange.Loop.Settle` (`coding-loop/FR-1927` to `coding-loop/FR-1932`). This change reuses each of them before a turn instead of after one.

## Evidence

- The figures of the proposal's Why come from `/home/gate/manual/review-1219/agents-cost.md` (F1, F3) and `/home/gate/manual/review-1219/agents-quality.md` (section 3), read from 1,726 agent sessions of 2026-12-12 to 2026-12-19; the loop store was not readable from the audit lane either.
- `packages/lagrange_loop/lib/lagrange/loop/settle.ex:35`: the settle pass reads an ask only once it is 15 minutes old.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:6177`: a stop with no `blocked` parks with the ask `blocked: task ID: REASON`, today's source of the canned answers.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2630`: the no-turn run of a task's own commands, `gate` tier only before this change.

## Decisions

- **D1. The wait is read from the store, not from prose.** The last `held` verdict of a task carries the hold the runner itself wrote from the stop note (`after:` or `change:`). Its lift test is `Blocked.lifted?/4`, the one the watch's lift pass uses, at the base and on the branch head, so a prerequisite committed on the loop's own branch does not hold the task.
- **D2. One query per loop start.** `Blocked.unmet/4` reads the last `held` verdict per `{change, task}` with `distinct` and `distinct_sort` over the picked tasks only; the lift tests are git reads.
- **D3. A pre-run only where a scenario is already cited.** A task's `Verify:` passing on a tree where its test is not written yet proves nothing. Requiring every scenario id the task names to be cited by a tracked `_test.exs` and the record lines to be written keeps a new task away from the pre-run; a green pre-run then ticks with the commands' output, a red one hands the coder the failing output (`coding-loop/FR-2158`'s red path).
- **D4. The settle pass's own table answers in session.** `Settle.in_session/4` runs `Settle.classify/4` on the ask text the stop would park with and returns only an `:answer`; holds and escalations still go through the park, so the person still gets every ask the escalation list allows. The `settled` event carries the class, so the pass's once-per-task rule sees the in-session answer.
- **D5. The answered stop is still a stop.** It records its `stopped` event, so a second stop with no edit holds on the base content (`coding-loop/FR-10295`) with no answer between.

## Risks / Trade-offs

- [A stale `held` verdict from a run that later converged on a branch that never landed] -> the hold reads the branch head too, and the task stays skipped only while the prerequisite is open on both.
- [A cited scenario from an older task] -> the pre-run is green and the task is ticked from it; the task's own `Caught-by` record stays the reviewer's proof, as for a gate task.
- [A `Verify:` with shell syntax] -> `GateTask.plan/2` refuses it and the coder turn starts as before.

## Forward review

### Related changes

- `check-a-task-is-ready-before-its-turn` (approved, tasks 2.1 and 3.1 open): its verify turn covers landed tasks without a runnable check; D3 ticks only what runs deterministically.
- `wait-for-a-prerequisite-on-the-base-without-a-turn` (approved, unstarted): reads `depends_on`, `{after: NAME#ID}` and approvals on the base; this change reads only what a stop already named.
- `hold-a-run-on-its-unready-prerequisite` (draft, code on main): writes the holds D1 reads.

### Options

Two-way door: each part is one call site in `Runner` (`hold_waits/4`, `met?/2` in `gate_run?/2`, the `settled_line/5` clause) and can be removed alone.

### Load and time budget

One indexed store read per loop start over the picked tasks; one `git grep -F` per task with cited scenarios; the pre-run costs the task's own `Verify:` command once.

### Complexity

Linear in the picked tasks and in the scenario ids a task names.

### Resource bounds

The store read is bounded by the picked tasks (`change in` and `task in` the picked sets, one row per pair).

### Recursion and re-entry

An in-session answer is given at most once per attempt chain (`a[:settled]`) and once per class and task by the settle pass's own count.

### Failure and degraded mode

A git read that fails counts as not met for D1 only when both reads fail to find the prerequisite; for D3 a failed grep counts as uncited, so the coder turn starts.

### Security and tenancy

No tenant data; the pre-run runs only the commands `GateTask` allows, without a shell.

### Public interface

The `skipped` reason "as its last stop named", the `settled` event field `in_session`, `Blocked.unmet/4`, `Settle.in_session/4`.

### Observability

`settled` events with and without `in_session` per class and day, and `skipped` events per day, read on the store (task 1.4).

### Second and third step

Hold on the waits the settle pass finds in a stop's text (`{:hold, ...}`) in session too, and let the watch skip a change whose every task is held by D1 before it starts a loop.
