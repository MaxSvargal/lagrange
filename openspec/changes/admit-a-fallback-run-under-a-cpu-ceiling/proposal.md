## Why

The owner, 2026-12-05 (chat, translated): "Agents may use 130 as a fallback CI in case of overload on their own host or no free slots, no more than 80-85% CPU."

Today `lagrange-mix` (`room_here`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:60`) admits a fallback run while the one-minute load is under the cores. On 130 (16 cores, about 13% stolen) the load sits at 25 to 50 while the CPU is 74 to 89% busy, so the rule is wrong in kind and never true; the lanes switch it off with a fake load file. Nothing caps how many fallback runs start at once, so once the rule is true they pile up. Agents also move to 178 (lane lgagentpool-1205), so 130 must be reachable as the fallback host of another host's agents, not only of its own. And the health pass raises `build:fallback:130` on every fallback, which the owner now allows.

## Evidence

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:60` on base `cc9263a7ae`: `room_here` admits a fallback while the first field of `/proc/loadavg` is under `nproc`.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:104` on the same base: `fallback_finding` raises `build:fallback:130` for any fallback row.
- The log of that proof on 130 (loops/logs/prepush-cc9263a7.log, line 193, 2026-12-05): `lagrange-mix: build:fallback:130 every seat of lagrange on gate@178.172.172.255 is busy`, then at line 194 `Unchecked dependencies for environment dev` and "lock mismatch" for each dependency.

## What Changes

- **A CPU ceiling replaces the load test (`coding-loop/FR-1919`).** A host has room for a fallback run while its CPU busy share (user, nice, system, irq, softirq and steal over all ticks, two readings of `/proc/stat` `LAGRANGE_MIX_CPU_SAMPLE_S` apart, default 1 s) is under `LAGRANGE_MIX_CPU_CEIL_PCT` (role setting, default 80), and `TMPDIR` and the work tree each have `LAGRANGE_MIX_DISK_FLOOR_KB` (8 GB) free.
- **No pile-up.** At most `LAGRANGE_MIX_LOCAL_SLOTS` fallback runs at once on a host (role setting; empty means the cores / 4, at least 1), each holding an flock on a slot file under `/run/lagrange-mix` (the role writes its tmpfiles rule), else the account's state directory. A waiter takes a slot only after the CPU test passes and tests again every poll. Fallback runs stay at nice 19 and run in a systemd user scope of `CPUWeight=idle` where one starts. The light run in the warm checkout (`deployment/FR-2022`) is admitted by the same room and slot.
- **A second check host (`coding-loop/FR-1919`, `deployment/FR-1676`, `deployment/FR-1677`).** `LAGRANGE_MIX_HOST` is a space-separated list, the first the primary. When the primary is busy or does not answer, the run goes to the next host as `lagrange-lane-gate REPO mix:SPEC --fallback`; that host's entry refuses it with exit 75 while its CPU is at or over `LAGRANGE_MIX_CPU_CEIL_PCT`, read from its `lane-gate-REPO.env`. The shim then waits as today and takes the first free seat or room of any host.
- **The alert is a routing fault only (`coding-loop/FR-1920`).** Each fallback still says `build:fallback:HOST REASON` once and writes its row in `build-fallback.log`; the health pass raises `build:fallback:130` only while a fallback beam runs and the primary has a free seat. The collector takes the first host of the list as the primary.
- **A fallback's deps follow its own mix.lock.** The proof of main cc9263a7 fell back to 130 (`build:fallback:130 every seat of lagrange on gate@178 is busy`) and stopped on "lock mismatch ... Can't continue due to errors on dependencies": it ran on a shared deps directory another lock had filled. A run here now fetches and uses the deps of its tree's `mix.lock` in the shim's cache keyed by that lock. Before its disk test the shim removes its own `stale-*` and `*.part` cache directories older than an hour (on 2026-12-05 they held 4.5 GB and put 130 under the floor).
- **Settings.** The role writes `LAGRANGE_MIX_HOST` as the list of its check hosts, `LAGRANGE_MIX_CPU_CEIL_PCT`, `LAGRANGE_MIX_LOCAL_SLOTS` and `LAGRANGE_MIX_SLOT_DIR` to `mix.env`, and `LAGRANGE_MIX_CPU_CEIL_PCT` to each `lane-gate-REPO.env`. 130's values, ceiling 80 and 4 slots, are the role's defaults on its 16 cores.

## Non-Goals

- Converging any host: the orchestrator converges after landing.
- The disk floor before a bundle is built (lane lgmixbase-1205) and the shim's pid file and temp-dir sweep (lane lgcheckspeed-1205): their hunks are left alone.
- A per-host key for a further check host: every host of the list is reached with the first row's key.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1919` (the fallback admission), `coding-loop/FR-1920` (the fallback alert).
- `deployment`: `deployment/FR-1676` (the shim's settings and fallback), `deployment/FR-1677` (the `--fallback` claim of a mix gate).
