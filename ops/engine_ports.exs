# The engine's ports (`agents/FR-441`, `agents/FR-442`): `{port, app, config path}`.
# `Gatehouse.Tests.Closure` crosses each only to the implementation `config/test.exs`
# names at that path (`testing/FR-001`). A port missing here is walked as an
# ordinary module: correct, only wider.
[
  {Axonn.Engine.Harness, :axonn, [Axonn.Engine, :harness]},
  {Axonn.Engine.Models, :axonn, [Axonn.Engine, :models]},
  {Axonn.Engine.Store, :axonn, [Axonn.Engine, :store]},
  {Axonn.Engine.Workspace, :axonn, [Axonn.Engine, :workspace]},
  {Axonn.Engine.Tenants, :axonn, [Axonn.Engine, :tenants]},
  {Axonn.Engine.Meter, :axonn, [Axonn.Engine, :meter]}
]
