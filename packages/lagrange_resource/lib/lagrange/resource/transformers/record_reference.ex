defmodule Lagrange.Resource.Transformers.RecordReference do
  @moduledoc """
  Adds the attributes, index and kind check of each `record_reference`
  entity (`tenancy/FR-037`, `tenancy/FR-038`). An attribute the resource
  wrote itself is kept. A resource with no section is unchanged.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Resource.RecordReference
  alias Lagrange.Resource.RecordReference.{KindReference, Reference}
  alias Spark.Dsl.Transformer
  alias Spark.Error.DslError

  @impl true
  def after?(Lagrange.Resource.TenantOwned.Transformers.AddTenancy), do: true
  def after?(_transformer), do: false

  @impl true
  def before?(Lagrange.Resource.TenantOwned.Transformers.AddTenancy), do: false
  def before?(_transformer), do: true

  @impl true
  def transform(dsl) do
    case RecordReference.references(dsl) do
      [] -> {:ok, dsl}
      references -> add(dsl, references, RecordReference.registry(dsl))
    end
  end

  defp add(dsl, _references, nil) do
    {:error,
     DslError.exception(
       module: Transformer.get_persisted(dsl, :module),
       path: [:record_reference, :registry],
       message: "record_reference needs `registry` naming a Lagrange.Resource.Reference.Registry"
     )}
  end

  defp add(dsl, references, registry) do
    {:ok, Enum.reduce(references, dsl, &add_reference(&2, &1, registry))}
  end

  defp add_reference(dsl, %Reference{role: role, id_type: id_type} = reference, registry) do
    kind = RecordReference.kind_attribute(reference)
    id = :"#{role}_id"

    dsl
    |> add_attribute(kind, :string)
    |> add_attribute(id, id_type || :uuid)
    |> add_index(kind, id)
    |> add_check(kind, registry)
  end

  defp add_reference(dsl, %KindReference{} = reference, registry) do
    kind = RecordReference.kind_attribute(reference)

    dsl
    |> add_attribute(kind, :string)
    |> add_check(kind, registry)
  end

  defp add_attribute(dsl, name, type) do
    if Enum.any?(Transformer.get_entities(dsl, [:attributes]), &(&1.name == name)) do
      dsl
    else
      {:ok, attribute} =
        Transformer.build_entity(Ash.Resource.Dsl, [:attributes], :attribute,
          name: name,
          type: type,
          allow_nil?: false,
          public?: true
        )

      Transformer.add_entity(dsl, [:attributes], attribute, type: :append)
    end
  end

  defp add_index(dsl, kind, id) do
    fields = tenant(dsl) ++ [kind, id]

    cond do
      Transformer.get_persisted(dsl, :data_layer) != AshPostgres.DataLayer ->
        dsl

      Enum.any?(
        Transformer.get_entities(dsl, [:postgres, :custom_indexes]),
        &(Enum.map(&1.fields, fn field -> to_string(field) end) == Enum.map(fields, &to_string/1))
      ) ->
        dsl

      true ->
        {:ok, index} =
          Transformer.build_entity(AshPostgres.DataLayer, [:postgres, :custom_indexes], :index,
            fields: fields,
            name: "#{Transformer.get_option(dsl, [:postgres], :table)}_#{kind}_#{id}_index"
          )

        Transformer.add_entity(dsl, [:postgres, :custom_indexes], index, type: :append)
    end
  end

  defp tenant(dsl) do
    case {Transformer.get_option(dsl, [:multitenancy], :strategy),
          Transformer.get_option(dsl, [:multitenancy], :attribute)} do
      {:attribute, attribute} when attribute != nil -> [attribute]
      _other -> []
    end
  end

  defp add_check(dsl, kind, registry) do
    {:ok, validation} =
      Transformer.build_entity(Ash.Resource.Dsl, [:validations], :validate,
        validation:
          {Lagrange.Resource.Validations.KnownKind, [attribute: kind, registry: registry]},
        on: [:create, :update]
      )

    Transformer.add_entity(dsl, [:validations], validation)
  end
end
