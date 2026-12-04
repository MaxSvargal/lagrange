## Context

The sharing task (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:136`) runs as the loop owner through `lagrange-as`. Its script takes `$shared` as its third argument, `{{ lagrange_repo_path | dirname }}` (`repo.yml:170`), and `$repo` as the fourth. For the owner's default row, `lagrange_repo_path` is `~/loops/<name>` (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml:5`), so `$shared` is `~/loops`: both checkouts, the loop root `_loop` (accounts, gates, proofs, slots, turns, warm, worktrees), the watch views `<checkout>.loop`, and loose files. The script's `find` guard carries the union of the `deployment/FR-414` tests with `-print -quit` (`repo.yml:150`); when it prints anything, five more `find ... -exec chgrp|chmod` passes read the same tree (`repo.yml:151-155`). `-user "$me"` filters what is acted on, not what is read, so every inode is visited.

Two approved, unbuilt changes already reshape this: `share-only-what-drifted-in-a-loop-host-converge` (`deployment/FR-524`: once per account, two levels deep below `_loop` and `<checkout>.loop`) and `repair-a-shared-tree-in-one-walk-and-write-it-shared` (`deployment/FR-564`: guard and repairs in one walk). Together they turn "6 passes over 7.5 M entries" into "1 pass over about 0.5 M". This change adds the three levers they do not have: skip rebuildable caches inside the checkouts, a time bound on the task, and a record of every task's time with a name for the slow one.

## Evidence

MEASURED 2026-11-24, 130.17.17.61 (16 cores), as `dev2` reading `/home/dev1/loops` read-only, `sudo -n nice -n 19 ionice -c3 find /home/dev1/loops -printf '%u\t%y\t%P\n'` piped to `awk` that counts by path class (one pass, script `~/orch/lgshare-scripts/walk.sh`, raw output `~/orch/lgshare-1124.walk.txt`). Start 06:51:33 MSK at load 53.40, end 07:16:41 at load 78.79, other converge and gate work running on the host throughout.

| What | Figure |
|---|---|
| One pass, wall time | 1508 s (25 min 8 s), about 200.6 microseconds per entry |
| Entries under `/home/dev1/loops` | 7,517,889 (1,111,541 directories, 17,099 links; 7,357,290 owned by `dev1`) |
| Entries with a `_build`, `deps` or `node_modules` path component | 4,841,253 = **64.4%** |
| Under `_loop` (all classes) | 6,863,154 = 91.3%: `slots` 2,738,960 cache + 382,525 other; `worktrees` 1,534,491 cache + 1,959,807 other; `warm` 220,609 cache + 22,751 other; `gates` 3,308; `accounts` 689 |
| Watch views `resher.loop`, `lagrange.loop` | 168,253 |
| Outside `_loop` and the views (the two checkouts and loose files) | 486,482: 237,873 in caches, **248,609** other (`lagrange` 230,027, `resher` 16,094, `logs` 2,365, rest under 100 each) |

Derived, ESTIMATED from the 200.6 microseconds per entry (a walk under this load; the 2026-11-23 walks of the owner-owned scope took 424 to 611 s at load 45 to 55 without `ionice`):

- Today's task, guard plus five passes when the guard fires: 6 x 1508 s = 9,048 s, over the 5,400 s of the caller's `timeout`. This matches the converge being killed inside this task.
- After `deployment/FR-524` and `FR-564` are built, one pass over the 486,482 entries outside `_loop` and the views, plus the two-level checks of the loop trees: about 98 s.
- After this change's skip of `_build`, `deps` and `node_modules` in the checkouts: 248,609 entries plus a few hundred cache roots, about 50 s. That is 49% fewer entries than the walk after `FR-524` alone.

Not measured: the time of the full converge's other tasks. The brief's converge was killed in the sharing task, so tasks after it never ran; the record of `deployment/FR-578` is what gives their times from the next converge.

## Decisions

### D1. Test the cache root, do not read below it (FR-577)

The walk puts a prune of directories named `_build`, `deps` or `node_modules` in front of the union test, and the repair of `deployment/FR-564` still applies to the pruned directory itself:

```
find "$shared" -user "$me" ! -type l \( <FR-414 union> \) -exec <repair> {} +  # one walk
        # with: \( -type d \( -name _build -o -name deps -o -name node_modules \) -prune \)
        # placed so the directory is tested (and printed) before -prune stops the descent
```

Exact order is task 1.1's: the prune applies to the directory after its own test, so the cache root is still repaired (`chgrp`, `g+u`, `g+s`) and its contents are not read. Options: (a) skip caches entirely; (b) test the root only; (c) share the caches by a repair at creation. Chosen (b) with (c) as the reason it is safe: every `_build` and `deps` below a checkout is created by the loop owner's unit (`UMask=0002`) or by the setup run through `lagrange-as` (umask `0002` after `deployment/FR-565`), inside a set-group-ID root, so each entry is born in the loop group with the group bits its owner has. (a) leaves the root unshared, so a pool user could not enter it. A cache entry that still drifts (a hand build with umask `0022`) is read by the pool user and only a write to that entry fails; a pool user's turn runs in its own slot or worktree and builds there, not in the owner's checkout caches.

Names are the three the loop's tools regenerate: `_build` (mix), `deps` (mix deps.get) and `node_modules` (npm). `.git` stays walked because `core.sharedRepository` needs it (`repo.yml`, the `git config` line after the walk). A host that wants caches walked sets `lagrange_loop_share_caches: true`, which drops the prune.

Rejected: pruning by size or by age. A walk that must `stat` to decide whether to read is the cost being removed.

### D2. A bound the walk cannot pass (FR-577)

The `find` runs under `timeout --signal=TERM "$limit"`, where `$limit` is `lagrange_loop_share_seconds` (default 900, a 20th of the 5,400 s the owner gave the converge, and about 18 times the 50 s estimate). The script then prints `warning: the share of $shared stopped after $limit s at $last`, with the last path `find` printed if it printed any. The play treats the warning as `deployment/FR-526` treats a failed repair: the task ends `ok` or `changed` with a warning and the play goes on. With the walk repairing as it reads (`deployment/FR-564`), nothing it already did is undone, and the next converge reads again from the top. Without a bound, a host whose tree grows past the target returns to this failure; with it, the task costs at most 900 s and says so.

Rejected: `async` with `poll` on the task. It leaves the walk running after the play ends, which adds load to a host that is already at load 50 to 110.

### D3. One callback, always on (FR-578, FR-579)

`packages/lagrange_host/priv/ansible/callback_plugins/lagrange_timing.py` is a notification callback with `CALLBACK_NEEDS_ENABLED = True`. `LagrangeHost.converge/3` sets `ANSIBLE_CALLBACK_PLUGINS` and adds `lagrange_timing` to `ANSIBLE_CALLBACKS_ENABLED` for every run, not only `--check` (`packages/lagrange_host/lib/lagrange_host.ex:293-299` sets it for a check only), joined with `lagrange_check` by a comma when both apply. Ansible's own `ansible.posix.timer` and `profile_tasks` print after a task ends and keep nothing for the next run, so neither names a task that never ends.

- `v2_runner_on_start` notes the task's start. A daemon thread of the callback wakes every second, and for any task started more than `LAGRANGE_SLOW_TASK_SECONDS` ago prints `slow: ROLE : TASK has run N s` through the callback's `_display`, once at the threshold and once at each multiple. The controller's linear strategy runs in one process, so the thread sees every running task.
- `v2_runner_on_ok`, `_failed` and `_skipped` write `{run, host, role, task, seconds, changed}` to `LAGRANGE_TASK_TIMES` (default `_build/converge/task-times.jsonl` under the product root, set by `converge/3`). `run` is the start time of the converge.
- At `v2_playbook_on_stats`: the ten slowest tasks of the run and the total.
- At task start, the callback reads the file once and keeps the newest earlier run's seconds per `host + role + task`; at task end it prints `grew: ROLE : TASK N s, was M s` when N is at least twice M and at least `LAGRANGE_GREW_SECONDS` (default 60) more.
- At the first second past 80% of `LAGRANGE_CONVERGE_BUDGET` the thread prints one `warn: converge at N s of B s` line naming the running task and the three slowest tasks so far.

A file that cannot be read or written warns once and never fails the converge. The file is append-only; `converge/3` truncates the file to its last 5,000 lines at start so it cannot grow without bound.

Rejected: writing the timing in Elixir from the stream of `Report.stream`. It sees only output lines, and the output of a long task is silent, which is the failing case.

## Reuse record

- The union test of `deployment/FR-414` and the one-walk repair of `deployment/FR-564`, unchanged.
- The fixture converge and `find` wrapper of `loop_host_no_change_test.exs` and `loop_host_case.ex`.
- The callback plug-in directory and `ANSIBLE_CALLBACK_PLUGINS` wiring of `lagrange_check`.

## Enforcement

- `deployment/FR-577/S1` to `S3` in `packages/lagrange_host/test/loop_host_share_bound_test.exs`.
- `deployment/FR-578/S1`, `S2` and `deployment/FR-579/S1`, `S2` in `packages/lagrange_host/test/converge_task_times_test.exs`.

## Risks / Trade-offs

- **A cache entry that drifts stays drifted.** Mitigation: `lagrange_loop_share_caches: true`; the cache root and everything outside it keep the walk; the loop's writers create shared entries (`deployment/FR-565`).
- **The bound hides an unfinished repair.** The warning names the path reached, and the next converge goes on; a repair that never finishes shows as a `warning:` on every converge, which `grew:` and the record make visible.
- **A thread in a callback.** It only reads its own dictionary of running tasks and writes display lines; a failure in it is caught and warns once.
- **Order with the approved changes.** If `deployment/FR-524` and `FR-564` have landed, task 1.1 edits the script where they placed it. If this change lands first, the script is still in `repo.yml` and the prune and bound apply to the six-pass script as well.
