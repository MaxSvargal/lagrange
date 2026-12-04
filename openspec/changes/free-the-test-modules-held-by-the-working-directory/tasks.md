## 1. The host probe (`lagrange_host`)

- [ ] 1.1 {no-behavior: test fixture speed; assertions unchanged} Record the `Finished in` line of `mix test test/host_probe_loop_units_test.exs test/host_probe_loop_accounts_test.exs test/host_probe_loop_rows_test.exs test/host_probe_loop_source_test.exs --slowest 10` in packages/lagrange_host at an `uptime` load under 12. Then let `Mix.Tasks.Host.Probe.run/2` read `root` with `Keyword.get_lazy(deps, :root, &File.cwd!/0)` as `host.scenarios.ex:29` does, pass `root:` from `HostProbeFixture.probe/4` instead of `File.cd!/2`, and turn the four modules `async: true` with their `# Sync:` lines removed. Verify: the four modules pass `--repeat-until-failure 5` with `--max-cases 6` beside `host_probe_capabilities_test.exs`; `git diff` touches no `assert` line; the `Finished in` lines before and after are in the change's record. Expected: about 80 s of serial time saved. {tokens: 25000}

## 2. The loop task (`lagrange_loop`)

- [ ] 2.1 {no-behavior: test fixture speed; assertions unchanged} Give the root to `Mix.Tasks.Lagrange.Loop.run/1` through the context its `cwd/0` already reads (`lib/mix/tasks/lagrange.loop.ex:653`), through one helper in `test/support/loop_case.ex`, and make each call under the task that reads `File.cwd!/0` take that root. Move `staging_test.exs`, `host_parity_test.exs`, `steward_repos_test.exs`, `parked_slot_test.exs`, `stop_test.exs` and `cli_build_lock_test.exs` to the helper and `async: true`. Verify: each passes `--repeat-until-failure 5` with `--max-cases 6` beside the package's async modules; `git diff` touches no `assert` line; `--slowest 10` before and after is recorded. Expected: about 110 s of their 131 s serial saved. Fault-injection: leave one `File.cwd!/0` read on the task's path. Caught-by: the moved module that reaches it fails when run beside another, reading the other test's tree. {tokens: 40000}
- [ ] 2.2 {no-behavior: test fixture speed; assertions unchanged} After 2.1, move the other modules that change directory only to run the loop task (47 modules, 122 s: the files of `git grep -l "File.cd" -- packages/lagrange_loop/test` that call `Mix.Tasks.Lagrange.Loop.run`), at most ten modules per step. A module that still fails side by side stays `async: false` with a `reason:` naming what it shares. Verify as 2.1 for each step. Expected: about 100 s serial saved. {tokens: 40000}

## 3. Measure

- [ ] 3.1 {no-behavior: measurement} After 1.1 and 2.2, at a load under 12, run `mix gatehouse.durations --serial` and record, with `MEASURED <date>` in `docs/agents/measurements.md`, the sync seconds of `packages/lagrange_loop` and `packages/lagrange_host` beside proposal.md, Metric; lower `hygiene_sync_no_reason` in `packages/lagrange_loop/test.ceiling` to the new count. Verify the row is written and `mix gatehouse.step source_rules` prints no `hygiene_ceiling` line for the package. {tokens: 8000}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate free-the-test-modules-held-by-the-working-directory --strict`. Verify each exits 0. {tokens: 10000}
