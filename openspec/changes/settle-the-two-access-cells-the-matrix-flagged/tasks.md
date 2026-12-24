## 1. Settle the cells

- [ ] 1.1 Write a test in `packages/lagrange_kernel/test/lagrange/integrations/connections_access_test.exs` (`# protects:` the connections read's tenant isolation): a member of organization A calls `connections` with B's `tenant_id` and gets none of B's rows; with A's id gets A's. If it is red, fix the action or its policy so the argument cannot reach another tenant, and record the requirement through an SCR. Oracle: a read policy that ignores the context's tenant passes B's rows and fails the test.
- [ ] 1.2 Write a test in `packages/lagrange_kernel/test/lagrange/outbox/signal_receipt_access_test.exs` (`# protects:` the receipts' scheduler-only policy): a platform admin's `prune_expired` is refused, and AshOban's run of it prunes an expired receipt. If the admin's call is allowed, find the bypass that admits it and either narrow it or name the approved requirement that grants it, through an SCR. Oracle: removing `forbid_if(always())` lets a member prune and fails the test.
- [ ] 1.3 For each test that is green, name the cell and the test's path in this task's `Verify:` line, so the domain's return to the mount (`make-the-derived-suites-pass-the-domains-the-platform-drops`) gives the cell a `matrix_skip:` row with that reason. {after: 1.1, 1.2}

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate settle-the-two-access-cells-the-matrix-flagged --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
