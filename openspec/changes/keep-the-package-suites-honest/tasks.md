## 1. Flaky tests

- [x] 1.1 Reproduce first. From `packages/lagrange_engine` with `MIX_DEPS_PATH=../../deps`, run the whole package suite with `--repeat-until-failure 20` and record each failing test and seed. This finds the surface lane's unnamed test too. Then fix `agent_run_stranded_test.exs`, `stage_lease_test.exs` and `compaction_pass_log_test.exs` at their cause (design D1), and allow or stop in tests the boot task that raises `DBConnection.OwnershipError` from `Lagrange.Platform`. Verify the whole suite passes 20 repeats. Oracle: a fix proven by running the test alone passes 15 of 15 on `main` already (MEASURED 2026-11-05), so it proves nothing; a `Process.sleep` or a retry that passes the repeat run is refused by `openspec/config.yaml`'s flake rule.
  Fault-injection: packages/lagrange_engine/test/lagrange/engine/stage_lease_test.exs -- the module's hour-long lease window dropped, so the test config's 300 ms window applies, and a 400 ms pause between the first take and the second, as on a loaded machine
  Caught-by: packages/lagrange_engine/test/lagrange/engine/stage_lease_test.exs -- "a take refuses while another holder's lease is live, and takes a lapsed one" fails at `{:error, :held}`; with the window kept it passes under the same pause
  Fault-injection: packages/lagrange_engine/test/lagrange/engine/agent_run_stranded_test.exs -- the two awaits back on `Task.await/2` with 5 s each, and a 5.2 s pause before the first attempt's strand
  Caught-by: packages/lagrange_engine/test/lagrange/engine/agent_run_stranded_test.exs -- "run concurrently against a live cancellation, exactly one commits" exits in `Task.await/2` after 5000 ms; with `Task.await_many/2` and `:infinity` it passes under the same pause
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/kernel.ex -- `suite/0` without `{:lagrange_model_access, :resume_interrupted_steps?, false}`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/boot_resume_in_suite_test.exs -- "the engine's suite switches the boot resume off", while the boot task logs its connection error from `Lagrange.Platform`
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- `start/1` without `preload()`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/preload_test.exs -- "every module of the kit's application is loaded before a test runs"
  Verified: the whole engine suite passed 20 separate runs with 20 seeds, none failing (`docs/agents/measurements.md`). `compaction_pass_log_test.exs` is `async: false` for the state its comment names, every tenant's idle runs; no injection reproduced its count skew in a single run, so it has no record of its own.
- [x] 1.2 Do the same for `packages/lagrange_kernel`: run its whole suite with `--repeat-until-failure 20`, then fix `product/slug_test.exs`, `http_test.exs` and `accounts/passkey_test.exs` at their cause. Verify the whole suite passes 20 repeats. Oracle: as in 1.1, the test alone is not the oracle; marking a test `async: false` without naming the shared state it touched hides the cause, so the fault-injection record names that state.
  Fault-injection: packages/lagrange_kernel/test/support/named_product.ex -- the lock id back to `{__MODULE__, name}`, which `:global` reads as one requester for every caller of a name
  Caught-by: packages/lagrange_kernel/test/lagrange/product/named_product_test.exs -- "concurrent callers with one new name all get the one module" fails with `CompileError` "cannot compile module"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/http.ex -- `retry: :transient` in `@defaults`
  Caught-by: packages/lagrange_kernel/test/lagrange/http_test.exs -- "nothing is retried by default", and "a service that never answers is one wait of the receive timeout", which counts the connections queued after the request
  Verified: the whole kernel suite passed 20 separate runs with 20 seeds, none failing (`docs/agents/measurements.md`). `TemplateTest` S2 waits on the machine's template role lock (D14) and has no injection: its failure was the wait, not a defect.
- [x] 1.3 Move each wall-clock bound found in a unit test (gatehouse `SourceRulesTest`'s 1 s walk, engine `AdmissionConcurrencyTest`'s quiet-tenant timing) onto a `:benchmark` tier, off without `LAGRANGE_BENCHMARK=1`, run by `mix test.live` (design D4); the unit test keeps a load-independent oracle (the walk's exact listing, the quiet tenant's admission). Verify with `ops/test/benchmark_tier_test.exs` first. Oracle: a bound widened to pass under load still fails at the next load spike, and a test deleted for it loses the claim.
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules.ex -- `find/1` replaced by `Path.wildcard(Path.join(dir, "**"), match_dot: true)`, which follows the looping link
  Caught-by: packages/gatehouse/test/gatehouse/source_rules_test.exs -- "verification/FR-901/S1" lists `tmp/loop/...` beside `packages/x/lib/a.ex`
  Fault-injection: ops/tiers.exs -- no `:benchmark` lane, and the kit registry without the tier
  Caught-by: ops/test/benchmark_tier_test.exs -- "mix test.live runs each suite's benchmarks"
- [x] 1.4 Build `ReportTest`'s 100-commit history with one `git fast-import` instead of a `git commit` per commit, which ran past the 60 s test timeout under load. Oracle: a smaller history passes faster and drops the count the scenario asserts.
  Fault-injection: packages/gatehouse/test/gatehouse/report_test.exs -- 32 library commits imported instead of 33
  Caught-by: packages/gatehouse/test/gatehouse/report_test.exs -- the S3 report reads `{26, 32, 99}` against `{26, 33, 100}`
- [x] 1.5 Keep `mix gatehouse.step <step> --format json`'s stdout to the JSON on a cold build: an alias (`packages/gatehouse/priv/mix/step_alias.exs`, required by the root `mix.exs`) compiles the dependencies with the group leader on stderr, then runs the task (design D5). Oracle: Mix loads a dependency's task only after `deps.loadpaths`, so nothing inside the task can capture that compile.
  Fault-injection: packages/gatehouse/priv/mix/step_alias.exs -- `deps.loadpaths` run without the group leader swap
  Caught-by: packages/gatehouse/test/gatehouse/runners_test.exs -- "a JSON step over a cold dev build keeps the dependency compile off stdout" (`JSON.DecodeError` at the `=` of `==> `)

## 2. Warnings in tests

- [x] 2.1 Write `test/gates/test_warnings_test.exs` first on a fixture package with an unused default, red on `main`. Then pass `--warnings-as-errors` in the gate's test lanes (`Ops.Lanes`, `Ops.PackageTests`) and drop the unused default at `packages/lagrange_kernel/test/lagrange/operators/passkey_test.exs:43`. Verify `testing/FR-1046/S1` and `S2`. Oracle: adding the flag to `compile` only passes S2 and fails S1, because `mix compile` never compiles test files.
  Fault-injection: ops/lib/lanes.ex -- `compiled/1` returns `[]`, so the lanes run `mix test` without `--warnings-as-errors`
  Caught-by: ops/test/gates/test_warnings_test.exs -- "testing/FR-1046/S1 an unused default in a test helper fails the lane, naming file and line" and "a flaky test that passes on its retry does not wash out a warning in another file"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the retry of a failed lane no longer skipped when the log holds a warning (`not warned?/2` dropped)
  Caught-by: ops/test/gates/test_warnings_test.exs -- "a flaky test that passes on its retry does not wash out a warning in another file" (the lane passes as flaky)

## 3. Identity options

- [x] 3.1 Write `flow/identity_defaults_run_test.exs` first: two flows, one with and one without the options, both admitted and run end to end. Verify `engine/FR-573/S1`. Oracle: a test that compares `Info` answers of the two flows passes when a reader bypasses `Info`, so the test compares tenant slot counts and conversation rows of real runs.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/pipelines/read.ex -- the table's `capacity` read with `get_opt/4` and no default instead of `Info.capacity/1`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/flow/identity_defaults_run_test.exs -- "engine/FR-573/S1" sees `while_running: {false, 0}` for the undeclared flow against `{true, 1}`
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/pipelines/read.ex -- `conversation?` read as `get_opt(module, [:identity], :conversation) == true`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/flow/identity_defaults_run_test.exs -- "engine/FR-573/S1" refuses the undeclared flow's threaded run: "runs only in a house tenant"
- [x] 3.2 Add the source rule over `get_opt/4` and `get_entities/2` reads of `conversation` and `capacity` outside `Lagrange.Engine.Pipeline.Info`, with `test/gates/identity_options_test.exs` first. Verify `engine/FR-573/S2`. Oracle: matching the option name as text flags `Info` itself and its docs, so the rule matches the call form and exempts the `Info` module by name.
  Fault-injection: ops/lib/gates/source_rules/identity_options.ex -- `:get_opt` dropped from `@readers`
  Caught-by: ops/test/gates/identity_options_test.exs -- "engine/FR-573/S2 a read of holds_tenant_slot? with get_opt/4 fails naming file and line" and "every bypassing call form is reported, in any package"

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate keep-the-package-suites-honest --strict`.
  Verified: 2026-11-05 after merging `main`, `MIX_ENV=test mix gatehouse.run precommit --all` passed with only report-only warnings, and `openspec validate keep-the-package-suites-honest --strict` reported the change valid. The touched suites passed whole: engine, kernel, hosting, gatehouse, gatehouse_openspec, test_kit and ops.
