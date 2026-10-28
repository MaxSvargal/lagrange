## 1. Publish

- [x] 1.1 Check whether `gatehouse.api` sees test-only modules; if not, let it snapshot them from the test build. Verify: `mix gatehouse.api --write` lists `Lagrange.Engine.Test.Case`.
  - Decided 2026-10-29: `gatehouse.api` already sees it: the snapshot is read from source (`Gatehouse.Graph.References.tiers/1` walks into the `if Mix.env() == :test` block), not from a build, which is why `Lagrange.Engine.Test`, under the same guard, already held its rows with `bind/2` and `script/2`. Gatehouse is unchanged; only the case's internal tier hid it.
- [x] 1.2 Drop the internal tier on the case, `bind/2` and `script/2`; regenerate the snapshot. Verify: renaming `bind/2` locally makes `mix gatehouse.api` raise. {no-behavior: tier metadata}
  - Decided 2026-10-29: `bind/2` and `script/2` carried no internal tier (`Lagrange.Engine.Test` is `:extension`, both already in the snapshot), so only the case's `@moduledoc tier: :internal` is dropped; the snapshot gains `module Lagrange.Engine.Test.Case`.
  - Fault-injection: renaming `bind/2` makes `mix gatehouse.api` raise ("differs from the source"), and after `--write` raise again ("drops `fun Lagrange.Engine.Test.bind/2`; name `bind/2` under `### Breaking`").
