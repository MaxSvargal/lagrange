## Why

A product owner decides how long copies are kept and how often a
restore is proven. RESHER's owner set 30 days and a weekly drill when
RESHER moved its host onto `lagrange_host`, and the `backups` role
cannot say the second number at all. The drill's schedule is a literal
in the `restore-drill` item of `lagrange_backup_units`
(`Sun *-*-1..7 04:00:00 UTC`, the first Sunday of each month); a host
can only change it by copying the whole unit list. Retention is one
host variable, `lagrange_backup_retention_days` (default 35): a product
alone on its host can set it in its own inventory, but on a host that
lists several products in `lagrange_products` every product gets the
same number, and the role runs in the host play only, so a product's
row has no say.

## What Changes

- A host variable `lagrange_backup_drill_calendar` holds the drill's
  systemd calendar, defaulting to today's first-Sunday value, so a host
  that sets nothing keeps its schedule byte for byte.
- A row of `lagrange_products` may carry `backup_retention_days` and
  `backup_drill_calendar`. A row without them takes the host's values.
- What a product owns alone follows its row: the history of its assets
  bucket, and its tenant files, which become one restic snapshot per
  product, tagged with the product's name, so each product's snapshots
  are forgotten under its own number.
- What the products share follows the longest number any product asks
  for: pgBackRest's retention on the shared clusters. The drill timer
  fires on every calendar a product or the host asks for, so each
  product is drilled at least as often as it asked.
- `mix host.converge` refuses, before any change, a row whose retention
  is not a whole number of days from 1 to 3650 or whose calendar is
  empty, naming the product and the field. The `backups` role refuses,
  before it writes a unit, a calendar `systemd-analyze calendar` cannot
  parse, naming the product or the variable that holds it.

## Non-Goals

- A product's own drill. The drill stays one restore of the shared
  clusters that covers every listed product (`deployment/FR-094`); a
  guest's own drill belongs to `harden-the-shared-host`.
- A retention per product on the shared clusters. WAL and pgBackRest
  stanzas are per cluster; a product that asks for less than another
  keeps the longer copy there, and the design says so.
- Rows of `lagrange_tenants` or `lagrange_host_guests`: a guest's own
  backup is `harden-the-shared-host`'s work, and the fields here are
  named so that it can read the same keys from a guest's row.
- An alert when a drill did not run on time. A failed drill already
  alerts through its unit's `OnFailure`.
- Changing the backup times of the other units.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-362`, the drill's schedule as a
  host variable, and `deployment/FR-363`, a product row's own retention
  and drill schedule.

## Impact

- `lagrange_host`: `roles/backups` (`defaults/main.yml`, the timer
  template, `product-files-snapshot.j2`, `product-files-prune.j2`,
  `product-objects-prune.j2`, `pgbackrest.conf.j2`,
  `product-restore-drill.j2`'s files check, `product-restore.j2`'s
  `files` verb, a calendar check task),
  the row check `mix host.converge` runs before any change, the
  `backups` Molecule scenario, `usage-rules/hosts.md`.
- No package code outside `lagrange_host`; no Ash resource.

## Consumers

- RESHER: `openspec/changes/90-operate-subscriptions-backups-and-observability/design.md`
  (D13) keeps copies for `backups.retention_days` and drills once a
  week; on `lagrange_host` that becomes `backup_retention_days: 30` and
  `backup_drill_calendar: "Sun *-*-* 04:00:00 UTC"` on its row.
- Axonn: `ops/ansible/inventory/group_vars/all/products.yml` sets no
  row field and keeps 35 days and the first-Sunday drill, unchanged.

Cost: one host variable, two optional row keys, a per-product loop in
the files snapshot and prune, a per-bucket cutoff in the objects prune,
and one control-node check.
Escape hatch: set neither key and leave the variable unset; every
rendered file holds the bytes it holds today, except the files
snapshot and prune, which gain the product tag.
