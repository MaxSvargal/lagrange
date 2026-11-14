defmodule Lagrange.Resource.Transformers.RowLevelSecurity do
  @moduledoc """
  Derives a tenant table's row-level security from its attribute
  multitenancy, unless the resource declares `isolated?(false)` or the
  product sets `config :lagrange_resource, tenant_policy_from_multitenancy: false`,
  or else from its `tenant_content` key (`platform/FR-078`, `platform/FR-248`):
  `custom_statements` entries creating the policy, which `mix ash.codegen`
  writes into a migration, and the change and preparation that set the
  action's tenant for its transaction. A resource that declares
  `row_level_security derive?(false)` gets none of them.

  The opt-out key is read at compile time: a product that changes it
  recompiles.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Resource.RowLevelSecurity
  alias Spark.Dsl.Transformer

  @impl true
  def after?(Lagrange.Resource.TenantOwned.Transformers.AddTenancy), do: true
  def after?(_transformer), do: false

  @impl true
  def transform(dsl) do
    with AshPostgres.DataLayer <- Transformer.get_persisted(dsl, :data_layer),
         true <- Transformer.get_option(dsl, [:row_level_security], :derive?, true) != false,
         key when not is_nil(key) <- key(dsl),
         table when is_binary(table) <- Transformer.get_option(dsl, [:postgres], :table) do
      {:ok, dsl |> add_policy(table, key) |> add_setting()}
    else
      _not_a_tenant_table -> {:ok, dsl}
    end
  end

  defp key(dsl) do
    attribute = Transformer.get_option(dsl, [:multitenancy], :attribute)

    if Transformer.get_option(dsl, [:multitenancy], :strategy) == :attribute and
         not is_nil(attribute) and
         Transformer.get_option(dsl, [:tenant_isolation], :isolated?) != false and
         Lagrange.Config.get_env(:lagrange_resource, :tenant_policy_from_multitenancy, true) !=
           false,
       do: attribute,
       else: Transformer.get_option(dsl, [:tenant_content], :key)
  end

  defp add_policy(dsl, table, key) do
    dsl
    |> add_statement(RowLevelSecurity.statement(), fn ->
      RowLevelSecurity.statements(table, key, key_type(dsl, key))
    end)
    |> add_statement(RowLevelSecurity.base_statement(), fn ->
      RowLevelSecurity.base_statements(table)
    end)
  end

  defp add_statement(dsl, name, sql) do
    if Enum.any?(
         Transformer.get_entities(dsl, [:postgres, :custom_statements]),
         &(&1.name == name)
       ) do
      dsl
    else
      {up, down} = sql.()

      {:ok, statement} =
        Transformer.build_entity(
          AshPostgres.DataLayer,
          [:postgres, :custom_statements],
          :statement,
          name: name,
          up: up,
          down: down
        )

      Transformer.add_entity(dsl, [:postgres, :custom_statements], statement, type: :append)
    end
  end

  defp key_type(dsl, key) do
    attribute = Enum.find(Transformer.get_entities(dsl, [:attributes]), &(&1.name == key))

    if attribute && Ash.Type.get_type(attribute.type) in [Ash.Type.UUID, Ash.Type.UUIDv7],
      do: :uuid,
      else: :text
  end

  defp add_setting(dsl) do
    {:ok, change} =
      Transformer.build_entity(Ash.Resource.Dsl, [:changes], :change,
        change: {Lagrange.Resource.Changes.SetTenantSetting, []},
        on: [:create, :update, :destroy]
      )

    {:ok, preparation} =
      Transformer.build_entity(Ash.Resource.Dsl, [:preparations], :prepare,
        preparation: {Lagrange.Resource.Preparations.SetTenantSetting, []}
      )

    dsl
    |> Transformer.add_entity([:changes], change)
    |> Transformer.add_entity([:preparations], preparation)
  end
end
