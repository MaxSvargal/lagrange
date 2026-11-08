## Context

`lagrange-green` serialises on `lagrange-green.lock`, then proves the mirror's current `main` tip (`deployment/FR-262`). A pass moves `green`; a failure writes the sha to `lagrange-green-failed`. The account that waited on the lock sees no `green` at the tip and proves it again.

## Decisions

### D1. The verdict check sits under the lock

After the lock is held and the tip is read, the run exits 0 when `green` equals or descends from the tip (unchanged) or the marker's first field equals the tip. No new file: the marker already records the failed sha. A newer tip differs from the marker and is proved.

## Enforcement

- `deployment/FR-262/S7`: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real `lagrange-green` over a real bare mirror and a stub helper.
