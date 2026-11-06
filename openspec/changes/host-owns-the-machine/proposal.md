## Why

`host-two-products-on-one-machine` put Axonn and Reelsberry on `130.17.18.224` by making Axonn the host owner: its inventory carries Reelsberry's row in `lagrange_host_guests` with hand-picked ports and subordinate ids, its repository holds Reelsberry's edge site, and its Lagrange pin decides what the machine can do for a guest. Axonn's old pin could not render the guest site loop, so a Reelsberry change waited on an Axonn release. The two products are not alike: one writes the machine and names the other, and the other reads a ledger and hopes.

## What Changes

- The machine becomes its own declared unit, the host repo: a Mix project that pins Lagrange like a product, keeps an inventory with one host per machine, and lists each tenant by name, index and domains. `mix host.converge` from it writes every per-machine file and the ledger. No product's inventory names another product.
- Every product is a tenant. Its inventory names its host, `lagrange_host`, and nothing of the machine: no slots, no port mapper port, no subordinate ids, no site file. Its converge reads its row from the ledger and writes only paths named for its product. A product alone on a machine is the host and its sole tenant from one repository, on the same code path.
- Lagrange allocates each tenant's slot ports, dist ports, port mapper port and subordinate id range from the tenant's index, by one rule in one Elixir module, into a generated `allocation.yml` the host repo commits. The index is explicit, never reused, and a tenant's numbers hold while it has a ledger row. `LagrangeHost.Inventory.port_overlap/2` stays as the guard over the allocation and the machine's reserved ports.
- The host's converge renders each tenant's edge site from its domains and slots with literal values, adds the edge parts its extensions declare, validates, then reloads. No site file is hand-written, and the host repo keeps only the machine `Caddyfile` of global options.
- The machine's secrets, pgBackRest, Garage, the toolchain, the firewall and the drift timer belong to the host repo. The host has no daemon: `lagrange-drift.timer` runs a check-mode converge from the tree the host's converge leaves.
- A live owner and guest move over with the same ports, so nothing restarts: the host's converge adopts the owner-form ledger and the owner's machine secrets, each product moves its pin with `mix lagrange.upgrade`, and the upgrader strips the owner and guest variables.
- **BREAKING**: `lagrange_host_owner`, `lagrange_host_guests`, `lagrange_host_guest`, `lagrange_host_cohosted`, `lagrange_default_slot_table`, a row's `slots`, `epmd_port`, `subid_start` and `caddy_site` go, and an inventory that sets one is refused by name with the line to write instead.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-227` (the host is a declared unit), `FR-228` (allocation from the index), `FR-229` (generated edge sites), `FR-230` (a symmetric tenant), `FR-231` (migration from owner and guest), `FR-236` (an extension owns its part of the edge) and `FR-237` (runtime routes in a tenant's namespace). Modifies `FR-094` (what one inventory with several products means), and `FR-202`, `FR-203`, `FR-206`, `FR-209` from `host-two-products-on-one-machine`, which this change reads as host and tenant.

## Non-Goals

- Hardening lines of `harden-the-shared-host`: the memory and connection budget, dump generations, drills, in-place restore, removal patterns and the contract integer. They keep their oracles and re-read "owner" as the host's converge and "guest" as a tenant's. Their artifacts are updated when this change lands, not here.
- More than one machine per host repo in this change's scenarios. The inventory form allows it and `--host` already picks one.
- A tenant that serves a different machine's edge, or two machines sharing a tenant.
- Containers or virtual machines per tenant, CPU limits, off-host backup copies.
- Changing a running tenant's index. Its ports move only through retirement and a new row.
- A tenant's own hand-written Caddy snippet or Caddyfile. The tenant template and the extensions' edge parts cover both products; a need they cannot cover is a change to an extension's edge part in the platform.

## Impact

`packages/lagrange_host`: `LagrangeHost.load/1` (a declaration without a release), a new `LagrangeHost.Allocation`, `LagrangeHost.Inventory.port_overlap/2`, `LagrangeHost.Playbook` (a host play and a tenant play), `mix host.converge` (allocation staleness), a new `mix lagrange_host.upgrade`, the `platform`, `accounts`, `confinement`, `firewall`, `toolchain`, `drift`, `backups`, `objects` and `escrow` roles, `host_ledger.py`, `base/tasks/old_names`, the `cohost`, `products` and `names` scenarios. `packages/lagrange_model_access`: the gate variable in `media_programs` and `agent_cli`. `packages/lagrange_hosting`: its edge part and `CaddyClient`'s route prefix. `packages/lagrange_storage`: a role manifest holding the `/store/*` edge part. The hosting extension's machine variables (`lagrange_slot_ready_ask`, the gateway unit) reach the host play through the tenant row's `extensions`.

## Consumers

- Axonn: `ops/ansible/inventory/group_vars/all/products.yml` carries Reelsberry's guest row and `ops/caddy/sites/reelsberry.caddy` its site; both go, and Axonn becomes tenant index 0 of the new host repo.
- Reelsberry: `ops/ansible/inventory/group_vars/all/slots.yml` and `lagrange_host_owner` go; it becomes tenant index 1 and names its host.

Cost: one module (`LagrangeHost.Allocation`), one upgrader, one `kind` in `ops/host.exs`, one template, and a host repo per operator.
Escape hatch: a product alone on a machine keeps one repository, and declares itself the host and the only tenant.
