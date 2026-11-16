## Why

The stream breaker (`coding-loop/FR-031`) reads each stream's window on
every watch tick. `Lagrange.Loop.StreamCost.tasks/3` filtered it with
`is_nil(^since) or inserted_at > ^since`, and for a stream that was never
lifted `since` is nil, so Ash printed "Comparing values with `nil` will
always return `false`" to stderr on every tick. The line fills the
loop's journal and hides warnings that matter.

## What Changes

- The window read adds the `inserted_at > since` filter only when the
  stream has been lifted, and no filter on `inserted_at` otherwise.
- A test asserts a tick over a never-lifted stream prints no such
  warning.

## Non-Goals

- Any change to what the breaker holds or lifts; `coding-loop/FR-031`'s
  scenarios are unchanged.
- Other `nil` comparisons elsewhere in the loop.

## Impact

- `lagrange_loop`: `Lagrange.Loop.StreamCost` and its test.
