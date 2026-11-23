## D1. The row names the variables, the gate fills them

The value is `_s<N>`, N the seat number the lock gave the run, so the name
starts with `_` and RESHER's partition rule joins it as `_s3_1`. The row
names the variables because the platform does not know a product's variable
names. A static `env` entry cannot do it: the seat unit runs with
`--expand-environment=no`, and the value differs per seat.

## D2. Where it is set

`lane-gate.env.j2` writes `LANE_GATE_SEAT_ENV` from
`lagrange_lane_gate_row.seat_env | default([]) | join(' ')`. The script adds
`--setenv=NAME=_s$seat` for each name after the row's static `env`, so the
seat value wins over a static entry of the same name, and
`--setenv=LANE_GATE_SEAT=$seat`.

## D3. Risks

- Connections: three RESHER holders at once open up to 192 connections to a
  container with 200. Task 3.2 reads the peak back; if it is within 16 of the
  limit, an SCR raises the container's limit in RESHER.
- Disk: 64 databases in the container's tmpfs. Task 3.2 reads its use back.

## Evidence

MEASURED 2026-11-22 on the check host 178, read only: the run logs under
`/home/gate/loops/logs/lane-gate-resher-runs/` and the user journal of
`gate` for `gatehouse-heavy-*` units. The seat unit options are in
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`
(`row_env`, `--expand-environment=no`) and
`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2`;
the heavy ticket keeps the enqueuer's environment in
`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex`.
