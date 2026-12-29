## Context

`Gatehouse.DepsAudit.run/1` runs `mix hex.audit` and `mix deps.audit` over
every tracked `mix.lock`, and every finding not in `deps.accepted` fails.
The hand-back already prints base findings: those that also fail on the
base alone.

## Goals / Non-Goals

**Goals:** a lane is never blocked by an advisory it did not bring in;
the base still cannot land a new vulnerable lock row, and the refresh
learns of the finding at once.

**Non-Goals:** accepting advisories; opening the refresh lane.

## Decisions

- **D1. Base finding by lock row.** A finding is the lane's when the diff
  against the base's merge base adds or changes the lock row of its
  package in its lock; otherwise, if the base's lock has the same row, it
  is a base finding. *Alternative:* rerun the audit on the base tree.
  Rejected: a second audit doubles the feed fetch; the lock rows decide
  the same question from the diff alone.
- **D2. Recorded for the refresh.** Each base finding is an event
  `deps_base_finding` keyed by base commit, package and advisory, which
  the refresh of `coding-loop/FR-577` reads as a trigger.
- **D3. The base run stays strict.** The landing run (no merge base other
  than itself) fails on every finding, as today; this keeps a vulnerable
  lock from landing and makes the refresh lane's own landing the fix.

## Risks / Trade-offs

- [A lane ships with a known advisory in an untouched lock] -> it is the
  base's advisory too; the lane neither adds nor removes risk, and the
  refresh fixes it for every lane at once.
- [The base is red at landing for a while] -> the refresh lane lands
  first; the landing queue already orders it.

## Migration Plan

No data change. Rollback: revert; every finding fails again.

## Open Questions

- `catch-dependency-drift-on-main-each-night` (branch only) states as a
  Non-Goal that `deps.audit` keeps failing every prepush. The owner's
  policy of 2026-11-19 (an unrelated commit is never blocked by a base
  audit finding) reverses that for lanes. Options: (a) amend that draft's
  Non-Goal to "every landing run" when it lands; (b) keep both and let
  this change narrow it. Recommended: (a), so the two drafts agree.

## Reuse record

- `Gatehouse.DepsAudit` findings and their lock and writer.
- The hand-back's base-finding section.
- `Gatehouse.Base` for the merge base.

## Forward review

### Related changes

- `refresh-dependencies-on-each-advisory-from-a-warm-registry`: reads the
  event of D2. Neither change requires the other.
- `make-the-gates-agree`: audits every lock; unchanged.

### Options

Two-way door: a split of findings and one event.

### Load and time budget

One `git diff` of lockfiles against the merge base; the audit itself is
unchanged.

### Complexity

O(findings).

### Resource bounds

One event per base commit, package and advisory.

### Recursion and re-entry

None.

### Failure and degraded mode

With no merge base to read, every finding fails as today.

### Security and tenancy

The lane does not hide an advisory: it is printed as a base finding and
recorded, and the landing run stays strict.

### Public interface

Base findings in the step's output; event `deps_base_finding`.

### Observability

The event count per base commit; the hand-back's base findings.

### Second and third step

Other whole-tree audits (licences, retired packages) can take the same
split.

### Grounding

`packages/gatehouse/lib/gatehouse/deps_audit.ex:1-45`,
`packages/gatehouse/lib/gatehouse/steps.ex`.
