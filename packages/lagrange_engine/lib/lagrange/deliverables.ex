defmodule Lagrange.Deliverables do
  @moduledoc """
  A product's declaration of which artifacts a flow hands to a person, and
  how each file is named (`agents/FR-489`):

      defmodule MyProduct.Deliverables do
        use Lagrange.Deliverables

        deliverables do
          flow :ad do
            deliver :video, name: "{product}-{format}"
            deliver :cover, name: "{product}-cover"
          end
        end
      end

  The declaration is checked when it compiles: a flow or a type declared
  twice fails, and for a flow named by its `Lagrange.Engine.Flow` module,
  `verify!/3` runs against the artifacts it declares and, when it maps over
  nothing, its start form. `verify!/3` checks each type against what the
  flow produces and each placeholder against the start form and the map keys.
  """

  use Lagrange.Boundary, deps: [Lagrange.Engine]
  @moduledoc tier: :extension
  use Spark.Dsl, default_extensions: [extensions: [Lagrange.Deliverables.Dsl]]

  alias Lagrange.Deliverables.Naming

  @doc """
  Raises `ArgumentError` when a declared type is not among `produced[flow]`
  or a placeholder is not among `placeholders[flow]` plus the built-ins.
  """
  @spec verify!(%{atom() => [map()]}, %{atom() => [atom()]}, %{atom() => [String.t()]}) :: :ok
  def verify!(declared, produced, placeholders) do
    for {flow, delivers} <- declared, %{type: type, name: pattern} <- delivers do
      unless type in Map.get(produced, flow, []) do
        raise ArgumentError,
              "flow #{inspect(flow)} never produces the deliverable #{inspect(type)}"
      end

      allowed = Naming.builtins() ++ Map.get(placeholders, flow, [])

      for name <- Naming.placeholders(pattern), name not in allowed do
        raise ArgumentError,
              "flow #{inspect(flow)} deliverable #{inspect(type)} names {#{name}}, " <>
                "which is neither an input, a map key nor a built-in"
      end
    end

    :ok
  end
end
