defmodule Lagrange.ModelAccess.Api.ImageResultTest do
  # Sync: named_process -- the grant registry is one named table another test may own.
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Lagrange.ModelAccess.TestSupport.ApiProviderStub

  alias Lagrange.Engine.Mcp
  alias Lagrange.Engine.Roles.Model.Harness.Wire
  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Cli.Grants

  @png <<0x89, "PNG\r\n", 0x1A, "\n", 1, 2, 3>>

  defmodule PictureTool do
    @moduledoc false
    def definition,
      do: %{"name" => "render", "description" => "", "inputSchema" => %{"type" => "object"}}

    def call(_arguments, _grant, _opts) do
      %{
        "content" => [
          Mcp.text("the chart as drawn"),
          Mcp.image(<<0x89, "PNG\r\n", 0x1A, "\n", 1, 2, 3>>, "image/png")
        ]
      }
    end
  end

  defmodule NoteTool do
    @moduledoc false
    def definition,
      do: %{"name" => "find_images", "description" => "", "inputSchema" => %{"type" => "object"}}

    def call(_arguments, _grant, _opts), do: %{"content" => [Mcp.text("noted")]}
  end

  defmodule PictureTools do
    @moduledoc false
    @behaviour Lagrange.Engine.Mcp.Scope
    @impl true
    def tools(_grant), do: [PictureTool, NoteTool]
  end

  setup %{tmp_dir: dir} do
    start_supervised!(Grants)

    with_config(:lagrange_kernel, %{:product => Lagrange.Platform.Test.NamedProduct.named("Acme")})

    with_config(:lagrange_engine, [{Mcp, scopes: [variant: PictureTools]}])

    with_config(:lagrange_model_access, [
      {Api, api_key: nil, req_options: [plug: {Req.Test, Api}]}
    ])

    token = Grants.grant(Ash.UUID.generate(), dir)
    on_exit(fn -> Grants.revoke(token) end)

    {:ok, token: token, paths: %{storage_path: dir, cwd: dir}}
  end

  defp tool_result(request) do
    [%{"type" => "tool_result", "content" => content} | _] =
      request["messages"] |> List.last() |> Map.fetch!("content")

    content
  end

  @tag scenario: "model-access/FR-062/S1"
  test "text and an image from a platform tool both reach the next request", ctx do
    agent = script([{:tool, "mcp__acme__render", %{}}, {:text, "seen"}])

    assert {:ok, %{events: events}} =
             Api.invoke("draw", ctx.paths, api_key: "test", tool_grant: ctx.token)

    [_first, second] = requests(agent)

    assert [
             %{"type" => "text", "text" => "the chart as drawn"},
             %{
               "type" => "image",
               "source" => %{"type" => "base64", "media_type" => "image/png", "data" => data}
             }
           ] = tool_result(second)

    assert Base.decode64!(data) == @png

    assert [line] = for(%{"type" => "user"} = raw <- Enum.map(events, &Wire.raw/1), do: raw)
    assert [%{"content" => "the chart as drawn"}] = line["message"]["content"]
  end

  @tag subject: "model-access/FR-062/a-text-only-result-stays-one-string"
  test "a text-only result stays one string", ctx do
    agent = script([{:tool, "mcp__acme__find_images", %{}}, {:text, "seen"}])

    assert {:ok, _} = Api.invoke("note", ctx.paths, api_key: "test", tool_grant: ctx.token)

    assert [_first, second] = requests(agent)
    assert tool_result(second) == "noted"
  end
end
