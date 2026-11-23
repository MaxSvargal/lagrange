defmodule Lagrange.Resource.Invariants.Info do
  @moduledoc "Reads a resource's `invariants` section (`platform/FR-127`)."
  @moduledoc tier: :public

  alias Lagrange.Resource.Invariants.Invariant

  @doc "Every invariant `resource` declares."
  @spec invariants(module() | map()) :: [Invariant.t()]
  def invariants(resource) do
    if is_map(resource) or declares?(resource),
      do: Spark.Dsl.Extension.get_entities(resource, [:invariants]),
      else: []
  end

  @doc "The invariant `name` of `resource`, or nil."
  @spec invariant(module(), atom()) :: Invariant.t() | nil
  def invariant(resource, name), do: Enum.find(invariants(resource), &(&1.name == name))

  @doc "Whether `resource` uses the extension."
  @spec declares?(module()) :: boolean()
  def declares?(resource) do
    Code.ensure_loaded?(resource) and function_exported?(resource, :spark_dsl_config, 0) and
      Lagrange.Resource.Invariants in Spark.extensions(resource)
  end
end
