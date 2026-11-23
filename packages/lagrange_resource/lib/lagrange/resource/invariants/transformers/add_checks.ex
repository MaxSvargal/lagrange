defmodule Lagrange.Resource.Invariants.Transformers.AddChecks do
  @moduledoc "Names each invariant's resource and rows (`platform/FR-127`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl true
  def transform(dsl) do
    module = Transformer.get_persisted(dsl, :module)

    dsl =
      dsl
      |> Transformer.get_entities([:invariants])
      |> Enum.reduce(dsl, fn invariant, dsl ->
        Transformer.replace_entity(
          dsl,
          [:invariants],
          %{invariant | resource: module, on: invariant.on || module},
          &(&1.name == invariant.name)
        )
      end)

    {:ok, dsl}
  end
end
