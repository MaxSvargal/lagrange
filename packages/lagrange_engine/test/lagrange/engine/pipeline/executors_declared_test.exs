defmodule Lagrange.Engine.Pipeline.ExecutorsDeclaredTest.Probes do
  @moduledoc false

  defmodule RunsWithoutBehaviour do
    @moduledoc false
    def executor_id, do: :pretender
    def version, do: "1"
    def timeout, do: 1_000
    def run(_consumed, _context), do: {:ok, %{}}
  end

  defmodule NoMcpHalf do
    @moduledoc false
    @behaviour Lagrange.Engine.Tool
    @impl true
    def executor_id, do: :no_mcp_half
    @impl true
    def version, do: "1"
    @impl true
    def timeout, do: 1_000
    @impl true
    def run(_consumed, _context), do: {:ok, %{}}
  end
end

defmodule Lagrange.Engine.Pipeline.ExecutorsDeclaredTest do
  @moduledoc "`engine/FR-414`: the refusals of `Verifiers.ExecutorsDeclared`."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Pipeline.ExecutorsDeclaredTest.Probes

  defp compile(tool, mcp) do
    name =
      "Lagrange.Engine.Pipeline.ExecutorsDeclaredTest.Pipeline#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{name} do
      use Lagrange.Engine.Pipeline.Dsl

      roles do
        role :solo, label: "Solo", not_implemented: "a probe: its stage runs a tool"
      end

      tools do
        tool :probe do
          implementation #{inspect(tool)}
          mcp #{mcp}
        end
      end

      pipeline do
        stage :solo, next: :complete, executor: {:tool, :probe}
      end
    end
    """)
  end

  @tag subject: "Lagrange.Engine.Pipeline.Dsl#tool_behaviour"
  test "a module exporting run/2 without the tool behaviour refuses the build" do
    assert_raise Spark.Error.DslError, ~r/does not implement Lagrange.Engine.Tool/, fn ->
      compile(Probes.RunsWithoutBehaviour, false)
    end
  end

  @tag subject: "Lagrange.Engine.Pipeline.Dsl#mcp_definition"
  test "an mcp tool without definition/1 refuses the build" do
    assert_raise Spark.Error.DslError, ~r/needs definition\/1 and call\/3/, fn ->
      compile(Probes.NoMcpHalf, true)
    end
  end

  @tag subject: "Lagrange.Engine.Pipeline.Dsl#tool_without_mcp"
  test "a tool with the behaviour and no mcp half builds when it is not mcp" do
    assert [{_module, _binary}] = compile(Probes.NoMcpHalf, false)
  end
end
