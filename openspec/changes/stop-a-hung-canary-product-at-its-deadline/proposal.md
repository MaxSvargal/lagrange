## Why

The canary waits on each product without a deadline: `Task.async_stream`
runs the products with `timeout: :infinity` (`ops/lib/canary.ex:105`), the
removed-package refusal does the same (`ops/lib/canary.ex:335`), and each
step is a bare `System.cmd("mix", ...)` (`ops/lib/canary.ex:719`). On
2026-11-17 the axonn `mix test` sat at 0% CPU for 33 minutes, and the whole
gate, with the heavy seat it holds, waited on it. Axonn is not blocking, so
its hang decided nothing and still cost the gate its time. See design,
Evidence.

## What Changes

- **A deadline per canary product.** Each product of `ops/canary.exs` may
  set `timeout:` in minutes; one that sets none takes a default of 20
  minutes (`gates/FR-025`). The deadline bounds the product's whole build,
  from fetch to the last check.
- **A hung product is ended, the rest go on.** When the deadline passes,
  the canary ends that product's process tree (its process group, TERM
  then KILL), records the product as failed at the step it was in, and
  prints a warning that names the product, the step and the minutes. The
  other products keep running.
- **The `blocking:` rule holds.** A non-blocking product that times out
  is a warning; a blocking one fails the step, as any other failure of it
  does (`testing/FR-295`, `testing/FR-1176`).
- **The refusal is bounded too.** The run that checks a removed package
  (`ops/lib/canary.ex:322`) takes the same deadline per product.

## Non-Goals

- Finding why the axonn suite hung; that is the product's own defect.
- Changing which products the canary builds, their checks, or the
  `blocking:` rule.
- A deadline on the wait for origin main (`wait_ms:` already bounds it).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-025` (added), a deadline per canary product.

## Metric

- Gate minutes held by one hung canary product: 33 on 2026-11-17; target
  at most the product's deadline plus 1 minute, falsified by a canary run
  whose log shows a product step running past its deadline
  (`gates/FR-025/S1`).

## Impact

- lagrange_ops: `ops/lib/canary.ex` (`run/3`, `refuse/4`, `build/3`,
  `mix/3`) and `ops/canary.exs` (an optional `timeout:` per product).
- No package code changes; the bounded command reuses the platform's
  process-group runner (design D2).
