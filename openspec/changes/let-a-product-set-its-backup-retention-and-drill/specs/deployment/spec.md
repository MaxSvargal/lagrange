## ADDED Requirements

### Requirement: `deployment/FR-362` - the restore drill's schedule is a host setting

The restore drill's timer SHALL fire on the systemd calendar the host's
`lagrange_backup_drill_calendar` holds, and a host that does not set it
SHALL keep the first Sunday of each month at 04:00 UTC. A calendar
`systemd-analyze calendar` cannot parse SHALL stop the `backups` role
before it writes or restarts any unit, naming the variable and the
value, and the timers SHALL keep the calendar they had.

#### Scenario: a host that sets nothing keeps its drill {#deployment/FR-362/S1}
- **GIVEN** a host whose vars do not set `lagrange_backup_drill_calendar`
- **WHEN** the drill's timer is rendered
- **THEN** its only `OnCalendar=` line is `Sun *-*-1..7 04:00:00 UTC`, the bytes the timer holds before this change

#### Scenario: a host asks for a weekly drill {#deployment/FR-362/S2}
- **GIVEN** a host whose vars set `lagrange_backup_drill_calendar: "Sun *-*-* 04:00:00 UTC"`
- **WHEN** the drill's timer is rendered
- **THEN** its only `OnCalendar=` line is that value, and the other backup timers are unchanged

#### Scenario: a calendar systemd cannot read {#deployment/FR-362/S3}
- **GIVEN** a converged host whose drill fires monthly
- **WHEN** it is converged with `lagrange_backup_drill_calendar: "every sunday"`
- **THEN** the converge fails naming `lagrange_backup_drill_calendar` and `every sunday`, and `systemctl show` on the drill's timer still lists the monthly calendar

### Requirement: `deployment/FR-363` - a product's row sets how long its copies are kept and how often they are drilled

A row of `lagrange_products` MAY carry `backup_retention_days` and
`backup_drill_calendar`; a row without one SHALL take the host's
`lagrange_backup_retention_days` or `lagrange_backup_drill_calendar`.
The history of a product's assets bucket and the restic snapshots of
its tenant files SHALL be kept for its own number of days, and its
files SHALL be snapshotted apart from every other product's, tagged
with its name. The copies the products share, pgBackRest's backups of
the clusters, SHALL be kept for the longest number any row gives. The
drill's timer SHALL fire on every distinct calendar the rows give, so
no product is drilled less often than its row asks; the drill SHALL
still restore and check every listed product's data, each product's
files from that product's newest snapshot, and `<host>-restore files` SHALL restore each product's newest snapshot, or only one product's with `--product <name>`. Snapshots taken before
files were tagged SHALL be kept for the longest number any row gives.
`mix host.converge` SHALL stop before any change when a row's
`backup_retention_days` is not a whole number from 1 to 3650 or its
`backup_drill_calendar` is not a non-empty string, naming the product,
the field and the value; a row calendar systemd cannot parse SHALL stop
the role as `deployment/FR-362` says, naming the product.

#### Scenario: one product sets its own numbers {#deployment/FR-363/S1}
- **GIVEN** a host listing one product `demo` whose row sets `backup_retention_days: 30` and `backup_drill_calendar: "Sun *-*-* 04:00:00 UTC"`, and a host retention of 35
- **WHEN** the `backups` role's files are rendered
- **THEN** `pgbackrest.conf` holds `repo1-retention-full=30`, the objects prune cuts `demo`'s history at 30 days, the files prune keeps 30 daily snapshots tagged `demo`, and the drill's timer fires weekly

#### Scenario: two products ask for different numbers {#deployment/FR-363/S2}
- **GIVEN** a host listing `demo` with `backup_retention_days: 30` and `backup_drill_calendar: "Sun *-*-* 04:00:00 UTC"`, and `shop` with neither, on a host retention of 35 and no drill variable
- **WHEN** the `backups` role's files are rendered
- **THEN** `pgbackrest.conf` holds `repo1-retention-full=35`, the objects prune cuts `demo`'s history at 30 days and `shop`'s at 35, the files prune keeps 30 daily snapshots tagged `demo` and 35 tagged `shop`, and the drill's timer holds the two `OnCalendar=` lines `Sun *-*-* 04:00:00 UTC` and `Sun *-*-1..7 04:00:00 UTC`

#### Scenario: a row the converge cannot use {#deployment/FR-363/S3}
- **WHEN** `mix host.converge` reads a row of `shop` with `backup_retention_days: "30d"`, one with `backup_retention_days: 0`, or one with `backup_drill_calendar: ""`
- **THEN** it raises before Ansible starts, naming `shop`, the field and the value

#### Scenario: each product's files are kept and drilled apart {#deployment/FR-363/S4}
- **GIVEN** a converged host with `demo` at 30 days and `shop` at 35, whose restic repository holds one untagged snapshot from before this change
- **WHEN** the files snapshot runs twice, the files prune runs, and the drill runs
- **THEN** the repository holds two snapshots tagged `demo` holding only `/var/lib/demo/tenants` and two tagged `shop` holding only `/var/lib/shop/tenants`, the untagged snapshot is still there, and the drill's record names a restore of each product's newest snapshot
- **AND** `demo-restore files --to <dir>` restores both products' newest trees, and with `--product shop` only `shop`'s
