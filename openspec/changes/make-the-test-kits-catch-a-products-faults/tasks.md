## 1. Tenant isolation over a product's resources

- [x] 1.1 Add to the kit's test support a fixture domain whose resources declare `multitenancy strategy: :attribute` and no tenant isolation section, one with `global? true`, and one with a named read `:by_number` taking a required argument; verify the kit's suite still passes.
  Verify: `KitTest.Attributed` (`KitTest.AttributeKept`, `KitTest.AttributeShared` with `global? true`, `KitTest.AttributeNumbered` with `:by_number`) in `packages/lagrange_test_kit/test/support/isolation.ex`, through `KitTest.TenantRows`'s new `section:` and `global?:` options; `cd packages/lagrange_test_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test` (171 passed, 3 excluded). On ETS, attribute multitenancy alone lets `destroy` reach the other tenant's record, so the fixtures carry `KitTest.Kept`'s tenant policy.
  Fault-injection: packages/lagrange_test_kit/test/support/isolation.ex -- `KitTest.TenantRows` ignored `section: false` and declared the section on every resource
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs:12 -- the fixture's shape check in "attribute multitenancy without the section is proven, and a lost tenant filter fails"
- [x] 1.2 Select resources by Ash multitenancy or the section, take `resources:`, and fail an empty proof (D1); write `testing/FR-296/S3` to `S5` in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs`; verify they and the existing `S1`, `S2` pass; oracle: with the selection back to the section only, S3's run returns an empty proof and S4 sees it pass.
  Verify: `cd packages/lagrange_test_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_test_kit/tenant_isolation_selection_test.exs test/examples/tenant_isolation_test.exs test/lagrange_test_kit/tenant_required_test.exs` (8 tests: S3 to S5, S1, S2 and `testing/FR-1086` green).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- selection back to the section only
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs:22 -- S3 fails `no action was checked in [KitTest.Attributed]`
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- an empty proof returned as a pass
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs:42 -- "a proof over nothing fails, naming the domain or each skipped resource"
- [x] 1.3 Add `assert_tenant_required/2` (D2); write `testing/FR-1086/S1` to `S3` in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_required_test.exs`; verify they pass; oracle: a helper that treats an empty result as a refusal passes S1's `multitenancy :bypass` read on an empty table.
  Verify: `cd packages/lagrange_test_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_test_kit/tenant_required_test.exs` (3 tests, S1 to S3 green). The work is loop run 509b5938's kept tree `refs/loop/509b5938/1.3`, carried from dev1's clone.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- `{:ok, []}` from a tenantless read counted as a refusal
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_required_test.exs:9 -- "a read that bypasses the tenant fails, naming the resource and the read"

## 2. Row-level security a product's role can run

- [ ] 2.1 Read the policy name, the setting and `owner_role:` through the kit's config reader with per-call overrides, and assert the defaults equal `Lagrange.Resource.RowLevelSecurity.policy/0` and `setting/0` (D3); write `testing/FR-304/S4` in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_row_level_security_test.exs`; verify it passes; oracle: a hard-coded `lagrange_tenant` finds no table in S4 and the leaking read is not proven under row-level security.
  Open: the code and S4 are on the branch and S4 passes, but the oracle does not fail S4 (a hard-coded `lagrange_tenant` still finds the checked table through `platform/FR-248`); `scr/001-the-policy-name-oracle-cannot-fail-s4.md` asks for a fixture that can.
- [x] 2.2 Choose the mode per table before the proof (D4); write `testing/FR-304/S5` and `S6` in `packages/lagrange_test_kit/test/lagrange_test_kit/row_level_security_forced_test.exs`, with the tables owned by a role the test creates and the run's role set to another; verify they pass and the existing `S3` still passes; oracle: always running `ALTER TABLE` fails S5 with `42501`, and accepting an unforced table lets S6 reach the proof.
  Verify: `cd packages/lagrange_test_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_test_kit/row_level_security_forced_test.exs test/lagrange_test_kit/tenant_isolation_row_level_security_test.exs` (5 tests, S3, S5 and S6 green).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- every table read as `owned`, so the helper always runs `ALTER TABLE`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/row_level_security_forced_test.exs:29 -- "a role that neither owns nor bypasses forced row-level security proves the domain without altering it" (and :41)
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- a table neither owned nor forced read as `forced` instead of `refused`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/row_level_security_forced_test.exs:41 -- "a table neither owned nor forced fails before any proof, naming both remedies"

## 3. Tenant seeds

- [x] 3.1 Add `seed!/3` with `tenant:` (D5); write `testing/FR-1087/S1` and `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/seed_tenant_test.exs` on the forced tables of 2.2; verify they pass; oracle: a seed that skips `set_config` fails S1 with the policy's `42501`, and one that leaves the setting set fails S1's last check.
  Split by a person's answer: this task delivered `tenant:` and S1 with its oracle; S2 moved to 3.1.1.
  Verify: `cd packages/lagrange_test_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_test_kit/seed_tenant_test.exs` (1 test, `testing/FR-1087/S1` green).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/seed.ex -- the seed wrote without `set_config` of the tenant setting
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/seed_tenant_test.exs:40 -- "a tenant row is written under forced row-level security and the setting is restored" (the policy's `42501`)
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/seed.ex -- the seed left the tenant setting set after the write
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/seed_tenant_test.exs:50 -- `assert held == other`
- [x] 3.1.1 Make `seed!/3` without `tenant:` fail on a tenant resource whose table row-level security binds the run's role, naming the resource and the option (D5); write `testing/FR-1087/S2` in the same file on the forced tables of 2.2; verify it and S1 pass; oracle: a seed that writes without the check fails S2 on the policy's `42501` instead of the named error.
  Verify: `cd packages/lagrange_test_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_test_kit/seed_tenant_test.exs` (2 tests, S1 and S2 green); the kit's suite (172 passed, 3 excluded).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/seed.ex -- the seed wrote without the check; on this fixture it failed before the policy, with `Ash.Error.Invalid` for the sampled `tenant_id`, not with `42501`, and still not with the named error
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/seed_tenant_test.exs:55 -- `assert_raise ArgumentError` in "a seed without tenant: on a table whose row-level security binds the role fails and writes nothing"
- [x] 3.2 Add `seed!/3`, `assert_tenant_required/2` and the new options to the kit's surface list with docs and examples, and to its README and usage rules (`testing/FR-055`); verify `mix precommit`'s `package_surface` step passes.
  Verify: `mix gatehouse.step package_surface` exit 0, "the test kit's surface holds". `seed!/3` was on the list already; `assert_tenant_required/2` added with its example `test/lagrange_test_kit/tenant_required_test.exs`, the README table regenerated with `Ops.KitSurface.write_kit_readme/0`, and `resources:`, `policy:`, `setting:`, `owner_role:`, the multitenancy selection and the tenantless seed refusal in `usage-rules.md`. The step reports, without blocking a person, two findings a person settles: `assert_tenant_required/2` has no consumer yet (RESHER 207 is the first), and `tenant_isolation.ex` reads its config through `LagrangeTestKit.Config.get_env/3` once beyond `surface.baseline` (as `database.ex` does under its own row); this branch adds no baseline row, as the baseline only shrinks.
  Fault-injection: packages/lagrange_test_kit/README.md -- the `assert_tenant_required/2` row left out of the surface table
  Caught-by: ops/lib/kit_surface.ex:296 -- `package_surface` blocked: "its surface table is not generated from LagrangeTestKit.surface/0"

## 4. The web kit in a product

- [x] 4.1 Build the fixture product of `testing/FR-1088/S1` under `packages/lagrange_test_kit_web/test/fixture_product/` and record which declaration brings in each of `lagrange_kernel`, `lagrange_billing`, `lagrange_storage` and `lagrange_web_kit`, and which config each compile needs, in this change's design (D8); verify the list names a declaration for each.
  Verify: `design.md`, D8's table names a declaration (or none on the fixture's path) and the compile-time config for each of the four packages; the fixture product is `packages/lagrange_test_kit_web/test/fixture_product/`.
  Fault-injection: packages/lagrange_test_kit_web/test/fixture_product/mix.exs -- the fixture product declared `lagrange_web_kit` as a test dependency
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/product_build_test.exs:78 -- "a product with the resource layer only compiles and runs its tests" (`assert status == 0`)
- [x] 4.2 Apply D8; write `testing/FR-1088/S1` and `S2` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/product_build_test.exs`; verify they pass and the web kit's own suite passes; oracle: restoring `lagrange_web_kit` as an `only: :test` dependency of the kit fetches it in S1, and dropping the compile guard makes S2 fail on an undefined module instead of naming the package.
  Verify: `cd packages/lagrange_test_kit_web && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/test_kit/product_build_test.exs` (2 tests, S1 and S2 green, 476 s); the web kit's suite `mix test` (29 passed).
  Fault-injection: packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/sign_in.ex -- the compile guard of `live_as/4` dropped
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/product_build_test.exs:89 -- "a kit module that needs lagrange_web_kit fails the compile naming it"
  Fixed on land/kit-1123: the loop's test built the fixture product in place, so `test/fixture_product/_build` linked each dependency's `priv/` under a test tree and `platform/FR-067/S2` read `Gatehouse.GateSlot` (from `gatehouse/priv/mix/gate_slot.exs`) as a test-tree module; the build now goes to `packages/lagrange_test_kit_web/_build/fixture_product`. S1 and S2 green again; `ops` guard file 5 passed.
  Fault-injection: packages/lagrange_test_kit_web/test/lagrange/test_kit/product_build_test.exs -- the fixture product built in place under `test/` (the loop's version)
  Caught-by: ops/test/promoted/split_the_framework_into_its_own_repo/package_names_its_dependencies_test.exs:66 -- "no package's lib names a module defined under a package's test tree", red in `mix precommit`'s `tree_guards` twice on 2026-11-23

## 5. Derived routes

- [ ] 5.1 Add `sign_in_as:` to the web kit's options and use it for signed-in examples, keeping the `signed_in:` tag while it is unset (D6); write `verification/FR-060/S6` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/examples/routes_test.exs` against the package's fixture web app; verify it passes; oracle: a fixture case that signs nobody in and a kit that ignores `sign_in_as:` fail S6 with redirects to sign-in.
- [ ] 5.2 Add `admitted:`, `only:` and `except:` and fail a `use` that derives nothing (D6); write `verification/FR-060/S3` and `S4` in the same file; verify they pass; oracle: the old admitted check (any redirect but sign-in) passes S3's `/account/password` redirect.
- [ ] 5.3 Add `records:` (D6); write `verification/FR-060/S5` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/examples/routes_record_test.exs` over a `/notes/:id` route of the fixture web app; verify it and `S2` pass; oracle: a note page that loads by id without the tenant renders the other tenant's note and fails S5.

## 6. Journeys over a product's screen

- [ ] 6.1 Add a sessions screen to the package's fixture web app: the member's current session and one other with an `End session` button (`verification/FR-034/S5`).
- [ ] 6.2 Sign the actor in for live and browser visits (D7); write `verification/FR-034/S4` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/journey/product_screen_test.exs`; verify it and `S1` to `S3` pass; oracle: a runner that builds a fresh conn per live run fails S4's first visit with a redirect to sign-in.
- [ ] 6.3 Let `press` take a selector or `text:` and `expect` take text (D7); write `verification/FR-034/S5` and `S6` in the same file; verify they pass; oracle: a screen whose `End session` handler ends no session leaves `2 sessions` drawn and fails S5's expect.

## 7. RESHER's faults

- [ ] 7.1 Map each of RESHER's ten faults of 2026-11-06 to the scenario above whose oracle reproduces it, or to `proposal.md`'s Non-Goals for the five declaration-rule faults; verify no fault outside the Non-Goals is left without a scenario.

## 8. Gates

- [ ] 8.1 Run `mix precommit`, `mix openspec.check` and `openspec validate make-the-test-kits-catch-a-products-faults --strict`.
