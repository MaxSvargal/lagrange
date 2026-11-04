defmodule Lagrange.Resource.Effects.Info do
  @moduledoc "Reads a resource's `effects` section (`platform/FR-021`)."
  @moduledoc tier: :public

  alias Lagrange.Resource.Effects.Declared

  @doc "Every effect `resource` declares."
  @spec effects(module() | map()) :: [Declared.t()]
  def effects(resource) do
    if is_map(resource) or declares?(resource) do
      resource
      |> Spark.Dsl.Extension.get_entities([:effects])
      |> Enum.filter(&is_struct(&1, Declared))
    else
      []
    end
  end

  @doc "The effect `name` of `resource`, or nil."
  @spec effect(module(), atom()) :: Declared.t() | nil
  def effect(resource, name), do: Enum.find(effects(resource), &(&1.name == name))

  @doc "Whether `resource` uses the extension."
  @spec declares?(module()) :: boolean()
  def declares?(resource) do
    Code.ensure_loaded?(resource) and function_exported?(resource, :spark_dsl_config, 0) and
      Lagrange.Resource.Effects in Spark.extensions(resource)
  end
end
