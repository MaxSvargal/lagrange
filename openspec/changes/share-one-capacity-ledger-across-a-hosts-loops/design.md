## Context

`schedule-coder-turns-across-credentials` declares providers in the host
profile, grants each to tenants, and keeps their lanes, holds and weekly
rows in the loop's database, `Lagrange.Loop.Repo`
(`LAGRANGE_LOOP_DATABASE_URL`). On a developer's machine every loop
shares that one database (`coding-loop/FR-1`), so the rows are shared
already. On a shared server each tenant's loop runs as its own service
account with its own database, as `host-owns-the-machine` gives each
tenant its own roles on the host's platform cluster
(`deployment/FR-204`), so the same provider has one set of rows per
tenant and none of them is true.

## Goals / Non-Goals

**Goals:** a provider's lanes, holds and week are one fact on a host,
whichever tenant's loop reads them; tenants share by a stated rule; no
process owns the ledger.

**Non-Goals:** see the proposal.

## Decisions

### D1. One capacity ledger per host, on the platform cluster

The host's converge creates the database `lagrange_capacity` on the
host's platform cluster, owned by the host, with one login role per
tenant loop (`deployment/FR-245`). The loop reads its URL from the host
profile key `ledger`; with no key it keeps its rows in its own database,
which on a developer's machine is already shared. Each loop holds a
second small pool (2 connections) to the ledger, counted in the
cluster's connection budget (`deployment/FR-205`).

Tables:

| Table | Rows | Scope |
|---|---|---|
| `providers` | name, kind, account, lanes, lanes_max, plan, allowance, grant | host |
| `holds` | provider, reason, until, set by tenant | host |
| `leases` | provider, tenant, loop, role, started, heartbeat | per tenant |
| `wants` | tenant, loop, role, candidate providers in order, since, heartbeat | per tenant |
| `weeks` | week, provider, model, tenant, token classes, weighted, turns | per tenant |
| `shares` | tenant, priority, priority_min, priority_max, lanes cap per provider | per tenant |

Provider rows and their grants come from the host repo, not from a
tenant's profile; a tenant's profile then names only `tenant` and
`ledger`. `providers` and `holds` belong to the host; the other tables
carry the tenant on every row.

As Ash resources in a `Lagrange.Loop.Capacity` domain with its own repo,
the per-tenant tables use `multitenancy strategy: :attribute, attribute:
:tenant`, and `providers` and `holds` use none, because a hold one
tenant meets binds every tenant. Each tenant's role may read every
table, insert and update only rows with its own tenant, and update a
provider's hold columns; Postgres row-level security enforces the same
under the Ash policies.

Alternatives:

- One tenant's loop database as the ledger. Rejected: it makes that
  tenant the host of the others, the asymmetry `host-owns-the-machine`
  removed, and its restore would rewrite their holds.
- A lock file per provider on disk. Rejected: no week, no fair share,
  and a stale lock after a crash is a guess.
- Oban queue limits across databases. Rejected as in
  `drive-a-loop-from-a-chat-within-limits`: a queue limit is per node and
  per database.
- Postgres advisory locks. Rejected: they hold no state; the lanes count
  still needs rows.

### D2. A lease taken under the provider's row lock

To start a turn, the loop writes or refreshes its want, then tries its
candidates in the pick order of `coding-loop/FR-185`. For each candidate
it opens a transaction, locks that one provider row with `SELECT ... FOR
UPDATE`, and in the same transaction checks: the provider grants the
tenant; no hold covers now; live leases on it are fewer than its lanes
and than the tenant's cap; the tenant is first in the fair order (D3)
among the live wants that list it. If all hold it inserts the lease,
deletes its want and commits; otherwise it rolls back and tries the next
candidate. One row lock per transaction means no lock order to get
wrong.

A running turn's loop refreshes its lease every 30 seconds; a lease or a
want whose heartbeat is older than 120 seconds is not live, so a crashed
loop's lane frees itself. The lease is deleted when the turn ends, and
the deleting transaction sends `NOTIFY lagrange_capacity`, which wakes
every waiting loop; a loop also retries every 10 seconds, so a lost
notification costs at most that.

A `:quota` or `:rate_limit` refusal writes the provider's hold in the
ledger, so every tenant's next try sees it. `pause --provider` writes a
pause for the calling tenant only, in `shares`; a hold for every tenant
is the host repo's.

### D3. The fair order

Among the live wants that list a provider P, the order is:

1. the fewest live leases on P, divided by the tenant's priority;
2. the least of P's week used by the tenant, divided by its priority;
3. the oldest want;
4. the tenant's name.

Priority is the host repo's per tenant, default 1, within the bounds
`priority_min` and `priority_max` set there. A want is live only while
its loop has room under its own `lanes` and its heartbeat is fresh, so a
tenant that could not start a turn anyway never holds a lane back. With
those two rules, a free lane on P is idle only when no live want lists
P.

Alternatives: strict round robin (rejected: ignores a tenant's week and
priority); weighted fair queueing with virtual times (rejected: the
counts above give the same long-run shares on a handful of tenants and
can be read off `providers`).

### D4. The week is shared

Weekly rows carry the tenant, so `coding-loop/FR-187`'s pace runs per
provider over the sum of every tenant's rows. One tenant at 30% and
another at 30% of the same provider's week show 60% used to both. The
controller of `pace-the-loop-to-a-weekly-budget-and-tune-it-live` moves
only its own tenant's knobs.

### D5. The orchestrator's view

`providers` in ledger mode adds, per provider, each tenant's live leases
and week share by tenant name, and the waiting wants by tenant. It shows
no change name, run or event of another tenant, because those stay in
their own databases. `share --priority N` sets the calling tenant's
priority within `priority_min` and `priority_max`, and is refused past
them, naming the host repo. `tune PROVIDER.lanes N` sets the calling
tenant's cap on that provider, up to the provider's lanes; the
provider's lanes and `lanes_max` are the host repo's.

### D6. An unreachable ledger, and joining it

When the ledger does not answer, the loop starts no new turn, lets
running turns complete, keeps their leases' heartbeats retrying, and
shows the ledger as unreachable in `status` with one notice in the
orchestrator's inbox. It never falls back to its own rows, which would
take a lane twice. On first start with a `ledger` key, the loop copies
its live holds and this week's rows into the ledger, keyed so a second
run copies nothing, and marks its own rows copied.

### D7. Names other drafts align to

Database `lagrange_capacity` on the host's platform cluster; host
profile key `ledger` (its URL); notification channel
`lagrange_capacity`; command and MCP tool `share --priority N`; host repo
keys per tenant `loop: [priority:, priority_min:, priority_max:]`; the
provider kinds and keys of `schedule-coder-turns-across-credentials`
(D10 there).

## Reuse record

- `Lagrange.Engine.Cancellation`'s row-lock pattern for the lease
  transaction.
- The host's platform cluster and per-tenant roles of
  `deployment/FR-204`; the connection budget of `deployment/FR-205`.
- `LagrangeHost.Allocation` and the tenant rows of `host-owns-the-machine`
  for tenant names and per-tenant settings.
- The pick, providers, kinds and turn script of
  `schedule-coder-turns-across-credentials`, unchanged; only where its
  rows live moves.
- `coding-loop/FR-66` run events, which record each lease taken or
  refused with its inputs in the loop's own database.

## Risks / Trade-offs

- [The ledger is a shared point of failure] A loop without it starts no
  turn; the platform cluster is already every tenant's dependency, and
  running turns complete.
- [Row-lock contention] One short transaction per turn start on a
  handful of providers; turns start minutes apart. No timing is claimed
  until task 4.1 measures it.
- [A tenant reads another's figures] Leases and week shares by tenant
  name are visible to every tenant on the host; changes, runs and events
  are not. A host that must hide the names can give tenants opaque names.
- [A priority race] Two loops reading the order at once are serialised
  by the provider's row lock, so only one takes the lane.

## Migration Plan

Converge the capacity database and provider rows, then add `ledger` to
each tenant's profile one at a time; each joining loop copies its rows
once (D6). Rollback is removing `ledger`: the loop goes back to its own
rows, which it kept.

## Enforcement

Tests per scenario against a Postgres test database with two loop
processes and two ledger roles, a property test that live leases never
pass lanes under concurrent takes, a render test of the host's converge,
and a measured run of two tenants on one host (task 4.1).

## Open Questions

None.
