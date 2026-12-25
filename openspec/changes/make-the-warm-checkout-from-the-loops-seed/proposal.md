## Why

`deployment/FR-2022` runs a busy light gate in the loop host's warm checkout, which an operator had to place. On 2026-12-25 no account of the loop host had one, so it never ran there: run aaf8d938 waited from 02:47 to 03:51 for its `source_rules` step, 90 refusals, then `build:fallback` and "Compiling 6451 files (.ex)".

## What Changes

- **The shim makes the warm checkout (`deployment/FR-12240`)** from the seed pool the loop already keeps (`coding-loop/FR-446`), so no second pool or timer is added. The `loop_host` role of `lagrange_host` writes the pool's path as `LAGRANGE_MIX_WARM_SEED`; without it the shim makes nothing.
- `deps` are hard links to the seed; the dependency builds are a copy, since a build writes in them. A checkout unused for 7 days goes.

## Evidence

Measured on the loop host, 2026-12-25, a RESHER seed at load about 50: the fill took 4 min 12 s; `deps` 32,755 hard-linked files, `_build` 394 MB, work tree about 300 MB, `.git` 2.8 MB, against about 5 GB for a full copy. Only 2 of the last 12 `mix.lock` versions of RESHER's main had a seed; the others are fetched. So the fill runs beside the command and does not hold it.

## Non-Goals

- Filling or removing a warm checkout a person placed.
- A first run that needs compiled code within 2 minutes: it waits for a seat or for the fill, whichever is first.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-12240` (added).

## Metric

- Light gates that waited for a seat while the check host answered 75 and no warm checkout existed: on 2026-12-25 every one. Target: none after the first fill.

## Impact

- `lagrange_host`: `lagrange-mix`, `lagrange-mix.env.j2` and `defaults/main.yml` of the `loop_host` role; `test/loop_host_mix_local_test.exs` and `test/loop_host_mix_test.exs`.
