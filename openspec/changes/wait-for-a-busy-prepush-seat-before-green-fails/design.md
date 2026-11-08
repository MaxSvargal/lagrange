## Context

The refusal of `lagrange-prepush` names the running units (`lagrange-prepush-<short>`) and says all seats are busy. `lagrange-green` already holds its lock, so it is the only starter.

## Decisions

### D1. Wait on the unit the refusal names, then retry

`lagrange-green` reads the first named unit from the refusal, runs `--wait` on its short sha ignoring the result, and repeats the whole check: the mirror's current `main` tip, the ancestor check against `green`, then the start. A pass that moved `green` over the tip during the wait ends the run with exit 0. The retries are capped at 20 so a stuck unit ends in the marker.

## Enforcement

- `deployment/FR-262/S5`: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real `lagrange-green` over a real bare mirror and a faked prepush helper.
