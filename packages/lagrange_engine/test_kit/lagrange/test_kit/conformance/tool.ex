if Mix.env() == :test do
  defmodule Lagrange.Engine.Tool.Conformance do
    @moduledoc "Conformance assertions for an `Lagrange.Engine.Tool` (`engine/FR-414/S5`)."
    @moduledoc tier: :internal

    import ExUnit.Assertions

    alias Lagrange.Engine.Tool.Context

    @doc "Runs `tool` twice on `consumed` and asserts both calls answer the same products."
    @spec assert_deterministic(module(), map(), Context.t()) :: term()
    def assert_deterministic(tool, consumed, %Context{} = context) do
      first = tool.run(consumed, context)
      second = tool.run(consumed, context)

      assert first == second,
             "#{inspect(tool)} answered different products for the same consumed artifacts"

      first
    end
  end
end
