## Why

On 2026-11-24 `mix host.converge --host dev-server` of the loop host 130.17.17.61 (load 40 to 110 on 16 cores), run under `timeout 5400`, was killed with rc=124 inside one task, "The checkout's directory is shared with the loop group and the owner's home lets the group through, as the account" (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:136`). Its script runs `find "$shared" ...` once as a guard and, when the guard finds one unshared entry, five more times, one per repair (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:150-155`). `$shared` is `{{ lagrange_repo_path | dirname }}` (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:170`), which is `~/loops`, the directory that holds both checkouts and the loop's own root `_loop`.

Measured read-only (design.md, `## Evidence`): one pass over that tree reads 7,517,889 entries and took 1508 s on 2026-11-24 at load 53 to 79. Six such passes are 9,048 s, which is more than the 5,400 s the caller allowed. 64.4% of the entries (4,841,253) sit under a directory named `_build`, `deps` or `node_modules`, which the loop rebuilds from the lock and the source. Of the 7.5 M entries, only 248,609 are source and other files of the two checkouts, outside the caches and outside `_loop`.

Nothing named the slow task while the converge ran. The only record is Ansible's own output after a task ends, so a task that does not end leaves the caller with a timeout and no name. The callback of a converge exists only for `--check` (`packages/lagrange_host/lib/lagrange_host.ex:293-299`, `packages/lagrange_host/priv/ansible/callback_plugins/lagrange_check.py:30-34`).

### Open drafts and approved changes matched

Searched on 2026-11-24: 98 `origin/draft/*`, `origin/land/*` and rescue branches, and `openspec/changes` on main at `526adf831c`, for converge time, the loop group share, `find`, `setgid`, `profile_tasks` and per-task time.

- `share-only-what-drifted-in-a-loop-host-converge` (approved, `deployment/FR-524` to `FR-526`, nothing ticked): runs the share once per account, walks the loop's own trees (`_loop`, `<checkout>.loop`) two levels deep only, and moves it after the restart. It keeps every `_build`, `deps` and `node_modules` inside the checkouts in the walk. This change `depends_on` it and does not edit it.
- `repair-a-shared-tree-in-one-walk-and-write-it-shared` (approved, `deployment/FR-564`, `FR-565`, nothing ticked): one walk finds and repairs, so the guard pass and the five repair passes become one; writers get umask `0002`. It is the "guard in one pass" this change needs, so it is cited and not specified again. This change `depends_on` it.
- `draft/share-only-what-drifted-1122` is merged (no commits ahead of main); no other open draft touches the share, a converge's time or its tasks. `draft/lgleak-1124` (lane gate leaks) holds `deployment/FR-575` and `FR-576` and is another session's.
- A grep of `profile_tasks`, `callbacks_enabled`, `callback_whitelist` and per-task time over `packages/lagrange_host` and the non-archived changes found one callback only, `lagrange_check`, enabled for `--check` runs alone (`packages/lagrange_host/lib/lagrange_host.ex:298`).
- Not found anywhere: a walk that skips rebuildable caches, a time bound on the share, or a record of each converge task's wall time. Those three are this change.

Both approved changes are unbuilt, so main's converge still runs the guard plus five passes over all 7.5 M entries. Landing them is the larger part of the cure (they cut the walk from 7.5 M to about 486 k entries and 6 passes to 1). This change adds what they lack, and the bound that keeps a converge from running past its caller's limit when they are built and the tree still grows.

## What Changes

- **`deployment/FR-577`: the share skips rebuildable caches and stops at a time bound.** Below a checkout the sharing walk does not descend into `_build`, `deps` or `node_modules`; it tests and repairs the directory itself, so new entries inherit the loop group by set-group-ID under `UMask=0002` (`deployment/FR-565`). `lagrange_loop_share_caches: true` walks them. The task runs under `lagrange_loop_share_seconds` (default 900) and, when it passes, stops, prints a `warning:` and lets the play go on, as a failed repair does (`deployment/FR-526`). What it already repaired stays repaired and the next converge goes on.
- **`deployment/FR-578`: a converge records each task's wall time and names a slow task while it runs.** A callback enabled for every converge writes one JSON line per task and host to `_build/converge/task-times.jsonl`, prints `slow: ROLE : TASK has run N s` while a task is past `LAGRANGE_SLOW_TASK_SECONDS` (default 300) and again at each multiple, and ends with the ten slowest tasks and the total.
- **`deployment/FR-579`: a converge names a task that grew and warns before its budget.** At the end of each task, if it took at least twice as long as in the previous recorded run and 60 s more, the converge prints `grew:`. At 80% of `LAGRANGE_CONVERGE_BUDGET` (default 5400) it prints one `warn: converge at N s of B s` naming the running task and the three slowest. It stops nothing; the bound that stops a task is `deployment/FR-577`'s.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| What counts as unshared, and a repair is a change | `deployment/FR-414` |
| The shared end state for pool users | `deployment/FR-264` |
| The share runs once per account, below `_loop` two levels deep, after the restart; a failed repair is a warning | `deployment/FR-524`, `deployment/FR-526` |
| One walk finds and repairs; the loop host's writers use umask `0002` | `deployment/FR-564`, `deployment/FR-565` |

## Non-Goals

- Changing the shared end state, the test of `deployment/FR-414`, or what `deployment/FR-524` walks below `_loop`.
- Editing `share-only-what-drifted-in-a-loop-host-converge` or `repair-a-shared-tree-in-one-walk-and-write-it-shared`; both are approved.
- Stopping a converge at its budget. The caller's `timeout` stays the caller's; this change only names the task before it fires.
- Reclaiming the caches (`draft/disk-1124`, `coding-loop/FR-817`) or making a build faster.
- Running a converge, changing a host file or permission: a person runs the first measured converge (task 4.2).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: FR-577 to FR-579 are added. They narrow nothing in `deployment/FR-414`, `FR-524` or `FR-564`.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml` (or `account.yml` once `deployment/FR-524` moved it): the share script gets the prune and `timeout`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`: `lagrange_loop_share_seconds`, `lagrange_loop_share_caches`.
- `packages/lagrange_host/priv/ansible/callback_plugins/lagrange_timing.py` (new), `packages/lagrange_host/lib/lagrange_host.ex` (`converge/3` enables it for every run), `packages/lagrange_host/lib/mix/tasks/host.converge.ex` (the closing summary).
- Tests: `packages/lagrange_host/test/loop_host_share_bound_test.exs`, `packages/lagrange_host/test/converge_task_times_test.exs` (new).
- `packages/lagrange_host/README.md`, `packages/lagrange_host/CHANGELOG.md`: the two variables, three environment variables and the record file.

## Consumers

- Every product that converges a host through `mix host.converge` gets the callback and the closing summary. Its output gains `slow:`, `grew:` and `warn:` lines and a summary; the `TASK [` lines and the recap are unchanged, and `--json` output keeps its keys (task 3.1 checks it). The share's skip and bound apply to loop hosts only (role `loop_host`). Escape hatches: `lagrange_loop_share_caches: true`, `LAGRANGE_SLOW_TASK_SECONDS=0` and `LAGRANGE_CONVERGE_BUDGET=0` turn each off.
- Owner: the loop host's converge on 130.17.17.61 and on the 178 check host (read, not touched).

## Metric

| Item | Baseline | Target |
|---|---|---|
| Entries the share reads, 130.17.17.61 | 7,517,889 (MEASURED 2026-11-24), 6 passes | at most 248,609 plus cache roots, 1 pass |
| One pass of the share walk | 1508 s at load 53 to 79 (MEASURED 2026-11-24) | about 50 s (ESTIMATED from 200.6 microseconds per entry) |
| Share task wall time | killed past 5,400 s (MEASURED 2026-11-24) | at most `share_seconds` (900) |
| Converge tasks with a recorded wall time | 0 | all |
| A converge killed by `timeout` with no `slow:` or `warn:` line before it | the 2026-11-24 converge | 0 |
