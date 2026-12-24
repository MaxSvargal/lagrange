## 1. The pipelined next train (`coding-loop/FR-1582`)

- [ ] 1.1 Write `coding-loop/FR-1582/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_pipe_test.exs` (`async: true`, a tmp repository with real branches, the gate and the push stubbed through the step runner, a temporary queue store); all red on the base, where a live flight blocks every other prepush. Then give the flight record a next slot with a base sha (design D1), form the next train on the flight's `land/` tip, and make the runner's push wait for the base in the base branch. Needs the accepted spec change request on `coding-loop/FR-848` (proposal.md). Fault-injection plan: push before the flight landed; S1 sees main without the flight. Second: judge a void train's red; S2 finds a hold. Third: judge a red next train while the flight runs; S3 bisects early. Fourth: start a third prepush; S4 sees three. Oracle: a lander that never starts a second prepush passes S3 and S4 and fails S1. {tokens: 70000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_pipe_test.exs` green; S1 to S4 red on the base.

## 2. Parallel halves (`coding-loop/FR-1583`)

- [ ] 2.1 After 1.1, write `coding-loop/FR-1583/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_halves_test.exs`; red on the base, where halves run one after another. Then put both halves in the two slots (design D2). Fault-injection plan: run the halves in sequence; S1 sees no overlap. Second: land the second green half without requeue; S2 finds a non-fast-forward push. Third: hold both entries of a red half; S1's variant holds an innocent one. Oracle: a bisection that gates one half only passes S2 and fails S1. {tokens: 50000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_halves_test.exs` green; S1 and S2 red on the base.

## 3. The capacity guard (`coding-loop/FR-1584`)

- [ ] 3.1 After 1.1, write `coding-loop/FR-1584/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_guard_test.exs` with a stubbed host reading; red on the base, where no guard exists. Then add the guard of design D3 and read `land: [gate_vms:]` in `Gatehouse.Config`. Fault-injection plan: treat a failed reading as room; S2 starts the second prepush. Second: read before the first prepush; S2's quiet case sees a reading. Third: log the reason on every tick; S1 sees more than one line. Fourth: lower the ceiling instead of reading it; S1 finds the value changed. Oracle: a guard that always refuses passes S1 and fails the first-prepush case. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_guard_test.exs` green; S1 and S2 red on the base.

## 4. Red classes (`coding-loop/FR-1585`)

- [ ] 4.1 Write `coding-loop/FR-1585/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_red_class_test.exs` with one fixture gate log per class and a base learned from a second train; red on the base, where a red line has no class. Then add the classifier and `mix gatehouse.land status --reds`. Fault-injection plan: class every non-zero exit `harness`; S1 mislabels the test failures. Second: call a test `flaky` when it failed alone once; S1's real log is `flaky`. Third: take the base ledger for any test name containing the failing name; S1's real log is `base`. Fourth: count by day only; S2 lacks the repository split. Oracle: a classifier that returns `real` for everything passes the real case and fails the other three. {tokens: 40000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_red_class_test.exs` green; S1 and S2 red on the base.

- [ ] 4.2 {no-behavior: measurement} After 1.1 to 4.1 are on main, read three days of `flight` rows and `status --reds`, record them in design.md, Evidence with `MEASURED <date>`, and check the targets. {tokens: 8000} {tier: standard}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `openspec validate pipeline-the-next-train-behind-the-one-in-flight --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {tokens: 10000} {tier: standard}
