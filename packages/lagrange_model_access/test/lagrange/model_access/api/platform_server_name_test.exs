defmodule Lagrange.ModelAccess.Api.PlatformServerNameTest do
  # Sync: named_process -- the grant registry is one named table another test may own.
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.ModelAccess.Api.Tools
  alias Lagrange.ModelAccess.Cli.Args
  alias Lagrange.ModelAccess.Cli.Grants

  defmodule InspectTool do
    @moduledoc false
    def definition,
      do: %{"name" => "inspect_app", "description" => "", "inputSchema" => %{"type" => "object"}}
  end

  defmodule VariantTools do
    @moduledoc false
    @behaviour Lagrange.Engine.Mcp.Scope
    @impl true
    def tools(_grant), do: [InspectTool]
  end

  setup %{tmp_dir: tmp_dir} do
    start_supervised!(Grants)

    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named("Acme")
    })

    LagrangeTestKit.Config.with_config(:lagrange_engine, [
      {Lagrange.Engine.Mcp, scopes: [variant: VariantTools]}
    ])

    token = Grants.grant(Ash.UUID.generate(), tmp_dir)
    on_exit(fn -> Grants.revoke(token) end)
    {:ok, token: token}
  end

  @tag scenario: "model-access/FR-059/S1"
  test "a product's model calls the platform's tools under the product's name", %{token: token} do
    names = [tools: []] |> Tools.definitions(token) |> Tools.names()

    assert names != []
    assert Enum.all?(names, &String.starts_with?(&1, "mcp__acme__"))
  end

  @tag scenario: "model-access/FR-059/S2"
  test "a call under the old server reaches the same platform tool", %{token: token} do
    current = Tools.call("mcp__acme__no_such_tool", %{}, nil, token)

    assert Tools.call("mcp__axonn__no_such_tool", %{}, nil, token) == current
    assert {text, true} = current
    assert text =~ "no tool named no_such_tool"
  end

  @tag subject: "model-access/FR-059/a-refusal-under-the-old-server-narrows"
  test "a refusal under the old server narrows a delegated launch too" do
    args =
      Args.pinned_config_args(
        disallowed_tools: ["mcp__axonn__inspect_app", "mcp__acme__inspect_app", "WebFetch"]
      )

    refused = args |> Enum.drop_while(&(&1 != "--disallowedTools")) |> Enum.at(1)

    assert refused == "mcp__acme__inspect_app,WebFetch"
  end
end
