defmodule Lagrange.Resource.Invariants.Transformers.AddChecks do
  @moduledoc """
  Names each invariant's resource and rows, and attaches one check to each
  action an invariant's `after` lists (`platform/FR-127`); refuses an action
  law naming an action the resource lacks (`testing/FR-1265`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Resource.Invariants.{Check, Invariant, Law}
  alias Spark.Dsl.Transformer

  @impl true
  def after?(Ash.Resource.Transformers.SetPrimaryActions), do: true
  def after?(Ash.Resource.Transformers.ResolvePipelines), do: true
  def after?(_), do: false

  @impl true
  def transform(dsl) do
    module = Transformer.get_persisted(dsl, :module)

    invariants =
      for %Invariant{} = invariant <- Transformer.get_entities(dsl, [:invariants]), do: invariant

    checked = invariants |> Enum.flat_map(& &1.after) |> MapSet.new()

    dsl = Enum.reduce(invariants, dsl, &name(&1, &2, module))

    dsl =
      dsl
      |> Transformer.get_entities([:actions])
      |> Enum.filter(&(writes?(&1) and &1.name in checked))
      |> Enum.reduce(dsl, &attach/2)

    case missing_law_action(dsl, module) do
      nil -> {:ok, dsl}
      error -> {:error, error}
    end
  end

  # A law naming an action the resource lacks fails the compile (`testing/FR-1265/S3`).
  defp missing_law_action(dsl, module) do
    names = for action <- Transformer.get_entities(dsl, [:actions]), do: action.name

    Enum.find_value(Transformer.get_entities(dsl, [:invariants]), fn
      %Law{} = law ->
        case Enum.find([law.action, law.of], &(&1 != nil and &1 not in names)) do
          nil ->
            nil

          name ->
            Spark.Error.DslError.exception(
              module: module,
              path: [:invariants, law.kind, law.action],
              message:
                "#{law.kind} #{inspect(law.action)} names #{inspect(name)}, which is not an action of this resource"
            )
        end

      _invariant ->
        nil
    end)
  end

  defp name(invariant, dsl, module) do
    Transformer.replace_entity(
      dsl,
      [:invariants],
      %{invariant | resource: module, on: invariant.on || module},
      &match?(%Invariant{name: name} when name == invariant.name, &1)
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
