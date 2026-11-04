defmodule Lagrange.Engine.McpTest do
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Mcp

  defmodule Harness do
    def lookup("spent"), do: {:ok, %{scope: :capture}}
    def allows?(_grant, _tool), do: true
    def spend("spent", "check"), do: {:over, 6, %{"test" => 3, "compile" => 12}}
  end

  for name <- ~w(check test compile render) do
    defmodule Module.concat(__MODULE__, Macro.camelize(name)) do
      @name name
      def definition, do: %{"name" => @name}
      def call(_arguments, _grant, _opts), do: Mcp.text("ran")
    end
  end

  defmodule Scope do
    def tools(_grant),
      do: Enum.map(~w(Check Test Compile Render), &Module.concat(Lagrange.Engine.McpTest, &1))
  end

  setup do
    Lagrange.Engine.Binding.bind(:harness, Harness)
    LagrangeTestKit.Config.with_config(:lagrange_engine, [{Mcp, scopes: %{capture: Scope}}])
    :ok
  end

  @tag subject: "Lagrange.Engine.Mcp/spent-call-names-tools-still-open"
  test "a call past its ceiling says the tool is spent and names the tools still open" do
    body = Jason.encode!(%{"id" => 1, "method" => "tools/call", "params" => %{"name" => "check"}})

    assert {200, answer} = Mcp.handle("POST", "spent", body)

    assert %{"result" => %{"isError" => true, "content" => [%{"text" => text}]}} =
             Jason.decode!(answer)

    assert text ==
             "check has been used 6 times in this pass, which is its ceiling. " <>
               "Still open: test (3 left), compile (12 left)."
  end
end
