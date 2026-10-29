defmodule Lagrange.Engine.Registry.Empty do
  @moduledoc "The pipeline registry of a host that registers no pipeline (`engine/FR-475`)."
  @moduledoc tier: :internal
  use Lagrange.Engine.Registry, pipelines: []
end
