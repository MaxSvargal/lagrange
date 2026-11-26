## 1. Record

- [ ] 1.1 Record a read of the audit log, its list and its page, from `LagrangeAdminWeb.ScreenGuard`, and correct the two moduledocs that say it leaves none. Verify: `mix test test/lagrange_admin_web/live/audit_read_test.exs` in `packages/lagrange_admin_kit` grades operators/FR-020/S4 and S5. Oracle: without the change no entry is written. {tokens: 30000}

## 2. Gates

- [ ] 2.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs}
