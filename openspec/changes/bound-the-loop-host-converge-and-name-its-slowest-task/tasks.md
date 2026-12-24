## 1. The share skips caches and stops at a bound (target: one pass of at most 248,609 entries, task time at most 900 s)

- [ ] 1.1 Write `deployment/FR-577/S1` and `S2` first in `packages/lagrange_host/test/loop_host_share_bound_test.exs`, a fixture converge in the way of `loop_host_no_change_test.exs` (rows `demo` and `fresh`, a pool user `{user: dev2}`), with a checkout holding `_build/dev/lib/x/ebin/x.beam`, `deps/y/z.ex`, `node_modules/m/i.js` (files `0644`, the three directories `0755` in the account's group), `lib/a.ex` at `0644`, and a `find` wrapper first on the account's `PATH` that logs its arguments and execs the real `find`. Both are red on the base, which reads the three files and repairs them. Then add the prune of design D1 to the sharing script, wherever `deployment/FR-524` and `deployment/FR-564` placed it, and `lagrange_loop_share_caches` (default `false`) in `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`. {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_share_bound_test.exs test/loop_host_no_change_test.exs test/loop_host_pool_test.exs` green; `deployment/FR-414/S3` stays green.
  Fault-injection plan: (a) prune placed before the unshared test: S1 fails, the cache roots stay `0755`; (b) prune on `_build` only: S1 fails on the `deps` and `node_modules` files read by the wrapper's log; (c) `share_caches` ignored: S2's second run leaves the cache files at `0644`; (d) prune every directory named `lib`: S2 fails, `lib/a.ex` stays `0644`.
  Fault-injection: the prune moved in front of the unshared test, so a cache root is skipped untested
  Caught-by: `deployment/FR-577/S1`, `deployment/FR-577/S2`

- [ ] 1.2 After 1.1, write `deployment/FR-577/S3` first in `loop_host_share_bound_test.exs`, with `lagrange_loop_share_seconds: 2` and a `find` wrapper that sleeps 5 s. It is red on the base, where the task waits the 5 s and no warning exists. Then run the walk under `timeout` with the variable and print the `warning:` of design D2, keeping the play's `failed=0`. {after: 1.1} {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_share_bound_test.exs test/loop_host_checkouts_test.exs` green.
  Fault-injection plan: (a) the `timeout` removed: S3 fails on the task's wall time; (b) a non-zero `timeout` exit left to fail the play: S3 fails on `failed=0`; (c) the warning printed also when the walk finishes in time: S1 fails on a spurious `warning:`.
  Fault-injection: the exit status of `timeout` returned to the play, so a stopped walk fails it
  Caught-by: `deployment/FR-577/S3`

## 2. Record each task's wall time and name a slow one (target: every converge task has a line)

- [ ] 2.1 Write `deployment/FR-578/S1` and `S2` first in `packages/lagrange_host/test/converge_task_times_test.exs`, with a fixture play of three `command` tasks (`true`, `sleep 2`, `true`) run through `LagrangeHost.converge/3` and `ansible-playbook` on `localhost`, the record file in the test's own tmp dir through `LAGRANGE_TASK_TIMES`, and for S2 a `sleep 6` task with `LAGRANGE_SLOW_TASK_SECONDS=2` and each output line stamped as it arrives. Both are red on the base: no record, no `slow:`. Then add `callback_plugins/lagrange_timing.py` by design D3 (record, the `slow:` thread, the closing table) and enable it in `LagrangeHost.converge/3` for every run, joined with `lagrange_check` when `--check` is on. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/converge_task_times_test.exs test/host_converge_tags_test.exs test/release_env_preflight_test.exs` green.
  Fault-injection plan: (a) the `slow:` line printed in `v2_runner_on_ok` only: S2 fails, the line comes after the task ends; (b) the record written only for changed tasks: S1 counts 1 line, not 3; (c) the callback enabled only with `--check`: S1 finds no record; (d) a record write error raised: a case in S1 with an unwritable path expects `failed=0` and one warning.
  Fault-injection: the slow line printed when the task ends, not while it runs
  Caught-by: `deployment/FR-578/S2`

## 3. Name growth and warn before the budget (target: no converge killed without a prior named line)

- [ ] 3.1 After 2.1, write `deployment/FR-579/S1` and `S2` first in `converge_task_times_test.exs`: S1 with a record whose last run holds task `T` at 3 s and a play whose `T` runs 7 s with `LAGRANGE_GREW_SECONDS=2` (and a second task at 3 s then 4 s that must not print `grew:`); S2 with tasks of 3 s each and `LAGRANGE_CONVERGE_BUDGET=10`. Both are red on the base. Then add the `grew:` and `warn:` of design D3 to the callback. Also run `mix host.converge --json` of the fixture and assert its keys are those of the base. {after: 2.1} {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/converge_task_times_test.exs test/host_converge_tags_test.exs` green.
  Fault-injection plan: (a) the ratio test `>= 2 x` replaced by `> 1 x`: S1 prints `grew:` for the 3 s to 4 s task; (b) the warn printed on every tick past 80%: S2 counts more than one `warn:` line; (c) the budget stops the converge: S2 fails on exit 0.
  Fault-injection: the 80% warning printed at every second instead of once
  Caught-by: `deployment/FR-579/S2`

## 4. Name it and run it once on the host

- [ ] 4.1 One line each in `packages/lagrange_host/README.md` and `packages/lagrange_host/CHANGELOG.md` for `lagrange_loop_share_seconds`, `lagrange_loop_share_caches`, `LAGRANGE_SLOW_TASK_SECONDS`, `LAGRANGE_GREW_SECONDS`, `LAGRANGE_CONVERGE_BUDGET` and the record file `_build/converge/task-times.jsonl`, with defaults and off values. Verify: `git grep -n "lagrange_loop_share_seconds" -- packages/lagrange_host/README.md packages/lagrange_host/CHANGELOG.md` lists both files. {after: 3.1} {no-behavior: docs} {tokens: 4000} {tier: standard}
- [ ] 4.2 After this change and `share-only-what-drifted-in-a-loop-host-converge` and `repair-a-shared-tree-in-one-walk-and-write-it-shared` land, a person runs `mix host.converge --host dev-server --tags loop_host` twice on 130.17.17.61 and records in `docs/agents/measurements.md` as MEASURED: the sharing task's wall time each time from the record file, the entries read (one pass of `find ... | wc -l`), the `slow:` and `grew:` lines seen, and the converge total, against 1508 s per pass and 7,517,889 entries of design.md, Evidence. Verify the row names the host, the date, both times and the load. {after: 4.1} {no-behavior: a measurement; the logic is graded by 1.1 to 3.1} {tokens: 8000} {tier: standard}
