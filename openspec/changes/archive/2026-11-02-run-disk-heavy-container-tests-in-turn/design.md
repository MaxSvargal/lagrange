## Context

`mix test.affected --gate` gives each lane its own `mix test` process, and the `ops` and
`lagrange_host` lanes run side by side. Their container tests share one Docker VM disk. Existing
data on that VM stays where it is, so the only thing to lower is what the run itself writes.

## Decisions

### Take turns rather than shrink each container

Readings, on the same VM:

| Layout | Idle free | Lowest free | Used at peak | Wall clock |
|---|---|---|---|---|
| Side by side | 1570 MB | 334 MB | 1236 MB | 3m22s |
| One at a time | 804 MB | 335 MB | 470 MB | 6m55s |
| One at a time, `--since origin/main` | 693 MB when they began | 224 MB | 469 MB | 7m35s, 5m19s of it in containers |

One at a time costs 3m33s on a run that selects all five, and nothing on a run that selects
none. No `docker ps -s` sample in either run, 281 in all, showed two of them at once. The
second run's database lanes wrote 110 MB into the test Postgres before the containers began, so
the idle reading moves between 693 MB and 804 MB and the spare at the lowest point was 224 MB.

Alternatives:

- **tmpfs for each Postgres data directory.** Takes about 275 MB off the backups container and
  about 50 MB off each Molecule one. Side by side that still peaks near 1 GB, so it does not fit,
  and a tmpfs is memory the lanes' budget does not know about. One at a time it is not needed.
- **Bake the installed packages into the Molecule image.** Moves the 400 MB from a writable layer
  into an image, which then stays on the VM between runs. The disk ends up fuller.

### A listening loopback port is the lock

The holder dies, the OS frees the port, and no stale file is left for anything to clean up. Every
lane and worktree on the machine sees the same port whatever its `TMPDIR`, which rules out
`Mix.Sync.Lock`, private and under `System.tmp_dir!`, and any path under one checkout.

### The tests hold it, not `Molecule.run/4`

`mix host.rehearse` and the stubbed runners in `host_logs_test.exs` go through `run/4` and write
nothing to the VM. A stubbed test inside the lock would wait behind a real run and hit its 60 s
timeout.

### Molecule timeouts rise to 30 minutes

The test body waits for the lock, so its timeout counts the wait. The worst real wait is the other
four tests in turn, under 6 minutes, or about 13 under the three seeds a push repeats a changed
package with. Two pushes on one machine can wait longer; a timeout there fails loudly and costs a
rerun.

### Reuse record

`docker_rm_keeps_volumes` and `rm -f -v` come from `testing/FR-933`, cherry-picked from
`stop-the-gates-reporting-green`, and keep the dangling volume count flat across a run. The lock
is new: the lanes' budget in `Gatehouse.Tests.Lanes` counts memory and cores inside one run, not
disk across runs.
