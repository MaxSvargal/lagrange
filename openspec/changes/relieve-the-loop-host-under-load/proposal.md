## Why

The owner, 2026-12-11 (chat, translated): "Fix all the problems", about the load of the check host 178.

Three causes keep 178 over its bound while the second check host, 130, sits idle (the numbers and paths in `## Evidence`):

- `lagrange-lane-run` asks only the first check host. The role writes `LANE_RUN_HOST` from the first row of `lagrange_check_hosts` (`testing/FR-1554`), so a focused run waits on 178 and never goes to 130 (`lagrange@e5652cefe0:packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-run.env.j2:3`). `lagrange-mix` already overflows to the next host with `--fallback` (`coding-loop/FR-1919`); the focused-run client does not.
- VMs started outside the loop owner's user manager busy-wait. `testing/FR-908` turns busy-wait off only for a gate's child VMs and `deployment/FR-2306` only for the owner's user units. `lagrange-as` resets the environment of every command it starts (seats, `gatehouse.heavy`, a check host's mix runs), and a pool account's login shell sets nothing.
- A queued heavy run has no wall time unless its enqueuer passes `--timeout`. `lagrange-prepush` enqueues without one, and the quiet bound of `testing/FR-1356` (adopted by `bound-every-gate-wait`, `testing/FR-1397`) fires only on a run that prints nothing and uses no CPU, so a run spinning one core never ends.

The owner's limit for 130 (grant 26, 2026-12-05): used only while 178 is overloaded or has no free seat, only while 130 is under 80% CPU, never past 85%. The entry's `--fallback` admission (`coding-loop/FR-1919`, ceiling 80) is that limit; this change only routes to it.

## Evidence

- Measured 2026-12-11 15:37Z on 178 (64 vCPU): load 130 to 147, steal 24 to 28%, swap 8 of 8 GB, 520k to 660k context switches/s. 130 (16 cores) at load 3 and 82% idle at the same time.
- 16 VMs without busy-wait off on 178, among them seat VMs (`lagrange-mix` with `-S 8:8 -SDcpu 8:8`, `gatehouse.step` on a seat) and the watch's and pool accounts' own mix runs.
- Three `Gatehouse.HeavyRun.Queue` runners and one prepush test VM ran 9 to 11 h on 178 at about one core each until killed by hand.
- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-run.env.j2` on base `e5652cefe0`: `{% set check = lagrange_check_hosts | first %}` and `LANE_RUN_HOST={{ check.host }}`.
- `packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2` on the same base: `setpriv ... --reset-env` and `sudo -n -u`, with no `ERL_AFLAGS` in the environment it builds.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:523` on the same base: `$queue enqueue` with no `--timeout`; `Gatehouse.HeavyRun.Queue.enqueue/2` records `timeout_ms: nil`.
- On 2026-12-11 the lane-gate installed on 178 (scripts of `4e546820`) answered `--fallback` with its usage line: the hosts need a converge before the overflow works.

## What Changes

- **`testing/FR-9162`: a focused run overflows to the next check host.** The role writes every check host to `LANE_RUN_HOST`, space-separated, the primary first. `lagrange-lane-run` asks them in order, each host after the first with `--fallback`; a host that answers 75 (busy, which the entry says when its load net of steal is over its bound, `deployment/FR-1586`) or 255 (no answer) passes the run to the next. When every host answers busy, the round waits as today; when none answers, it exits 255.
- **`deployment/FR-2637`: every VM the roles start, and every login shell, runs with busy-wait off.** `lagrange-as` sets `ERL_AFLAGS` with `+sbwt none +sbwtdcpu none +sbwtdio none` for every command, keeping an `ERL_AFLAGS` it passes on that already holds `+sbwt`. The loop_host role installs `/etc/profile.d/lagrange-busy-wait.sh`, which adds the same flags to a login shell's `ERL_AFLAGS` unless it holds `+sbwt`. No hand-set flag is needed.
- **`testing/FR-9163`: a queued heavy run has a wall time.** A ticket whose enqueuer gives no timeout gets `heavy: [wall_s:]` of the root's `.gatehouse.exs`, 14400 s by default, the heavy wall time of a lane-gate seat (`deployment/FR-448`); `nil` turns it off. At the wall the runner ends the run and every process it started with exit 124, as for an enqueuer's timeout.

## Non-Goals

- Swap. The confinement role sets `vm.swappiness` 10 and an 8 GB swapfile (`deployment/FR-017`, "a bounded, compressed swap"). The lane-gate admission reads `MemAvailable` (`deployment/FR-1586`), not swap, and no spec ties swap to the 6 GB peak of a light run; nothing changes here. A full swap with 30 GB available is cold pages, most likely those of the 9 to 11 h runs `testing/FR-9163` now ends.
- A bound on a runner's wait for a seat: with every running ticket under its wall time, a wait ends once the runs ahead of it end.
- Converging any host: the orchestrator converges after landing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-9162` (added), `testing/FR-9163` (added).
- `deployment`: `deployment/FR-2637` (added).
