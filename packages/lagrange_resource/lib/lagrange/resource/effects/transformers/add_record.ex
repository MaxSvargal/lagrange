defmodule Lagrange.Resource.Effects.Transformers.AddRecord do
  @moduledoc """
  Adds `Lagrange.Resource.Effects.Changes.Record` to each action an effect's
  `on:` names (`platform/FR-021`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Resource.Effects.Changes.Record
  alias Lagrange.Resource.Effects.Declared
  alias Spark.Dsl.Transformer

  @impl true
  def after?(Ash.Resource.Transformers.SetPrimaryActions), do: true
  def after?(_), do: false

  @impl true
  def transform(dsl) do
    effects =
      dsl
      |> Transformer.get_entities([:effects])
      |> Enum.filter(&is_struct(&1, Declared))

    dsl =
      dsl
      |> Transformer.get_entities([:actions])
      |> Enum.filter(&(Map.get(&1, :type) in [:create, :update, :destroy]))
      |> Enum.reduce(dsl, fn action, dsl ->
        case Enum.filter(effects, &applies_to?(&1, action)) do
          [] ->
            dsl

          named ->
            changes = Enum.map(named, &change/1)

            Transformer.replace_entity(
              dsl,
              [:actions],
              %{action | changes: action.changes ++ changes},
              &(Map.get(&1, :type) == action.type and &1.name == action.name)
            )
        end
      end)

    {:ok, dsl}
  end

  @doc false
  def applies_to?(%Declared{on: on}, action), do: action.name in on or action.type in on

  defp change(effect) do
    %Ash.Resource.Change{
      change: {Record, effect: effect.name},
      only_when_valid?: true,
      always_atomic?: false,
      where: []
    }
  end
end
