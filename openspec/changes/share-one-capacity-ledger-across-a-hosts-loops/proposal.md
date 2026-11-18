> Superseded in part 2026-11-18 by `admit-every-gate-run-through-one-seat`: the gate seat part moves there; this change keeps the loop-turn ledger.

## Why

The owner's requirement of 2026-11-06 runs several products' loops on one
server, and the owner decided the same day that a provider may be granted
to several projects. `schedule-coder-turns-across-credentials` gives each
loop providers, lanes, holds and a weekly ledger, but keeps them in the
loop's own database, and each product's loop has its own
(`LAGRANGE_LOOP_DATABASE_URL`). Two loops granted the same Claude account
then each believe they hold its lanes, so the account runs twice the
turns it may; one loop's `:quota` is unknown to the other, which spends
the next turn learning it again; and each loop paces against half a
week it cannot see.

## What Changes

- **One capacity ledger per host** (`coding-loop/FR-191`). Provider rows,
  lanes, holds and weekly rows move to one host-level database on the
  host's platform cluster. Each tenant's loop takes a lane by writing a
  lease under the provider's row lock, in the same transaction that
  checks lanes, holds and fair share. A `:quota` that one loop meets
  holds the provider for every loop. Runs, inbox and events stay in each
  loop's own database.
- **A fair share with priority** (`coding-loop/FR-192`). When tenants
  wait for the same providers, the next lane goes to the tenant with the
  fewest leases per unit of priority, then the least week used per unit
  of priority, then the oldest wait. Priority is a host repo setting per
  tenant, default 1. No lane stays idle while a granted tenant waits.
- **The orchestrator sees its share** (`coding-loop/FR-193`). `providers`
  shows each tenant's leases and week share by tenant name, never
  another tenant's changes; the orchestrator may set its own tenant's
  priority within the host repo's bounds.
- **An unreachable ledger stops new turns, not running ones**
  (`coding-loop/FR-194`), and a loop that joins migrates its live holds
  and this week's rows once.
- **The host's converge sets it up** (`deployment/FR-245`): the capacity
  database, one role per tenant loop, the provider rows and grants, the
  sudo rules that let a granted tenant's loop run turns as a provider's
  account, counted in the cluster's connection budget.

## Non-Goals

- Several hosts sharing one ledger. A provider's limit is one account's;
  two hosts with the same account each run their own ledger, and the
  provider's `:quota` reaches each through its own turns.
- Per-person shares. Priority is per tenant.
- Moving runs, events or inboxes to the host. They stay the loop's.
- A scheduler service. Each loop picks for itself under a row lock; no
  process owns the ledger.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-191` to `coding-loop/FR-194`.
- `deployment`: adds `deployment/FR-245`.

## Impact

- `packages/lagrange_loop`: a capacity ledger repo and Ash domain beside
  `Lagrange.Loop.Repo`; leases, wants, provider rows, holds and weekly
  rows; the pick of `coding-loop/FR-185` reading the ledger under a row
  lock; `share --priority`; the profile key `ledger`.
- `packages/lagrange_host`: the capacity database and roles, provider
  rows and grants in the host repo, the sudo rules, the profile values
  written per tenant, and the connection budget of `deployment/FR-205`.
- Spec Change Request: the key `ledger` in `coding-loop/FR-140` on
  `run-the-loop-the-same-on-every-host`.

## Consumers

- RESHER, axonn, Reelsberry: tenants of the shared server whose loops
  share providers. Cost: one profile value written by the host's
  converge. Escape hatch: no `ledger` key keeps the loop's own rows of
  `schedule-coder-turns-across-credentials`.
