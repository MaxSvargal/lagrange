## Evidence

Measured on the loop host, 2026-12-25, a RESHER seed at load about 50: the fill took 4 min 12 s; `deps` 32,755 hard-linked files, `_build` 394 MB, work tree about 300 MB, `.git` 2.8 MB, against about 5 GB for a full copy. Only 2 of the last 12 `mix.lock` versions of RESHER's main had a seed; the others are fetched. So the fill runs beside the command and does not hold it.

## Forward review

### Related changes

- `run-a-light-gate-locally-when-the-check-host-is-busy`: runs the gate in the checkout this change makes, and its `deployment/FR-9364` keeps the source-tree commands out of it.
- `size-the-warm-slot-pool-from-the-host`: sizes the loop's slot pool. This change reads the seeds of that pool and adds none.

### Options

Two-way door: without `LAGRANGE_MIX_WARM_SEED` the shim makes nothing and a busy light gate waits for a seat as before. A seed copy per account was refused for its disk, about 5 GB each; a timer that fills ahead of use was refused because it also fills for accounts that run no light gate.

### Load and time budget

One fill per account, repository and `mix.lock`, at nice 19, about 4 minutes. The command that starts it waits for the first of a seat and the fill.

### Complexity

One function that fills and one branch in `warm_run`; the seed copy is the loop's own `Lagrange.Loop.Warm`.

### Resource bounds

About 700 MB per account and repository beside the hard-linked `deps`. Nothing is filled under the shim's disk floor of 8 GB, and a made checkout goes after 7 unused days.

### Recursion and re-entry

One lock per checkout: a second run neither fills nor uses it while the first holds it. The fill calls the toolchain's `mix` with the shim's local mark, so it does not send itself to a seat.

### Failure and degraded mode

A failed fill leaves the marker empty and the command waits for a seat; the next command fills again. An interrupted clone stays in a `.part` directory, which the next one replaces.

### Security and tenancy

Each account makes its own checkout in its own cache from the repository it already reads. `deps` share their files with the seed, as the loop's slots do.

### Public interface

One role variable, `lagrange_loop_mix_warm_seed`, and its line in the shim's environment file.

### Observability

The shim says that the checkout is being filled, that the run goes there, or why it cannot; the verdict row names `host=local`.

### Second and third step

At ten times the accounts or repositories the checkouts, about 700 MB each, are the cost to watch; one checkout per repository for all accounts is the step after.
