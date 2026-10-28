## Why

The package surface baselines list 1,014 public functions that no other
package calls: engine 614, platform 211, model access 136, browser 17,
resource 15, fonts 11, canvas 11, site 9. Only about 115 of them appear by
name in axonn or Reelsberry; the other 880 have no caller anywhere a
reader can find. The ratchet only stops growth. Every unused function is
API a product may start to depend on and a pin bump must keep.
The engine baseline also still holds 8 `Axonn.` rows.

Depends on: `check-the-products-at-lagrange-head`, `split-the-platform-package`.

## What Changes

- Delete, per package, each public function with no caller in Lagrange,
  axonn or Reelsberry at Lagrange HEAD. The canary decides "no caller",
  not a text search.
- A function a product calls stays and is marked `@doc` public in the
  package's usage rules; a function only its own package calls becomes
  `defp` or moves behind `@doc false`.
- `surface.baseline` rows drop with the code; the 8 `Axonn.` rows go.

## Non-Goals

- Renaming kept functions.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. Structure only; the existing suites and the canary grade it.

## Impact

`packages/*/lib`, `packages/*/surface.baseline`. Metric: unused surface
rows, 1,014 today; ratchet: the existing "only shrink" baseline.

## Consumers

- axonn and Reelsberry: no change; the canary proves both still compile
  and pass at Lagrange HEAD.

Cost: one deletion pass per package. Escape hatch: restore a function from
git when a product needs it, with a caller.
