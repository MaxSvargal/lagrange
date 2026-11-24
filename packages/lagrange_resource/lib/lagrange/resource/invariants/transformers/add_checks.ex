defmodule Lagrange.Resource.Invariants.Transformers.AddChecks do
  @moduledoc """
  Names each invariant's resource and rows, and attaches one check to each
  action an invariant's `after` lists (`platform/FR-127`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Resource.Invariants.Check
  alias Spark.Dsl.Transformer

  @impl true
  def after?(Ash.Resource.Transformers.SetPrimaryActions), do: true
  def after?(Ash.Resource.Transformers.ResolvePipelines), do: true
  def after?(_), do: false

  @impl true
  def transform(dsl) do
    module = Transformer.get_persisted(dsl, :module)
    invariants = Transformer.get_entities(dsl, [:invariants])
    checked = invariants |> Enum.flat_map(& &1.after) |> MapSet.new()

    dsl = Enum.reduce(invariants, dsl, &name(&1, &2, module))

    dsl =
      dsl
      |> Transformer.get_entities([:actions])
      |> Enum.filter(&(writes?(&1) and &1.name in checked))
      |> Enum.reduce(dsl, &attach/2)

    {:ok, dsl}
  end

  defp name(invariant, dsl, module) do
    Transformer.replace_entity(
      dsl,
      [:invariants],
      %{invariant | resource: module, on: invariant.on || module},
      &(&1.name == invariant.name)
    )
  end

  defp attach(action, dsl) do
    change = %Ash.Resource.Change{
      change: {Check, []},
      only_when_valid?: false,
      always_atomic?: false,
      where: []
    }

    Transformer.replace_entity(
      dsl,
      [:actions],
      %{action | changes: action.changes ++ [change]},
      &(is_map_key(&1, :type) and &1.name == action.name)
    )
  end

  defp writes?(%{type: type}), do: type in [:create, :update, :destroy]
  defp writes?(_entity), do: false
end
