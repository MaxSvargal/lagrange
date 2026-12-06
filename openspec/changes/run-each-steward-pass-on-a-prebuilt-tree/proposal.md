## Why

The owner, 2026-12-06 (translated): "all of the orchestrator's routine goes into the platform or into the steward". The steward can take the routine only if its passes run. Its units run `mix` in the steward's checkout through `/bin/sh -lc` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.service.j2:11`), so each pass may compile and take Mix's build lock of that checkout, which the health pass and the other timers of the same checkout take too, and none of them goes through `lagrange-as`, the one switch that gives an account its own mise state and cache (`deployment/FR-076`, `packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2:53`).

## Evidence

Measured by the orchestrator on 2026-12-06, steward on loop host 130, 24 hours:

- 146 passes ran of 288 the 5-minute timer scheduled; the passes waited on the steward checkout's own build lock.
- 788 journal lines "mise WARN failed to write cache file ... Permission denied".

## What Changes

One mechanism: the steward's units run on what the converge prepared for the steward's account.

- **A pass runs a prebuilt tree and takes no build lock (`deployment/FR-2204`).** The converge compiles the steward's checkout, when its HEAD or `mix.lock` moved, into a build directory named by its HEAD. The steward's, the health pass's and the waste pass's units run with that build directory and without compiling, so no pass takes Mix's build lock. A unit whose build directory for the checkout's HEAD is missing does not start, and the health pass names it.
- **The units run through `lagrange-as` (`deployment/FR-2205`).** Every unit the `loop_host` role writes for the steward's account starts its command through `lagrange-as`, so mise's state and cache are under that account's home and writable, as `lagrange-as` gives every other account.

## Non-Goals

- Changing the steward's timer period or its pass.
- A release build of the steward.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2204` and `deployment/FR-2205`.

## Metric

- Passes run of passes scheduled: 146 of 288 on 2026-12-06. Target at least 280.
- mise cache warnings in the steward's journal: 788 a day. Target 0.

## Impact

- `lagrange_host`: the `loop_host` role's steward checkout tasks, the steward, health and waste unit templates, and their tests.
