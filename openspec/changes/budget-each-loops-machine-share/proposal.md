## Why

The owner is moving several projects onto one Linux server, each in an
endless loop. A loop is the heaviest thing on the box: every change gets
a worktree, every worktree a cold `mix deps.get` and test compile
(`Lagrange.Loop.Worktree.prepare/1`), every task a gate run and a test
database. Nothing divides the machine between tenants' loops:

- **CPU and memory.** `harden-the-shared-host` puts each product's
  release in a slice with `MemoryHigh` and `MemoryMax` and lists CPU
  limits as a non-goal. The loop's service (`coding-loop/FR-141`) has no
  slice, so one tenant's compile storm takes every core from the
  others' loops and releases. The load sizing (`testing/FR-901`) counts
  the machine's cores, not a tenant's share.
- **Disk.** Measured on 2026-11-06 (design, Measurements) a worktree of
  this repository holds 0.7 to 2.4 GB, of which 44 MB is source; the
  rest is `deps` and `_build`. The loop keeps a parked run's worktree
  forever (`coding-loop/FR-026`). `keep-lanes-from-filling-the-disk`
  guards the developer's lanes, not the loop's worktrees, and nothing
  stops one tenant from filling the disk for all.
- **Cold preparation.** A loop worktree fetches deps (203 s cold on
  2026-11-06) and compiles from nothing, while the base checkout beside
  it holds the same build. Lane worktrees already clone a prepared build
  (`testing/FR-1045`); loop worktrees do not.
- **Test databases.** Template clones take 24 to 43 ms, but only on the
  Docker container (`testing/FR-063`); on a named server the kit
  migrates every suite's database. Docker group membership is
  root-equivalent, so a tenant's loop account must not have it.
- **One lock for all.** Heavy runs take turns on one machine-wide port
  (`testing/FR-935`); on a shared host one tenant's heavy run blocks
  every other tenant's.

## What Changes

- **A loop slice per tenant** (`deployment/FR-241`): CPU weight and
  quota and memory limits from the tenant's row; the loop service and
  everything it starts runs inside it.
- **A disk quota per tenant's loop worktrees** (`deployment/FR-242`): a
  filesystem project quota, a hold on new starts at 90% of it.
- **A host test database server, and a heavy-run turn per tenant**
  (`deployment/FR-243`): one separate test cluster per host with one
  `CREATEDB` role and a connection limit per tenant, no Docker for loop
  accounts, and each tenant's heavy runs on its own port.
- **Template clones on a named server** (`testing/FR-1086`): the kit
  builds and clones templates wherever its role may create databases.
- **Load sizing reads the slice** (`testing/FR-1087`): slots and memory
  come from the cgroup's `cpu.max` and `memory.max` when they are lower
  than the machine's.
- **Loop worktrees start from the tenant's prepared build**
  (`coding-loop/FR-176`): `deps` and `_build` are cloned from the base
  checkout, and `HEX_HOME` is one per tenant.
- **Retention** (`coding-loop/FR-177`): a parked or interrupted run past
  its age keeps its source and branch and drops its build; under a disk
  hold the oldest go first.

## Non-Goals

- A Hex or deps cache shared across tenants. A tenant's `deps` is 110 to
  114 MB and the whole package cache 162 MB, against 0.5 to 2.4 GB of
  `_build`; sharing would cross the tenant boundary for a tenth of the
  bytes. Each tenant shares one `HEX_HOME` among its own worktrees.
- A shared `_build` across worktrees of one tenant. Two compiles writing
  one build corrupt it (MEASURED 2026-09-17, `docs/agents/measurements.md`);
  a clone per worktree is the safe form.
- Release slices, connection limits and the memory preflight for
  releases: `harden-the-shared-host`.
- Which providers or turns a loop may spend:
  `schedule-coder-turns-across-credentials` and
  `share-one-capacity-ledger-across-a-hosts-loops`.
- macOS hosts. The slice, quota and test cluster are Linux host roles;
  a developer's Mac keeps today's Docker path.

## Assumptions

- The host's loop worktrees live on XFS with `reflink=1` and project
  quotas (`pquota`), as decided 2026-11-06 (design). A host without XFS
  sets the host profile value `loop_worktree_fs: :ext4_prjquota`: ext4
  mounted `prjquota`, quotas on and copy-on-write clones off, so a seed
  there is a full copy; the design gives the cost.
- The tenant row's `loop:` block is the one `know-who-drives-the-loop`
  (on `lane/team-loop`) reads for `account`, `checkout` and `persons`;
  this change adds its machine keys to the same block.
- `run-the-loop-the-same-on-every-host` names the tenant's loop service
  unit and its working directory; this change adds `Slice=` and
  environment to it.
- `prepare-a-worktree-once-per-lock` lands its stamp and clone helpers
  before this change starts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-241` to `deployment/FR-243`.
- `testing`: adds `testing/FR-1086` and `testing/FR-1087`.
- `coding-loop`: adds `coding-loop/FR-176` and `coding-loop/FR-177`.

## Impact

- `packages/lagrange_host`: machine keys in the tenant row's `loop:`
  block, a `loop_slice` part of the `confinement` role, a
  `test_database` role, the host profile value `loop_worktree_fs:` and
  the quota setup in `storage`, the loop service's `Slice=` and
  environment, and the preflight's memory sum.
- `packages/lagrange_test_kit`: `LagrangeTestKit.Database` builds and
  clones templates on a named server.
- `packages/gatehouse`: the load sizing reads cgroup limits.
- `packages/lagrange_loop`: `Worktree.create/5` seeds from the prepared
  base; retention and the `disk` hold; `loop: [retention:]`.

## Consumers

- The owner's team host: RESHER, axonn and Reelsberry loops side by
  side. Cost: one `loop:` block per tenant row and a filesystem with
  project quotas. Escape hatch: a tenant row without `loop:` keeps
  today's behaviour.
- A developer's Mac: only the worktree seeding and retention apply.
