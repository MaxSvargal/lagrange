## 1. Helper

- [ ] 1.1 The kit offers a property helper that returns the run count by gate tier for a DB-backed check (`testing/FR-1450`).
- [ ] 1.2 The helper states the check's deadline in work done (`testing/FR-1451`).

## 2. Acceptance

- [ ] 2.1 Ten prepush runs on the check host under normal load show no DB-backed property timeout, and the precommit time of the adopting files drops by at least 70% (`testing/FR-1450`).
