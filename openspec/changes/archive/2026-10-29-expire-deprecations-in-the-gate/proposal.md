## Why

`split-the-platform-package` keeps `lagrange_platform` for one pin and
other changes rename tasks (`lagrange.install` to `lagrange_gen.install`).
Lagrange has no `@deprecated` attribute today, and nothing says when a
compatibility shim goes. Shims stay forever unless something counts them.

Depends on: `split-the-platform-package`.

## What Changes

- A shim carries `@deprecated "Use X. Removed after YYYY-MM-DD."`.
- A gatehouse step `deprecations` reports each one past its date, and fails
  in `prepush` on one past its date by more than 30 days.
- A `@deprecated` without a date is reported.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-300`, a deprecation names its removal date and
  is reported once past it.

## Impact

One gatehouse step.

## Consumers

- axonn and Reelsberry: the compiler's deprecation warnings name the
  replacement; they change callers within the window.

Cost: one step. Escape hatch: move the date, seen in review.
