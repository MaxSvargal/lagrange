## Why

The server's green proof (`lagrange-prepush`) stops starting test lanes after
the first one fails (`testing/FR-1073`). Each red round of about an hour then
shows one failure and hides the rest; on 2026-11-10 four rounds in a row each
showed a different latent failure. `GATEHOUSE_KEEP_GOING=1` already keeps the
lanes going, but nothing sets it on the server.

## What Changes

- `lagrange-prepush` starts its unit with `GATEHOUSE_KEEP_GOING` set from
  `PREPUSH_KEEP_GOING` in the account's `prepush.env`, or to 1 when the file
  holds none. The `loop_host` play writes it from `lagrange_loop_keep_going`
  (default 1), as it does `PREPUSH_HEAVY_RUNS`.
- `deployment/FR-257` is modified to say so, with scenario `S2`.

## Non-Goals

- This is a stopgap on the server proof only. `report-every-failure-in-one-run`
  (`gates/FR-019`) will later generalise it: a run with `GATEHOUSE_REFERENCE`
  set keeps going on any machine, and this variable becomes redundant there.
- No change to a person's local run, which still stops at the first failure.
