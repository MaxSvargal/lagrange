defmodule Lagrange.Resource.Transformers.TenantFromParent do
  @moduledoc """
  On every create action of a resource whose `tenant_content` declares
  `from`, puts `Lagrange.Resource.Changes.ReadParent` at the head of the
  action's own changes (`tenancy/FR-017`) and adds
  `Lagrange.Resource.Changes.TenantFromParent` as a global change
  (`tenancy/FR-016`).

  Ash runs an action's own changes and validations, in order, before the
  global ones, and authorizes after both, so the head of the action's list
  is the first thing every check reads after.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl true
  def after?(Ash.Resource.Transformers.ResolvePipelines), do: true
  def after?(Ash.Resource.Transformers.SetPrimaryActions), do: true
  def after?(_transformer), do: false

  @impl true
  def transform(dsl) do
    case Transformer.get_option(dsl, [:tenant_content], :from) do
      nil ->
        {:ok, dsl}

      relationship ->
        key = Transformer.get_option(dsl, [:tenant_content], :key)

        {:ok, fill} =
          Transformer.build_entity(Ash.Resource.Dsl, [:changes], :change,
            change:
              {Lagrange.Resource.Changes.TenantFromParent, relationship: relationship, key: key},
            on: [:create]
          )

        {:ok, read} =
          Transformer.build_entity(Ash.Resource.Dsl, [:changes], :change,
            change: {Lagrange.Resource.Changes.ReadParent, relationship: relationship}
          )

        {:ok, dsl |> Transformer.add_entity([:changes], fill) |> read_first(read)}
    end
  end

  defp read_first(dsl, read) do
    dsl
    |> Transformer.get_entities([:actions])
    |> Enum.filter(&(&1.type == :create))
    |> Enum.reduce(dsl, fn action, dsl ->
      Transformer.replace_entity(
        dsl,
        [:actions],
        %{action | changes: [read | action.changes]},
        &(&1.name == action.name and &1.type == :create)
      )
    end)
  end
end
