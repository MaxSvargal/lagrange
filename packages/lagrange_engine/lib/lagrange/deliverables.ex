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

  `verify!/3` checks each type against what the flow produces and each
  placeholder against the start form and the map keys.
  """

  use Boundary, check: [in: false, out: false]
  @moduledoc tier: :extension

  alias Lagrange.Deliverables.Naming

  defmacro __using__(_opts) do
    quote do
      import Lagrange.Deliverables, only: [deliverables: 1]
      Module.register_attribute(__MODULE__, :deliverable_flows, accumulate: true)
      @before_compile Lagrange.Deliverables
    end
  end

  defmacro __before_compile__(env) do
    flows =
      env.module |> Module.get_attribute(:deliverable_flows) |> Enum.reverse() |> Map.new()

    quote do
      @doc "`%{flow => [%{type, name}]}`, as declared."
      def deliverables, do: unquote(Macro.escape(flows))
    end
  end

  defmacro deliverables(do: block) do
    quote do
      import Lagrange.Deliverables, only: [flow: 2]
      unquote(block)
    end
  end

  defmacro flow(name, do: block) do
    delivers = block |> block_to_list() |> Enum.map(&deliver_ast/1)

    quote do
      @deliverable_flows {unquote(name), unquote(delivers)}
    end
  end

  defp block_to_list({:__block__, _meta, list}), do: list
  defp block_to_list(single), do: [single]

  defp deliver_ast({:deliver, _meta, [type, opts]}) do
    quote do
      %{type: unquote(type), name: Keyword.fetch!(unquote(opts), :name)}
    end
  end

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
