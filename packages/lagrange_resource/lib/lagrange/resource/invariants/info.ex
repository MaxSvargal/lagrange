defmodule Lagrange.Resource.Invariants.Info do
  @moduledoc "Reads a resource's `invariants` section (`platform/FR-127`)."
  @moduledoc tier: :public

  alias Lagrange.Resource.Invariants.{Invariant, Law}

  @doc "Every invariant `resource` declares."
  @spec invariants(module() | map()) :: [Invariant.t()]
  def invariants(resource), do: for(%Invariant{} = invariant <- entities(resource), do: invariant)

  @doc "Every action law `resource` declares (`testing/FR-1265`)."
  @spec laws(module() | map()) :: [Law.t()]
  def laws(resource), do: for(%Law{} = law <- entities(resource), do: law)

  defp entities(resource) do
    if is_map(resource) or declares?(resource),
      do: Spark.Dsl.Extension.get_entities(resource, [:invariants]),
      else: []
  end

  @doc false
  @spec invariant(module(), atom()) :: Invariant.t() | nil
  def invariant(resource, name), do: Enum.find(invariants(resource), &(&1.name == name))

  @doc false
  @spec declares?(module()) :: boolean()
  def declares?(resource) do
    Code.ensure_loaded?(resource) and function_exported?(resource, :spark_dsl_config, 0) and
      Lagrange.Resource.Invariants in Spark.extensions(resource)
  end
end
