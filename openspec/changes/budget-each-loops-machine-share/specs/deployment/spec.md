## ADDED Requirements

### Requirement: `deployment/FR-241` - each tenant's loop runs in a slice sized by its row

A tenant row in `lagrange_tenants` MAY carry `loop: [cpu_weight:,
cpu_quota:, memory_high:, memory_max:]`. For a tenant with a `loop:`
block the host SHALL write `<tenant>-loop.slice` with `CPUWeight` from
`cpu_weight` (default 100), `CPUQuota` from `cpu_quota` as a share of
the machine's cores when set, and `MemoryHigh` and `MemoryMax` when set,
and the tenant's loop service (`coding-loop/FR-141`) SHALL run with
`Slice=<tenant>-loop.slice`, so every process it starts, agents, gates
and test servers included, is inside it. The converge preflight SHALL
refuse, naming each tenant and figure, when the loop slices'
`memory_max` plus the release floors of `harden-the-shared-host`
exceed the machine's memory, and when one `cpu_quota` exceeds the
machine's cores. A change to a slice's figures SHALL apply without
restarting the loop service.

#### Scenario: two busy loops share the cores by weight {#deployment/FR-241/S1}
- **GIVEN** tenants `a` and `b` with `cpu_weight: 100` each, both loops running a CPU-bound compile on every core
- **WHEN** one minute passes
- **THEN** each slice's `cpu.stat` `usage_usec` grew by between 40% and 60% of the two slices' sum

#### Scenario: a quota caps one loop {#deployment/FR-241/S2}
- **GIVEN** tenant `a` with `cpu_quota: 2` on a 16-core host, its loop compiling on every core and the host otherwise idle
- **WHEN** one minute passes
- **THEN** `a-loop.slice` used at most 2.1 cores on average

#### Scenario: memory that does not fit {#deployment/FR-241/S3}
- **GIVEN** a 64 GiB host, release floors of 16 GiB and two loop rows with `memory_max: 30G`
- **WHEN** the operator converges
- **THEN** the preflight refuses before any change, naming both tenants, 60 GiB, 16 GiB and 64 GiB

### Requirement: `deployment/FR-242` - each tenant's loop worktrees have a disk quota

A tenant `loop:` block MAY carry `disk_gb:`. The host SHALL make the
tenant's loop worktree directory a project-quota directory with a hard
block limit of `disk_gb`. The host profile value `loop_worktree_fs:`
SHALL name the worktrees' filesystem: `:xfs_reflink` (the default), XFS
made with `reflink=1` and mounted with `pquota`, or `:ext4_prjquota`,
ext4 mounted with `prjquota`, with copy-on-write clones off so the loop
seeds by plain copy (`coding-loop/FR-176`). The host SHALL refuse at
converge, before any change, naming the mount and the option to add,
when the mount does not match the value. The loop SHALL read its usage from the quota (or, where a
person set `loop: [disk: [measure: :du]]`, by `du` at each start) and
SHALL hold new starts under a `disk` hold (`coding-loop/FR-011`) while
usage is at or above 90% of the limit, after running retention
(`coding-loop/FR-177`), and SHALL lift the hold below 80%. `status`
SHALL show the usage, the limit and the largest worktrees.

#### Scenario: the quota stops one tenant, not the host {#deployment/FR-242/S1}
- **GIVEN** tenant `a` with `disk_gb: 10`, its worktrees at 10 GB, and tenant `b` writing
- **WHEN** a process in `a`'s loop writes one more megabyte under its worktree directory
- **THEN** the write fails with a quota error and `b`'s write succeeds

#### Scenario: the loop holds before the wall {#deployment/FR-242/S2}
- **GIVEN** tenant `a` at 9.2 GB of `disk_gb: 10` with nothing retention may remove
- **WHEN** the loop would start a change
- **THEN** it holds under `disk`, `status` names the usage and the three largest worktrees, and the hold lifts once usage falls below 8 GB

#### Scenario: no project quota on the fallback filesystem {#deployment/FR-242/S3}
- **GIVEN** `loop_worktree_fs: :ext4_prjquota` and a tenant with `disk_gb: 10` on an ext4 mount without `prjquota`
- **WHEN** the operator converges
- **THEN** the run refuses before any change, naming the mount and `prjquota`

#### Scenario: the default wants XFS with reflink {#deployment/FR-242/S4}
- **GIVEN** the default `loop_worktree_fs` and a tenant with `disk_gb: 10` whose worktree directory is on an ext4 mount with `prjquota`
- **WHEN** the operator converges
- **THEN** the run refuses before any change, naming the mount, XFS with `reflink=1` and `pquota`, and the fallback value `:ext4_prjquota`

### Requirement: `deployment/FR-243` - a tenant's loop tests on the host's test database server, with its own heavy-run turn

For a tenant with a `loop:` block the host SHALL run, once per host, a
test PostgreSQL cluster separate from the platform's cluster, listening
only on a local socket, with one login role per tenant that has
`CREATEDB`, a `CONNECTION LIMIT` from `loop: [test_connections:]`
(default 20), and neither `SUPERUSER` nor `CREATEROLE`, and
`CONNECT` revoked from `PUBLIC` on every database it creates. The
cluster's `max_connections` SHALL be the sum of the tenants' limits
plus its superuser reserve. The
tenant's loop service SHALL get `LAGRANGE_DB_HOST` and the role's
credentials for that cluster, and `GATEHOUSE_HEAVY_PORT` set to a port
from the tenant's allocation (`deployment/FR-228`), so heavy runs
(`testing/FR-935`) take turns within a tenant and never across
tenants. No tenant's loop account SHALL be a member of the `docker`
group, and the drift check SHALL name one that is.

#### Scenario: two tenants' heavy runs at once {#deployment/FR-243/S1}
- **GIVEN** tenants `a` and `b` with `loop:` blocks
- **WHEN** each loop starts a heavy run at the same moment
- **THEN** both hold their turn at once, each on its own port

#### Scenario: a tenant cannot reach another's test databases {#deployment/FR-243/S2}
- **GIVEN** `a`'s suite running on the test cluster
- **WHEN** `b`'s role tries to connect to `a`'s template or suite database
- **THEN** the connection is refused

#### Scenario: no Docker for a loop account {#deployment/FR-243/S3}
- **GIVEN** a tenant's loop account added to `docker` by hand
- **WHEN** the drift timer runs
- **THEN** it names the account and the group as drift

#### Scenario: one tenant at its connection limit {#deployment/FR-243/S4}
- **GIVEN** tenants `a` with `test_connections: 4` and `b` with the default, and `a`'s role holding 4 connections to the test cluster
- **WHEN** `a`'s role opens a fifth connection and `b`'s role opens one
- **THEN** `a`'s is refused for its role's limit, `b`'s succeeds, and the cluster's `max_connections` is 24 plus its reserve
