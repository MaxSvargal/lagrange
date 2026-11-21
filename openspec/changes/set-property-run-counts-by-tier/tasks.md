## 0. Tests first

- [ ] 0.1 Write `test/lagrange_test_kit/property_tier_test.exs` (app `lagrange_test_kit`) with one test per scenario of the specs, each failing before the change and passing after.

## 1. Helper

- [ ] 1.1 The kit offers a property helper that returns the run count by gate tier for a DB-backed check (`testing/FR-1474`).
- [ ] 1.2 The helper states the check's deadline in work done (`testing/FR-1475`).

## 2. Acceptance

- [ ] 2.1 Ten prepush runs on the check host under normal load show no DB-backed property timeout, and the precommit time of the adopting files drops by at least 70% (`testing/FR-1474`).
