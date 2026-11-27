
# SCR-002: harden-the-shared-host edits FR-203, FR-204 and FR-209 with no order against the two host changes

Status: accepted

## Trigger

Signature: contradiction
Criterion: `deployment/FR-203`, `deployment/FR-204`, `deployment/FR-209`
Iterations affected: 0 (found by the overlap scan drafted as `verification/FR-1137`)
Cost to date on this criterion: $0.00

## Current text

`.openspec.yaml` of this change (newest copy, `lane/host-harden`) has no
`depends_on:` line.

Overlap scan of 2026-11-06 over every local `lane/*` branch and `main`,
open changes only, each change read from its newest lane copy:

| Id | `host-two-products-on-one-machine` (in-progress, 37/40, `lane/host-harden`) | `host-owns-the-machine` (in-progress, 25/43, `lane/edge-impl`) | this change (in-progress, 7/25, `lane/host-harden`) |
|---|---|---|---|
| `deployment/FR-203` | ADDED | MODIFIED | MODIFIED |
| `deployment/FR-204` | ADDED | none | MODIFIED |
| `deployment/FR-209` | ADDED | MODIFIED | MODIFIED |

This change's three MODIFIED blocks hold the requirement's text plus its
own sentences, and only the scenarios it adds: `FR-203/S6`, `S7`;
`FR-204/S5`; `FR-209/S4`, `S6`, `S8`.

## Why the loop cannot satisfy it

Archive replaces the whole requirement with a MODIFIED block. As
written, archiving this change drops `FR-203/S1` to `S5`, `FR-204/S1` to
`S4` and `FR-209/S1`, `S2`, `S3`, `S5`, `S7` from the living spec. Against
`host-owns-the-machine`, whichever of the two archives second drops the
other's edit of `FR-203` and `FR-209`: either the host and tenant
reading or this change's after-reload, build-slice and removal lines.
No `depends_on` orders the three changes.

## Fault layer

Spec

## Proposed replacement

Order: `host-two-products-on-one-machine`, then `host-owns-the-machine`
(SCR-001 of that change), then this change. `host-owns-the-machine`
already plans it: its proposal's Non-Goals say this change's lines
"re-read 'owner' as the host's converge and 'guest' as a tenant's", and
its design names this change as in flight on the same roles.

`.openspec.yaml`, one line added after `level: platform`:

```yaml
depends_on: [host-two-products-on-one-machine, host-owns-the-machine]
```

`specs/deployment/spec.md`: the three blocks under `## MODIFIED
Requirements` become the following, in full. `FR-203` and `FR-209` are
`host-owns-the-machine`'s blocks plus this change's sentences and
scenarios, read as host and tenant. `FR-204` is
`host-two-products-on-one-machine`'s block plus this change's sentence
and scenario; `host-owns-the-machine` does not modify it, so it keeps
the owner and guest words of the living text.

```markdown
### Requirement: `deployment/FR-203` — the host alone writes and reloads the edge

The host's converge SHALL write every tenant's site file from the tenant's row and SHALL validate the result before it reloads Caddy. A tenant SHALL NOT write under `/etc/caddy` or reload Caddy, and its accounts SHALL NOT join the `caddy` group, except the release account of the one tenant whose row holds an edge part with runtime routes (`deployment/FR-237`). No tenant's readiness SHALL delay, stop or prevent Caddy's start or reload. After a reload, the host SHALL run the configured after-reload commands, which the hosting extension uses to ask its reconciler for a pass, and the server holding routes registered at runtime SHALL keep its name.

#### Scenario: a tenant's site loads without a restart {#deployment/FR-203/S1}

- **WHEN** the host converges with `shop`'s row and `shop` then serves
- **THEN** `shop`'s host name answers through Caddy, `demo`'s still does, and Caddy's main process is the same one

#### Scenario: an invalid site does not reach the edge {#deployment/FR-203/S2}

- **WHEN** the rendered site of `shop`'s row fails `caddy validate`
- **THEN** the host's converge fails naming the tenant before any reload, and Caddy keeps serving what it had

#### Scenario: a tenant holds no edge administration {#deployment/FR-203/S3}

- **WHEN** `shop`'s accounts open Caddy's admin socket or ask sudo to reload `caddy.service`
- **THEN** both are refused, and no account of `shop` is in the `caddy` group

#### Scenario: a hung tenant does not take another's site down {#deployment/FR-203/S4}

- **WHEN** `demo`'s slots accept connections and never answer, and Caddy restarts
- **THEN** Caddy starts without waiting for `demo`, `shop`'s host name answers, and `demo`'s answers 502

#### Scenario: a Caddy package change waits for no tenant {#deployment/FR-203/S5}

- **WHEN** the host's pin moves the Caddy package while `demo` is not ready
- **THEN** Caddy runs again by the end of the host's converge and `shop`'s host name answers

#### Scenario: a route registered at runtime survives the host's reload {#deployment/FR-203/S6}

- **WHEN** a route is registered through the admin socket and the host's converge reloads Caddy
- **THEN** the after-reload commands run and the route answers again

#### Scenario: the runtime routes' server keeps its name {#deployment/FR-203/S7}

- **WHEN** the host's Caddyfile with a tenant's site is adapted
- **THEN** the server holding the tenant listener of the tenant whose row names the hosting extension is still `srv0`
```

```markdown
### Requirement: `deployment/FR-204` — a guest uses the owner's cluster through its own roles

A guest SHALL connect to the owner's platform cluster over loopback TCP with its own password, as `<product>_app`, `<product>_app_migrator` and `<product>_app_system` on `<product>_prod`. Its converge SHALL create those through the local `postgres` account and SHALL NOT write the cluster's configuration or restart it. One product's roles SHALL NOT connect to the other's database. A guest SHALL NOT use the pooler, and a guest that registers the tenants cluster or the pooler SHALL be refused before any change. A restart of the cluster by the owner SHALL leave the guest's pool reconnecting without a restart of the guest.

#### Scenario: neither product connects to the other's database {#deployment/FR-204/S1}

- **WHEN** each of `demo`'s and `shop`'s three roles connects to each product's database, with its own password over TCP and through the socket
- **THEN** only a product's own roles connect to its own database

#### Scenario: a guest's converge leaves the cluster running {#deployment/FR-204/S2}

- **WHEN** `shop` converges as a guest
- **THEN** its database and roles exist, the cluster's configuration directory has no file for `shop`, and the postmaster's process id is the same

#### Scenario: a guest's release has no pooler settings {#deployment/FR-204/S3}

- **WHEN** `shop`'s release environment is written
- **THEN** `DATABASE_URL` names loopback at the platform port, no pooler variable is set, and `/run/shop-db` does not exist

#### Scenario: a guest asking for the sandbox databases refuses {#deployment/FR-204/S4}

- **WHEN** a guest's inventory sets `lagrange_tenant_pool_port` or lists a tenants cluster
- **THEN** its converge stops before any change and names the setting

#### Scenario: a guest reconnects after the owner restarts the cluster {#deployment/FR-204/S5}

- **WHEN** the owner's converge or `pg-upgrade.sh` restarts the platform cluster while `shop` serves
- **THEN** `shop`'s slots keep their process ids and `shop` answers again once the cluster is up
```

```markdown
### Requirement: `deployment/FR-209` — adding a tenant leaves the others serving

Adding a tenant SHALL NOT interrupt another tenant's serving, at any step from the host's converge with the new row to the tenant's first deploy and its later cutovers. No step of that sequence SHALL restart another tenant's slots, the database cluster, Caddy or Garage. A tenant's converge before its first release SHALL stop at the read-back that names the missing release, having changed only its own names. A later converge of the host or of a tenant SHALL NOT interrupt another tenant's serving. A tenant's deploy SHALL build under the tenant's own helper and Erlang, in a capped build slice, one build at a time across the host, while deploys of different tenants stay concurrent. Removing a tenant SHALL stop all its units and timers and remove its site, firewall rows and ledger row, the row last, while leaving its data.

#### Scenario: the first tenant answers through every step {#deployment/FR-209/S1}

- **WHEN** the steps run in order, including a deploy cutover of `shop`, with a probe of `demo`'s host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: nothing the first tenant runs on restarts {#deployment/FR-209/S2}

- **WHEN** the steps have run
- **THEN** the main process ids of `demo`'s slots, Postgres, Caddy and Garage are those from before the first step

#### Scenario: a tenant's first converge stops at the missing release {#deployment/FR-209/S3}

- **WHEN** `shop` converges before any release is installed
- **THEN** it fails naming the missing release and the next step, and after `mix host.deploy --no-start` the next converge completes

#### Scenario: a converge of the host keeps a tenant serving {#deployment/FR-209/S4}

- **WHEN** the host converges again with a probe of `shop`'s host name every 200 ms
- **THEN** the probe records no answer other than a 2xx

#### Scenario: every converge settles {#deployment/FR-209/S5}

- **WHEN** the host and each tenant converge a second time
- **THEN** none reports a change

#### Scenario: removing a tenant leaves its data {#deployment/FR-209/S6}

- **WHEN** the host's declaration drops `shop`'s row and names it in `lagrange_products_removed`
- **THEN** every unit and timer of `shop` is stopped, its site, firewall rows and ledger row are gone, `shop_prod` and its state directory remain, no alert of `shop` fires afterwards, and `demo` kept answering

#### Scenario: a tenant deploys under its own tools {#deployment/FR-209/S7}

- **WHEN** `shop` runs `mix host.deploy` and then `mix host.status`
- **THEN** the build ran under `shop`'s helper and Erlang, with no client setting naming the helper, and the status reports `shop`

#### Scenario: builds take turns and stay in their slice {#deployment/FR-209/S8}

- **WHEN** deploys of `demo` and `shop` start at once
- **THEN** both deploys run, one build waits for the other, and `shop`'s build runs in `shop-build.slice`
```

The reading applied to this change's own lines, and nothing else:

| This change's text | Merged text |
|---|---|
| the owner SHALL run the configured after-reload commands | the host SHALL run them |
| `FR-203/S6`: the owner's reload, the owner's converge | the host's reload, the host's converge |
| `FR-203/S7`: the owner's Caddyfile with a guest's site; the owner's tenant listener | the host's Caddyfile with a tenant's site; the tenant listener of the tenant whose row names the hosting extension |
| `FR-209`: a later converge of either product, a guest's deploy, deploys of different products, removing a guest | a later converge of the host or of a tenant, a tenant's deploy, deploys of different tenants, removing a tenant |
| `FR-209/S4`: `demo` converges again | the host converges again |
| `FR-209/S6`: `demo`'s inventory drops `shop`'s row | the host's declaration drops `shop`'s row (`deployment/FR-094` as `host-owns-the-machine` writes it) |

## Behavior change?

**NO**

Every SHALL and scenario above is either already in one of the three
approved changes or is this change's line under the actor names
`host-owns-the-machine` approved for it. On a machine with one host and
one tenant the owner's converge is the host's converge and the guest is
the tenant, so each scenario's observations are the same. The
`depends_on` line records an order the deltas already imply: this
change modifies requirements only `host-two-products-on-one-machine`
adds.

## Blast radius

coupled
Capabilities affected: deployment

## Downstream regeneration required

- [ ] `.openspec.yaml` (`depends_on:`)
- [ ] specs/deployment/spec.md (the three blocks above)
- [ ] contract.yaml: no row changes; the scenario ids are the same
- [ ] tests for `deployment/FR-203/S6`, `S7`, `FR-209/S4`, `S6`: only their names and wording if they say owner or guest, when `host-owns-the-machine` lands

## Alternatives considered

- `host-owns-the-machine` lands after this change and carries these
  lines. Rejected: that change is further along (25 of 43 against 7 of
  25), and its own proposal and design already place the update of this
  change's artifacts when it lands.
- Keep owner and guest words in `FR-203` and `FR-209`. Rejected: they
  would replace `host-owns-the-machine`'s host and tenant text in the
  living spec, which is the lost edit this SCR closes.

## Decision

By: person (owner), through the orchestrator under standing permissions 1, 12 and 13
Date: 2026-11-22
Rationale: Accepted as proposed. `host-two-products-on-one-machine` archived on 2026-11-17, and `host-owns-the-machine` is the reading this change moves onto, so the three MODIFIED blocks now carry the host and tenant text with this change's sentences and scenarios, and `.openspec.yaml` orders this change after both. `FR-204` is unchanged, since `host-owns-the-machine` does not modify it. Applied to `.openspec.yaml` and `specs/deployment/spec.md`; contract rows keep their ids.
