## Context

See proposal.md, Why.

## Evidence

- `packages/lagrange_resource/test/support/lagrange/resource/test/invariants.ex:3-4`: the kit is compiled only beside `LagrangeTestKit.Config`, in test support.
- `packages/lagrange_resource/mix.exs:31-34`: `test/support` joins the compile only when `lagrange_resource` is the top project.
- `packages/lagrange_resource/test_kit/lagrange/test_kit/laws.ex:27`, `packages/lagrange_resource/test_kit/lagrange/test_kit/laws.ex:89`: the sweep calls the kit when loaded and fails each invariant otherwise.
- Lane derive1-1125 ran `testing/FR-1264/S1` and `S2` in `lagrange_resource` itself, where the kit is loaded; no product run exists.

## Goals / Non-Goals

Goal: a product's invariants get their property with no file of the framework's test support.

## Decisions

### D1. Move the kit, keep the fixtures

`git mv` the kit into `packages/lagrange_resource/test_kit/lagrange/test_kit/invariants.ex` under `if Mix.env() == :test`, as the examples kit is. `InvariantFixtures` stay in `test/support`. Rejected: a new package, because the `invariants` section the kit reads is in `lagrange_resource`.

## Risks / Trade-offs

- [A dependent compiles the kit in its test build.] It already compiles the examples kit there; the kit names only `lagrange_resource` modules.
