## Context

`Lagrange.Loop.Rehearsal.run/3` builds a scratch repository under
`System.tmp_dir!()/lagrange-rehearsal-<n>/product` and calls
`Lagrange.Loop.Runner.run/3` on it. The runner writes `Loop`, `TaskRun`,
`Event` and `Item` rows through Ash into `Lagrange.Loop.Repo`, whose URL is
the host profile's `database`: the same database the real loop uses. The
rehearsal removed its scratch directory after the run but never its rows.

## Decisions

### D1. A rolled-back transaction, not a second database

The scratch loop runs inside `Lagrange.Loop.Rehearsal.sandbox/1`: an
`Ash.transact/3` on the loop's repository that always ends in a rollback,
holding the function's value in the process dictionary across it. The
rehearsal reads the scratch loop's status lines inside it. Ash drops the
notifications it queued in a transaction it rolls back.

A second database would need a create grant or a provisioned database per
host account, a migration run per rehearsal, and a second repository
started next to the first; the runner reaches the repository by its module,
so a dynamic repository would also have to follow every process the runner
touches. The runner writes only rows of its own loop (no shared row, no
advisory lock), so a long transaction holds no lock another loop waits on.
It holds one connection of the pool for the rehearsal's turn.

The sandbox refuses to open inside a transaction it did not start, since
its rollback would then end the caller's transaction.

### D2. The guard is a validation on the create actions

`Lagrange.Loop.Store.OutsideRehearsal` refuses a `repo_root` that holds the
marker `.lagrange-rehearsal` or matches `/lagrange-rehearsal-<digits>/product`
unless `Rehearsal.sandboxed?/0` (the sandbox flag of the process and an
open transaction). It sits on the store, not in the runner, so every writer
is covered, and a refused run writes nothing: not even its `refused_start`
loop.

### D3. The cleanup matches the default path only, and keeps live ones

`gc --rehearsals` lists rows whose `repo_root` contains
`lagrange-rehearsal-`, keeps those matching the default scratch path whose
directory is gone, and destroys them one by one through a new primary
`destroy` action. A scratch directory that still exists belongs to a
rehearsal that may still run, so its rows are kept. `--dry-run` prints the
counts it would remove.

## Risks

- A rehearsal that crashes the VM leaves nothing: the transaction dies with
  its connection.
- The rehearsal's coder turn is not counted by queries other processes run
  while it is open; the outer run that started it is.
