defmodule Axonn.Engine.Test.Generators.Projects do
  @moduledoc "Host projects for the engine's tests: rows of the platform's standalone project (`testing/FR-005`)."

  import Axonn.Engine.Test.GeneratorRows

  alias Axonn.Engine.Test.Generators.Tenancy

  @doc "A project. Takes `scope:` (its owner) or `owner_ref:`, and `name:`."
  @spec project(keyword() | map()) :: Axonn.Platform.Standalone.Project.t()
  def project(opts \\ []) do
    opts = Map.new(opts)
    scope = opts[:scope] || if(!Map.has_key?(opts, :owner_ref), do: Tenancy.new_scope())

    inputs =
      opts
      |> Map.put_new_lazy(:owner_ref, fn -> Axonn.Scope.tenant_id(scope) end)
      |> Map.put_new_lazy(:name, fn -> "project-#{unique()}" end)

    build(Axonn.Platform.Standalone.Project, :create, inputs, %{authorize?: false})
  end
end
