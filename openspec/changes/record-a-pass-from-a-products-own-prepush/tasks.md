## 1. Read the alias

- [x] 1.1 Write `testing/FR-1226/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gate_alias_test.exs`; red while the refusal never reads aliases. Then add `Gatehouse.GateAlias.finding/2` (aliases from `Mix.Project.config()`, the line from `mix.exs`) and use it in `Mix.Tasks.Gatehouse.Passed`. Verify the test file and the `gatehouse.passed` tests. {tokens: 40000}
  Decision: the finding is `Gatehouse.AliasFinding.finding/2` and reads the parsed `mix.exs`, not `Mix.Project.config()`, because `gatehouse.install` runs `gatehouse.githooks` in the VM whose loaded config predates the aliases it just rewrote; and it lives in `lib/` apart from `Gatehouse.GateAlias`, which a product's `mix.exs` loads from `priv/mix/` before its dependencies compile, as it loads `Gatehouse.GateSlot`.
  Verify: `mix test test/gatehouse/gate_alias_test.exs test/gatehouse/push_record_test.exs` in `packages/gatehouse`, 10 passed.
  Fault-injection: packages/gatehouse/lib/gatehouse/alias_finding.ex -- the finding ignores a trailing record step (3/4 passed), and then the line number is off by one (2/4 passed).
  Caught-by: `packages/gatehouse/test/gatehouse/gate_alias_test.exs`.

## 2. Wrap

- [x] 2.1 Write `testing/FR-1227/S1` and `S2` first in the same file; red while no wrapper exists. Then add `GateAlias.wrap/2`. Verify the test file. {tokens: 25000}
  Decision: `Gatehouse.GateAlias` lives in `packages/gatehouse/priv/mix/gate_alias.exs`, not `lib/`, since a `mix.exs` evaluates its aliases before any dependency compiles; the scenarios run `mix prepush` in a VM of their own with gatehouse on its code path, since a scratch project loaded in the test VM through `Mix.Project.in_project/4` left Mix state that failed `serial_report_test.exs` under `mix gatehouse.handback`.
  Verify: `mix test test/gatehouse/gate_alias_test.exs test/gatehouse/push_record_test.exs` in `packages/gatehouse`, 14 passed on seeds 1 to 4; the whole `packages/gatehouse` suite with `--seed 391355`, 1050 passed.
  Fault-injection: packages/gatehouse/priv/mix/gate_alias.exs -- the record step is put first (S2 fails, 8/9), and then it is dropped (S1 and the dirty-tree test fail, 7/9).
  Caught-by: `packages/gatehouse/test/gatehouse/gate_alias_test.exs`.

## 3. Warn at setup

- [x] 3.1 Write `testing/FR-1228/S1` first in the same file; red while setup is silent. Then print the finding in `gatehouse.githooks` and `gatehouse.install`. Verify the test file. {tokens: 25000}
  Decision: `gatehouse.install` prints the finding through the `gatehouse.githooks` run it already composes after writing the aliases, which reads the written `mix.exs`; install rewrites both gate aliases to `gatehouse.run GATE`, so a warning from install itself would name an alias it just replaced.
  Verify: `mix test test/gatehouse/gate_alias_test.exs test/gatehouse/push_record_test.exs test/gatehouse/githooks_test.exs` in `packages/gatehouse`, 22 passed on seeds 1 and 2.
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.githooks.ex -- the warning is printed for a wrapped alias (8/10), and then it makes setup exit 1 (9/10).
  Caught-by: `packages/gatehouse/test/gatehouse/gate_alias_test.exs`.

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate record-a-pass-from-a-products-own-prepush --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
  Verify: `mix precommit` green, `openspec validate record-a-pass-from-a-products-own-prepush --strict` valid, `mix gatehouse.openspec.ids` 0 collisions, `mix gatehouse.openspec.check` clean.
