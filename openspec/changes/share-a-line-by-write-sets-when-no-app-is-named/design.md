## Context

`proposal.md` states the measurement and the two spec edits. The runner's
join test (`Lagrange.Loop.Batch.refusal/5`) keeps the cap when set, the
model entry and the line; `Lagrange.Loop.Batch.rank/2` orders the ready
tasks; `Lagrange.Loop.Batch.plan/2` is the runner's decision as a pure
fold, shared by the dry-run plan, the property tests and the queue replay.
The watch takes a no-app change's app set from its write-set keys and
holds a line whose claim collides with an earlier line's in the same tick.

## Forward review

### Related changes

`mix gatehouse.openspec.related "batch session budget line write set"`
names no other open change, only `coding-loop/FR-051`, `FR-052`, `FR-347`,
`FR-349` and `FR-350`;
`route-each-task-by-its-tier` keeps its tier test inside the join test,
and `pace-the-loop-to-a-weekly-budget-and-tune-it-live` still tunes
`batch_tasks`, which stays a setting.

### Options

Two-way door: one default (`batch_tasks: nil`) and one join test; setting
`batch_tasks:` or `batch_rule: :overlap` in `.gatehouse.exs` restores a cap
and `tasks.md` order.

### Load and time budget

The join test is a set comparison per ready task at a task boundary; the
history estimate reads the repository's `closed` events once, only for a
session with no closed task and a task without `{tokens:}`. The replay
over 4276 tasks runs in under a second.

### Complexity

O(ready tasks x batch tasks) per boundary, as before; lines O(changes^2)
over the startable changes (173 today), as before.

### Resource bounds

No process, file or connection is added; the history read is one query.

### Recursion and re-entry

None: the fold and the join test are pure; the watch's collision check runs
once per tick over that tick's lines.

### Failure and degraded mode

An estimate that undershoots ends the session at the hard limit of
`coding-loop/FR-053`, as before; a collision held in one tick starts at the
next tick once the earlier line's claim is released.

### Security and tenancy

n/a: no secret, tenant or trust boundary is read or crossed.

### Public interface

`Lagrange.Loop.Batch.refusal/5` drops the rule and threshold arguments;
`rank/2`, `estimate/3` and `plan/2` are new; `loop: [batch_tasks:]`
defaults to unset; `batch_rule:` and `batch_affinity:` still load.

### Observability

The `closed` events' `peak` and `session` give tasks per session and the
mean peak; `rotated` events now name the budget, the cap, the model or the
tier. The queue replay (`batch_replay_test.exs`) pins tasks per session
and the budget share.

### Second and third step

With batching bound by the budget, the per-task estimate is the limit:
a measured marginal size per task (sessions' later tasks) would raise the
tasks per session further; at 10x changes the line test stays quadratic.
