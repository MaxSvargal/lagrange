defmodule Lagrange.Resource.Secrets do
  @moduledoc """
  The `secrets` section (`platform/FR-283`): attributes kept encrypted at rest.

      attributes do
        attribute :api_key, :string
      end

      secrets do
        secret :api_key
      end

  The declaration is the whole job: the attribute becomes an `Encrypted`
  bound to its column, sensitive, private, not selected by default. No action
  returns the value; platform code reads it with `reveal/2`. A secret naming no
  `:string` or `:map` attribute fails the compile.
  """
  @moduledoc tier: :extension

  alias Lagrange.Resource.Secrets.Declared

  @secret %Spark.Dsl.Entity{
    name: :secret,
    target: Declared,
    args: [:name],
    describe: "An attribute kept encrypted at rest and revealed only by platform code.",
    examples: ["secret :api_key"],
    schema: [
      name: [type: :atom, required: true, doc: "A `:string` or `:map` attribute of the resource."]
    ]
  }

  @secrets %Spark.Dsl.Section{
    name: :secrets,
    describe: "Attributes this resource keeps encrypted at rest.",
    examples: [
      """
      secrets do
        secret :api_key
        secret :settings
      end
      """
    ],
    entities: [@secret]
  }

  use Spark.Dsl.Extension,
    sections: [@secrets],
    transformers: [Lagrange.Resource.Secrets.Transformers.Seal]

  @doc """
  The value of `record`'s declared secret `field`, for platform code
  (`platform/FR-281`). Loads the field without authorization when the record
  was read without it, opens it, and emits `[:lagrange, :secret, :reveal]`
  with the resource, field, record id, caller module and `:ok` or `:error`,
  never the value.

      require Lagrange.Resource.Secrets
      {:ok, api_key} = Lagrange.Resource.Secrets.reveal(connection, :api_key)

  Answers `{:ok, nil}` for an empty secret and
  `{:error, %Lagrange.Resource.Secrets.Error{}}` for one that does not open.
  """
  defmacro reveal(record, field) do
    caller = __CALLER__.module

    quote do
      Lagrange.Resource.Secrets.Reveal.reveal(unquote(record), unquote(field), unquote(caller))
    end
  end

  @doc "`reveal/2`, raising `Lagrange.Resource.Secrets.Error` when the value does not open."
  defmacro reveal!(record, field) do
    caller = __CALLER__.module

    quote do
      Lagrange.Resource.Secrets.Reveal.reveal!(unquote(record), unquote(field), unquote(caller))
    end
  end

  @doc "The attributes `resource` declares secret, in declaration order; `[]` without the extension."
  @spec declared(module()) :: [atom()]
  def declared(resource) do
    if Code.ensure_loaded?(resource) and function_exported?(resource, :spark_dsl_config, 0) and
         __MODULE__ in Spark.extensions(resource) do
      resource
      |> Spark.Dsl.Extension.get_entities([:secrets])
      |> Enum.filter(&is_struct(&1, Declared))
      |> Enum.map(& &1.name)
    else
      []
    end
  end
end
