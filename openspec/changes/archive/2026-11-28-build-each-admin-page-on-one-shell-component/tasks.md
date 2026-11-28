## 1. One shell component

- [x] 1.1 Write a test first in `packages/lagrange_admin_kit/test/lagrange_admin_web/components/admin_page_test.exs`: `rendered_to_string/1` of `Layouts.admin_page/1` with only the required attributes equals `Layouts.admin/1` with `fluid?={false}`, `live_resource={nil}` and `step_up={nil}`, and a `step_up` map renders `#step-up-prompt` in both. It is red because `admin_page/1` does not exist. Then add it to `packages/lagrange_admin_kit/lib/lagrange_admin_web/components/layouts.ex`. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/components/admin_page_test.exs`. {tokens: 25000}
  Fault-injection: defaulted `fluid?` to `true` in `admin_page/1`; the "renders the shell with the defaults" case went red (1 of 2 failed), then reverted.
  Caught-by: `packages/lagrange_admin_kit/test/lagrange_admin_web/components/admin_page_test.exs`, case "the page component renders the shell with the defaults".
- [x] 1.2 Move the 25 `<Layouts.admin>` calls under `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/` to `<Layouts.admin_page>`, keeping `fluid?={true}` on the five fluid pages and passing `step_up={assigns[:step_up]}` on all. The test from 1.1 pins the shell first. Verify `git grep -n '<Layouts.admin$' -- 'packages/lagrange_admin_kit/lib/**'` prints nothing and `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test`. {no-behavior: each page renders the same shell} {tokens: 30000}

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit build-each-admin-page-on-one-shell-component --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
