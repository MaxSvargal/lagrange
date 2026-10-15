defmodule Axonn.Resource.Transformers.TenantFromParent do
  @moduledoc """
  Adds `Axonn.Resource.Changes.TenantFromParent` as a global change on every
  create action of a resource whose `tenant_content` declares `from`
  (`tenancy/FR-016`).
  """
  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl true
  def transform(dsl) do
    case Transformer.get_option(dsl, [:tenant_content], :from) do
      nil ->
        {:ok, dsl}

      relationship ->
        key = Transformer.get_option(dsl, [:tenant_content], :key)

        {:ok, change} =
          Transformer.build_entity(Ash.Resource.Dsl, [:changes], :change,
            change:
              {Axonn.Resource.Changes.TenantFromParent, relationship: relationship, key: key},
            on: [:create]
          )

        {:ok, Transformer.add_entity(dsl, [:changes], change)}
    end
  end
end
