defmodule Lagrange.Resource.Transformers.ReadOnlyScope do
  @moduledoc """
  Adds `Lagrange.Resource.Validations.ReadOnlyScope` on create, update and
  destroy to every resource of the extension, so no write runs under a
  read-only scope whatever the product's policies say (`platform/FR-246`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl true
  def transform(dsl) do
    {:ok, validation} =
      Transformer.build_entity(Ash.Resource.Dsl, [:validations], :validate,
        validation: {Lagrange.Resource.Validations.ReadOnlyScope, []},
        on: [:create, :update, :destroy]
      )

    {:ok, Transformer.add_entity(dsl, [:validations], validation)}
  end
end
