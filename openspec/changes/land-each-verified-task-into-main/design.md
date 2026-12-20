## Context

Today a code run converges a task on `loop/<change>/<run>` and, through
`land_task/3` (`coding-loop/FR-10175`), lands it on its precommit only when
no later task of the same change follows in the run and the change is not
finished. Otherwise the commits stay on the branch until the finish
(`coding-loop/FR-020`): finish gate, review, archive, then the landing. The
owner decided on 2026-12-19 that a verified task reaches main at once and
the product hides what is not finished yet (proposal, Evidence).

## Decisions

### Where a task run lands

- The trigger is the task's own gate: the runner's task commit gate passed
  and the task converged. No second precommit on an unchanged tree: the land
  queue grades the merged tree with `finish_gate`, and while the base has not
  moved since the task's verdict the step cache makes that grading `cached`.
- The task lands through the existing land queue (`Gatehouse.OpenSpec.Land`,
  aliased `Queue` in the runner), not a new path. The runner pins the task's
  head as `refs/heads/loop/<change>/<run>/<task>` and enqueues that ref with
  `change:` and `task:`; the run's worktree stays on its branch and starts
  the next task at once. The queue's rebase drops the commits of an earlier
  task of the same change that already landed (same patch), so a later
  task's ref carries only its own work.
- After a task landed, the run's next task of the same change starts from the
  base holding it: before the next task the runner rebases its branch on the
  base when the base contains a landed ref of the branch.
- A returned or failed task landing (`task_land_failed`) keeps the task
  converged; the next landing of the branch carries it, as in
  `coding-loop/FR-10175`. The ratio of `coding-loop/FR-10241` counts it as
  not landed.
- Events: `task_land_queued` when enqueued, `task_landed` (task, merge, base)
  when landed, as today.

### When the change archives

- The finish runs once, for the change's last open task: finish gate,
  review, archive, landing (`coding-loop/FR-020`). The review reads the
  change's whole diff from the base its first `task_landed` event names, so
  the reviewer sees landed and unlanded tasks together.
- A change whose every task already landed reaches the finish with an empty
  branch diff past the base; its archive commit is the only commit landed.

### Hiding unfinished parts: one flag per change

- One flag per change, named by the change's id. A product reads it with
  `Lagrange.Unfinished.shown?(change)` in `packages/lagrange_resource`, next
  to `Lagrange.Config`, which it reads through (so a package reads
  `Application` env only in Config, and a test overrides it with the test
  kit's `with_config/2`).
- Value: `config :lagrange_kernel, :unfinished` is `:shown`, `:hidden`, or a
  list of change ids shown. Absent, it is `:hidden`: prod hides every
  unfinished change. `mix lagrange.gen` writes `:shown` into a new product's
  `config/test.exs` and `config/dev.exs`, so tests exercise the new parts and
  a developer sees them. A staging deployment can list ids.
- The helper reads no OpenSpec tree at runtime (a release has none). The
  flag's end is enforced at the gate instead: the `unfinished_flag` precommit
  step reports a `shown?/1` call whose literal id names an archived change
  or no change, and a call with a non-literal id. The archive commit runs
  the finish gate, so the finish repair removes the read and the part is
  shown in prod from that landing on.
- A web product may also switch a change's parts per browser through
  `LagrangeWeb.Experiments` (an `ff_<key>` flag); that stays optional and is
  not part of this change.
- A change with no user-visible part needs no flag.

### What stays whole-change

- `land: whole` in the change's `.openspec.yaml` (a new metadata key): no
  task lands alone; the change lands at its finish, as today.
- `migration: tests` changes keep their train rule (`testing/FR-1623`) and
  land whole.
- A task whose diff touches the change's contract files
  (`openspec/changes/<id>/proposed/contract.yaml`, `contract.yaml`) waits for
  the finish: the contract lands with the change's archive.
- Migrations that must land together: tasks carrying `{land: with ID}` form
  one group; a group lands when its last task converges, as one queue entry.
  A task with a migration and no marker lands alone; its own gate ran the
  migration on its tree.

## Forward review

### Related changes

`land-a-loop-change-on-its-precommit` (approved, `coding-loop/FR-10175`,
`coding-loop/FR-10241`) lands a lone converged task; this change widens it
to every task and depends on it. `land-each-ready-branch-the-moment-it-merges`
and `make-the-land-queue-the-one-landing-path` own the land queue this change
reuses. `split-visitors-between-variants-and-flip-features` owns the per
browser flags left optional here. `defer-task-depth-and-whole-changes` owns
`deferred:`, which still holds a whole change.

### Options

Two-way door: with every change marked `land: whole` the loop behaves as
today. Set aside: a flag per task (too many switches, and a task is not a
user-facing unit); reading the OpenSpec tree at runtime to switch a flag off
on archive (a release has no tree); landing synchronously in the run as
`land_task/3` does today (blocks the next task for a gate).

### Load and time budget

One queue entry per task instead of per change: more landings, each graded
on a cached tree when the base did not move. The queue folds entries of one
change in order.

### Complexity

One condition dropped and one enqueue in the runner, one metadata key and
one marker in gatehouse_openspec, one small module, one gate step.

### Resource bounds

The whole-change checks read the task's diff names and the change's
metadata, both bounded by the change.

### Recursion and re-entry

A task landing does not start another: the next task of the run starts after
it, from the base that holds the landed ref, and the change's finish lands
only what no task landing carried (same patch skipped).

No retry loop: a task landing runs once per converged task, and a returned one is
carried by the branch's next landing, never retried in a loop.

### Failure and degraded mode

A failed task landing leaves the task converged and recorded; the next one
carries it. A missing `:unfinished` config hides, never breaks.

### Security and tenancy

The flag only hides; it grants nothing and reads no tenant data.

### Public interface

`Lagrange.Unfinished.shown?/1`; config key `:lagrange_kernel, :unfinished`;
metadata key `land`; task marker `{land: with ID}`; event `task_land_queued`.

### Observability

`task_land_queued` and `task_landed` per task; the land ratio rises as
tasks land.

### Second and third step

A console view of the changes each deployment shows; a per-tenant preview
list.
