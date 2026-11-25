defmodule Lagrange.Resource.Verification.Transformers.AddEnsures do
  @moduledoc """
  Attaches each `requires` and `ensures` to its action through Ash's own
  hooks: a change on create, update and destroy, a preparation on read and
  generic actions; a `requires` goes first, before the action's own changes
  (`verification/FR-004`, `verification/FR-1247`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Resource.Verification.{Ensure, Ensures, Require, Requires}
  alias Spark.Dsl.Transformer

  @impl true
  def after?(Ash.Resource.Transformers.SetPrimaryActions), do: true
  def after?(Ash.Resource.Transformers.ResolvePipelines), do: true
  def after?(_), do: false

  @impl true
  def transform(dsl) do
    checks =
      dsl
      |> Transformer.get_entities([:verification])
      |> Enum.filter(&(is_struct(&1, Ensures) or is_struct(&1, Requires)))
      |> Enum.group_by(& &1.action)

    dsl =
      dsl
      |> Transformer.get_entities([:actions])
      |> Enum.filter(&(is_map_key(&1, :type) and Map.has_key?(checks, &1.name)))
      |> Enum.reduce(dsl, fn action, dsl ->
        attached = Enum.reduce(checks[action.name], action, &attach/2)

        Transformer.replace_entity(
          dsl,
          [:actions],
          attached,
          &(is_map_key(&1, :type) and &1.name == action.name)
        )
      end)

    {:ok, dsl}
  end

  defp attach(%Requires{check: check}, %{type: type} = action)
       when type in [:create, :update, :destroy] do
    change = %Ash.Resource.Change{
      change: {Require.Change, check: check},
      only_when_valid?: false,
      always_atomic?: false,
      where: []
    }

    %{action | changes: [change | action.changes]}
  end

  defp attach(%Requires{check: check}, %{type: type} = action) when type in [:read, :action] do
    preparation = %Ash.Resource.Preparation{
      preparation: {Require.Preparation, check: check},
      on: [type],
      where: []
    }

    %{action | preparations: [preparation | action.preparations]}
  end

  defp attach(%Ensures{check: check}, %{type: type} = action)
       when type in [:create, :update, :destroy] do
    change = %Ash.Resource.Change{
      change: {Ensure.Change, check: check},
      only_when_valid?: false,
      always_atomic?: false,
      where: []
    }

    %{action | changes: action.changes ++ [change]}
  end

  defp attach(%Ensures{check: check}, %{type: type} = action) when type in [:read, :action] do
    preparation = %Ash.Resource.Preparation{
      preparation: {Ensure.Preparation, check: check},
      on: [type],
      where: []
    }

    %{action | preparations: action.preparations ++ [preparation]}
  end
end
