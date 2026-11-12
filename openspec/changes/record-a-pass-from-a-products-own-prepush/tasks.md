## 1. Read the alias

- [ ] 1.1 Write `testing/FR-1226/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gate_alias_test.exs`; red while the refusal never reads aliases. Then add `Gatehouse.GateAlias.finding/2` (aliases from `Mix.Project.config()`, the line from `mix.exs`) and use it in `Mix.Tasks.Gatehouse.Passed`. Verify the test file and the `gatehouse.passed` tests. {tokens: 40000}
  Fault-injection: the finding ignores a trailing record step, and then the line number is off by one.
  Caught-by: `packages/gatehouse/test/gatehouse/gate_alias_test.exs`.

## 2. Wrap

- [ ] 2.1 Write `testing/FR-1227/S1` and `S2` first in the same file; red while no wrapper exists. Then add `GateAlias.wrap/2`. Verify the test file. {tokens: 25000}
  Fault-injection: the record step is put first, and then it is dropped.
  Caught-by: `packages/gatehouse/test/gatehouse/gate_alias_test.exs`.

## 3. Warn at setup

- [ ] 3.1 Write `testing/FR-1228/S1` first in the same file; red while setup is silent. Then print the finding in `gatehouse.githooks` and `gatehouse.install`. Verify the test file. {tokens: 25000}
  Fault-injection: the warning is printed for a wrapped alias, and then it makes setup exit 1.
  Caught-by: `packages/gatehouse/test/gatehouse/gate_alias_test.exs`.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate record-a-pass-from-a-products-own-prepush --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
