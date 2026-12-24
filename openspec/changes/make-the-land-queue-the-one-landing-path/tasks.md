## 1. One priority (`coding-loop/FR-1966`)

- [x] 1.1 Write `coding-loop/FR-1966/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_urgent_test.exs` over entry maps (`async: true`); S1 and S2 are red on the base, where `Train.pick/2` sorts approvals first and `Train.due?/3` waits the settle window. Then make `Train.pick/2` take urgent entries only while one is queued, `Train.due?/3` due at once for an urgent entry, and `Land.enqueue/3` store `"priority"` from `:priority`.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_urgent_test.exs test/gatehouse/open_spec/land_train_test.exs` green; S1 and S2 red on the base.

- [x] 1.2 After 1.1, add `--urgent`, `--grant ID` and `--reason TEXT` to `mix gatehouse.land enqueue` (`Gatehouse.OpenSpec.Land.command/3`), refusing `--urgent` without a grant the grants table holds for `hotfix`, with a test in `land_urgent_test.exs`.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_urgent_test.exs` green.

## 2. One check policy (`coding-loop/FR-1967`)

- [x] 2.1 Write `coding-loop/FR-1967/S1` and `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_policy_test.exs` with scripted `:prove`, `:land` and `:after` functions; S1 is red on the base, where `Train.drain/3` takes no `:after`. Then read `check`, `prove` and `base_red` in `Train.settings/1` and call `:after` with each landed batch when `prove` is `:after`.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_policy_test.exs test/gatehouse/open_spec/land_train_split_test.exs` green; S1 red on the base.

- [ ] 2.2 After 2.1 and `keep-one-train-in-flight` task 1.1, write `coding-loop/FR-1967/S2` first in `land_policy_test.exs` over a tmp heavy-run queue; then the lander's `:after` queues the prove of `main` as a ticket of class `main` keyed by the repository, superseding a queued older one. {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_policy_test.exs` green; S2 red on the base.

## 3. One record of main (`coding-loop/FR-1968`)

- [x] 3.1 Write `coding-loop/FR-1968/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_main_record_test.exs`; S1 is red on the base, where a base red reruns and holds. Then add `Gatehouse.OpenSpec.Land.Main` (read and write `main.json` in the store directory) and the `{:land, entries}` plan of `Split.red/3` under `base_red: :land`, with `drain/3` landing such a batch and noting `base_red` on it.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_main_record_test.exs test/gatehouse/open_spec/land_train_split_test.exs` green; S1 red on the base.

- [x] 3.2 After 3.1, write `coding-loop/FR-1968/S4` first in `land_main_record_test.exs`; then `Land.Main.write/2` returns `:opened`, `:kept` or `:closed` (built with 3.1), and the train's tick (`packages/lagrange_loop/lib/lagrange/loop/train.ex`) opens and closes the `main-red:REPO` alert item of `coding-loop/FR-1617` from it.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_main_record_test.exs` green; S4 red on the base.

## 4. A red main names its batch (`coding-loop/FR-1969`)

- [x] 4.1 After 3.1, write `coding-loop/FR-1969/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_main_culprit_test.exs` over a fixture land log and a scripted test runner; red on the base. Then add `Land.Main.suspects/2` and `Land.Main.culprit/3` (design D4) and the `fixforward:REPO:BRANCH` item.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_main_culprit_test.exs` green; S1 and S2 red on the base.

## 5. One seat order (`coding-loop/FR-1970`)

- [x] 5.1 Write `coding-loop/FR-1970/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_class_test.exs` over the lane gate's sandbox; red on the base. Then add `--class` and `--urgent` to `lagrange-lane-gate`'s claim order (design D5), and drop the `hotfix/NAME` ref rule of `deployment/FR-1685` from the draft that holds it.
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_class_test.exs` green (on 178).

## 6. The bridge only shrinks (`coding-loop/FR-1971`)

- [ ] 6.1 After `land-every-branch-through-a-platform-train-queue` task 1.2, write `coding-loop/FR-1971/S1` and `S2` first in `packages/gatehouse/test/gatehouse/source_rules/bridge_lines_test.exs`; red on the base. Then add the rule to `Gatehouse.SourceRules` and `ops/baselines/bridge_lines.ceiling` with the tracked script's line count. {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/source_rules/bridge_lines_test.exs` green; `mix gatehouse.step source_rules --all` green.

## 7. Gates

- [ ] 7.1 {no-behavior: gate runs; no logic} Run `openspec validate make-the-land-queue-the-one-landing-path --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {tokens: 10000} {tier: standard}
