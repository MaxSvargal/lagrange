## Why

A product listed in `lagrange_host_guests` is served by the host but
is in no backup the host's converge writes, apart from the platform
cluster that holds its database. Read on 2026-11-13: the `backups` role
runs for the owner only (`backups/tasks/main.yml:1-4`, gated on
`not lagrange_host_tenant`), and every list it builds is made from
`lagrange_host_products` alone: the dumps in `product-product-dumps.j2:7`,
the tenant roots in `product-files-snapshot.j2:6-9`, the assets buckets
in `lagrange_backup_object_buckets` (`backups/defaults/main.yml:8`).
`lagrange_host_guests` (`host_context/defaults/main.yml:13`) reaches
only Caddy, the ledger, accounts and firewall rows. The guest's own
form of the role is not written: `harden-the-shared-host` gates it off
(`proposal.md:5`) and its section 5 is not started.

What a rebuilt host gets back for a guest today: its database, through
pgBackRest and the owner's physical drill (`deployment/FR-207/S2` of
that change); not its tenant files, not its assets, not a logical dump
to restore one database from, and nothing the drill checks. That is
data loss on a rebuild, for a product whose owner was told its data is
backed up.

## What Changes

- The owner's `backups` role takes `lagrange_host_products` and
  `lagrange_host_guests` together as "the products this host serves"
  for four lists: product dumps, tenant files, assets buckets and the
  drill. A guest's files are one tagged snapshot like any product's
  (`deployment/FR-363`), its assets history is kept in the owner's
  crypt under its bucket's name, and its dump is one more file in the
  owner's dump directory.
- The owner's drill restores each guest's files from that guest's
  newest snapshot, samples its assets copy and runs `pg_amcheck` on
  its database in the restored cluster, and records each name in
  `last.json`.
- The drill fails, naming the guest, when a name in the ledger has no
  dump, no snapshot of an existing tenant root or no assets copy it
  should have; a guest with no tenant root or no bucket says so and
  passes.
- `mix host.converge` prints, before any change, which guests the
  owner's backup will cover and what each is missing on the host
  (a root that does not exist yet), so a person sees the gap.

## Non-Goals

- A guest's own repository, keys, drill and retention: that stays
  `harden-the-shared-host` (`deployment/FR-207`). The two forms add up:
  the owner's is the net for a host rebuild, the guest's gives the guest
  generations of its own.
- Off-host copies. Every copy here lives in the owner's Garage on the
  same machine; the accepted staging risk of `harden-the-shared-host`
  stands.
- A guest's retention number: it takes the owner's, because the guest's
  rows do not reach the owner's play; `deployment/FR-363` already
  allows a row key, and a guest row that sets one is read here.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-366`, the owner's backup and drill
  cover every product the host serves.

## Impact

- `lagrange_host`: `roles/backups` (`defaults/main.yml`,
  `product-product-dumps.j2`, `product-files-snapshot.j2`,
  `product-files-prune.j2`, `product-objects-prune.j2`,
  `product-restore-drill.j2`, `product-restore.j2`), the converge
  summary of `mix host.converge`, the `backups` Molecule scenario,
  `usage-rules/hosts.md`.
- No package code outside `lagrange_host`; no Ash resource.

## Consumers

- RESHER and Axonn on a shared host: `ops/ansible/inventory/group_vars/all/products.yml`
  lists the guest rows; the host that holds them today backs up the
  owner's data only.
- A host with no guest renders what it renders today.

Cost: one list widened in four templates, a coverage check in the
drill, one converge summary.
Escape hatch: leave `lagrange_host_guests` empty; nothing changes.
