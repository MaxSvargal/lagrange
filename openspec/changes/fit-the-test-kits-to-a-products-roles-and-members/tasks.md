## 1. Two roles in the template

- [x] 1.1 Take `roles:` in `LagrangeTestKit.start/1` and `Database.open/3` and through the kit's config reader, and name the template from both roles (D1); write `testing/FR-1182/S3` in `packages/lagrange_test_kit/test/lagrange_test_kit/template_roles_test.exs`; verify S3 and the existing `testing/FR-921` tests; oracle: a name hashed from the app role only reuses the first template and fails S3.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- role_digest/1 hashed only the app role's name for two roles
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/template_roles_test.exs:79 -- "a changed owner builds a template of another name and leaves the first as it was"
- [x] 1.2 Build with migrations as the owner and grants to the app role (D2) in `Template.build/3`, `mix lagrange.db.roles` and `mix lagrange.db.own`; write `testing/FR-1182/S1` and `S2`; verify both; oracle: a `db.own` that still hands ownership to the app role passes S1's write and fails S1's owner check and S2's refusal.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- two_roles/3 handed the build the superuser URL instead of the owner's login, so the superuser owned every table
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/template_roles_test.exs:44 -- "the owner owns the tables, the run connects as the app role, and its write succeeds"
- [x] 1.3 Run cleanup as the owner when the roles differ (D3); verify the kit's cleanup test passes with two roles; oracle: cleanup as the app role fails on `must be owner of sequence`.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex -- sweep!/1 ran the TRUNCATE through the repo, as the app role, instead of as the owner
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/template_roles_test.exs:103 -- "the cleanup truncates as the owner when the roles differ"
- [x] 1.4 Default the row-level security helper's `owner_role:` to `roles[:owner]` once `make-the-test-kits-catch-a-products-faults` 2.1 has landed; verify its `testing/FR-304/S5` passes with only `roles:` set; oracle: no default fails S5 with `42501`.
  Verified per `scr/002-s5-cannot-tell-an-owner-role-default.md` (decided by the orchestrator, 2026-11-25): `testing/FR-304/S5` and the case beside it pass with only `roles:` set (packages/lagrange_test_kit, 10 of 10 with `tenant_isolation_selection_test.exs`, 2026-11-24).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- settings/1 put no owner_role default from the kit's roles:
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/row_level_security_forced_test.exs:55 -- "a table neither owned nor forced is altered as the owner that only roles: names" (fails with the helper's message naming `owner_role:`)

## 2. The sign-in helper

- [x] 2.1 Add `Lagrange.TestKit.SignIn.sign_in/3` and `live_as/4` with the platform accounts' session (D4); write `testing/FR-1183/S1` and `S3` in `packages/lagrange_test_kit_web/test/lagrange/test_kit/sign_in_test.exs`; verify both; oracle: a session without the tenant key mounts with no tenant and fails S1's `acme`.
  Fault-injection: packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/sign_in.ex -- sign_in/3 put the tenant under a key the accounts do not read, so the member's session named no tenant and the mount was sent to sign-in
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/sign_in_test.exs:17 -- "a member mounts a members-only LiveView"
- [x] 2.2 Take the product's `sign_in:` function and make it the default of `sign_in_as:` (D4); write `testing/FR-1183/S2`; verify it and `verification/FR-060/S6`; oracle: a helper that ignores the configured function fails S2's call count.
  Fault-injection: packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/sign_in.ex -- sign_in_option/1 ignored the configured function
  Caught-by: packages/lagrange_test_kit_web/test/lagrange/test_kit/sign_in_test.exs:77 -- "the function the config names is called once and the mount runs as that member"
- [x] 2.3 Add both functions and the `roles:`, `grants:` and `sign_in:` options to the kits' surface lists, READMEs and usage rules (`testing/FR-055`); verify `mix precommit`'s `package_surface` step passes. {no-behavior: docs and surface lists; sign_in: runtime lands under 2.2}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate fit-the-test-kits-to-a-products-roles-and-members --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Gate: `lagrange-lane-gate lagrange precommit` green on 178 at tree 62e2dbcd800e, base main 91b86aa63, 2026-11-24; `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate --strict` exit 0 on this branch.
