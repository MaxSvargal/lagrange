defmodule Lagrange.Resource.TenantOwned.Transformers.AddTenancy do
  @moduledoc """
  Adds to a resource that adopts `Lagrange.Resource.TenantOwned` each element of
  its tenant plumbing the resource did not write itself (`platform/FR-054`).
  Running it twice changes nothing the first run did not.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  require Ash.Expr

  alias Spark.Dsl.Transformer
  alias Spark.Error.DslError

  @key :tenant_id
  @index ["tenant_id", "id"]
  @filtered_types [:read, :update, :destroy]
  @tenant_from_scope {:_context, :tenant_id}

  @impl true
  def before?(Lagrange.Resource.OperatorAccess.Transformers.PrependBypass), do: false
  def before?(_transformer), do: true

  @impl true
  def transform(dsl) do
    with :ok <- requires(dsl, Lagrange.Resource, Transformer.get_persisted(dsl, :extensions, [])),
         :ok <-
           requires(dsl, Ash.Policy.Authorizer, Transformer.get_persisted(dsl, :authorizers, [])) do
      {:ok,
       dsl
       |> add_attribute()
       |> set_unless_set(Ash.Resource.Dsl, :multitenancy, strategy: :attribute, attribute: @key)
       |> add_index()
       |> add_policies()
       |> set_unless_set(Lagrange.Resource, :tenant_isolation, isolated?: true)
       |> set_unless_set(Lagrange.Resource, :tenant_content, key: @key)}
    end
  end

  defp requires(dsl, module, present) do
    if module in present do
      :ok
    else
      {:error,
       DslError.exception(
         module: Transformer.get_persisted(dsl, :module),
         message: "Lagrange.Resource.TenantOwned needs #{inspect(module)} named beside it"
       )}
    end
  end

  defp add_attribute(dsl) do
    if Enum.any?(Transformer.get_entities(dsl, [:attributes]), &(&1.name == @key)) do
      dsl
    else
      {:ok, attribute} =
        Transformer.build_entity(Ash.Resource.Dsl, [:attributes], :attribute,
          name: @key,
          type: :uuid,
          allow_nil?: false,
          public?: true
        )

      Transformer.add_entity(dsl, [:attributes], attribute, type: :append)
    end
  end

  # A section whose first option the resource set is the resource's, and none
  # of its options are added. Spark fills a section's defaults only when it is
  # written, so an added section gets them here.
  defp set_unless_set(dsl, extension, section, [{first, _} | _] = options) do
    if Transformer.get_option(dsl, [section], first) == nil do
      %{schema: schema} = Enum.find(extension.sections(), &(&1.name == section))

      schema
      |> Enum.filter(fn {_name, opts} -> Keyword.has_key?(opts, :default) end)
      |> Enum.map(fn {name, opts} -> {name, opts[:default]} end)
      |> Keyword.merge(options)
      |> Enum.reduce(dsl, fn {name, value}, dsl ->
        Transformer.set_option(dsl, [section], name, value)
      end)
    else
      dsl
    end
  end

  defp add_index(dsl) do
    cond do
      Transformer.get_persisted(dsl, :data_layer) != AshPostgres.DataLayer ->
        dsl

      Enum.any?(
        Transformer.get_entities(dsl, [:postgres, :custom_indexes]),
        &(Enum.map(&1.fields, fn field -> to_string(field) end) == @index)
      ) ->
        dsl

      true ->
        {:ok, index} =
          Transformer.build_entity(AshPostgres.DataLayer, [:postgres, :custom_indexes], :index,
            fields: [@key, :id],
            name: "#{Transformer.get_option(dsl, [:postgres], :table)}_tenant_id_id_index",
            concurrently: true
          )

        Transformer.add_entity(dsl, [:postgres, :custom_indexes], index, type: :append)
    end
  end

  defp add_policies(dsl) do
    written =
      dsl
      |> Transformer.get_entities([:policies])
      |> Enum.flat_map(&action_types/1)

    (@filtered_types -- written)
    |> Enum.reduce(dsl, fn type, dsl ->
      Transformer.add_entity(dsl, [:policies], policy(type), type: :append)
    end)
  end

  defp action_types(%{condition: condition}) do
    condition
    |> List.wrap()
    |> Enum.flat_map(fn
      {Ash.Policy.Check.ActionType, opts} -> List.wrap(opts[:type])
      _other -> []
    end)
  end

  defp action_types(_entity), do: []

  defp policy(type) do
    {:ok, check} =
      Transformer.build_entity(Ash.Policy.Authorizer, [:policies, :policy], :authorize_if,
        check:
          {Ash.Policy.Check.Expression, [expr: Ash.Expr.expr(tenant_id == ^@tenant_from_scope)]}
      )

    {:ok, policy} =
      Transformer.build_entity(Ash.Policy.Authorizer, [:policies], :policy,
        condition: [{Ash.Policy.Check.ActionType, [type: [type]]}],
        policies: [check]
      )

    policy
  end
end
