# The engine's ports (`engine/FR-441`, `engine/FR-442`): `{port, app, config path}`.
# `Gatehouse.Tests.Closure` crosses each only to the implementation `config/test.exs`
# names at that path (`testing/FR-001`). A port missing here is walked as an
# ordinary module: correct, only wider.
[
  {Lagrange.Engine.Harness, :axonn, [Lagrange.Engine, :harness]},
  {Lagrange.Engine.Models, :axonn, [Lagrange.Engine, :models]},
  {Lagrange.Engine.Store, :axonn, [Lagrange.Engine, :store]},
  {Lagrange.Engine.Workspace, :axonn, [Lagrange.Engine, :workspace]},
  {Lagrange.Engine.Tenants, :axonn, [Lagrange.Engine, :tenants]},
  {Lagrange.Engine.Meter, :axonn, [Lagrange.Engine, :meter]}
]
