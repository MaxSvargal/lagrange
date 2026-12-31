# Count the modules only tests reach

## Why
A module of `lib/` that nothing but its test calls looks alive to every gate: it compiles, is covered and has a green test. `Gatehouse.PackageSurface.Callers` (`packages/gatehouse/lib/gatehouse/package_surface/callers.ex`) reads calls for a package's public functions, and no check counts such modules of a product, so a product counted 84 of them once by hand and cannot hold the number.

## What Changes
- A check, `Gatehouse.Unwired`, counts the `lib/` modules no other `lib/` module calls or names, and fails above the number in a ceiling file, naming them.
- The product names the places it finds modules in another way under `unwired: [discovery:]`.

## Non-Goals
- No list of excused modules and no step of this repository's own gates: a product adds the step and its number.
- Unreached functions, and modules reached only by other unreached modules, are not counted.

## Capabilities
### New Capabilities
None.
### Modified Capabilities
- `verification`: `verification/FR-12281` is new.

## Impact
`Gatehouse.Unwired`, the `unwired:` section of `.gatehouse.exs`. A raise of the ceiling is caught by the `bookkeeping` step, whose default already holds every `**/*.ceiling` to fall.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| modules_only_tests_reach | not counted | never above the product's ceiling | the ceiling file of the product |
