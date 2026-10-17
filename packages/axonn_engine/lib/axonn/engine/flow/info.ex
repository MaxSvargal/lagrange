defmodule Axonn.Engine.Flow.Info do
  @moduledoc "Reads a flow's steps (`agents/FR-461`); a pipeline's stages read as `:step` steps."

  alias Axonn.Engine.Flow.Step

  @doc "The steps, in declaration order; a map's children under its `steps`."
  @spec steps(module() | map()) :: [Step.t()]
  def steps(dsl), do: Spark.Dsl.Extension.get_persisted(dsl, :flow_steps, [])

  @doc "Whether the declaration has a `flow` section of its own."
  @spec native?(module() | map()) :: boolean()
  def native?(dsl), do: Spark.Dsl.Extension.get_persisted(dsl, :flow_native?, false)

  @doc "The step named `name`, a map's child included."
  @spec step(module() | map(), atom()) :: {:ok, Step.t()} | :error
  def step(dsl, name) do
    case Enum.find(all_steps(dsl), &(&1.name == name)) do
      nil -> :error
      step -> {:ok, step}
    end
  end

  @doc "Every step, a map's children after their map."
  @spec all_steps(module() | map()) :: [Step.t()]
  def all_steps(dsl), do: Enum.flat_map(steps(dsl), &[&1 | &1.steps])

  @doc "The map whose child `name` is, or `nil`."
  @spec map_of(module() | map(), atom()) :: Step.t() | nil
  def map_of(dsl, name),
    do: Enum.find(steps(dsl), fn step -> Enum.any?(step.steps, &(&1.name == name)) end)
end
