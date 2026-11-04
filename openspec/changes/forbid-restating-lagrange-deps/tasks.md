## 1. The check

- [x] 1.1 Add `LagrangeGen.RestatedDeps` and its `Gatehouse.Check`. Verify: `platform/FR-105/S1` to `S3` and the gate test in `packages/lagrange_gen/test/lagrange_gen/restated_deps_test.exs`, oracle the exact finding for a restated pin.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/restated_deps.ex -- set `@hex_blocks true`
  Caught-by: packages/lagrange_gen/test/lagrange_gen/restated_deps_test.exs:80 -- a restated hex range is reported and does not block
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/restated_deps.ex -- dropped the `only:` condition from `reaches_product?/2`
  Caught-by: packages/lagrange_gen/test/lagrange_gen/restated_deps_test.exs:96 -- a Lagrange package, a test-only and an optional dep of a package are the product's to name
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/restated_deps.ex -- dropped the sibling condition from `reaches_product?/2`
  Caught-by: packages/lagrange_gen/test/lagrange_gen/restated_deps_test.exs:96 -- a Lagrange package, a test-only and an optional dep of a package are the product's to name
- [x] 1.2 Run the check read-only over Reelsberry and Axonn. Verify: Reelsberry has 2 pinned findings (`ex_sandbox`, `muontrap`) and 12 reported; Axonn has 6 pinned (`ex_sandbox`, `assent` three times, `muontrap`, `lucide`) and 67 reported.

## 2. The bump

- [x] 2.1 Run the check against the new ref's packages in `mix lagrange.upgrade` before the pin. Verify: `platform/FR-105/S4` in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs`, oracle an unchanged product tree and the printed finding.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- replaced the `restated.result == "failed"` condition with `false`
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs -- a dep the product restates from the new ref's packages stops the bump before the pin
- [x] 2.2 Report a restated hex range and go on. Verify: the `reports-a-restated-hex-range` test in the same file.
- [x] 2.3 Refresh the product's lock after `deps.update lagrange`, so an upgrader runs against the pins the new ref's packages moved. Verify: `platform/FR-105/S6` in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs`, oracle the step order and the moved ref in `mix.lock`.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- dropped the `deps.get` step (the code before this task)
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs -- a new ref that moves a package's pin refreshes the product's lock before the upgraders

## 3. The gates

- [x] 3.1 Name the step in `priv/base/.gatehouse.exs` and the install's default gates. Verify: `verification/FR-066/S2` in `packages/lagrange_gen/test/lagrange_gen/generated_app_gates_test.exs` and the `gates-restated-deps` test in `packages/lagrange_gen/test/mix/lagrange_gen_install_test.exs`, and the re-recorded goldens.
- [x] 3.2 Add the step to an existing product's `precommit` from the kernel's upgrade. Verify: `platform/FR-105/S5` in `packages/lagrange_kernel/test/lagrange/product/upgrade_gate_test.exs`, oracle the entry and a second run with no change.

## 4. Found by the product dedupe

- [x] 4.1 Run `mix gatehouse.fix` and its fixes in the environment the project prefers for `precommit`. Verify: the `fixes-run-in-the-gate-env` and `fix-reruns-in-the-declared-env` tests in `packages/gatehouse/test/gatehouse/gates_test.exs`, oracle the `MIX_ENV` a fix sees.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- the fix's `System.cmd` without `env:` (the code before this task)
  Caught-by: packages/gatehouse/test/gatehouse/gates_test.exs -- a mechanical fix runs in the environment the gate ran in
- [x] 4.2 Settle whether a product may name `live_optimistic` to get its skill. Verify: `platform/FR-105/S3` holds a product declaring it, with no finding.

## 5. Found by Axonn's bump to 091bb4b6

- [x] 5.1 Take the new ref's `mix.lock` entry for each dependency the product does not declare, before `deps.update lagrange` and before `deps.get`. Hex unlocks every child of a locked hex package that turns into a git one, so `ash_sandbox`'s move to git let `nimble_options` float to 1.2.0 past Lagrange's 1.1.1. Verify: `platform/FR-105/S7` in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs`, oracle `nimble_options` at 1.1.1 and `sandbox_fixture` from git in the product's lock.
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- dropped both `follow_lock/1` calls (the code before this task)
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs -- a package dep moved from hex to git keeps its children at the framework lock's versions
