## Context

`roles/backups` runs in the host play (`roles.exs`, `host:`) and reads
the products from `lagrange_host_products`, the rows of
`lagrange_products` (default: the one product the play converges). It
keeps four kinds of copy, and they are not shaped alike:

| Copy | Where | Scope | Retention today |
|---|---|---|---|
| pgBackRest full, diff and WAL | `<host>-backups` bucket, stanzas `platform` and `tenants` | one per cluster, every product's database inside | `repo1-retention-full={{ lagrange_backup_retention_days }}` |
| Assets history | rclone crypt, `objects-history` and `objects-<bucket>-history` | one history per assets bucket, so per product | `product-objects-prune.j2`, one cutoff for every history |
| Tenant files | restic repository | one snapshot holding every product's tenant root | `product-files-prune.j2`, `forget --keep-daily N` over the whole repository |
| Product dumps | `/var/lib/<host>-backup/dumps` | one overwritten file per product | none; one generation |

The drill (`product-restore-drill.j2`) restores both clusters into
scratch, compares them with production, samples the assets copy, and
restores restic's `latest` to check sampled git workspaces. Its timer
comes from the `restore-drill` item of `lagrange_backup_units`.

A product alone on its host already sets `lagrange_backup_retention_days`
in its own inventory, because the host play reads that inventory. The
gap is the drill's literal calendar, and per-product numbers on a host
that lists more than one product.

`harden-the-shared-host` (in progress) gives a guest product its own
run of this role, with its own restic repository, dump generations and
a drill on `Sun *-*-8..14`. It reads the guest's own
`lagrange_host_products`, so a guest that sets the row keys of this
change gets them through the same lookups.

## Goals / Non-Goals

**Goals:**
- A product owner's two numbers are two keys on the product's row.
- A host that sets nothing renders what it renders today, except the
  restic tag (D3).
- No product gets fewer days or fewer drills than its row asks for.

**Non-Goals:**
- Per-product pgBackRest retention (impossible on a shared cluster).
- A per-product drill on the owner's side.

## Decisions

**D1. One variable and two row keys, resolved once in defaults.**
`defaults/main.yml` gains:

```yaml
lagrange_backup_drill_calendar: "Sun *-*-1..7 04:00:00 UTC"
lagrange_backup_product_retention: "{{ dict(lagrange_host_products | map(attribute='name') | zip(lagrange_host_products | map(attribute='backup_retention_days', default=lagrange_backup_retention_days) | map('int'))) }}"
lagrange_backup_drill_calendars: "{{ lagrange_host_products | map(attribute='backup_drill_calendar', default=lagrange_backup_drill_calendar) | unique | list }}"
lagrange_backup_cluster_retention: "{{ lagrange_backup_product_retention.values() | max }}"
```

The `restore-drill` item's `calendar` becomes
`{{ lagrange_backup_drill_calendars }}`, and every other item keeps its
string. Alternative: let a product override `lagrange_backup_units`.
Rejected: a product would copy eleven items to change one field, and
miss the next item the platform adds.

**D2. The timer template takes a string or a list.**
`product-backup-unit.timer.j2` writes one `OnCalendar=` line per entry
when `item.0.calendar` is a list, and the one line it writes today when
it is a string. systemd fires a timer with several `OnCalendar=` lines
on each of them (`systemd.timer(5)`), so the union of the rows'
calendars needs no merge logic: a weekly row and a monthly row fire
weekly, plus the first Sunday's run, which is the same day and the same
minute and so is one run. The Molecule check "the drill's calendar
lists only first Sundays" reads every `OnCalendar` of the timer instead
of the first.

**D3. Tenant files become one restic snapshot per product, tagged.**
`product-files-snapshot.j2` runs `restic backup --tag <product>
<root>` once per product whose root exists (the multi form's `-d`
check, applied to both forms). `product-files-prune.j2` runs one
`forget --tag <product> --keep-hourly 48 --keep-daily <N>` per product,
then `forget --tag '' --keep-hourly 48 --keep-daily <longest>` for the
snapshots taken before the change (restic matches untagged snapshots
with an empty `--tag`), then the one `prune` and `check` it runs today.
The drill's `check_workspaces` restores `latest --tag <product>` per
product into `<drill>/files/<product>` and samples workspaces from each,
and its record gains `files: {<product>: <snapshot id>}`.
`product-restore.j2`'s `files` verb gains `--product <name>`: with it,
`latest` means `latest --tag <name>`; without it and without
`--snapshot`, it restores each product's `latest --tag` in turn, so an
in-place restore never brings back one product's tree alone because
its snapshot happened to be the newest. `--snapshot <id>` keeps its
meaning. Alternative:
one restic repository per product. Rejected here: it is the guest form
of `harden-the-shared-host`, with its own keys and bucket; for rows of
one inventory it would add a repository, a password and an escrow
entry per product to change one number.

**D4. The objects prune takes a cutoff per bucket.**
`lagrange_backup_object_buckets` pairs each bucket with its product
(the first is `lagrange_product`'s assets bucket, then `<name>-assets`
per other row), and `product-objects-prune.j2` computes one cutoff per
history from that product's retention.

**D5. Shared clusters keep the longest.** `pgbackrest.conf.j2` writes
`repo1-retention-full={{ lagrange_backup_cluster_retention }}`. With
one product, that is the product's own number, so RESHER's 30 reaches
pgBackRest. With several, a product that asks for less keeps the
longer copy of its rows in the cluster backup; `usage-rules/hosts.md`
says so beside the keys. Deleting earlier for one product needs a
cluster of its own, which no host has today.

**D6. Two checks, where each can be decided.**
The control node decides the shape: `LagrangeHost.Inventory` gains a
row check that `mix host.converge` runs beside `port_overlap/2`, before
Ansible starts; `backup_retention_days` an integer 1..3650 and
`backup_drill_calendar` a non-empty string, each refusal naming the
product, the field and the value. The host decides the grammar: the
role's first task, before `units.yml`, runs `systemd-analyze calendar`
once per entry of `lagrange_backup_drill_calendars` (`check_mode:
false`, `changed_when: false`), and fails naming the row's product, or
`lagrange_backup_drill_calendar` for the host's value. Alternative:
parse systemd calendars in Elixir. Rejected: a second grammar that
drifts from the one that fires the timer. A refusal here protects the
drill: a timer with an unreadable calendar never fires, and nothing
would say so.

The upper bound 3650 is not a policy; it catches a value in hours or
seconds typed as days.

Enforcement: `deployment/FR-362/S1`, `S2` and `deployment/FR-363/S1`
to `S3` render the role's templates and run the row check in
`packages/lagrange_host/test/backups_schedule_test.exs` (async, through
`priv/bin/render.sh`); `deployment/FR-362/S3` and `deployment/FR-363/S4`
run in the `backups` Molecule scenario from
`packages/lagrange_host/test/backups_schedule_molecule_test.exs` under
`:integration_docker`.

### Reuse record

- `priv/bin/render.sh` and the render pattern of
  `test/backups_drill_archive_wait_test.exs`: reused for the render
  scenarios.
- `LagrangeHost.Inventory.port_overlap/2` and its call in
  `Mix.Tasks.Host.Converge`: the place and shape of the row check.
- `product-files-snapshot.j2`'s multi form `-d` loop: reused for both
  forms (D3).
- systemd's several `OnCalendar=` lines: adopted instead of merging
  calendars (D2).
- restic `--tag` and `forget --tag ''`: adopted (D3).
- `molecule/backups`: extended with a second row and an untagged
  snapshot for `deployment/FR-363/S4`.

## Risks / Trade-offs

- [A product's copy in the cluster backup outlives its row's number on
  a shared host] -> D5 states it, the usage rule says it, and the
  owner can lower every row together.
- [The first prune after the change forgets nothing tagged, so the
  repository holds both forms for up to the longest retention] -> the
  untagged snapshots age out under the longest number; disk grows by at
  most one retention of tagged snapshots, which the files snapshot is
  deduplicated against.
- [The owner and a guest both ask for weekly drills and two scratch
  clusters meet on one host] -> out of this change: the guest's drill
  is `harden-the-shared-host`'s, whose `deployment/FR-207/S5` keeps
  them in different weeks; that change should read the guest's row
  calendar and keep its own check.

## Migration Plan

Lagrange first: a host that sets nothing converges with the restic
tag as the only change. RESHER then sets `backup_retention_days: 30`
and `backup_drill_calendar: "Sun *-*-* 04:00:00 UTC"` on its row (or
`lagrange_backup_retention_days: 30` and
`lagrange_backup_drill_calendar` in its inventory, which is the same
for a product alone) and converges. Rollback: drop the keys; the
timer returns to the first Sunday on the next converge, and tagged
snapshots stay readable by `<host>-restore files`.
