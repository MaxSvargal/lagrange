defmodule Lagrange.Contract.DeclareAnExternalMcpServerOnAStage.DeclaredServerConfigTest do
  @moduledoc """
  `model-access/FR-073` -- a stage declares its own MCP servers beside the
  grant; `model-access/FR-027/S3` -- a caller's own config never reaches the
  child.

  The launch is real up to the driver: a stub driver records the options it
  is handed, the servers run as `LagrangeTestKit.FakeMcpServer` under a fake
  confinement mechanism, and a stand-in listener holds the egress proxy's
  name so the launch reads a port.
  """
  use Lagrange.Platform.DataCase, async: false
  use Lagrange.ModelAccess.TestSupport.DelegatedCliCase

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.ModelAccess.Api
  alias Lagrange.ModelAccess.Cli.Egress
  alias Lagrange.ModelAccess.Cli.Grants
  alias Lagrange.ModelAccess.Cli.Invoke
  alias LagrangeTestKit.FakeMcpServer

  defmodule Confinement do
    @moduledoc false
    def confine({cmd, args}, opts) do
      send(self(), {:confined, opts})
      {:ok, %{cmd: cmd, args: args, env: opts[:env] || [], cd: opts[:permit_path]}}
    end
  end

  defmodule Scene do
    @moduledoc false
    @behaviour Lagrange.Engine.McpServer
    @impl true
    def name, do: "scene"
    @impl true
    def spec(context), do: FakeMcpServer.spec(:persistent_term.get({__MODULE__, context.run_id}))
  end

  defmodule NotAServer do
    @moduledoc false
    def name, do: "lonely"
  end

  defmodule SceneTwin do
    @moduledoc false
    @behaviour Lagrange.Engine.McpServer
    @impl true
    def name, do: "scene"
    @impl true
    def spec(_context), do: %{command: "/bin/true"}
  end

  defmodule Driver do
    @moduledoc false
    def invoke(_prompt, paths, opts) do
      send(paths.test, {:launched, opts})
      if during = paths[:during], do: send(paths.test, {:during, during.(opts)})
      {:error, :stubbed}
    end

    def pre_launch_refusal?(:stubbed), do: true
    def pre_launch_refusal?(_other), do: false
  end

  defmodule Listener do
    @moduledoc false
    use ThousandIsland.Handler
  end

  setup %{storage_path: root} do
    start_supervised!(Grants)

    start_supervised!(
      {ThousandIsland,
       port: 0, handler_module: Listener, supervisor_options: [name: Egress.server()]}
    )

    with_config(:lagrange_engine, [{Lagrange.Engine.Roles.Model, server_confinement: Confinement}])

    run_id = Ash.UUID.generate()
    script = FakeMcpServer.script!(Path.join(root, "fake"), %{"tools" => [%{"name" => "render"}]})
    :persistent_term.put({Scene, run_id}, script)
    on_exit(fn -> :persistent_term.erase({Scene, run_id}) end)

    workspace = Path.join(root, "workspace")
    File.mkdir_p!(workspace)

    {:ok,
     run_id: run_id,
     script: script,
     paths: %{storage_path: root, cwd: workspace, test: self()},
     attribution: %{tenant_ref: Ash.UUID.generate(), stage_ref: "stage-1"}}
  end

  defp launch(ctx, opts, during \\ nil) do
    ctx = if during, do: put_in(ctx.paths[:during], during), else: ctx
    opts = Keyword.merge([mcp_context: %{run_id: ctx.run_id, stage_id: "stage-1"}], opts)
    answer = Invoke.invoke_metered(Driver, "go", ctx.paths, opts, ctx.attribution)
    assert_received {:launched, launched}
    {answer, launched}
  end

  defp servers(launched), do: get_in(launched, [:mcp_config, "mcpServers"]) || %{}

  defp route(launched, name),
    do: servers(launched)[name]["url"] |> String.split("/mcp/") |> List.last()

  defp proxy_url(port), do: "http://127.0.0.1:#{port}"

  describe "a grant and a server together" do
    @describetag scenario: "model-access/FR-073/S1"

    test "the config holds the platform's server and the declared one, each on its own URL",
         ctx do
      grant = Grants.grant(Ash.UUID.generate(), ctx.paths.cwd)
      on_exit(fn -> Grants.revoke(grant) end)

      {_answer, launched} = launch(ctx, tool_grant: grant, mcp_servers: [Scene])
      servers = servers(launched)
      platform = Lagrange.Config.product_slug()
      port = Egress.port()

      assert Enum.sort(Map.keys(servers)) == Enum.sort([platform, "scene"])
      assert servers[platform]["url"] == "#{proxy_url(port)}/mcp/#{grant}"
      assert servers["scene"]["url"] == "#{proxy_url(port)}/mcp/#{grant}/scene"
      assert servers[platform]["url"] != servers["scene"]["url"]
    end
  end

  describe "a server with no grant" do
    @describetag scenario: "model-access/FR-073/S2"

    test "the config holds only the declared server, and the child reaches only the proxy",
         ctx do
      {_answer, launched} = launch(ctx, mcp_servers: [Scene])

      assert Map.keys(servers(launched)) == ["scene"]
      assert servers(launched)["scene"]["url"] =~ ~r"/mcp/[^/]+/scene$"

      env = Map.new(Keyword.get(launched, :env, []), fn {k, v} -> {to_string(k), v} end)
      assert env["HTTPS_PROXY"] == proxy_url(Egress.port())
      assert env["HTTP_PROXY"] == proxy_url(Egress.port())
    end
  end

  describe "either kind offers the same tools" do
    @describetag scenario: "model-access/FR-073/S3"

    test "the CLI's server and the api loop both offer render as mcp__scene__render", ctx do
      {_answer, _launched} = launch(ctx, [mcp_servers: [Scene]], &listed(route(&1, "scene")))
      assert_received {:during, tools}
      cli = for tool <- tools, do: "mcp__scene__" <> tool["name"]

      with_config(:lagrange_model_access, [
        {Api, api_key: nil, req_options: [plug: {Req.Test, Api}, retry: false]}
      ])

      seen = self()

      Req.Test.stub(Api, fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(seen, {:offered, Enum.map(JSON.decode!(body)["tools"] || [], & &1["name"])})

        conn
        |> Plug.Conn.put_resp_content_type("text/event-stream")
        |> Plug.Conn.send_resp(200, done())
      end)

      _answer =
        Invoke.invoke_metered(
          Driver,
          "go",
          ctx.paths,
          [
            backend: :api,
            api_key: "test",
            mcp_servers: [Scene],
            mcp_context: %{run_id: ctx.run_id, stage_id: "stage-1"}
          ],
          ctx.attribution
        )

      assert_received {:offered, api}
      assert cli == ["mcp__scene__render"]
      assert "mcp__scene__render" in api
    end
  end

  describe "a bad declaration refuses the build" do
    @describetag scenario: "model-access/FR-073/S4"

    test "a module that does not implement the behaviour is named" do
      assert {:error, message} = Lagrange.Engine.McpServer.validate([NotAServer])
      assert message =~ inspect(NotAServer)
    end

    test "two servers answering one name are both named" do
      assert {:error, message} = Lagrange.Engine.McpServer.validate([Scene, SceneTwin])
      assert message =~ inspect(Scene)
      assert message =~ inspect(SceneTwin)
    end

    test "compiling a flow that names a non-server fails, naming the module" do
      error = catch_error(compile_flow("tools: [servers: [#{inspect(NotAServer)}]]"))
      assert Exception.message(error) =~ inspect(NotAServer)
    end

    test "compiling a flow that names two servers of one name fails, naming both" do
      error = catch_error(compile_flow("tools: [servers: [#{inspect(Scene)}, #{inspect(SceneTwin)}]]"))
      assert Exception.message(error) =~ inspect(Scene)
      assert Exception.message(error) =~ inspect(SceneTwin)
    end

    test "a flow that names one server compiles and reads it back" do
      [{flow, _}] = compile_flow("tools: [servers: [#{inspect(Scene)}]]")
      assert Lagrange.Engine.Pipelines.capability(flow, :worker, :mcp_servers) == [Scene]
    end
  end

  defp compile_flow(options) do
    name = "Lagrange.Contract.DeclaredServerProbe#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{name} do
      use Lagrange.Engine.Flow

      roles do
        role :worker, label: "Work", not_implemented: "a probe"
      end

      model do
        role_options :worker, #{options}
      end

      pipeline do
        stage :worker, next: :complete
      end
    end
    """)
  end

  describe "an undeclared server never reaches the child" do
    @describetag scenario: "model-access/FR-027/S3"

    test "a caller's own mcp_config is dropped; the config holds only the stage's grant", ctx do
      grant = Grants.grant(Ash.UUID.generate(), ctx.paths.cwd)
      on_exit(fn -> Grants.revoke(grant) end)

      caller = %{"mcpServers" => %{"stray" => %{"type" => "http", "url" => "http://evil/"}}}
      {_answer, launched} = launch(ctx, tool_grant: grant, mcp_config: caller)

      assert Map.keys(servers(launched)) == [Lagrange.Config.product_slug()]
    end
  end

  defp listed(route) do
    post = fn body -> Lagrange.Engine.Mcp.handle("POST", route, JSON.encode!(body)) end

    {200, _} =
      post.(%{
        "jsonrpc" => "2.0",
        "id" => 1,
        "method" => "initialize",
        "params" => %{"protocolVersion" => "2025-06-18", "capabilities" => %{}}
      })

    {202, nil} = post.(%{"jsonrpc" => "2.0", "method" => "notifications/initialized"})
    {200, body} = post.(%{"jsonrpc" => "2.0", "id" => 2, "method" => "tools/list"})
    JSON.decode!(body)["result"]["tools"]
  end

  defp done do
    [
      {"message_start",
       %{
         type: "message_start",
         message: %{id: "msg_1", model: "claude-sonnet-5-5", usage: %{input_tokens: 1, output_tokens: 1}}
       }},
      {"content_block_start",
       %{type: "content_block_start", index: 0, content_block: %{type: "text", text: ""}}},
      {"content_block_delta",
       %{type: "content_block_delta", index: 0, delta: %{type: "text_delta", text: "done"}}},
      {"content_block_stop", %{type: "content_block_stop", index: 0}},
      {"message_delta",
       %{type: "message_delta", delta: %{stop_reason: "end_turn"}, usage: %{output_tokens: 1}}},
      {"message_stop", %{type: "message_stop"}}
    ]
    |> Enum.map_join(fn {event, data} -> "event: #{event}\ndata: #{JSON.encode!(data)}\n\n" end)
  end
end
