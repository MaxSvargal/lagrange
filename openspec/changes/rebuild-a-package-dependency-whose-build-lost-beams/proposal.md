## Why

On 2026-12-02 the hotfix checks of `shimdeps-1202` went red twice on seat 1 of the gate host at "packages compile alone":
`lagrange_engine` stopped on `--warnings-as-errors` with `:otel_attributes.new/3`, `:otel_tracer.start_span/4`,
`:opentelemetry.get_application_tracer/1` and `:otel_propagator_text_map.inject/1` undefined. Every one of those modules
belongs to `opentelemetry_api`, which `packages/lagrange_engine/mix.exs` declares with the SDK, and the same tree compiled
alone on seat 6 the same day (`slotacct-1202b`).

The seat's own package build was torn: `packages/lagrange_engine/_build/test/lib/opentelemetry_api/ebin` held the five
Elixir beams and the `.app`, but none of the 19 Erlang beams the `.app` names, while the dependency's scm stamp and compile
manifests still said it was built (design.md, `## Evidence`). Mix compiles a dependency again only when its stamp or lock
row says so, so every compile of that directory failed, while seats with a pass recorded on the tree hash skipped it. Seat
24 holds the same tear. A shimdeps lane touches `packages/lagrange_host`, which `lagrange_kernel` reads and the engine's test
build compiles, so its hash rightly differed from main's and the step really compiled on the torn build.

## What Changes

- **`testing/FR-1731`: a package build rebuilds a dependency that lost a beam.** The marking of `testing/FR-1547` also
  removes the scm stamp of each built Hex package whose `ebin` lacks a module its `.app` names, and of the packages that
  read it, so Mix rebuilds it and the directory compiles whole once.

## Consumers

- Each Lagrange lane-gate seat: a dependency build torn by a stopped run heals on the next compile instead of failing every
  branch whose tree hash is new on that seat.

Cost: one `.app` read and one directory listing per built package. A whole build removes nothing.
Escape hatch: none needed; a removed stamp costs one compile of that package.

## Non-Goals

- Finding which stopped run tore the build; the marking heals any cause.
- The root build, which every gate compiles with its own checks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1731`.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/dep_builds.ex` (`Gatehouse.Tests.DepBuilds.mark_stale/2`), which every compile
  of a package directory with its own build calls. Package `gatehouse`.
