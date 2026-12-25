## Why

The owner, 2026-12-13: "how fast and effective are checks and precommit; optimize, speed up"; 2026-12-12: "turn off checks that never work properly". Measured on 178 from `/home/gate/loops/logs/lane-gate-{lagrange,resher}-seats.log` since 2026-12-12 00:00Z:

- Lagrange: precommit 12 green of 78 (15%), files 48 of 126 (38%), mix 982 of 1527 (64%). RESHER: precommit 0 of 90, files 70 of 468 (15%), mix 136 of 399 (34%).
- The journal of 2026-12-13 to 09:30Z: 433 lane-gate units, 168 failed, 24 OOM-killed, red runs 650 to 870 s on average; the host at load 131 on 64 vCPU with its 8 GB swap full.
- No run records its duration or wait: `runs.tsv`, which the admission reads for a gate's peak (`deployment/FR-1586`), has no writer, so `testing/FR-1586` of the approved `record-each-gate-runs-memory-peak-and-cpu-seconds` is unbuilt; the run directories stopped on 2026-12-09.
- A red precommit runs every step past its first red (`testing/FR-1832`), and a step that hangs silent (`677b1ee0`: "waiting on precommit 8m1s, last output 8m ago") holds its seat to the run's wall time.
- Parked Lagrange runs stalled on "one finding failed three times" on files main had removed: the branch's age, re-gated each turn.
- A lane's waiter `until grep ...; do read -t 5 < /dev/zero; done` holds a core at 100% (measured: 2.0 s of CPU in a 2.0 s wait).
- The user journal repeats "Failed to open /run/user/1000/systemd/transient/lagrange-lane-gate-resher-N.service": the entry stops the unit of a dead holder whose transient unit was collected.

The gate's admission is `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1770`, its step scheduler `packages/gatehouse/lib/gatehouse/gates.ex:306`, the watch's limit `packages/lagrange_loop/lib/lagrange/loop/limits.ex:59`.

Checked and left: no check is red over 90% of 2 days with one finding on main. `source_rules` was red in 38 of 170 loop precommits, 29 of them the main finding "lagrange_kernel has 176 unauthorized calls over its row of 171", green again in the newest runs; so nothing is switched off. A deps tree out of `mix.lock` is already a harness park (`coding-loop/FR-1943`), and its fetch with the toolchain's mix is lane `lgloopstop-1213`'s.

## What Changes

- **`deployment/FR-9335`**: the `runs.tsv` row of `testing/FR-1586` (built here) gains `wait_s` and `oom`; `lagrange-lane-gate REPO stats [--since TIME]` prints per gate kind the runs, green share, p50/p95 of run and wait, and OOM kills.
- **`deployment/FR-9336`** and **`testing/FR-9174`**: a lane run stops at its first red: its unit gets `GATEHOUSE_KEEP_GOING=0` and `GATEHOUSE_PRECOMMIT_FIRST_RED=1`, under which a precommit's first red starts no further step. `--keep-going` and landings go on.
- **`testing/FR-9173`**: a gate step silent past `GATEHOUSE_STEP_SILENT_S` (900) is stopped and red with its name.
- **`deployment/FR-9337`** and **`coding-loop/FR-10147`**: no lane gate claim and no new turn starts while `MemAvailable` is under 8 GB, or over 256 pages are swapped in a second with `MemAvailable` under 16 GB.
- **`coding-loop/FR-10146`**: a red on a file the base removed parks the run, and the base-changed answer merges the base into it.
- **`deployment/FR-9338`**: the lane gate stops a seat unit only while the user manager lists it.
- **`coding-loop/FR-10148`**: the lane protocol names the blocking pause `read -t 5 <> <(:)`.

## Non-Goals

- Ordering the precommit's steps by measured cost: the `tier: :cheap` steps already run first (`testing/FR-1292`) and a step's `after` order is its declared chain.
- Quarantining a check: none met the bar; the gates' `skip:` with a reason (`testing/FR-1132`) stays the switch when one does.
- The RESHER files gate's reds on its per-run test database and pool (`lagrange_test_<pid>_<hash>_resher` does not exist): the product's test setup.

## Capabilities

- `deployment`: adds `deployment/FR-9335` to `deployment/FR-9338`.
- `testing`: adds `testing/FR-9173` and `testing/FR-9174`.
- `coding-loop`: adds `coding-loop/FR-10146` to `coding-loop/FR-10148`.

Apps: lagrange_host, gatehouse, lagrange_loop, gatehouse_openspec.
