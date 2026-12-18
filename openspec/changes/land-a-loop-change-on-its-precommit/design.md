## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: `finish_change/5` defaulted to `settle/3`, which ran `Finish.commands/3` (the `finish:` commands) before `review/3`, `archive/3` and `land/3`; a red command went to `fix/6`, in front of the landing.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: `systemd_run/6` and `own_unit/4` gave a unit `EnvironmentFile=-~/.config/lagrange/loop.env` only.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo_env.yml`: the row's env file reaches the watch unit alone, through `20-row-env.conf`.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: `orphans/3` stops a unit whose key lapsed and `ended_units/4` one silent past `limit_wait`; `packages/lagrange_loop/lib/lagrange/loop/reap.ex`: `orphan_asks/1` counted every `rule:orphaned` answer against `@limit 3`.
- gate@178, 2026-12-18 (orchestrator's measurement): RESHER 72 h, 86 converged task runs, 0 `land_queued`, 0 `landed`; 231 `finish_gate` passed at 08:42:41Z with no later event; runs 44b497f1 and 51650c90 stopped after about 50 minutes, reaped as orphans.

## Decisions

- The reviewer stays in front of the landing; only the `finish:` commands move after it, as `coding-loop/FR-10026` names precommit the only refusal.
- `land_here` stays the default; with the row's env in its runs a product's push switch reaches the runner.
- Every stop the watch makes counts as a harness stop.
- A task landing goes through `land_here`'s path (`Land.queued`, the finish gate) also under `land: [handoff: true]`: the run keeps its worktree for its next task, which a hand-off's detach would take.
- The ratio counts `landed` and `task_landed` events per `closed` task run: each converged task lands once, by its own landing or its change's.

## Forward review

### Related changes

`never-hold-development-on-anything-but-precommit` (`coding-loop/FR-10026`) states the rule this change applies to the finish commands. `review-and-land-a-finished-change` owns `coding-loop/FR-020`, modified here. `ask-a-person-only-on-the-escalation-list` (`coding-loop/FR-10018`) owns the orphan resume limit this change refines.

### Options

Two-way door: each edit reverts alone. Running the finish commands in a unit of their own after the landing was set aside: the run already holds the worktree, and a red command is recorded either way. Reading the row's file by the checkout's name was set aside: the row name is not the checkout's basename on every host.

### Load and time budget

A landing no longer waits on mutation testing (about an hour for 231). The commands still run in the same run unit after the landing.

### Complexity

Three small edits: one function replaced, one helper for env files, one count.

### Resource bounds

`orphan_asks/1` reads the same events as before and counts one more kind in memory.

### Recursion and re-entry

None added; a harness stop resumes through the existing rule answer.

### Failure and degraded mode

A red finish command leaves a `finish_commands` event; the change is landed. A missing row env file is optional (`EnvironmentFile=-`).

### Security and tenancy

The row's env file stays mode 0640, read by the account's own units.

### Public interface

A new environment variable `LAGRANGE_LOOP_ROW_ENV` in the watch unit; `harness` in `orphaned` and `reaped` event data.

### Observability

`finish_commands` events after `landed`; `harness: true` on the orphan and reap events.

### Second and third step

A task that converges before another task of its change in the same run waits for that task; landing it too would cost one landing per task where one does (`coding-loop/FR-020/S1`). Converge-time steward action to install a missing host helper (`mix host.converge`), not wired yet.
