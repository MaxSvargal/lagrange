## 1. Report advisories

- [x] 1.1 Change `Gatehouse.DepsAudit` tests first: an unaccepted advisory and a retired package land in `advisories`, a reasonless row in `failing`. Then split the report and let the task pass on advisories. Oracle: the old report keeps `advisories` empty. {tokens: 15000}
  Verify: `mix test test/gatehouse/deps_audit_test.exs` (in packages/gatehouse) passes, placing the contract's scenarios (S1–S2).
  Fault-injection: packages/gatehouse/lib/gatehouse/deps_audit.ex -- advisories fail the step and `advisories` stays empty
  Caught-by: packages/gatehouse/test/gatehouse/deps_audit_test.exs -- "a locked package with an advisory not on the accepted list is reported naming both"

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000} {no-behavior: gate runs; no logic}
