## Context

The loop owner's `systemd --user` manager runs everything the loop does on the host: the `lagrange-loop-<slug>.service` units that `Lagrange.Loop.ServiceUnit` writes without a `Slice=`, the attended runs a person starts with `systemd-run --user`, and the `lagrange-prepush-<short>` units `lagrange-prepush` starts for `lagrange-green` (`deployment/FR-256`, `deployment/FR-262`). A user manager places a unit without `Slice=` in `app.slice`; `lagrange_hosting`'s `builder_storage` role already reads sandbox scopes from `user@<uid>.service/app.slice/`. So the proof and the work it competes with sit in one slice at one weight, and a coder session's `mix gatehouse.flake --load 2`, 32 busy loops on the 16-core dev server, took enough of the CPU on 2026-11-09 that nine converge tests of the proof of `2538d695` passed ExUnit's 60 s timeout.

The dev server has 31.3 GiB of memory and 16 CPUs (`converge-a-loop-host-in-one-command`). Ubuntu 24.04's `user@.service` delegates the `cpu`, `memory` and `pids` controllers to the user manager; the `confinement` role's `rootless_sandbox.yml` already proves on the host that a `--user` scope applies `MemoryMax`.

## Decisions

### D1. A proof slice beside `app.slice`, and a drop-in for `app.slice`

The role writes `~/.config/systemd/user/prepush.slice` (`CPUWeight=1000`, `IOWeight=1000`) and `~/.config/systemd/user/app.slice.d/10-lagrange.conf` (`CPUWeight=100`, `IOWeight=100`) for every owner, from `tasks/slices.yml`, and reloads the user manager when either changed, as `tasks/prepush.yml` does for the green units. `lagrange-prepush` adds `--slice=prepush.slice` to its `systemd-run`.

Weights are shares among siblings: when both slices want every core, the proof gets 1000/1100, about 91%, and when the proof idles the loop's work gets the whole machine. The 100 in the drop-in is systemd's default, stated so the ratio reads from the files.

The loop units and attended runs stay where the user manager puts them. The alternative, a `lagrange-work.slice` named in each loop unit and in every attended `systemd-run`, would touch `Lagrange.Loop.ServiceUnit`, restart every loop on the next converge, and miss any attended run started without the flag. The drop-in covers both with no change to them.

### D2. A name with no dash

systemd reads a dash in a slice name as nesting: `lagrange-prepush.slice` would sit under `lagrange.slice`, not beside `app.slice`, and its weight would be a share of `lagrange.slice`'s. `prepush.slice` is a direct child of `user@<uid>.service`. S1 asserts the name.

### D3. `Gatehouse.Tests.Load` does not change

The load's busy loops are ports of the VM that runs `mix gatehouse.flake`, so they live in the cgroup of the session that runs it: a loop unit or an attended run, both in `app.slice`. The slice weight is what decides between the proof and the whole flake run, the VM under test and its load together. Lowering the load itself was the other choice:

- `nice 19` or `SCHED_IDLE` on the busy loops act only among tasks of one cgroup. Under cgroup v2 group scheduling they do not reach the proof in another slice, so they would not fix the incident.
- Inside its own cgroup a nice-19 loop gets 15/1039 of a contested core against the nice-0 test VM, so the load would stop contending with the VM it is meant to slow, and `mix gatehouse.flake --load` would stop reproducing load flakes.

So the load keeps full contention with the tests it measures, which is what `testing/FR-1047` asks of it, and the proof is protected one level up. A flake run started from a plain ssh session sits in that session's scope under `user.slice`, outside the user manager, and is not weighted; the loop and attended runs do not run there.

### D4. Memory ceilings as role defaults

Both slices carry `MemoryHigh` (the kernel reclaims and throttles above it) and `MemoryMax` (the kernel's OOM killer acts inside the slice above it), from four role defaults, so a host with more memory sets them in its inventory.

- `app.slice`: `MemoryHigh=50%`, `MemoryMax=60%` of physical memory, 15.6 and 18.8 GiB on the dev server. The loop's sessions and attended runs vary with the work, so a share scales with the host. A runaway like the 41 GB VM of 2026-11-10 is throttled, then killed inside the slice, and leaves about 12 GiB for the system, PostgreSQL and a proof.
- `prepush.slice`: `MemoryHigh=14G`, `MemoryMax=18G`. A prepush's memory is its test lanes: `Gatehouse.Budget` (`testing/FR-901`) runs at most one lane per four cases at a case and a half per idle scheduler, 6 lanes on 16 idle cores, at about 2 GB a lane (below). That is 12 GB for the suites, plus the gate VM's 0.3 GB, whether one seat runs or two seats split the idle CPU. `MemoryHigh` sits 2 GB above it so a normal proof is never throttled; `MemoryMax` leaves 4 GB more before the kernel kills inside the slice.

The two maxima add to 36.8 GiB, past the dev server's 31.3; each is a backstop for its own slice, and both at their ceiling at once means two runaways.

## Measurements

All MEASURED 2026-11-10.

| What | Figure | How |
|---|---|---|
| One test lane's peak, the budget's `unit:lane` | 1866 MB | `_build/gatehouse/memory.last.tsv` of a full local `mix prepush`, 2026-11-09 22:17; the budget's fallback when no row is accepted is 2 GB |
| A whole local `mix prepush` tree, peak resident memory | 2.0 GB (2 082 784 kB) | sum of RSS over the run's process tree every 3 s, 00:30 to 01:34, 1252 samples, on the owner's 14-core 36 GiB Mac at load 54 to 112, so the CPU bound held it to one or two lanes |
| The gate VM's own steps | at most 295 MB (`compile`) | the same `memory.last.tsv`; the server's prepush of `e29af1742` reports at most 238 MB (`package_surface`) |
| Dev server | 31.3 GiB, 16 CPUs | `converge-a-loop-host-in-one-command` |

MEASURED 2026-11-13, task 2.2, on the dev server after the converge of 2026-11-13 09:42Z, read as the loop owner:

| What | Figure | How |
|---|---|---|
| `prepush.slice` as the user manager applied it | `CPUWeight=1000`, `IOWeight=1000`, `MemoryHigh=15032385536` (14 GiB), `MemoryMax=19327352832` (18 GiB) | `systemctl --user show prepush.slice -p CPUWeight -p IOWeight -p MemoryHigh -p MemoryMax` |
| `app.slice` as applied | `CPUWeight=100`, `IOWeight=100`, `MemoryHigh=25238999040` (75%), `MemoryMax=28604198912` (85%) of 32 863 280 kB | the same command; the host inventory sets `lagrange_loop_work_memory_high: "75%"` and `_max: "85%"` in `group_vars/all/loop.yml`, over the role defaults of D4, so the drop-in carries the host's figures as designed |
| The slice of a running proof | `prepush.slice/lagrange-prepush-107a1e33.service` | `systemctl --user status 'lagrange-prepush-*'`, during the server prepush of `107a1e33` |
| A running proof's memory, mid-run | 794 MB (793 776 128 B) | `systemctl --user show lagrange-prepush-107a1e33 -p MemoryCurrent` at the gate steps |
| Memory peak of the last five proofs in the journal | 2.3, 2.6, 3.2, 4.2, 3.9 GB (`58a0f4b7` to `11d45d79`, 2026-11-10 to 11) | `journalctl --user -u 'lagrange-prepush-*' \| grep 'memory peak' \| tail -n 5`; all below `MemoryHigh`, so no proof was throttled |

The local run is a floor, not the server's peak: on an idle 16-core host the budget runs up to 6 lanes, so the sizing above takes lanes times the lane cost. The units' journal on the host holds the real figure (`systemd` logs a unit's memory peak when it stops); task 2.2 reads it and records it here.

## Reuse record

- The slice file shape and `CPUWeight`/`MemoryMax` lines: `backups`' `product-backup.slice.j2` and `confinement`'s `user-product-sandbox.slice.j2`.
- The user manager reload as the account through `lagrange-as`: `tasks/prepush.yml`'s green units.
- Placement in `app.slice`: `lagrange_hosting`'s `builder_storage` role. Delegated memory in a user manager: `confinement`'s `rootless_sandbox.yml`.
- The `systemd-run` stub of `loop_host_prepush_test.exs`, which now records `--slice`.

## Enforcement

- `deployment/FR-294/S1`, `S2`, `S3`: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real role converged over a fixture account and the real `lagrange-prepush` over a stubbed `systemd-run`.
- Whether the running host applies the files: task 2.2's reading on the dev server, recorded as `MEASURED`.

## Risks / Trade-offs

- `IOWeight` needs the `io` controller delegated to the user manager and a scheduler that honours weights (BFQ or `io.cost`); Ubuntu 24.04 delegates neither by default, so the IO line is inert there until a host enables them. The CPU weight carries the incident's fix.
- The containers a prepush starts on the owner's rootless engine run in the engine's scopes, under neither slice. Their PostgreSQL is small next to the suites.
- `daemon-reload` applies changed slice properties to running slices; task 2.2 reads them back on the host.
- `Gatehouse.Budget` reads free memory from `MemAvailable` and from `/sys/fs/cgroup/memory.max`, the namespace root, which on a host is not the unit's slice. A test run inside either slice sizes its lanes from the machine, not the slice, so a run that wants more than its slice holds is throttled at `MemoryHigh` and, past `MemoryMax`, loses a lane to the kernel instead of running fewer lanes. The ceilings sit above the budget's own CPU bound for a proof; for `app.slice` they are a backstop against a runaway, sized for sessions, not for several full suites at once.
- `budget-each-loops-machine-share` (`deployment/FR-241`) puts a tenant's loop in `<tenant>-loop.slice`. When it lands, its slice and this drop-in hold the same work; the tenant slice's limits are the stricter and stay in force.
