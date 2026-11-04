## Why

`host-two-products-on-one-machine` was cut down to what a guest product needs to boot, serve through Caddy, hold its own database on the shared cluster and deploy, while the owner keeps serving. Its `design.md` still describes the rest: the combined memory and connection budget, each product's dump generations, drills, in-place restore and escrow, the removal path, the contract integer, the after-reload hook, the build slice and lock, and the target runbook. This change carries those lines, with the scenarios and tasks moved out of the first change unchanged.

Until it lands, a guest's `backups` role is gated off, so a guest has no dump, drill or restic repository of its own. The owner's physical backup covers the cluster, which holds the guest's database, and that is the accepted staging state.

## What Changes

- A guest watches its own units, Caddy and the platform cluster, and `pg-upgrade.sh` restarts the guest's slots from the ledger.
- A guest builds in `<guest>-build.slice`, one build at a time across the host, and a stand-in cutover runs under the owner's probe.
- The owner runs after-reload commands, the hosting extension sets them, the runtime routes' server keeps its name, and an owner re-converge is graded under a probe of the guest.
- The owner's preflight grades the combined memory and connection budget, each database carries a connection limit, and product slices gain `MemoryHigh` and `MemoryMax` with guests listed.
- Each product keeps its own dump generations in restic, drills, restores its database in place and holds its own escrow. The owner alone holds pgBackRest.
- Removal stops every unit and timer of a guest and takes its site, firewall rows and ledger row.
- One contract integer in the role manifest gates two pins.
- The target runbook.

## Capabilities

### Modified Capabilities

- `deployment`: adds `deployment/FR-205`, `FR-207`, `FR-208` and `FR-210`; adds scenarios to `FR-203`, `FR-204` and `FR-209`; modifies `FR-147`.

## Non-Goals

As in `host-two-products-on-one-machine`.

## Impact

The same files as the first change: `packages/lagrange_host/priv/ansible/roles/`, `priv/bin/deploy.sh`, `priv/bin/pg-upgrade.sh`, the `backups` role's templates and the `cohost` scenario. `lagrange_hosting` sets one after-reload hook.
