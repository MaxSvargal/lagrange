## 0. Tests first

- [x] 0.1 Write `test/lagrange_test_kit/property_tier_test.exs` (app `lagrange_test_kit`) with one test per scenario of the specs, each failing before the change and passing after.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/property.ex:41 -- the deadline ignores the host's load
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/property_tier_test.exs -- "a host at half the reference speed gives the same work twice the time"

## 1. Helper

- [x] 1.1 The kit offers a property helper that returns the run count by gate tier for a DB-backed check (`testing/FR-1474`).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/property.ex:15 -- every gate runs 100 cases
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/property_tier_test.exs -- "precommit runs fewer cases than prepush, and nightly more"
- [x] 1.2 The helper states the check's deadline in work done (`testing/FR-1475`).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/property.ex:41 -- the deadline ignores the host's load
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/property_tier_test.exs -- "a host at half the reference speed gives the same work twice the time"

## 2. Acceptance

- [ ] 2.1 Ten prepush runs on the check host under normal load show no DB-backed property timeout, and the precommit time of the adopting files drops by at least 70% (`testing/FR-1474`).
