## Why

On 2026-11-19 the advisory EEF-CVE-2026-117678 for `idna` was published,
and every Lagrange prepush went red at `deps.audit` (`testing/FR-297`) at
once, on lanes whose diffs touched no lockfile
(`packages/gatehouse/lib/gatehouse/deps_audit.ex:1-17`). Each lane stopped
on a finding it neither made nor could fix in scope. The same day the
owner set the policy that dependencies named by specs are downloaded
without asking and updated automatically, and that an unrelated commit is
never blocked by an audit finding in the base: the refresh lane fixes it.

The audit reads every tracked lock against the advisory feed of today, so
a finding that also holds on the base fails a lane exactly as one the lane
made.

## What Changes

- **A base advisory is a base finding (`testing/FR-1402`).** At the commit
  gate, at the hand-back and at a lane's prepush, `deps.audit` reports an
  advisory or retirement that also holds on the base's locks, on lock rows
  the diff against the base does not change, as a base finding naming the
  package, the lock and the advisory, and does not fail on it. Each such
  finding is recorded once per base commit as an event the dependency
  refresh reads. A finding on a lock row the diff adds or changes fails as
  before, and the run that lands on the base keeps failing on every
  finding until the refresh lands.

## Non-Goals

- Accepting an advisory. `deps.accepted` keeps its rows and its review.
- Opening the refresh lane; that is
  `refresh-dependencies-on-each-advisory-from-a-warm-registry` and the
  nightly drift lane it extends.
- Retired packages and advisories in a lock the diff changes: they fail.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1402` (added).

## Metric

- Lane gate runs failed at `deps.audit` on a diff that changes no lock
  row, per day: every Lagrange prepush on 2026-11-19 (observed; task 2.1
  counts them from the verdict stream as `MEASURED <date>`). Target 0.

## Impact

- `gatehouse`: `Gatehouse.DepsAudit` (compare with the base's locks and
  the diff's lock rows), the `deps.audit` step's base-finding output.
- Related, not dependencies: `catch-dependency-drift-on-main-each-night`
  (branch `lane/test-impact`, not on main), whose Non-Goal keeps
  `deps.audit` failing every prepush; see Open Questions in the design.
