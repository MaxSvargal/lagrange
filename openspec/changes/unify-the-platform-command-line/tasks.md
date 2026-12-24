## 1. Fixes, ranked by operator pain

- [ ] 1.1 Write `coding-loop/FR-335/S1` and `S2` first in `packages/lagrange_loop/test/mix/tasks/loop_inbox_read_test.exs`; red with the forced checkout. Then read the tree through `git show`/`git archive`, pass the host profile, and move `Inbox.withdraw` into the watch tick. Record the server wall time as `MEASURED` in the repository's measurements file. Verify the test file and, on the server, `time mix lagrange.loop inbox` under the recorded ceiling. {tokens: 90000} {tier: standard}
  Fault-injection: restore `Watch.view` in `inbox/0`; S1 finds a written event.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_inbox_read_test.exs`.
- [ ] 1.2 Write `coding-loop/FR-336/S1` first in `packages/lagrange_loop/test/mix/tasks/loop_status_read_test.exs`. Then remove `Inbox.withdraw` from `status/2`. Verify the file. {tokens: 30000} {tier: standard}
  Fault-injection: call `withdraw` in `status/2`; S1 sees a new event.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_status_read_test.exs`.
- [ ] 1.3 Write `coding-loop/FR-337/S1` and `S2` first in `packages/lagrange_loop/test/mix/tasks/loop_flags_test.exs`. Then give each subcommand its flag list and run `app.config` only for `run`, `watch`, `plan` and `rehearse`. Verify the file and `mix lagrange.loop roadmap` without a database. {tokens: 80000} {tier: standard}
  Fault-injection: restore the shared `@switches`; S1 accepts `--interval` on `status`.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_flags_test.exs`.
- [ ] 1.4 Write `verification/FR-1199/S1` and `deployment/FR-353/S1` first in `packages/lagrange_host/test/mix/tasks/host_flags_test.exs` and `packages/gatehouse/test/mix/tasks/gatehouse_step_flags_test.exs`. Then switch `host.status`, `host.rollback`, `host.run`, the other `host.*` tasks and `gatehouse.step` to `OptionParser.parse!` with exit 64 and a usage line. Verify both files. {tokens: 70000} {tier: standard}
  Fault-injection: keep `OptionParser.parse` in `host.rollback`; S1 rolls back the default host.
  Caught-by: `packages/lagrange_host/test/mix/tasks/host_flags_test.exs`.
- [ ] 1.5 Write `verification/FR-1198/S1` and `S2` and `coding-loop/FR-338/S1` first in `packages/gatehouse/test/gatehouse/cli_test.exs`. Then add `Gatehouse.Cli` (`--by`, `--base`, `--host`, `--json`) and use it in `approve`, the loop CLI (`:319`, `:407`) and the host tasks. Verify the file. {tokens: 80000} {tier: standard}
  Fault-injection: map an unknown `--by` to `person` in the parser; S1 exits 0.
  Caught-by: `packages/gatehouse/test/gatehouse/cli_test.exs`.
- [ ] 1.6 Write `coding-loop/FR-339/S1`, `S2` and `verification/FR-1199/S2` first in `packages/lagrange_loop/test/mix/tasks/loop_approve_commit_test.exs`. Then make commit the default of both approve commands with `--no-commit`, and name the commit of `priority` in its shortdoc and output. Verify the file and the approve tests of `gatehouse_openspec`. {tokens: 60000} {tier: standard}
  Fault-injection: leave `gatehouse.openspec.approve` without a default commit; S1 finds no commit.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_approve_commit_test.exs`.
- [ ] 1.7 Write `verification/FR-1197/S1` and `S2` and `deployment/FR-353/S2` first in `packages/lagrange_host/test/mix/tasks/host_dry_run_test.exs`. Then make `host.converge --dry-run` print the plan and run nothing (the `--check` run stays under `--check`), and add the read-only check to the tasks' test template. Verify the file. {tokens: 60000} {tier: standard}
  Fault-injection: run `ansible-playbook --check` under `--dry-run`; S2 sees the process start.
  Caught-by: `packages/lagrange_host/test/mix/tasks/host_dry_run_test.exs`.
- [ ] 1.8 Write `deployment/FR-354/S1` and `S2` first in `packages/lagrange_host/test/lagrange_host/prepush_script_test.exs`. Then change `lagrange-prepush`: if the unit is active print it and exit 0 before the `rm -f`; own errors exit 64 to 69; add `--list` and lookup of `--wait`/`--cancel` by branch. Grep the platform, roles and docs for callers of exit code 2 first and record the result. Verify the file. {tokens: 70000} {tier: standard}
  Fault-injection: restore `rm -f "$log" "$done_file"` before the active check; S1 finds the log gone.
  Caught-by: `packages/lagrange_host/test/lagrange_host/prepush_script_test.exs`.
- [ ] 1.9 Write `verification/FR-1196/S1` and `S2` and `verification/FR-1202/S1` and `S2` first in `packages/gatehouse_openspec/test/mix/tasks/cli_names_test.exs`. Then add `mix gatehouse.openspec.cli_names` (names against the table, migration list, shims due, product alias shadowing a platform task, alias steps against `gates:`), warning for a product until it opts in. Re-read RESHER `mix.exs:212-262` and `tools/mix/tasks/openspec.ash.sync.ex` and record them in the task's hand-back. The alias recording part is `record-a-pass-from-a-products-own-prepush`. Verify the file. {tokens: 100000}
  Fault-injection: skip the `gates:` comparison; S2 passes.
  Caught-by: `packages/gatehouse_openspec/test/mix/tasks/cli_names_test.exs`.

## 2. Simplify

- [ ] 2.1 Write `coding-loop/FR-340/S1` first in `packages/lagrange_loop/test/mix/tasks/loop_pause_target_test.exs`. Then add `pause|resume [all|staging|unprioritized|stream:N|change:N]` over `Hold.target`; the old flags are shims. Verify the file. {tokens: 60000} {tier: standard}
  Fault-injection: parse `stream:3` as `change:3`; S1 lifts nothing.
  Caught-by: `packages/lagrange_loop/test/mix/tasks/loop_pause_target_test.exs`.
- [ ] 2.2 Write `verification/FR-1200/S1` and `S2` first in `packages/gatehouse/test/mix/tasks/shim_test.exs`. Then add the shim mechanism (`Gatehouse.Cli.Shim`: same work, same exit code, new name on stderr, release in the moduledoc) and fold `gatehouse.openspec.bytes`, `ids`, `lock`, `archive_index` and `registries` into `gatehouse.step NAME`, and `passed`, `passed.import`, `passed.record` into one task. Docs, roles and the skill switch to the new names in this task. Verify the file. {tokens: 120000} {tier: standard}
  Fault-injection: a shim exits 0 on a finding; S1 sees a different code.
  Caught-by: `packages/gatehouse/test/mix/tasks/shim_test.exs`.
- [ ] 2.3 Write `verification/FR-1201/S1` first in `packages/gatehouse/test/mix/tasks/inbox_report_test.exs`. Then make one inbox (`openspec.inbox`), one metrics report (`gatehouse.metrics`) and one roadmap (`openspec.roadmap`), the old names as shims. Depends on 1.1. Verify the file. {tokens: 100000} {tier: standard}
  Fault-injection: drop the `needs_person` rows from the one inbox; S1 lacks the row.
  Caught-by: `packages/gatehouse/test/mix/tasks/inbox_report_test.exs`.
- [ ] 2.4 Write the rename of `lagrange_gen.gen.*` and `lagrange_gen.new` to `lagrange.gen.*` as `verification/FR-1196/S2` rows in `cli_names_test.exs`, then rename with shims. Verify the file and that a generated app still compiles. {tokens: 60000}
  Fault-injection: omit one shim; the migration-list check fails.
  Caught-by: `packages/gatehouse_openspec/test/mix/tasks/cli_names_test.exs`.
- [ ] 2.5 Write `verification/FR-1203/S1` first in `packages/gatehouse_openspec/test/mix/tasks/cli_names_callers_test.exs`. Then add `cli_names --callers NAME`, run it for `gatehouse.openspec.person`, `lagrange.install`, `lagrange_platform.install`, `host.gateway`, `gatehouse.sobelow.migrate`, `gatehouse.debt.init`, `lagrange_billing.upgrade` and `lagrange_storage.upgrade` over the platform, roles, docs and the products' `mix.exs`, and remove only those with no caller; record each result. Verify the file. {tokens: 70000}
  Fault-injection: skip the roles directory in the search; S1 misses the caller.
  Caught-by: `packages/gatehouse_openspec/test/mix/tasks/cli_names_callers_test.exs`.

## 3. Documentation and gates

- [ ] 3.1 State the convention table, flag convention and exit codes in `packages/gatehouse/usage-rules.md` and the lane skill as one line each, pointing to `design.md`. {no-behavior: documentation of the tasks above} {tokens: 30000} {tier: standard}
- [ ] 3.2 Run `openspec validate unify-the-platform-command-line --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit` (the server batch runs the last). Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
