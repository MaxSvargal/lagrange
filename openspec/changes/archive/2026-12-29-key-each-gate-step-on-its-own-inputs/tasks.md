## 1. Baseline and causes

- [x] 1.1 Measure the tick-only commit (one line of a `tasks.md`) and a one-file `lib/` edit, three runs each, with the load average; write them MEASURED under "Commit gate" in `docs/agents/measurements.md`; verify the heading holds the new rows with a date and a load. {no-behavior: a measurement} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 1.2 Measure `registries` peak memory cold (no cache file), warm in its own root, and in a clone of a warm `_build`, three runs each; write them MEASURED; verify the clone row is near the cold row, which confirms the cause of `gates/FR-034`. {no-behavior: a measurement}
- [x] 1.3 Read the `application_controller` queue (`Process.info(pid, :message_queue_len)`) in a `pubsub_check` run under load, or record why it cannot be read; write the finding in design "Context". {no-behavior: a measurement}

## 2. Declared inputs

- [x] 2.1 Write `gates/FR-030/S1` to `S5` first, then add `reads:` and `tree:` to `Gatehouse.Step` and read them in `Gatehouse.StepKey`; verify those scenarios and `step_key_test.exs`; oracle: dropping the path-only globs from the key fails S3.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/step_key_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/step_key.ex -- the path-only globs of `reads:` left out of the key
  Caught-by: packages/gatehouse/test/gatehouse/step_key_test.exs -- gates/FR-030/S3
- [x] 2.2 Write `gates/FR-031/S1` to `S4` first, then declare the inputs of the eight steps in `Ops.Gates`, each naming every file its check opens; run the key-miss oracle (`testing/FR-1187`) on each; verify the scenarios.
  Verify: `cd ops && mix test test/ops/gates_inputs_test.exs`; the key-miss oracle (`testing/FR-1187`) on the eight steps
  Fault-injection: ops/lib/gates.ex -- sobelow declared without its `lib/` content glob
  Caught-by: ops/test/ops/gates_inputs_test.exs -- gates/FR-031/S2

## 3. The check

- [x] 3.1 Write `gates/FR-032/S1` to `S5` first, then add the `step_inputs:` rule to `Gatehouse.Table`, `ops/baselines/step_inputs.tsv` with owner and end date per row, and the `.gatehouse.exs` section; verify the scenarios and `mix gates.check`.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/table_step_inputs_test.exs` (6 passed); `mix gates.check` exit 0 (2026-11-18, lane/speed-step-keys)
  Fault-injection: packages/gatehouse/lib/gatehouse/table.ex -- the stale-row rule left out of `undeclared/2`
  Caught-by: packages/gatehouse/test/gatehouse/table_step_inputs_test.exs -- gates/FR-032/S3 (1 of 6 red)

## 4. The two flakes

- [x] 4.1 Write `gates/FR-033/S1` to `S3` first, then rerun once in `Gatehouse.Gates.raced/2` on a timed-out call to `:application_controller`, with `catch :exit`; verify the scenarios.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/gates_test.exs test/gatehouse/build_race_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `controller_timeout?` always false
  Caught-by: packages/gatehouse/test/gatehouse/gates_test.exs -- gates/FR-033/S1 and S2 (2 of 26 red)
- [x] 4.2 Write `gates/FR-034/S1` to `S4` first, then add the portable scan to `Gatehouse.SourceCache` and use it in `Gatehouse.Registries.Source.facts`; verify the scenarios and `verification/FR-902`.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/source_cache_test.exs test/gatehouse/registries_test.exs`; `mix gatehouse.step registries` green on a warm cache
  Fault-injection: packages/gatehouse/lib/gatehouse/source_cache.ex -- the portable key built on the path, not the content hash
  Caught-by: packages/gatehouse/test/gatehouse/source_cache_test.exs -- gates/FR-034/S1

## 5. Close

- [x] 5.1 Measure the tick-only commit again and `pubsub_check` failures over a day; write both MEASURED; verify the tick row is below the 1.1 row. {no-behavior: a measurement} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 5.2 Run `openspec validate key-each-gate-step-on-its-own-inputs --strict`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `mix precommit`; verify each is green. {no-behavior: a gate run}
