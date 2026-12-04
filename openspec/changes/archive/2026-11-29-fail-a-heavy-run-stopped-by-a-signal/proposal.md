## Why

A heavy run whose unit is stopped on the check host reports success. On
2026-11-25 the routed run `1795633421819987-4c51` was stopped with
`systemctl --user stop`; its log shows `SIGTERM received - shutting down`
twice, then `heavy run 1795633421819987-4c51: exit 0`, and `mix prepush`
exited 0 with no recorded pass, so the push hook refused the head (see
`## Evidence` in `design.md`). A person reading the exit status sees green
for a gate that never finished; an unattended caller that trusts the exit
status would land an unchecked tree.

## What Changes

- **A stopped or killed run is red (`gates/FR-077`).** The gate's BEAM
  answers SIGTERM by halting with status 143 instead of the default
  `init:stop/0`, which halts with 0.
- **Green needs the run's result (`gates/FR-077`).** `mix prepush` and the
  heavy run client report a routed run green only when the run printed its
  final step table and recorded a pass for the tree; an exit 0 without
  them is red and names the run as stopped.

## Non-Goals

- Cancelling routed runs from the client (`mix gatehouse.heavy cancel`).

## Impact

`packages/gatehouse` (`Gatehouse.HeavyRun.Remote`, `Gatehouse.HeavyRun.Queue`,
the gate's boot in `Gatehouse.Gates`).
