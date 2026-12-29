## Why

On 2026-11-13 the loop database of the host account `dev1`
(`lagrange_loop_dev1`) held 118 task runs whose repository root was a
rehearsal scratch repository, `/tmp/lagrange-rehearsal-<n>/product`; 3 of
them were `waiting`. A rehearsal (`coding-loop/FR-246`, and the finish that
runs one itself, `coding-loop/FR-252`) runs the scratch loop through
`Lagrange.Loop.Runner.run/3` in the same process as the real loop, and
`Lagrange.Loop.Repo` is the one database of the machine
(`coding-loop/FR-001`). Every loop, task run, event and inbox item of the
scratch loop was committed there, and the scratch directory was removed
after, so the rows point at nothing. They reach the inbox, the metrics and
every query that does not filter by repository root.

## What Changes

- **A rehearsal writes inside a sandbox** (`coding-loop/FR-378`). The
  scratch loop runs inside one transaction of the loop's database that is
  rolled back when the rehearsal ends, converged or not, after its status
  lines are read. The scratch repository carries a marker file.
- **A guard at the store**: the create actions of `Loop`, `TaskRun`,
  `Event` and `Item` refuse a repository root that is a rehearsal scratch
  repository (the marker, or the default scratch path) unless the caller
  writes inside the rehearsal sandbox.
- **A one-shot cleanup** (`coding-loop/FR-379`):
  `mix lagrange.loop gc --rehearsals [--dry-run]` removes the loops, task
  runs, events and inbox items whose repository root is a default scratch
  path that no longer exists, and names the counts.

## Non-Goals

- A second database per host for rehearsals: the sandbox needs no new
  database, role or grant on the host.
- Changing what a rehearsal records in `rehearsal.txt`.
- Removing rows of any repository root that is not a rehearsal's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-378` (rehearsal sandbox and guard),
  `coding-loop/FR-379` (cleanup of rehearsal rows).

## Impact

- lagrange_loop: `Lagrange.Loop.Rehearsal`, a validation
  `Lagrange.Loop.Store.OutsideRehearsal` on the create actions of `Loop`,
  `TaskRun`, `Event` and `Item`, a `destroy` action on each, and the `gc`
  command of `mix lagrange.loop`.
- Hosts: after the deploy, the person runs
  `mix lagrange.loop gc --rehearsals --dry-run`, then without
  `--dry-run`, in the loop's checkout on each host account.
