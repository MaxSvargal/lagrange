## 1. Record

- [x] 1.1 Record a read of the audit log, its list and its page, from `LagrangeAdminWeb.ScreenGuard`, and correct the two moduledocs that say it leaves none. Verify: `mix test test/lagrange_admin_web/live/audit_read_test.exs` in `packages/lagrange_admin_kit` grades operators/FR-020/S4 and S5. Oracle: without the change no entry is written. {tokens: 30000}
  Fault-injection: packages/lagrange_admin_kit/lib/lagrange_admin_web/screen_guard.ex -- the `live_resource: LagrangeAdminWeb.AuditLive` clause of `read/1` matched `:never`
  Caught-by: packages/lagrange_admin_kit/test/lagrange_admin_web/live/audit_read_test.exs -- "opening the audit log leaves one read entry, once an hour" and "opening one entry's page leaves one read entry for it"
  Result: 2 passed; with the fault 0/2.

## 2. Gates

- [x] 2.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs}
  Result: `MIX_ENV=test mix openspec.check` exit 0 on the lane at 2026-11-26; none of its warnings names this change, and `mix gatehouse.openspec.ids` reports 0 collisions.
