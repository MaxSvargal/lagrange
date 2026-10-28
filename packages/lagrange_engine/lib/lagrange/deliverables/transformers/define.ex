defmodule Lagrange.Deliverables.Transformers.Define do
  @moduledoc "Defines `deliverables/0` on a deliverables declaration (`agents/FR-489`)."
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    flows =
      for flow <- Transformer.get_entities(dsl, [:deliverables]),
          into: %{},
          do: {flow.name, Enum.map(flow.delivers, &%{type: &1.type, name: &1.name})}

    {:ok,
     Transformer.eval(
       dsl,
       [],
       quote do
         @doc "`%{flow => [%{type, name}]}`, as declared."
         def deliverables, do: unquote(Macro.escape(flows))
       end
     )}
  end
end
