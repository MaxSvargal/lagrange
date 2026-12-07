defmodule Lagrange.Engine.Flow.Info do
  @moduledoc "Reads a flow's steps (`agents/FR-461`), a pipeline's stages read as `:step` steps, and its start form."

  alias Lagrange.Engine.Flow.Step

  @doc "The steps, in declaration order; a map's children under its `steps`."
  @spec steps(module() | map()) :: [Step.t()]
  def steps(dsl), do: Spark.Dsl.Extension.get_persisted(dsl, :flow_steps, [])

  @doc "Whether the declaration has a `flow` section of its own."
  @spec native?(module() | map()) :: boolean()
  def native?(dsl), do: Spark.Dsl.Extension.get_persisted(dsl, :flow_native?, false)

  @doc false
  @spec step(module() | map(), atom()) :: {:ok, Step.t()} | :error
  def step(dsl, name) do
    case Enum.find(all_steps(dsl), &(&1.name == name)) do
      nil -> :error
      step -> {:ok, step}
    end
  end

  @doc """
  The step `name` reads as after a deploy (`agents/FR-543`): `{:step, step}`
  for a current name or one in a step's `was:`, `{:resume_at, step}` for a
  retired name, else `:error`.
  """
  @spec resolve(module() | map(), atom()) :: {:step, Step.t()} | {:resume_at, Step.t()} | :error
  def resolve(dsl, name) do
    steps = all_steps(dsl)

    case Enum.find(steps, &(&1.name == name)) || Enum.find(steps, &(name in &1.was)) do
      %Step{} = step -> {:step, step}
      nil -> retired(dsl, steps, name)
    end
  end

  defp retired(dsl, steps, name) do
    with %{resume_at: target} <- Enum.find(retired(dsl), &(&1.name == name)),
         %Step{} = step <- Enum.find(steps, &(&1.name == target)) do
      {:resume_at, step}
    else
      _unresolved -> :error
    end
  end

  @doc "The flow's `retire` declarations."
  @spec retired(module() | map()) :: [Lagrange.Engine.Flow.Dsl.Retire.t()]
  def retired(dsl), do: Spark.Dsl.Extension.get_persisted(dsl, :flow_retired, [])

  @doc "The flow's `compensates` laws (`verification/FR-1244`)."
  @spec compensates(module() | map()) :: [Lagrange.Engine.Flow.Dsl.Compensates.t()]
  def compensates(dsl), do: Spark.Dsl.Extension.get_entities(dsl, [:verification])

  @doc "Every step, a map's children after their map."
  @spec all_steps(module() | map()) :: [Step.t()]
  def all_steps(dsl), do: Enum.flat_map(steps(dsl), &[&1 | &1.steps])

  @doc "The map whose child `name` is, or `nil`."
  @spec map_of(module() | map(), atom()) :: Step.t() | nil
  def map_of(dsl, name),
    do: Enum.find(steps(dsl), fn step -> Enum.any?(step.steps, &(&1.name == name)) end)

  @doc "The flow's start form, or `nil` for a flow that declares none (`agents/FR-482`)."
  @spec form(module() | map()) ::
          %{title: String.t() | nil, description: String.t(), fields: [struct()]} | nil
  def form(dsl) do
    case Spark.Dsl.Extension.get_entities(dsl, [:start_form]) do
      [] ->
        nil

      fields ->
        %{
          title: Spark.Dsl.Extension.get_opt(dsl, [:start_form], :title),
          description: Spark.Dsl.Extension.get_opt(dsl, [:start_form], :description, ""),
          fields: fields
        }
    end
  end

  @doc false
  @spec settings(module() | map()) :: [Lagrange.Engine.Flow.Dsl.Setting.t()]
  def settings(dsl), do: settings_of(dsl, Lagrange.Engine.Flow.Dsl.Setting)

  @doc false
  @spec choices(module() | map()) :: [Lagrange.Engine.Flow.Dsl.Choice.t()]
  def choices(dsl), do: settings_of(dsl, Lagrange.Engine.Flow.Dsl.Choice)

  @doc false
  @spec settings_policy(module() | map()) :: module() | nil
  def settings_policy(dsl), do: Spark.Dsl.Extension.get_opt(dsl, [:settings], :policy)

  defp settings_of(dsl, kind),
    do: Enum.filter(Spark.Dsl.Extension.get_entities(dsl, [:settings]), &is_struct(&1, kind))
end
