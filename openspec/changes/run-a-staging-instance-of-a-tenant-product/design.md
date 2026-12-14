## Context

See proposal.md, Why. The tree read is `server/main` at `c0e1f7a194`.

- `LagrangeHost.Inventory.plays/2` makes a product a tenant when `lagrange_host` or `lagrange_host_owner` is set in its group vars; the tenant play derives from that.
- A host's converge writes `/etc/lagrange/host.json` from its allocation: every row's slots, epmd port, domains, release, routes and database connections. The tenant play reads it in `platform/tasks/host_ledger.yml` and sets `lagrange_ledger_row = tenants[lagrange_product]`; the platform defaults take `lagrange_slot_table` and `lagrange_epmd_port` from that row, and the domains are set from it.
- The tenant play's per-product roles loop over `lagrange_host_products`, which is the tenant's `lagrange_products`. Reelsberry's lists `reelsberry` with epmd port 4371.
- `kernel.env.j2` wrote `PORT`, `ADMIN_PORT` and `LAGRANGE_PLATFORM_UPSTREAM` from `lagrange_default_slot_table`; the slot env files overwrite `PORT` per slot, but the upstream the hosting extension's Caddy client reads stayed production's.

## Goals / Non-Goals

Goals: `--instance` for a tenant with no row of its own in its inventory; the allocation read from one place; production's converge unchanged.

Non-Goals: see proposal.md.

## Decisions

### D1. The tenant declares the name, the host owns the row

The tenant lists `lagrange_instances: [NAME]`. `LagrangeHost.instance!/3` checks NAME against that list for a tenant, and against `lagrange_tenants` rows of the release for a host repo, before anything runs, so a typo never reaches the host.

Alternative: copy the row (index, domains) into the tenant's inventory. Rejected: two sources for one allocation drift, and the index decides ports another product may hold.

Alternative: accept any `--instance` and let the ledger refuse. Rejected: the refusal comes after ssh and tools, and S3 of FR-2213 already refuses before the host.

### D2. The converge names the instance as the only product

The converge passes `lagrange_product=NAME`, `lagrange_release_name=R`, `lagrange_instance_release=R` and `lagrange_products: [{name: NAME}]` as extra vars. Extra vars outrank the tenant's group vars, so the per-product roles run for NAME alone and production's entry, with its epmd port, never enters the run. No domain is passed: the ledger row's domains are set by the existing task.

### D3. The ledger row must name the release

A new assert in `host_ledger.yml`, after the existing refusal that names a missing row, stops the converge when `lagrange_ledger_row.release` differs from `lagrange_instance_release`, naming the host repo's row to set. A row without `release` is production's of another product, and an instance converge onto it would replace that product.

### D4. An instance's ports come from its row in either repo

`host_context` gets `lagrange_instance_row` (the allocated row named `lagrange_product`) and `lagrange_instance_release` (its `release`). The platform defaults take `lagrange_slot_table` and `lagrange_epmd_port` from the ledger row for a tenant, from `lagrange_instance_row` for a host repo's instance, and as before otherwise. `kernel.env.j2` uses `lagrange_slot_table` with the default table as fallback. Production keeps its values: a tenant's ledger row equals its slots, and a host repo's production falls back as before.

## Risks / Trade-offs

- A host repo's instance converge runs the host play with `lagrange_product=NAME`; host roles that iterate `lagrange_host_products` were not reviewed for an instance here, as in `run-a-staging-instance-of-a-product`.
- The instance's database `NAME_prod` lives on the owner's platform cluster with roles `NAME_app*`, as for any tenant; the host's database connection budget counts the row once the host repo lists it.

## Forward review

### Related changes

- `run-a-staging-instance-of-a-product` (approved): the host repo's instance row and `--instance`, which this change extends to tenants and whose port fallback it corrects.
- `host-owns-the-machine`: the ledger and the tenant play this change reads.
- `stage-each-landing`: the loop's staging deploy, which passes `--instance` the same way for a tenant.

### Options

One-way door: stored data. The instance's database and env file are named for the name in `lagrange_instances` and the host's row.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Name in the tenant, row in the host ledger (chosen) | one list key, one assert | one name per instance | low: one source for ports | ~60 |
| Copy the row into the tenant's inventory | index and domains in two repos | drift per instance | ports collide on drift | ~40 |
| Let the ledger alone decide which names exist | none locally | none | refusal only after ssh and tools | ~30 |

Switch if: a tenant runs instances on a host whose repo it does not reach (then the ledger must carry a per-tenant list).

### Load and time budget

An instance converge costs a tenant converge; the name check reads local YAML in milliseconds.

### Complexity

O(instances) to check the name; one today.

### Resource bounds

The instance holds its row's slots, epmd port and database connections, budgeted by the host repo's allocation.

### Recursion and re-entry

`deploy.sh --push` passes `--instance` to its inner converge (`run-a-staging-instance-of-a-product`), which takes this change's tenant path.

### Failure and degraded mode

A refused name fails before any host command; a missing or foreign ledger row stops the converge in its pre-tasks, before any change. Production keeps serving either way.

### Security and tenancy

The instance gets its own accounts, env file, database and roles. The release assert stops an instance converge from taking over another product's row.

### Public interface

New: the inventory key `lagrange_instances` for a tenant, the extra var `lagrange_instance_release`. Unchanged: every command without `--instance`.

### Observability

The converge's plan notes say the instance serves on its ledger row; `mix host.status --instance NAME` reports it as for production.

### Second and third step

The loop stages a tenant product after each landing with `--instance`; a third product's staging needs only its row and its list entry.

### Grounding

`packages/lagrange_host/lib/lagrange_host.ex` (`instance!/3`), `lib/lagrange_host/inventory.ex` (`plays/2`), `lib/mix/tasks/host.converge.ex`, `priv/ansible/roles/platform/tasks/host_ledger.yml`, `priv/ansible/roles/platform/defaults/main.yml:2,40`, `priv/ansible/release_env/kernel.env.j2:21,32-33`; Reelsberry `ops/ansible/inventory/group_vars/all/products.yml`.
