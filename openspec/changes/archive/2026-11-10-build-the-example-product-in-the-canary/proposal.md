## Why

`ops/canary.exs` names two products, Axonn over ssh and Reelsberry over https, both on GitHub. The loop host holds no key and no credentials for either, so its canary skips both and has never built a product there (`fetch-the-canary-products-from-the-host-mirrors` reads host mirrors, but only where one exists and is filled). A framework change that breaks every consumer still passes the push gate on the host with a yellow `skipped` line.

The repository already holds a product: `examples/gatehouse_phoenix`, a Phoenix app with `gatehouse` and `gatehouse_openspec` installed, which takes both packages from `GATEHOUSE_PATH` when it is set. Building it needs no clone and no credentials, so it can never be skipped for an unreachable host.

## What Changes

- A canary product may be declared by a directory of the checkout, `example: [path: "examples/gatehouse_phoenix"]`. The canary copies the directory from the checkout's `HEAD` into `tmp/canary/<product>`, commits it in a repository of its own, and builds it with the existing steps.
- The canary sets `GATEHOUSE_PATH` to the checkout's `packages` for every product, beside `LAGRANGE_PATH`.
- The stamp of an in-repo product is its directory's tree at `HEAD`; the removed-package refusal reads its `mix.exs` as a clone's.
- `ops/canary.exs` names the example, `blocking: true`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1176`, the in-repo canary product.

## Non-Goals

- Changing the example's `mix.exs` to read `LAGRANGE_PATH`: it shows a product consuming `gatehouse` on its own, and `GATEHOUSE_PATH` is its documented switch.
- Serving Hex packages offline. The example's Hex dependencies come from the Hex cache or hex.pm, as Lagrange's own `deps.get` does; no git network and no credentials are needed.
- Building the example in the package suites. The canary step already runs it on every push gate.

## Impact

- `lagrange_ops`: `Ops.Canary`, `ops/canary.exs`, `ops/test/canary_test.exs`.
- The push gate's `canary` step builds the example: about 20 s on a warm `tmp/canary/example`, about 130 s cold (design, Measurements). Products build side by side, so the step's wall is the slowest product's.
- A framework change that breaks the example fails the push, since the example is blocking.
