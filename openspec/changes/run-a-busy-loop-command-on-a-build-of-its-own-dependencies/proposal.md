## Why

With every check seat busy, `lagrange-mix` runs a loop command on the newest cached build of the repository
(`coding-loop/FR-2170`), whatever tree it was built from. A build with an older platform pin then reads the host's newer
settings and refuses them. On 2026-12-31 at 19:01, 20:02 and 21:01 `mix lagrange.loop gc` in the product's checkout on the main loop
host fell to such a build and stopped with "the host profile .../loop_host.exs holds `push`, which a host may not set",
though the checkout's own pin knows the key, and `lagrange-scratch` failed each hour. The cache keeps four builds, so with
many trees built per hour the fitting one is gone within minutes, and one missed `gc` fails the whole sweep.

## What Changes

- With busy seats the loop's VM runs only on a cached build whose dependencies are those of the checkout's `mix.lock`.
  With none it waits for a seat, and the message names the missing build.
- The commands that wait for nothing (`status`, `inbox` and the other read-only ones, `help`, the seat's prune) take the
  checkout's own fresh `_build` (the loop's read-only ones), then a cached build of its dependencies. A build of another
  tree is the last resort, with a line on stderr.
- The cache keeps the newest build on main's `mix.lock` beside its four newest, at most one build more.
- A `gc` of the scratch sweep that finds no seat and no build ends at once and is a notice. It fails the sweep once the
  checkout's `gc` was missed for over 24 hours.

It narrows `coding-loop/FR-2170` of `keep-loop-vms-out-of-the-fallback-slots`, whose text says "the newest cached build of
the repository", and adds to `deployment/FR-583` of `keep-the-scratch-sweep-green-over-checkouts-it-cannot-gc`. Both
changes are approved and not archived, so their text is not edited here.

## Non-Goals

- Reading a host's settings leniently in an older build.
- A larger cache: the four newest builds stay the count.
- The routing in Elixir (`decide-the-loop-host-mix-route-in-elixir`).

## Capabilities

### Modified Capabilities

- `coding-loop`: which cached build a busy loop command runs on.
- `deployment`: a `gc` the scratch sweep could not start.

## Impact

`packages/lagrange_host`: `lagrange-mix` and `lagrange-scratch` of the `loop_host` role, and their tests.

## Consumers

The loop host's operator and the orchestrator that reads its failed units. A host gets it with the next converge.
