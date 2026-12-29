## Why

The owner asked on 2026-12-11 that a lane's check run spill to the
overflow host 130 (130.17.17.61, 16 cores, often 70% idle) when the lane
gate on 178 has no free seat or refuses for load, instead of waiting:
178 first, 130 only as overflow, 130 under 80% CPU at admission and never
past 85%.

The platform already routes runs between check hosts:

- `deployment/FR-455` (change `run-loop-checks-on-a-check-host`) and the
  fleet's derived `check_hosts` name a host's check hosts in order, its
  own seats first. On 178 the role writes
  `LAGRANGE_MIX_HOST="gate@178.172.172.255 dev1@130.17.17.61"`.
- `coding-loop/FR-1919` and `deployment/FR-1677/S3` (change
  `admit-a-fallback-run-under-a-cpu-ceiling`): `lagrange-mix` asks the
  primary, then each next host with `--fallback`, and the receiving
  `lagrange-lane-gate` refuses a fallback claim with 75 while its CPU is
  at `LAGRANGE_MIX_CPU_CEIL_PCT` (80) or over.
- `deployment/FR-1586`: a refusal for load exits 75, as a refusal for
  seats does.

The gap: `lagrange-lane-run` (`testing/FR-1554`, change
`bound-a-focused-run-and-send-it-without-a-build`), the client a lane
runs its gates with, reads only the first check host
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-run.env.j2:2`: `lagrange_check_hosts | first`) and waits
on it. No path caps an admitted fallback run, so 80% at admission is not
"never past 85%".

## What Changes

- **`testing/FR-9162`: a focused run spills to the next check host.**
  `lagrange-lane-run` asks the hosts of `LANE_RUN_HOST` in order, the
  first plain and each next one with `--fallback`, on a 75 or a 255 from
  the one before; every round starts at the primary again. The same
  bundle goes to each host, and the seat that takes the run streams its
  output and exit back as before.
- The role writes every check host into `lane-run.env`, as it does into
  `mix.env`.
- A lane-gate entry runs an admitted fallback claim under a `CPUQuota`
  that leaves the host at `lagrange_loop_fallback_cpu_max_pct` (85).

## Non-Goals

- A second routing mechanism: the order, the `--fallback` claim and the
  80% admission ceiling are the existing ones.
- Heavy runs: a prepush keeps `coding-loop/FR-729` and
  `mix gatehouse.remote`.
- A fleet row change: 130 is already a check host of 178.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-9162`.

## Impact

`packages/lagrange_host/priv/ansible/roles/loop_host`:
`files/lagrange-lane-run`, `files/lagrange-lane-gate`,
`templates/lane-run.env.j2`, `templates/lane-gate.env.j2`,
`defaults/main.yml`, `tasks/nobuild.yml`. Tests in `lagrange_host`.
Converge 178 (`loop_host`) and 130 (`loop_host`).
