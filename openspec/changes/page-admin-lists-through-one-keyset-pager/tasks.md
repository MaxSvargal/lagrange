## 1. One pager

- [ ] 1.1 Write a characterization test in `packages/lagrange_admin_kit/test/promoted/manage_tenants_from_the_admin/admin_lists_test.exs`: a tenant with 21 members shows 20 in its members section, the section's "more" button loads the 21st, and the button is then gone. It passes today. Then move the tenant page's `page/3` into `LagrangeAdminWeb.Pager.read/4` in `packages/lagrange_admin_kit/lib/lagrange_admin_web/pager.ex` and call it from `tenant_live/page.ex`. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/promoted/manage_tenants_from_the_admin/admin_lists_test.exs`. {no-behavior: the tenant page reads the same pages} {tokens: 30000}
- [ ] 1.2 Write a test first in `packages/lagrange_admin_kit/test/promoted/polish_the_admin_console/run_page_test.exs`: a run with exactly 200 events shows all 200 and no `#more-events`. It is red because the run page offers more whenever a page came back full. Then give `RunEvent`'s `:read` `pagination keyset?: true, required?: false` and read the run's events through `LagrangeAdminWeb.Pager.read/4`, streaming each page and showing `#more-events` only while `next` is set. The existing 401-event case stays green. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/promoted/polish_the_admin_console/run_page_test.exs` and `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine`. {tokens: 35000}
  Fault-injection plan: set `next` whenever a page holds 200 rows; the 200-event case fails.
  Caught-by: `packages/lagrange_admin_kit/test/promoted/polish_the_admin_console/run_page_test.exs`.

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.task_commit page-admin-lists-through-one-keyset-pager --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
