defmodule Lagrange.Resource.Secrets.Transformers.Seal do
  @moduledoc """
  Makes each declared secret an `Encrypted` attribute bound to its column,
  `sensitive?`, not public, not selected by default, not filterable or
  sortable (`platform/FR-283`). A secret that names no attribute, or an
  attribute that is not a `:string` or a `:map`, fails the compile naming the
  resource and the attribute.

  It runs before Ash's own transformers, which cache the attributes.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Resource.Secrets.{Declared, Encrypted}
  alias Spark.Dsl.Transformer
  alias Spark.Error.DslError

  @value_types %{
    :string => :string,
    Ash.Type.String => :string,
    :map => :map,
    Ash.Type.Map => :map
  }

  @impl true
  def before?(module), do: ash_transformer?(module)

  @impl true
  def transform(dsl) do
    resource = Transformer.get_persisted(dsl, :module)

    dsl
    |> Transformer.get_entities([:secrets])
    |> Enum.filter(&is_struct(&1, Declared))
    |> Enum.reduce_while({:ok, dsl}, fn %Declared{name: name}, {:ok, dsl} ->
      case seal(dsl, resource, name) do
        {:ok, dsl} -> {:cont, {:ok, dsl}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp seal(dsl, resource, name) do
    attribute =
      dsl
      |> Transformer.get_entities([:attributes])
      |> Enum.find(&(is_struct(&1, Ash.Resource.Attribute) and &1.name == name))

    case attribute && Map.get(@value_types, attribute.type) do
      nil when is_nil(attribute) ->
        error(resource, name, "declares secret #{inspect(name)}, but has no attribute #{name}")

      nil ->
        error(
          resource,
          name,
          "declares secret #{inspect(name)}, whose type #{inspect(attribute.type)} " <>
            "cannot be encrypted: a secret holds a :string or a :map"
        )

      value ->
        sealed = %{
          attribute
          | type: Encrypted,
            constraints: [value: value, aad: "#{inspect(resource)}.#{name}"],
            sensitive?: true,
            public?: false,
            select_by_default?: false,
            filterable?: false,
            sortable?: false
        }

        {:ok,
         Transformer.replace_entity(
           dsl,
           [:attributes],
           sealed,
           &(is_struct(&1, Ash.Resource.Attribute) and &1.name == name)
         )}
    end
  end

  defp error(resource, name, message) do
    {:error,
     DslError.exception(
       module: resource,
       path: [:secrets, :secret, name],
       message: "#{inspect(resource)} #{message}"
     )}
  end

  defp ash_transformer?(module),
    do: String.starts_with?(Atom.to_string(module), "Elixir.Ash.Resource.Transformers.")
end
