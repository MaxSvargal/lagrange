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
    entities: [@secret]
  }

  use Spark.Dsl.Extension,
    sections: [@secrets],
    transformers: [Lagrange.Resource.Secrets.Transformers.Seal]
end
