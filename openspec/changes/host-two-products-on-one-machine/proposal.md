## Why

Axonn and Reelsberry are meant to share `130.17.18.224`, one x86_64 machine with 7 GB of RAM. They live in two repositories, each with its own inventory, secrets and Lagrange pin, and host roles come from each product's pin.

`deployment/FR-094` covers several products named in one inventory. It does not cover two repositories. A plain converge of the second product replaced `Caddyfile`, `caddy.env`, `garage.toml`, `nftables.conf`, `pgbackrest.conf`, the drift unit and `lagrange-as`, and stopped the first product's slots. The in-flight `refuse-a-product-the-inventory-does-not-name` makes that converge refuse. This change is what lets it proceed.

A working prototype (12 role files, not landed) ran the two side by side in a rehearsal container, with hand fixes the roles do not make and a stand-in release. It left the question of two pins unanswered and shares one epmd, which its own logs show is a hazard.

## What Changes

- One product is the host owner and writes every per-machine file. Its inventory lists guests in `lagrange_host_guests`. A guest's inventory names the owner in `lagrange_host_owner`.
- The owner writes a ledger at `/etc/lagrange/host.json`. A guest reads it before any change and refuses when it finds no row for itself. A guest lists no neighbours and carries no budget for the machine.
- A guest's converge writes only paths named for its product, its database and roles, its bucket and its one site file under `/etc/caddy/sites/`.
- The owner's preflight refuses a combined memory or connection budget that does not fit, naming each product and number.
- Each product runs its own epmd on its own port. `mix host.converge` refuses any port two products claim, across slot ranges, dist, epmd and scratch ports.
- Each product keeps its own dumps, restic repository, object sync, drill and escrow. The owner alone holds pgBackRest, whose WAL is cluster-wide.
- A same-inventory run stops overwriting one product's escrow with another's.
- An integer host contract in the role manifest decides whether two pins may share a host. Both sides evaluate one rule before any change.
- A `cohost` Molecule scenario adds a guest beside a serving owner, each from its own role tree, and grades the probe, the machine files and the owner's process ids.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-125` to `deployment/FR-133`. `deployment/FR-094` stays as the in-flight change leaves it.

## Non-Goals

- Two operators who distrust each other. Both converges run as root under one operator. Sole writing is checked by a snapshot, and the runtime boundary is accounts, firewall, database roles and cookies.
- A guest using the hosting extension, the tenants cluster, the pooler, the Caddy admin socket or on-demand TLS.
- Handing the owner role to another product. Retiring an owner with guests is refused.
- A third repository for the machine, containers or virtual machines.
- CPU limits.
- More than one guest on 7 GB. The list form allows it, the budget decides, and the scenario proves one.

## Impact

Nothing changes for a host with neither variable: no ledger, the same files, the same firewall form. `products.yml` gains an optional `epmd_port`, default 4369, so a same-inventory host with two products must set it on the second. A same-inventory second product's escrow moves to `ops/secrets/<product>.sops.yaml`.

Mostly `packages/lagrange_host/priv/ansible/roles/`, `LagrangeHost.Inventory` and a new scenario under `packages/lagrange_host/priv/ansible/molecule/`. `sandbox_databases` in `lagrange_hosting` keeps its one pooler and gains a refusal for a guest.

The change waits for Axonn to be stable on the shared host, and it is only drafted here. The design reads the `backups` and `escrow` roles at `lane/hostops-backup` (`9192f95a`), so its build starts after that line lands.

## Consumers

- `ops/ansible/inventory/group_vars/all/budget.yml` in Axonn holds the owner's budget, and its `products.yml` gains the guest row.
- Reelsberry joins as the guest with `lagrange_host_owner` and its own `reelsberry.axonn.io` site.

Cost: about 400 lines of role changes, the size of the prototype's patch, one Molecule scenario, and a number to keep at each change to the shared surface.
Escape hatch: a host with neither variable behaves as before, and a product that outgrows the machine retires as a guest and moves away with its own dump and escrow.
