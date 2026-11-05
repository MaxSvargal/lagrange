## 1. Gates

- [x] 1.1 Set every spec's row to its size today, rounded up, and make `spec_bytes` end `warned` on an overage or a missing row; verify `testing/FR-932/S1` and `S2`, and `mix prepush`.
  Fault-injection: `reset/1` left as the old lower-only `write/1`; the reset test fails on the missing webhooks row.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/spec_bytes_test.exs`.
  Deferred: `mix prepush`, skipped by the owner's time rule for this run.
- [x] 1.2 Add the freeze pass, without declaring any capability frozen yet; verify `testing/FR-931/S1` and `S2`.
  Fault-injection: the `length(added) <= removed` clause returning findings for every delta; the removal test fails.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/openspec/freeze_test.exs`.

## 2. Link

- [x] 2.1 Link webhooks' 14 scenarios; verify the baseline row is gone; oracle: a scenario with no possible test gets deleted, with a reason.
  13 of 14 linked and out of the baseline. `webhooks/FR-004/S3` has no possible test; its deletion goes to the owner as `scr/001-webhooks-fr-004-s3-has-no-subject.md`, and its row stays until then.
  Fault-injection: `Lagrange.Webhooks.Inbound` reading no declared source; the second product's listed source fails with a `KeyError` instead of `200`.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/controllers/webhook_route_test.exs`.
- [ ] 2.2 Link billing's 47 scenarios, in as many sessions as they need, and split the task if a test is missing; verify the same way.
  Deferred: time.

## 3. Write the core

- [ ] 3.1 Read the engine's published surface, list behaviour with no requirement, and open a change for the first group; verify the list is saved and the change passes `openspec validate`.
  Deferred: time.
- [ ] 3.2 Do the same for web shell and hosting; verify the same way.
  Deferred: time.
- [x] 3.3 Record a decision on `lagrange_site` and `browser`, ids or an accepted exemption; verify by a line in `docs/agents/codemap.md`.

## 4. Freeze

- [ ] 4.1 After this change set's testing ids archive, declare `testing` and `verification` frozen; verify `mix openspec.check`.
  Deferred: waits on this change set's testing ids archiving (design D1).
