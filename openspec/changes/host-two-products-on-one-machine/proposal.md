## Why

Axonn and Reelsberry are meant to share `130.17.18.224`, one x86_64 machine with 7 GB of RAM. They live in two repositories, each with its own inventory, secrets and Lagrange pin, and host roles come from each product's pin.

`deployment/FR-094` covers several products named in one inventory. It does not cover two repositories. A plain converge of the second product replaced `Caddyfile`, `caddy.env`, `garage.toml`, `nftables.conf`, `pgbackrest.conf`, the drift unit and `lagrange-as`, and stopped the first product's slots. The guard from `refuse-a-product-the-inventory-does-not-name` is live on main and makes that converge refuse. This change is what lets it proceed.

A working prototype (12 role files, not landed) ran the two side by side in a rehearsal container, with hand fixes the roles do not make and a stand-in release. It left the question of two pins unanswered and shares one epmd, which its own logs show is a hazard.

## What Changes

- One product is the host owner and writes every per-machine file. Its inventory lists guests in `lagrange_host_guests`. A guest's inventory names the owner in `lagrange_host_owner`.
- The owner writes a ledger at `/etc/lagrange/host.json` as its last step, so a row means the machine is ready for that guest. A guest reads it before any change and refuses when it finds no row for itself. A guest lists no neighbours and carries no budget for the machine.
- The owner counts only its own inventory when it meets a product on the host, so an owner that lost a guest's row stops instead of passing. A guest names nothing for removal.
- The owner is the only writer of the edge and of AppArmor profiles. It renders the guest's site from the guest's row and reloads Caddy. A guest's converge writes only paths named for its product, its database and roles, and its bucket.
- A machine converge lock refuses a second converge at once, naming the holder.
- The owner's preflight refuses a combined memory or connection budget that does not fit, naming each product and number. A per-database connection limit makes the share real at runtime.
- Each product runs its own epmd on its own port. `mix host.converge` refuses any port two products claim, across slot ranges, dist, epmd and the machine's reserved ports.
- A guest deploys through its own helper, its own Erlang and a capped build, one build at a time across the machine.
- Each product keeps its own dump generations in its own restic repository, object sync, drill and escrow, and restores its own database in place while the other keeps serving. The owner alone holds pgBackRest, whose WAL is cluster-wide.
- One integer host contract in the role manifest decides whether two pins may share a host. A guest refuses unless it matches the ledger's, naming who moves first. The owner prints it and never refuses.
- A `cohost` Molecule scenario adds a guest beside a serving owner, each from its own role tree, and grades the probe, a snapshot of every machine write and the owner's process ids. A probe on a throwaway real-kernel VM comes first, because Docker cannot show AppArmor attachment.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-202` to `deployment/FR-210`. Modifies `deployment/FR-094` (what each side counts as named) and `deployment/FR-147` (what each restore verb waits for).

## Non-Goals

- Two operators who distrust each other. Both converges run as root under one operator. Sole writing is checked by a snapshot, and the runtime boundary is accounts, firewall, database roles and cookies.
- A guest using the hosting extension, the tenants cluster, the pooler, the Caddy admin socket or on-demand TLS.
- Handing the owner role to another product. Retiring an owner with guests is refused, and an owner leaving the host means moving the guest first.
- Off-host copies. Every backup copy sits on this machine's Garage, so losing the machine or its disk loses both products. This is accepted while the host counts as staging and not for production. `design.md` names the first task once that risk is lifted.
- One inventory listing several products, and its escrow overwrite. That shape stays as `deployment/FR-094` has it, and any fix to it is another change.
- A third repository for the machine, containers or virtual machines.
- CPU limits and a disk budget. Disk is a stated risk with a measurement in the migration.
- More than one guest on 7 GB. The list form allows it, the budget decides, and the scenario proves one.

## Impact

Nothing changes for a host with neither variable: no ledger, no lock, the same files, the same firewall form. `products.yml` gains an optional `epmd_port`, default 4369, and a row may carry `caddy_site`, as a product's row already can. `<p>-restore` gains a `database` verb for every product. It needs dumps in restic, which only a host with either variable gets.

Mostly `packages/lagrange_host/priv/ansible/roles/`, `LagrangeHost.Inventory`, `priv/bin/deploy.sh`, `LagrangeHost.host_command/2` and a new scenario under `packages/lagrange_host/priv/ansible/molecule/`. `lagrange_hosting` sets one after-reload hook, and `sandbox_databases` keeps its one pooler and gains a refusal for a guest.

The change waits for Axonn to be stable on the shared host, and it is only drafted here. No scenario has been run.

## Consumers

- `ops/ansible/inventory/group_vars/all/budget.yml` in Axonn holds the owner's budget, its `products.yml` gains the guest row, and `ops/caddy/sites/reelsberry.caddy` holds the guest's site.
- Reelsberry joins as the guest with `lagrange_host_owner`, rewrites nothing on the edge, and its `ops/caddy/Caddyfile` moves into Axonn's row file with literal values.

Cost: role changes above the prototype's 400 lines because of the backup verb, the removal path and the helper wiring, one Molecule scenario, one VM probe, and one integer to keep at each change to the shared surface.
Escape hatch: a host with neither variable behaves as before, and a product that outgrows the machine retires as a guest and moves away with its own dump and escrow.
