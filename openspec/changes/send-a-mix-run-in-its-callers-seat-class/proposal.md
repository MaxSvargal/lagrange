## Why

The mix of a loop host (`deployment/FR-1676`) sends every run to the lane gate of the check host
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:250`). It sent each one as class lane, and it
sent installs that compile nothing to a seat too (`## Evidence`).

## Evidence

- 2026-12-05 08:20Z, host 178: lgsync3-1205's `openspec.check`, a main-red repair, waited at 0 idle cores of 64 while
  lane test runs held the seats; the lane gate orders its queue by class (`coding-loop/FR-1970`), but the shim gave it
  none.
- 2026-12-05, twice: the loop_host converge hung at its deps task, because `mix local.hex` went to a seat and waited up
  to 7200 s for room. 130 carried a hand fix that the converge reverts.
- The code landed as the hotfix of lane lgloopflow2-1205 (4c418349e7); this draft states it.

## What Changes

- **`deployment/FR-2040`: the mix of a loop host asks the class its caller names.** It passes `LAGRANGE_MIX_CLASS`
  (main, land or lane, the default) to the lane gate as `--class` and, with land, `LAGRANGE_MIX_URGENT=1` as
  `--urgent`; another value goes as lane with one line on stderr.
- **`deployment/FR-2041`: the mix of a loop host runs its installs here.** `mix local.hex`, `local.rebar`, `archive`
  and `archive.*` run with the real mix here, as `help` does.

## Metric

- Runs of class main that waited behind lane runs on the check host: 1 on 2026-12-05 (lgsync3-1205's
  `openspec.check`). Target 0, counted from the lane gate's queue files by class.

## Non-Goals

- No change to the lane gate's floors, ceilings or queue order.
- Which callers set `LAGRANGE_MIX_CLASS` is each caller's own change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-2040` and `deployment/FR-2041`.

## Impact

- `packages/lagrange_host`: `lagrange-mix` and `test/loop_host_mix_test.exs`. Reach every loop host through its next
  converge.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`, run by a person's step or a main-red
  repair on a loop host that sets `LAGRANGE_MIX_CLASS=main`: its run goes ahead of queued lane runs on the check host.
  - Cost: none.
  - Escape hatch: leave `LAGRANGE_MIX_CLASS` unset; the run goes as lane, as before.
- The loop_host converge, whose deps task runs `mix local.hex` and `mix local.rebar`: they run here at once instead of
  waiting for a seat.
  - Cost: none; the converge already ran them in this account.
  - Escape hatch: none needed; the installs compile nothing.
