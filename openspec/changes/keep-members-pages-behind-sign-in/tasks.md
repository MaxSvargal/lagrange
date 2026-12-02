## 1. Members' pages behind sign-in

- [x] 1.1 Write `platform/FR-240/S4` first in `packages/lagrange_gen/test/lagrange_gen/plan_test.exs`; red where `accounts?/1` ignores pages. Then add the `access` key, `members_pages/1` and the `accounts?/1` clause. Verify S4 and the existing plan tests. Oracle: `accounts?/1` is true for S4's plan and unchanged for every existing fixture plan.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/plan.ex -- literal `"members"` -> `""` in LagrangeGen.Plan.members_pages/1, line 299
  Caught-by: packages/lagrange_gen/test/lagrange_gen/plan_test.exs:149 -- "platform/FR-240/S4 a page marked for members brings accounts"
- [x] 1.2 Write `platform/FR-240/S1` to `S3` first in `packages/lagrange_gen/test/lagrange_gen/members_pages_test.exs` over a rendered fixture application; red where every page is open. Then add the pipeline, the `on_mount` hook and the routes by design D1, and the return by D2. Verify S1 to S3 and the accounts goldens. Oracle: the response status and `location` per path and sign-in state equal the scenarios'.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/accounts/members.ex -- default_return `web = Macro.camelize(app) <> "Web" {kept, open} = split(source, web) {moved, open} = take(open, paths) case {kept, moved} do {_kept, []} -> source {nil, moved} -> open |> pipeline(web) |> place(scope(web, moved, []), web) {kept, moved} -> place(open, scope(web, moved, kept), web) end` -> `nil` in LagrangeGen.Accounts.Members.router/3, line 27
  Caught-by: packages/lagrange_gen/test/lagrange_gen/members_pages_test.exs:146 -- "platform/FR-240 platform/FR-240/S3 a live members' page sends a signed-out visitor to sign in"

## 2. The pages test

- [x] 2.1 Write `platform/FR-241/S1` first in the same file; red where the rendered test expects `/` at `/`. Then fill the expected addresses by D3. Verify S1 by following each rendered `@paths` entry through the rendered router and the rendered `Members` plug, redirects included, as the rendered test's `visit/2` does; running the rendered test itself in a generated application is `compile-every-generated-app-without-warnings`'s, by its SCR-001 (SCR-001 here). Oracle: the rendered `@paths` equals `[{"/about", "/about"}, {"/", "/sign-in"}]` in plan order, and each path lands where the rendered test expects.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/base.ex -- default_return `[{"/", "/"}]` -> `nil` in LagrangeGen.Base.paths/1, line 111
  Caught-by: packages/lagrange_gen/test/promoted/scaffold_generated_app_tests_on_the_kit/new_app_test_tree_test.exs:50 -- "the helper starts the kit with the app's repo, loads no file, and test/support is compiled"
  Verified: not run in this lane (operator mode, no-check); the orchestrator runs the verify step

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-240` and `FR-241` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-members-pages-behind-sign-in --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
