## Context

A loop run cuts a worktree per change (`coding-loop/FR-001`) and
prepares it with `mix deps.get`, `mix compile` and
`mix gatehouse.githooks` in `MIX_ENV=test`, cold
(`Lagrange.Loop.Worktree.prepare/1`). It keeps a parked run's worktree
until a person continues it (`coding-loop/FR-026`). Gate runs size their
parallelism from the machine (`testing/FR-901`) and take turns on one
loopback port for heavy work (`testing/FR-935`). Suites clone their
database from a template on the kit's own Docker container
(`testing/FR-063`) and migrate on any other server. On a team host,
`host-owns-the-machine` gives each tenant an index, ports and sub-ids
from its row, and `harden-the-shared-host` puts each release in a
memory-limited slice. The loop itself has no place in that model yet,
beyond the tenant row's `loop:` block that `know-who-drives-the-loop`
adds for `account`, `checkout` and `persons`; this change puts its
machine keys in the same block.

## Measurements

All MEASURED 2026-11-06 on the owner's 14-core Mac, at load average 32
to 104 (other lanes compiling and testing), with 22 GiB of 926 GiB
free. `du` counts APFS clones in full, so the disk figures are logical
bytes, an upper bound for clone-backed worktrees.

| What | Figure |
|---|---|
| Source of one worktree (tracked files) | about 44 MB |
| `deps` of one worktree | 110 to 114 MB |
| Root `_build` (dev and test) of existing worktrees | 458 to 549 MB |
| Package `_build`s of existing worktrees | 0 to 1.6 GB |
| Whole worktree, six lanes sampled | 0.7 GB (`team-loop`), 1.4 (`metrics`), 1.45 (`speed`), 1.5 (`host-harden`), 1.85 (`loop-core`), 2.4 (`archive-prep`) |
| `~/.hex/packages` cache | 162 MB |
| Cold `mix deps.get`, new worktree | 203 s |
| Cold `MIX_ENV=test mix compile`, same worktree | 705 s; root `_build` 190 MB after |
| `mix gatehouse.githooks` after it | 75 s |
| A second `MIX_ENV=test mix compile`, nothing changed | 123 s at load 114 to 122 |
| `CREATE DATABASE ... TEMPLATE ... STRATEGY FILE_COPY` from a 16 MB template | 24 to 43 ms; drop 7 to 8 ms |

Earlier figures this design leans on: a satisfied `deps.get` 15.6 s, the
first test compile on a cloned `_build` 269.9 s and a no-op 62.4 s
(MEASURED 2026-11-05, `prepare-a-worktree-once-per-lock`); a clone
recompiled in 123 s and took 374 MiB (`keep-lanes-from-filling-the-disk`);
the first template build about 400 s (`speed-up-the-dev-loop`).

So a cold loop worktree costs about 16 minutes of a loaded machine
before its first task, and a seeded one about 4.5 minutes at worst and
1 to 2 minutes when nothing changed. The build, not the source or the
packages, is the disk: a host with three tenants and ten parked runs
each holds 20 to 70 GB of builds.

## Goals / Non-Goals

Goals: one tenant's loop cannot take another's cores, memory or disk;
a new loop worktree costs a clone, not a cold build; parked work does
not hold its build forever. Non-Goals are in the proposal.

## Decided

- **Loop worktrees on XFS with reflink and project quotas.** Decided
  2026-11-06 by the orchestrator: the host profile value
  `loop_worktree_fs:` defaults to `:xfs_reflink`, and `:ext4_prjquota`
  stays as the fallback, with project quotas on and copy-on-write
  clones off (D2, D5). Reason: XFS gives cheap clones and a per-tenant
  quota on one filesystem, and ext4 keeps the quota where XFS is not an
  option.
- **One test PostgreSQL cluster per host.** Decided 2026-11-06 by the
  orchestrator: one test cluster serves every tenant, each through its
  own `CREATEDB` role with a connection limit (D3). Reason: one cluster
  is less to run and keeps clones fast, and the role and its limit keep
  tenants apart without a cluster each.

## Decisions

### D1. A loop slice beside the release slice

`harden-the-shared-host` already writes `<product>.slice` for releases.
The loop gets its own `<tenant>-loop.slice` so a release's memory floor
is never eaten by its own loop's compile, and so CPU weight can favour
releases (default weight 100 for loops; the release slices keep
systemd's default, also 100, and an operator raises them). `CPUWeight`
shares under contention and costs nothing when idle; `CPUQuota` is a
hard cap for a tenant the operator wants bounded. Both and the memory
limits are set with `systemctl set-property --runtime` plus the unit
file, so a change applies without a restart.

### D2. Project quota, not a filesystem per tenant

A filesystem or logical volume per tenant fixes its size at creation
and wastes the free space of the others. A project quota on one
filesystem bounds each tenant's worktree directory, keeps the free space
shared, and is read in constant time (`xfs_quota` or `repquota -P`),
where `du` over 2 GB worktrees takes seconds. The hold at 90% and the
release at 80% leave room for the run in flight to finish its task
rather than die on a write.

The host profile (`ops/host.exs`) names the filesystem in
`loop_worktree_fs:`. `:xfs_reflink`, the default, wants XFS mounted
with `pquota` and made with `reflink=1`: quotas and clones. The
fallback `:ext4_prjquota` wants ext4 mounted `prjquota`: quotas, and
clones off, so every seed is a plain copy (D5). The converge checks the
mount against the value and refuses, naming the option to add, before
any change.

### D3. A separate test cluster, roles with CREATEDB

The kit's Docker path needs the `docker` group, which is root on the
host. A second PostgreSQL cluster on a local socket, with `fsync`,
`synchronous_commit` and `full_page_writes` off (test data only), gives
every tenant template clones without Docker, and keeps test load and
crash risk off the platform cluster that serves releases. `CREATEDB`
without `CREATEROLE` lets a tenant make and drop its own databases;
`CONNECT` revoked from `PUBLIC` on each keeps tenants apart. Each role
has a `CONNECTION LIMIT` from `loop: [test_connections:]` (default 20, a
starting value), and the cluster's `max_connections` is their sum plus
its superuser reserve, so one tenant's suites cannot take the
connections another's need. Clones cost
24 to 43 ms (Measurements), so the remaining cost of a suite's database
is the one-time template build.

### D4. The heavy-run turn per tenant, the machine share by cgroup

`testing/FR-935` serialises heavy runs because two on one machine
starved each other of disk and memory. On a host with slices, each
tenant's slice already bounds what its heavy run can take, so the turn
is needed within a tenant, not across. The host sets
`GATEHOUSE_HEAVY_PORT` per tenant from its allocation; no code changes
in `Gatehouse.HeavyRun`. The slot sizing reads the slice's `cpu.max` and
`memory.max` (`testing/FR-1105`), or a tenant capped at 4 cores would
start 14 test partitions.

### D5. Seed from the base checkout, per worktree clone

`Gatehouse.Handback` already clones with `cp -c -R` on Darwin and
`cp --reflink=auto -R` on Linux; the loop reuses it. The source of the
clone is the loop's own base checkout, kept prepared with the
`testing/FR-1045` stamp, because it is the build of the commit every
worktree is cut from. On XFS with reflink or btrfs the clone shares
blocks, so the disk cost is what each worktree changes; on the ext4
fallback, with clones off, it is a full copy of about 0.3 to 2 GB,
still minutes cheaper than a cold build. One `HEX_HOME` and `MIX_HOME` per loop means packages are
fetched once per tenant.

### D6. Retention sheds builds, keeps work

A parked run's value is its branch, its parked diff and its place in
the task list, all of which are git objects and a few kilobytes. Its
build is a cache that D5 rebuilds in minutes. So retention drops `deps`
and `_build` and nothing else, and `--from` re-seeds. Removing the
worktree itself would also be safe for git, but would make a person's
open editor on it point nowhere.

## Alternatives rejected

- **One shared `_build` per tenant.** Two compiles in one build corrupt
  it (MEASURED 2026-09-17, `docs/agents/measurements.md`).
- **A cross-tenant Hex mirror.** 162 MB saved at most; crosses tenants.
- **Docker per tenant (rootless).** Workable, but a second container
  runtime per tenant to keep current, and the template clone still needs
  a PostgreSQL per tenant; one test cluster is less to run.
- **A test cluster per tenant**, for crash isolation. Rejected (Decided
  above): `fsync` is off and the data is rebuilt from templates, so a
  crash costs a rerun, not data; the role's connection limit covers the
  load one tenant can put on the others.
- **Limiting worktrees by count.** A count does not bound bytes: one
  worktree ranged from 0.7 to 2.4 GB.

## Enforcement

- `systemd` enforces the slice; `deployment/FR-241/S1` and `S2` measure
  `cpu.stat` on the container host.
- The kernel enforces the project quota (`deployment/FR-242/S1`); the
  loop's hold only keeps the run from hitting it.
- PostgreSQL enforces `CONNECT` (`deployment/FR-243/S2`).
- The drift check names a loop account in `docker` (`deployment/FR-243/S3`).
- `Worktree.create/5` is the only place a loop worktree is made; the
  seed is in it (`coding-loop/FR-176/S1`).

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `confinement` role slice drop-ins | Extended with the loop slice. |
| `harden-the-shared-host` memory preflight | Extended with the loop slices' `memory_max`. |
| `LagrangeHost.Allocation` | Extended with one heavy-run port per tenant. |
| `Gatehouse.Handback` clone | Reused for the seed. |
| `testing/FR-1045` stamp | Reused for the base checkout and the worktrees. |
| `LagrangeTestKit.Database` template build | Reused on a named server. |
| `Gatehouse.HeavyRun` | Unchanged; the port comes from the environment. |
| `coding-loop/FR-011` holds | Reused for the `disk` hold. |
| `coding-loop/FR-026` gc | Reused by the watch. |

## Risks / Trade-offs

- A full copy on the ext4 fallback doubles a worktree's disk at once;
  the quota counts it. The host profile defaults to XFS with reflink,
  and the fallback is a value an operator sets on purpose.
- `fsync` off on the test cluster loses its data on a crash; that data
  is test databases rebuilt from templates.
- Weights do not cap: an idle host lets one loop take every core, which
  is the point, but a person reading `top` may be surprised.
- The figures above are from a loaded Mac, not the Linux host; the
  attended task 5.1 measures the host.

## Migration Plan

A tenant row without `loop:` keeps today's behaviour. Adding the block
converges the slice, quota, test role and service environment; the
loop service restarts once to enter the slice.

## Open Questions

None. The filesystem and the test cluster are decided above.
