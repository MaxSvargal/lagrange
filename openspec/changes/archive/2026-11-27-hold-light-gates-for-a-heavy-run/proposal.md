## Why

MEASURED 2026-11-21 on dev1 (`dev1@130.17.17.61`, 16 cores), read-only from
the `lagrange_loop_dev1` store, `ps` and the cgroup tree: the one-minute
load held at 38 to 41 for hours while the Lagrange `prepush` of `37a4ef76`
waited for and then held the host's heavy seat. The prepush goes red as an
overload (`failed at load X over ceiling 24`) or runs into its 180-minute
bound, so nothing lands.

- Turn starts do hold. From 01:00 to 05:00 UTC the dev1 loop placed 22 to 55
  `load:` holds an hour, each about 60 s, all at `over 16` while the proof
  unit was active (load 16.2 to 115.4), and `over 32` (load 36.6 to 46.1)
  in the 47 minutes it was not. So `coding-loop/FR-413` halves the bound to
  1.0 per core on dev1. No hold named an aged run: `aged.json` never
  appeared, because the prepush unit does not queue through
  `Gatehouse.HeavyRun.Queue`.
- The running work does not. A coder turn's wall time is p50 2326 s and p90
  6189 s, and 89% of it (p50 2075 s) is tool wait. The runner's gate checks
  (`Lagrange.Loop.Gate.check/4` at
  `packages/lagrange_loop/lib/lagrange/loop/gate.ex:79`,
  `mix gatehouse.run precommit`) took p50
  568 s, p90 2916 s and at most 13394 s over the last 3 hours, and 12 to
  145 s once the load fell. They start with no admission at all: they call
  `gatehouse.run` and so skip the `precommit` alias's gate-slot hold
  (`testing/FR-1348`). `ps` showed 15 `-S 2:2` VMs of dev1 at 635% CPU and
  4 of dev2 at 265%.
- The halving is per account. `HostProfile.proof?/1` asks
  `systemctl --user`, so the RESHER loop of dev2 (`load_per_core` 3.0,
  bound 48) never sees the Lagrange proof unit of dev1 and keeps starting
  turns up to load 48, twice the heavy ceiling of 24. The unit is visible
  to every account at
  `/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/prepush.slice/lagrange-prepush-37a4ef76.service`.

Holding new turns drains the load only as the running turns end, about one
p90 turn (103 minutes). The running turns keep starting gate checks.

- dev1 asks itself over ssh. The Lagrange gate config names
  `handback: [host: "dev1@130.17.17.61"]` (`./.gatehouse.exs:229`), so on dev1 the remote seats of
  `Gatehouse.HeavyRun.Remote.seats/1` hold dev1 itself, next to its local
  seat `379867` (the hostname). Each report call fails with "Host key
  verification failed" or "Permission denied (publickey)" and the seat is
  logged as not answering. The local seat already counts dev1, so the red
  "no seat came under its ceiling within 10 minutes" came from the local
  load of about 40, not from the failed call.

## What Changes

- **A proof of any account halves the bound** (`coding-loop/FR-413`,
  modified, scenario S2): on Linux the loop reads `prepush.slice` units
  from the cgroup tree of every user manager, and asks
  `systemctl --user` only where that tree is missing.
- **A light gate check waits for a heavy run on the machine**
  (`coding-loop/FR-673`): before a check that is not a heavy run starts
  locally, the loop reads the load. While a proof runs or a heavy run is
  aged and the load is over the halved bound, the check waits, reading every
  minute, for at most 30 minutes, the time after which the heavy queue
  admits a starved run anyway (`testing/FR-1408`). A heavy check, a check on
  a verify host and a `nil` `load_per_core` never wait. Running checks are
  not stopped.
- **A seat on this machine is not asked over ssh** (`testing/FR-1452`): the
  remote seats leave out a seat whose host is this machine's hostname, its
  first label, `localhost` or an interface address.

With both, no new turn and no new gate check starts on the host while a
heavy run is there and the load is over 16 (dev1) or 24 (dev2). The load
then falls as the running checks end: p50 568 s at the current load,
shorter as it falls. The expected time to a load under the ceiling is
about 10 to 15 minutes. The tail is a check already running at p90 2916 s.

## Non-Goals

- Stopping a running turn or check, or the coder's own `mix precommit` in a
  turn. That run goes through the product's `precommit` alias, and RESHER's
  alias takes no gate slot.
- Changing `load_per_core`, the heavy ceiling or `starve_after_s`.
- Queueing the `lagrange-prepush` unit through `Gatehouse.HeavyRun.Queue`.
- Admission of `mix lagrange.loop answer` turns. They already resume the
  coder through the same `Accounts.turn` call as loop turns, with the
  machine slot and `load_per_core`, so they wait for the load as loop
  turns do.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-resources`: modifies `coding-loop/FR-413` (adds S2), adds
  `coding-loop/FR-673`.
- `testing`: adds `testing/FR-1452`.

## Impact

- `packages/lagrange_loop` (app `lagrange_loop`):
  - `Lagrange.Loop.HostProfile`: `proof_unit?/1`, which `reading/0` uses on Linux
  - `Lagrange.Loop.Gate`: `yielding/3`
  - `Lagrange.Loop.Runner`: its default check is `Gate.yielding/3` over `Gate.check/4`
- `packages/gatehouse` (app `gatehouse`): `Gatehouse.HeavyRun.Remote.seats/1`
  leaves out the seats on this machine
- No resource change.

## Metric

- `heavy_run_load_wait`: minutes from a `prepush.slice` unit's start on dev1
  until the five-minute load is under the heavy ceiling of 24. On
  2026-11-21 the load did not fall under 24 for over 3 hours. Target: under
  15 minutes.
