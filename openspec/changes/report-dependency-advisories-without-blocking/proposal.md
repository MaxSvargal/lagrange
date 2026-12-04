## Why

An advisory published against a third-party package failed `deps.audit`
(`packages/gatehouse/lib/gatehouse/deps_audit.ex:129`) and
held a production hotfix until the lock was bumped. The operator, 2026-11-24:
"Dependency updates are warnings, not errors. Updates of third-party packages
must not block releases; we upgrade when it suits us."

## Evidence

- 2026-11-24, Axonn hotfix prepush: `deps.audit` failed on a published
  advisory in `mix.lock` and held the release until the lock moved.

## What Changes

- `Gatehouse.DepsAudit.report/5` keeps unaccepted advisories and retired
  packages apart from failures, each with the writer that clears it;
  `mix gatehouse.deps_audit` reports them and passes, so the step reads
  `warned`.
- A `deps.accepted` row without a package and a reason still fails: the file
  is ours, and a reasonless row hides an advisory with no record of why.
- `testing/FR-297` says so.

## Non-Goals

- Scheduling the upgrades. They stay visible in every gate run's report.

## Decisions

- 2026-11-24, operator: advisories warn and never block a release. Recorded
  here as given.
