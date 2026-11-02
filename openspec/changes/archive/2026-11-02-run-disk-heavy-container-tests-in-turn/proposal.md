## Why

`mix prepush` failed `affected` on `host_kernel_only_molecule_test.exs:12` and
`host_products_molecule_test.exs:12` with `grep: /etc/postgresql/*/main/pg_hba.conf: No such
file or directory`. The Docker VM had about 690 MB free when idle. The cause is the disk, and
apt hides it: in a container whose `/var/lib/postgresql` holds only 8 MB, installing
`postgresql` exits 0, its log carries `could not write to file "pg_wal/xlogtemp"` and `could
not create default cluster`, no cluster is left, and the next `grep` prints exactly that line.

The container tests run in the `ops` and `lagrange_host` lanes at once, and their writable
layers add up. Measured on a full gate run:

| Test | Writable layer, peak | Alone in the VM for |
|---|---|---|
| `Axonn.Platform.BackupsContainerTest` | 469 MB | 102 s |
| `host_kernel_only_molecule_test` | 435 MB | 122 s |
| `host_products_molecule_test` | 395 MB | 86 s |
| `pg_upgrade_scenario_test` | 211 MB | 28 s |
| `host_wide_names_test` | 18 MB | 16 s |

Side by side they reached 1235 MB at one moment, which no idle reading below that survives.

## What Changes

- `LagrangeHost.DockerDisk.one_at_a_time/2`: a lock every lane and worktree on the machine shares.
- The five tests above run their containers inside it, so the peak is the largest of them, not
  their sum.
- The three Molecule tests' timeouts rise to 30 minutes, since waiting for the lock counts.

## Non-Goals

- Removing existing Docker data, skipping a test or lowering a precondition.
- Holding the lock in `LagrangeHost.Molecule.run/4` itself: `mix host.rehearse` and the stubbed
  runners in `host_logs_test.exs` go through it and hold no disk.
- `packages/lagrange_browser`'s container test, which no measured run selected.

## Impact

`packages/lagrange_host` gains the module and its test; the five tests change. A gate run with
all five takes 6m55s instead of 3m22s. A push that changes `packages/lagrange_host` repeats that
package's suite under three seeds, and those seeds now take turns in the four container tests
there.

## Consumers

None. Tests of this repository call it; a product's suite does not run these scenarios.
