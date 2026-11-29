## 1. Tenant isolation over a product's resources

- [x] 1.1 Add to the kit's test support a fixture domain whose resources declare `multitenancy strategy: :attribute` and no tenant isolation section, one with `global? true`, and one with a named read `:by_number` taking a required argument; verify the kit's suite still passes. {no-behavior: test fixtures, used by 1.2 and 1.3}
- [x] 1.2 Select resources by Ash multitenancy or the section, take `resources:`, and fail an empty proof (D1); write `testing/FR-296/S3` to `S5` in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs`; verify they and the existing `S1`, `S2` pass; oracle: with the selection back to the section only, S3's run returns an empty proof and S4 sees it pass.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- isolated?/1 selected only a resource declaring the tenant isolation section
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs:11 -- "attribute multitenancy without the section is proven, and a lost filter fails"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- an empty proof returned as a pass
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs:27 -- "a proof over nothing fails, naming the domain or each skipped resource"
- [x] 1.3 Add `assert_tenant_required/2` (D2); write `testing/FR-1086/S1` to `S3` in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_required_test.exs`; verify they pass; oracle: a helper that treats an empty result as a refusal passes S1's `multitenancy :bypass` read on an empty table.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- refusal/3 took an empty result as a refusal
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_required_test.exs:11 -- "a read that bypasses the tenant fails naming the resource and the read, on an empty table"

## 2. Row-level security a product's role can run

- [x] 2.1 Read the policy name, the setting and `owner_role:` through the kit's config reader with per-call overrides, and assert the defaults equal `Lagrange.Resource.RowLevelSecurity.policy/0` and `setting/0` (D3); write `testing/FR-304/S4` in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_row_level_security_test.exs` over the checked `KitTest.RawLeaking` and `kit_named_rows`, a table that carries the `tenant_isolation` policy and belongs to no checked resource; verify it passes; oracle: a hard-coded `lagrange_tenant` leaves `kit_named_rows` without row-level security and S4 fails.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- assert_isolated/2 looked the tenant tables up by the hard-coded policy lagrange_tenant
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_row_level_security_test.exs:66 -- "a table no checked resource names is a tenant table by the product's policy name"
- [x] 2.2 Choose the mode per table before the proof (D4); write `testing/FR-304/S5` and `S6` in `packages/lagrange_test_kit/test/lagrange_test_kit/row_level_security_forced_test.exs`, with the tables owned by a role the test creates and the run's role set to another; verify they pass and the existing `S3` still passes; oracle: always running `ALTER TABLE` fails S5 with `42501`, and accepting an unforced table lets S6 reach the proof.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- the table modes called an unforced table forced, so the proof ran over it
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/row_level_security_forced_test.exs:41 -- "a table neither owned nor forced fails before any proof, naming both remedies"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- every table read as owned, so the helper always ran ALTER TABLE
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/row_level_security_forced_test.exs:29 -- "a role that neither owns nor bypasses forced row-level security proves the domain without altering it"

## 3. Tenant seeds

- [x] 3.1 Add `seed!/3` with `tenant:` (D5); write `testing/FR-1087/S1` and `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/seed_tenant_test.exs` on the forced tables of 2.2; verify they pass; oracle: a seed that skips `set_config` fails S1 with the policy's `42501`, and one that leaves the setting set fails S1's last check.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/seed.ex -- as_tenant/3 wrote the row without set_config
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/seed_tenant_test.exs:41 -- "a tenant row is written under forced row-level security and the setting is restored"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/seed.ex -- as_tenant/3 left the tenant setting set after the write
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/seed_tenant_test.exs:51 -- "a tenant row is written under forced row-level security and the setting is restored"
  Split by a person's answer: this task delivered `tenant:` and S1 with its oracle; S2 moved to 3.1.1.
- [x] 3.1.1 Make `seed!/3` without `tenant:` fail on a tenant resource whose table row-level security binds the run's role, naming the resource and the option (D5); write `testing/FR-1087/S2` in the same file on the forced tables of 2.2; verify it and S1 pass; oracle: a seed that writes without the check fails S2 on the policy's `42501` instead of the named error.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/seed.ex -- seed!/3 wrote without the unbound!/1 check
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/seed_tenant_test.exs:56 -- "a tenant row seeded with no tenant fails naming the resource and the option"
- [x] 3.2 Add `seed!/3`, `assert_tenant_required/2` and the new options to the kit's surface list with docs and examples, and to its README and usage rules (`testing/FR-055`); verify `mix precommit`'s `package_surface` step passes. {no-behavior: surface list and docs}

## 4. The web kit in a product

- [x] 4.1 Build the fixture product of `testing/FR-1088/S1` under `packages/lagrange_test_kit_web/test/fixture_product/` and record which declaration brings in each of `lagrange_kernel`, `lagrange_billing`, `lagrange_storage` and `lagrange_web_kit`, and which config each compile needs, in this change's design (D8); verify the list names a declaration for each. {no-behavior: a fixture project and a recorded finding}
- [x] 4.2 Apply D8; write `testing/FR-1088/S1` and `S2` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/product_build_test.exs`; verify they pass and the web kit's own suite passes; oracle: restoring `lagrange_web_kit` as an `only: :test` dependency of the kit fetches it in S1, and dropping the compile guard makes S2 fail on an undefined module instead of naming the package.
  Fault-injection: packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/sign_in.ex -- the compile guard of live_as/4 dropped
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/product_build_test.exs:89 -- "a kit module that needs lagrange_web_kit fails the compile naming it"

## 5. Derived routes

- [x] 5.1 Add `sign_in_as:` to the web kit's options and use it for signed-in examples, keeping the `signed_in:` tag while it is unset (D6); write `verification/FR-060/S6` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/examples/routes_test.exs` against the package's fixture web app; verify it passes; oracle: a fixture case that signs nobody in and a kit that ignores `sign_in_as:` fail S6 with redirects to sign-in.
  Fault-injection: packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/examples/routes.ex -- signed_in/2 ignored sign_in_as: and left the conn signed out
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/examples/routes_test.exs:90 -- "every signed-in example is signed in through sign_in_as: and mounts"
- [x] 5.2 Add `admitted:`, `only:` and `except:` and fail a `use` that derives nothing (D6); write `verification/FR-060/S3` and `S4` in the same file; verify they pass; oracle: the old admitted check (any redirect but sign-in) passes S3's `/account/password` redirect.
  Fault-injection: packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/examples/routes.ex -- run/5 admitted any redirect but to sign-in
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/examples/routes_test.exs:118 -- "a redirect nobody listed fails every signed-in example, naming its route and where it went"
- [x] 5.3 Add `records:` (D6); write `verification/FR-060/S5` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/examples/routes_record_test.exs` over a `/notes/:id` route of the fixture web app; verify it and `S2` pass; oracle: a note page that loads by id without the tenant renders the other tenant's note and fails S5.
  Fault-injection: packages/lagrange_test_kit_web/test/support/fixture/web.ex -- the note page loaded a note by id without the tenant
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/examples/routes_record_test.exs:38 -- "the signed-in visit mounts a record of its tenant and the other tenant's answers not found"

## 6. Journeys over a product's screen

- [x] 6.1 Add a sessions screen to the package's fixture web app: the member's current session and one other with an `End session` button (`verification/FR-034/S5`). {no-behavior: a fixture screen, used by 6.2 and 6.3}
- [x] 6.2 Sign the actor in for live and browser visits (D7); write `verification/FR-034/S4` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/journey/product_screen_test.exs`; verify it and `S1` to `S3` pass; oracle: a runner that builds a fresh conn per live run fails S4's first visit with a redirect to sign-in.
  Fault-injection: packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/journey/runner.ex -- run_state/2 built a fresh conn per live run
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/journey/product_screen_test.exs:104 -- "every visit after the actor is signed in, through one sign-in"
- [x] 6.3 Let `press` take a selector or `text:` and `expect` take text (D7); write `verification/FR-034/S5` and `S6` in the same file; verify they pass; oracle: a screen whose `End session` handler ends no session leaves `2 sessions` drawn and fails S5's expect.
  Fault-injection: packages/lagrange_test_kit_web/test/support/fixture/member.ex -- the sessions screen's End session handler ended no session
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/journey/product_screen_test.exs:165 -- "a product's own control is pressed: ends_the_other_session"

## 7. RESHER's faults

- [x] 7.1 Map each of RESHER's ten faults of 2026-11-06 to the scenario above whose oracle reproduces it, or to `proposal.md`'s Non-Goals for the five declaration-rule faults; verify no fault outside the Non-Goals is left without a scenario.
  The faults are the ten rows of RESHER commit 577cce87, `openspec/changes/151-move-onto-lagrange-platform/design.md`:
  faults 1 to 5 (a resource without history, a resource that skips the product's `use`, a resource without policies, a mistyped permission key, row-level security not forced) are declaration rules, in the Non-Goals;
  fault 6 (a journal read bypasses the tenant): `testing/FR-1086/S1`, `KitTest.LeakyOrder`, and `testing/FR-296/S3`;
  fault 8 (a folder read allows the global mode): `testing/FR-1086/S1`, `KitTest.Attachment`, at packages/lagrange_test_kit/test/lagrange_test_kit/tenant_required_test.exs "a read that may run globally fails naming it";
  fault 9 (every signed-in member is sent to change the password): `verification/FR-060/S3`;
  fault 10 (the current session's label is removed): `verification/FR-034/S5`, whose journey expects the text `Current session`; the label removed from the fixture screen fails packages/lagrange_test_kit_web/test/lagrange/test_kit/journey/product_screen_test.exs "a product's own control is pressed: ends_the_other_session".
  fault 7 (the labels' read policy lets strangers through), both readings of `scr/002-fault-7-has-no-scenario-that-fails.md`: a read that reaches another tenant's row is `testing/FR-296/S3`; a read that hides its own tenant's row is `testing/FR-296/S6` of the draft `fail-a-read-that-hides-its-own-tenants-row`, implemented on lane/kitfin-1125 and waiting for approval.
  Map checked 2026-11-24 against RESHER `577cce874476`, `openspec/changes/151-move-onto-lagrange-platform/design.md` rows 1 to 10: no fault outside the Non-Goals is left without a scenario. Faults 6, 8 and 9 rest on the Caught-by lines of 1.2, 1.3 and 5.2; fault 10 on 6.3's journey, not re-run here.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- verdict/4 took a read that misses its own tenant's row as skipped (fault 7, second reading)
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_selection_test.exs:105 -- "a read that hides its own tenant's row fails, unless skip: names its resource"

## 8. Gates

- [x] 8.1 Run `mix precommit`, `mix openspec.check` and `openspec validate make-the-test-kits-catch-a-products-faults --strict`.
  Gate: `lagrange-lane-gate lagrange precommit` green on 178 at tree f65020c8699e (lane/kitfin-1125 f776e9969), base main 61469e52a, 2026-11-25; `mix gatehouse.openspec.check` and `openspec validate --strict` exit 0. Earlier gate record: tree 62e2dbcd800e, base main 91b86aa63, 2026-11-24.
