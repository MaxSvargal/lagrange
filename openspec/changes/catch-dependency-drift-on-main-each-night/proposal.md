## Why

A dependency advisory reaches us only when a prepush fails. On 2026-11-19
the hex advisory EEF-CVE-2026-117678 for `idna` was published, and every
Lagrange prepush went red at `deps.audit` (`testing/FR-297`) at once, on
lanes whose diffs touched no dependency
(`packages/gatehouse/lib/gatehouse/steps.ex:142`,
`packages/gatehouse/lib/gatehouse/deps_audit.ex:33`). The audit is right to fail; what
is missing is someone checking `main` before the lanes do. Nothing runs
`mix deps.audit` or `mix hex.outdated` on `main` on a schedule, so the bump
starts only after work is already blocked, and a breaking release of a
direct dependency is noticed only when someone reads `hex.outdated` by
hand.

## What Changes

- **`mix gatehouse.deps_drift` names the bumps `main` needs
  (`testing/FR-1385`).** It runs the audit of `testing/FR-297` and
  `mix hex.outdated` for direct dependencies, and prints one candidate per
  unaccepted advisory or retired package (package, lock, locked version,
  the first version that clears it) and per direct dependency whose latest
  release is outside its requirement (a breaking release). It exits 0
  whatever it finds: it is a report, not a gate.
- **The loop opens a lane per candidate, and an inbox item only when the
  bump is red (`coding-loop/FR-804`).** `mix lagrange.loop deps_drift`
  takes each candidate the server has no lane for, opens
  `lane/deps-<package>-<version>` from the base tip, applies the bump with
  the lock's writer (`testing/FR-938`) or, for a breaking release, the
  requirement in `mix.exs`, commits it and runs the lane's precommit and
  prepush. A green lane is pushed to the server for landing and recorded as
  an event; a red lane is pushed too, and an inbox item keyed by package
  and version names the failing step and its log.
- **The loop host runs it each night (`deployment/FR-431`).** The
  `loop_host` role installs a `systemd --user` timer for the prepush account
  per repository marked prepush, on `lagrange_loop_deps_drift_schedule`
  (default `*-*-* 02:00:00`, before the whole proof of
  `deployment/FR-295`), whose service runs the command in a seat's clone at
  the mirror's `main`.

## Non-Goals

- Loosening `deps.audit`. This change leaves its strictness as it is and
  adds no automatic acceptance; `deps.accepted` keeps its rows. Under the
  approved `report-a-base-advisory-as-a-base-finding` (`testing/FR-1402`),
  an advisory the base already holds is a base finding at precommit, at the
  hand-back and at a lane's prepush, and fails only the run that lands on
  the base; this change's nightly lane is what clears that finding.
- Landing a bump. A green lane waits for the landing that takes every lane;
  the change adds no auto-merge.
- Minor and patch releases inside the requirement with no advisory. They
  stay with `mix deps.update` when someone wants them; a nightly lane for
  each would flood the queue.
- Transitive dependencies' breaking releases. Only direct dependencies are
  compared with their requirements; a transitive one moves with its parent.
- Products. RESHER and Axonn get the command and the timer by marking a
  repository prepush; their own `deps.accepted` stays theirs.

## Metric

- Prepush runs that fail at `deps.audit` on a lane whose diff touches no
  lockfile: at least every prepush of 2026-11-19 (count read by task 4.1
  from the verdict stream); target 0 for an advisory published more than
  one night before.
- Hours from an advisory's publication to a lane holding its bump: read
  from the lane's first commit time against the advisory's date by task
  4.1; target under 24 hours.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1385` (the drift report).
- `coding-loop`: adds `coding-loop/FR-804` (a lane per bump, an inbox item
  only when red).
- `deployment`: adds `deployment/FR-431` (the nightly timer).

## Impact

- gatehouse: a new `Gatehouse.DepsDrift` reusing `Gatehouse.DepsAudit`'s
  report, and `mix gatehouse.deps_drift`.
- lagrange_loop: a new `deps_drift` command of `mix lagrange.loop`, using
  `Gatehouse.OpenSpec.LaneNew`, `LanePush` and `Lagrange.Loop.Inbox.open/2`.
- lagrange_host: the `loop_host` role's timer and service templates and a
  default schedule.
