## 1. Billing extension

- [ ] 1.1 `Lagrange.Billing.Extension` with queues, crontab, routes, `provides`, `requires`; remove billing from the kernel lists. Verify: tests keyed `platform/FR-072/S1` and `platform/FR-077/S1` with billing; axonn's queues and crons unchanged; oracle: the two lists.
- [ ] 1.2 The boot check logs default extensions a declaration leaves out. Verify: test asserts the log line.
- [ ] 1.3 `seed_plans` refuses and the Stripe route is absent when billing is not registered. Verify: tests keyed `platform/FR-077/S2`, `S3`; oracle: the error tuple, an untouched plans table and the 404.
- [ ] 1.4 CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
