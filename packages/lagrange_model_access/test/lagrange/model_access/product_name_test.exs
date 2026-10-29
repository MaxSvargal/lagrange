defmodule Lagrange.ModelAccess.ProductNameTest do
  # Sync: named_process -- the grant registry is one named table another test may own.
  use ExUnit.Case, async: false

  alias Lagrange.Engine.Grants

  setup do
    start_supervised!(Lagrange.ModelAccess.Cli.Grants)
    :ok
  end

  @moduletag :tmp_dir

  @tag scenario: "platform/FR-069/S1"
  test "the declared identity name shows on the passkey prompt, the TOTP issuer and the MCP server",
       %{tmp_dir: tmp_dir} do
    assert surfaces(tmp_dir) == List.duplicate("Fixture", 4)
  end

  @tag scenario: "platform/FR-069/S2"
  test "a configured product name wins on every surface", %{tmp_dir: tmp_dir} do
    platform = Lagrange.Config.get_env(:lagrange_platform, Lagrange.Platform, [])

    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      Lagrange.Platform => Keyword.put(platform, :product_name, "Axonn")
    })

    assert surfaces(tmp_dir) == List.duplicate("Axonn", 4)
  end

  defp surfaces(workspace) do
    {:ok, %{name: studio}} = Lagrange.Passkeys.relying_party(:studio)
    {:ok, %{name: admin}} = Lagrange.Passkeys.relying_party(:admin)

    %URI{query: query} =
      URI.parse(Lagrange.Operators.Totp.otpauth_uri("op@example.com", "secret"))

    [
      studio,
      String.trim_trailing(admin, " admin"),
      URI.decode_query(query)["issuer"],
      mcp_server_name(workspace)
    ]
  end

  defp mcp_server_name(workspace) do
    token = Grants.grant({:variant, Ash.UUID.generate(), workspace})

    body =
      JSON.encode!(%{"jsonrpc" => "2.0", "id" => 1, "method" => "initialize", "params" => %{}})

    {200, reply} = Lagrange.Engine.Mcp.handle("POST", token, body)
    JSON.decode!(reply)["result"]["serverInfo"]["name"]
  end
end
