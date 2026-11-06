## 1. Members' pages behind sign-in

- [ ] 1.1 Write `platform/FR-227/S4` first in `packages/lagrange_gen/test/lagrange_gen/plan_test.exs`; red where `accounts?/1` ignores pages. Then add the `access` key, `members_pages/1` and the `accounts?/1` clause. Verify S4 and the existing plan tests. Oracle: `accounts?/1` is true for S4's plan and unchanged for every existing fixture plan.
  Fault-injection: `members_pages/1` matches any `access` value, and then a page marked `public` is closed.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/plan_test.exs`.
- [ ] 1.2 Write `platform/FR-227/S1` to `S3` first in `packages/lagrange_gen/test/lagrange_gen/members_pages_test.exs` over a rendered fixture application; red where every page is open. Then add the pipeline, the `on_mount` hook and the routes by design D1, and the return by D2. Verify S1 to S3 and the accounts goldens. Oracle: the response status and `location` per path and sign-in state equal the scenarios'.
  Fault-injection: the members' scope is inserted before the auth routes, and then `/sign-in` redirects to itself in S2.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/members_pages_test.exs`.

## 2. The pages test

- [ ] 2.1 Write `platform/FR-228/S1` first in the same file; red where the rendered test expects `/` at `/`. Then fill the expected addresses by D3. Verify S1, including running the rendered test in the fixture application. Oracle: the rendered `@paths` equals `[{"/about", "/about"}, {"/", "/sign-in"}]` in plan order, and the rendered test exits 0.
  Fault-injection: `Base` expects `/sign-in` for every page when any page is for members, and then `/about` fails.
  Caught-by: `packages/lagrange_gen/test/lagrange_gen/members_pages_test.exs`.

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-227` and `FR-228` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-members-pages-behind-sign-in --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
