## 1. The examples kit reaches a product

- [ ] 1.1 Record the run time and the derived-example count of `lagrange_engine`'s examples suites before the move (`MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/examples`), as the baseline in this change's design. Verify that the numbers are written with the commit.
- [ ] 1.2 Move base, derive, given, generator, sequence, verifiers, the domain suite and the non-flow half of properties into `packages/lagrange_resource/test_kit/` (D1). Keep the module names and `use` lines. Leave `steps`, flow subjects and the engine glue in `lagrange_engine`. Verify that both packages' suites pass with the same derived-example count as 1.1.
- [ ] 1.3 Add `Lagrange.Examples.Product` with the platform default (D2). Write `verification/FR-1233/S1` to `S3` in `packages/lagrange_resource/test/lagrange/examples/product_test.exs` on a fixture product in the package's test support with its own tenant and user resources. Verify that they pass and `S2` keeps the platform's actor. Oracle: a kit that ignores the product module builds the platform member, so S1's `:clerk` example fails.

## 2. The access matrix

- [ ] 2.1 Derive the cells and the `Ash.can?`-versus-call agreement (D3). Write `verification/FR-1234/S2` in `packages/lagrange_resource/test/lagrange/examples/matrix_test.exs`. Verify that it passes. Oracle: comparing only `Ash.can?` with the file lets S2's forbidding change pass.
- [ ] 2.2 Add `access.matrix`, `mix lagrange.examples.matrix --write` and the bookkeeping entry (D3). Write `S1`, `S3`, `S4` and `S5` in the same file. Verify that they pass. Oracle for S1 and S3: a matrix that derives the expected value from the policies passes S1's loosened policy and S3's removed check. Oracle for S4: a writer without the loosening check writes the row.

## 3. Constraint refusals and the derived-key lock

- [ ] 3.1 Derive constraint refusals, identity duplicates and read-backs (D4). Write `verification/FR-1235/S1` to `S5` in `packages/lagrange_resource/test/lagrange/examples/constraint_refusals_test.exs`. Verify that they pass. Oracle for S1: an example that asserts only an error, without the field and the row count, passes S1's truncating change. Oracle for S2: a renderer that falls back to the English text passes the missing translation. Oracle for S4: a duplicate example that checks only for an error passes the removed identity when the second insert fails on another field. Oracle for S5: a read-back that compares the action's return value instead of a fresh read passes the dropped `note`.
- [ ] 3.2 Write and check `derived.lock` (D5). Write `verification/FR-1236/S1` and `S2` in `packages/lagrange_resource/test/lagrange/examples/derived_lock_test.exs`. Verify that they pass. Oracle: with the lock check off, deleting `max_length` removes the derived example and the suite stays green.

## 4. Reachability and cost

- [ ] 4.1 Add the reachability walk and the undeclared-move check to `Sequence.resource/2` (D7). Write `verification/FR-1238/S1` and `S2` in `packages/lagrange_resource/test/lagrange/examples/sequence_reach_test.exs`. Verify that they pass, and that `verification/FR-018`'s scenarios still pass. Oracle: the sequence property without the walk passes S1's unreachable `:archived`, and the one without the pair check passes S2's move to `:posted`.
- [ ] 4.2 Add the `:gate` profile, the shared base and the affected-resource selection (D8). Write `verification/FR-1239/S1` to `S3` in `packages/lagrange_resource/test/lagrange/examples/gate_profile_test.exs`, counting calls through telemetry. Verify that they pass. Oracle: a profile that ignores `:gate` runs six real calls in S1.
- [ ] 4.3 Run `lagrange_kernel`'s domains under the domain suite with the matrix and the lock. Record precommit and prepush run time against 1.1 as `MEASURED <date>` in this change's design. Verify that kernel's suite passes and the times are recorded.

## 5. Helpers, screens and laws

- [ ] 5.1 Add `assert_forbidden/1` and `assert_invalid/2` to `lagrange_test_kit` (`testing/FR-1262`). Write `S1` and `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/refusals_test.exs`. Verify that they pass. Oracle: an `assert_invalid/2` that matches any `Ash.Error` passes S1's forbidden error.
- [ ] 5.2 Add `LagrangeWeb.ScreenActions` (D6). Write `verification/FR-1237/S1` to `S3` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/screen_actions_test.exs` on the package's fixture web app. Verify that they pass. Oracles: a suite that checks only drawn controls passes S2's `authorize?: false` handler, and one that checks only a row change passes S3's `:destroy`.
- [ ] 5.3 Add `idempotent` and `inverse` to the `invariants` section with their verifier (D9). Write `testing/FR-1265/S1` to `S3` in `packages/lagrange_resource/test/lagrange/resource/action_laws_test.exs`. Verify that they pass. Oracle: a property that compares only the action's return value passes S1's doubling post and S2's leftover fee. This task waits for `declare-invariants-once` task 1.
- [ ] 5.4 Add `LagrangeTestKit.Laws.assert_laws/2` (D9). Write `testing/FR-1264/S1` and `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/laws_test.exs`. Verify that they pass. Oracle: a sweep that skips a resource whose generator yields nothing passes S1.
- [ ] 5.5 Add `LagrangeTestKit.Scope` with `as/2` and `elsewhere/1` (D11). Write `testing/FR-1266/S1` to `S3` in `packages/lagrange_test_kit/test/lagrange_test_kit/scope_test.exs` on the fixture product of 1.3. Verify that they pass. Oracle: a scope that sets a process-wide tenant passes S2's unscoped read, and an `elsewhere/1` that returns the same tenant passes S3 only if the read ignores the tenant, which S3's tenant check catches.

## 6. Hand-written lines per resource

- [ ] 6.1 Add `mix lagrange_test_kit.hand_lines` and `**/hand_lines.ceiling` to the default keyed kinds and `ratchets:` (D10). Write `testing/FR-1263/S1` to `S3` in `packages/lagrange_test_kit/test/mix/tasks/hand_lines_test.exs` and `packages/gatehouse/test/gatehouse/bookkeeping/hand_lines_test.exs`. Verify that they pass. Oracle: a counter that skips files naming several resources passes S1, and a ceiling without `ratchet: :down` passes S3.

## 7. Surface and gates

- [ ] 7.1 Add the new public modules, functions and mix tasks to each package's surface list, README and usage rules (`testing/FR-055`). Verify that `mix precommit`'s `package_surface` step passes.
- [ ] 7.2 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate derive-a-products-tests-from-its-declarations --strict`. Verify that each passes.
