defmodule Lagrange.Contract.DeclareAnExternalMcpServerOnAStage.DeclaredServerProcessTest do
  @moduledoc """
  `model-access/FR-074` -- a declared server runs as a confined process for
  one invocation, reached over stdio through the proxy route.

  The server is `LagrangeTestKit.FakeMcpServer`, a real process; the
  confinement mechanism is a fake that records what it is handed and runs
  the command as it is.
  """
  use Lagrange.Platform.DataCase, async: false

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.ModelAccess.Cli.Grants
  alias Lagrange.ModelAccess.Cli.Invoke
  alias Lagrange.ModelAccess.Cli.Servers
  alias Lagrange.ModelAccess.Cli.Servers.Owner
  alias LagrangeTestKit.FakeMcpServer

  defmodule Confinement do
    @moduledoc false
    def confine({cmd, args}, opts) do
      send(self(), {:confined, opts})
      {:ok, %{cmd: cmd, args: args, env: opts[:env] || [], cd: opts[:permit_path]}}
    end
  end

  defmodule Unconfinable do
    @moduledoc false
    def confine(_command, _opts),
      do: {:error, {:cannot_enforce, :network_isolation, "no network namespace on this host"}}
  end

  defmodule Scene do
    @moduledoc false
    @behaviour Lagrange.Engine.McpServer
    @impl true
    def name, do: "scene"

    @impl true
    def spec(context) do
      {script, extra} = :persistent_term.get({__MODULE__, context.run_id})
      FakeMcpServer.spec(script, extra)
    end
  end

  defmodule Driver do
    @moduledoc false
    def invoke(_prompt, paths, opts) do
      send(paths.test, {:launched, opts})
      {:error, :stubbed}
    end

    def pre_launch_refusal?(:stubbed), do: true
    def pre_launch_refusal?(_other), do: false
  end

  @render %{
    "jsonrpc" => "2.0",
    "id" => 7,
    "method" => "tools/call",
    "params" => %{"name" => "render", "arguments" => %{"scene" => 1}}
  }

  setup do
    start_supervised!(Grants)
    dir = Path.join(System.tmp_dir!(), "declared-server-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf(dir) end)
    {:ok, dir: dir, run_id: Ash.UUID.generate()}
  end

  defp declare(ctx, script, extra \\ %{}) do
    path = FakeMcpServer.script!(ctx.dir, script)
    :persistent_term.put({Scene, ctx.run_id}, {path, extra})
    on_exit(fn -> :persistent_term.erase({Scene, ctx.run_id}) end)
    path
  end

  defp context(ctx), do: %{run_id: ctx.run_id, stage_id: "stage-1"}

  defp post(route, body) do
    case Lagrange.Engine.Mcp.handle("POST", route, JSON.encode!(body)) do
      {200, reply} -> JSON.decode!(reply)
      other -> other
    end
  end

  defp os_pid(owner), do: :sys.get_state(owner).os_pid

  defp gone?(os_pid, tries \\ 50) do
    case System.cmd("kill", ["-0", to_string(os_pid)], stderr_to_stdout: true) do
      {_, 0} when tries > 0 ->
        receive after: (100 -> gone?(os_pid, tries - 1))

      {_, 0} ->
        false

      _gone ->
        true
    end
  end

  describe "a tool call reaches the server over stdio" do
    @describetag scenario: "model-access/FR-074/S1"

    test "the fake reads the tools/call with its arguments, and the caller gets its answer",
         ctx do
      script =
        declare(ctx, %{
          "tools" => [%{"name" => "render"}],
          "calls" => %{"render" => %{"text" => "rendered scene 1"}}
        })

      {:ok, opened} = Servers.open([Scene], Grants.token(), context(ctx), Confinement)
      [{"scene", route}] = Servers.routes(opened)

      assert %{"result" => %{"content" => [%{"text" => "rendered scene 1"}]}} =
               post(route, @render)

      _records = Servers.close(opened)

      assert [%{"method" => "tools/call", "params" => params}] =
               Enum.filter(FakeMcpServer.stdin(script), &(&1["method"] == "tools/call"))

      assert params == %{"name" => "render", "arguments" => %{"scene" => 1}}
    end
  end

  describe "the server holds only what its module declares" do
    @describetag scenario: "model-access/FR-074/S2"

    test "the mechanism receives exactly the declared path and network; the env only SCENE_MODE",
         ctx do
      previous = System.get_env("CLAUDE_CODE_OAUTH_TOKEN")
      System.put_env("CLAUDE_CODE_OAUTH_TOKEN", "platform-credential")

      on_exit(fn ->
        if previous,
          do: System.put_env("CLAUDE_CODE_OAUTH_TOKEN", previous),
          else: System.delete_env("CLAUDE_CODE_OAUTH_TOKEN")
      end)

      path = System.get_env("PATH")
      script = declare(ctx, %{"tools" => []}, %{env: [{"SCENE_MODE", "draft"}, {"PATH", path}]})

      {:ok, opened} = Servers.open([Scene], Grants.token(), context(ctx), Confinement)
      [{"scene", route}] = Servers.routes(opened)
      assert %{"result" => %{"tools" => []}} = post(route, %{"jsonrpc" => "2.0", "id" => 1, "method" => "tools/list"})
      _records = Servers.close(opened)

      assert_received {:confined, opts}
      assert opts[:permit_path] == ctx.dir
      assert opts[:permit_read_subpaths] == []
      assert opts[:egress] == :none
      assert opts[:env] == [{"SCENE_MODE", "draft"}, {"PATH", path}]
      assert Enum.all?(opts[:permit_extra_subpaths], &String.contains?(&1, "mcp-scene-"))

      env = FakeMcpServer.env(script)
      assert env["SCENE_MODE"] == "draft"
      refute Map.has_key?(env, "CLAUDE_CODE_OAUTH_TOKEN")
      refute Enum.any?(Map.values(env), &(&1 == "platform-credential"))
    end
  end

  describe "the server ends with its invocation" do
    @describetag scenario: "model-access/FR-074/S3"

    test "an open call returns a tool error, and no server process is left", ctx do
      declare(ctx, %{
        "tools" => [%{"name" => "render"}],
        "calls" => %{"render" => %{"sleep_ms" => 60_000, "text" => "late"}}
      })

      test = self()

      invocation =
        spawn(fn ->
          {:ok, opened} = Servers.open([Scene], Grants.token(), context(ctx), Confinement)
          send(test, {:opened, opened})
          receive do: (:never -> :ok)
        end)

      assert_receive {:opened, %{servers: [%{owner: owner, route: route}]}}, 10_000
      os_pid = os_pid(owner)
      call = Task.async(fn -> post(route, @render) end)
      owner_ref = Process.monitor(owner)

      wait_until(fn -> map_size(:sys.get_state(owner).pending) == 1 end)
      Process.exit(invocation, :kill)

      assert %{"result" => %{"isError" => true}} = Task.await(call, 10_000)
      assert_receive {:DOWN, ^owner_ref, :process, ^owner, _}, 5_000
      assert gone?(os_pid)
    end
  end

  describe "a crashed server is a tool error" do
    @describetag scenario: "model-access/FR-074/S4"

    test "the call answers isError, and the record keeps stderr cut at the bound", ctx do
      declare(
        ctx,
        %{
          "tools" => [%{"name" => "render"}],
          "calls" => %{"render" => %{"stderr" => String.duplicate("e", 500), "exit" => 3}}
        },
        %{limits: %{stderr_bytes: 100}}
      )

      {:ok, opened} = Servers.open([Scene], Grants.token(), context(ctx), Confinement)
      [{"scene", route}] = Servers.routes(opened)

      assert %{"result" => %{"isError" => true, "content" => [%{"text" => why}]}} =
               post(route, @render)

      assert why =~ "scene"

      assert %{"result" => %{"isError" => true}} =
               post(route, Map.put(@render, "id", 8))

      assert [%{name: "scene", stderr: stderr, exit: 3}] = Servers.close(opened)
      assert stderr == String.duplicate("e", 100)
    end
  end

  describe "a host that cannot confine starts nothing" do
    @describetag scenario: "model-access/FR-074/S5"

    test "no server starts, no model call is made, and the launch is refused with its sentence",
         ctx do
      with_config(:lagrange_engine, [{Lagrange.Engine.Roles.Model, server_confinement: Unconfinable}])
      declare(ctx, %{"tools" => []})

      assert {:refused, {:mcp_server_unavailable, "scene", sentence}} =
               Invoke.invoke_metered(
                 Driver,
                 "go",
                 %{cwd: ctx.dir, storage_path: ctx.dir, test: self()},
                 [mcp_servers: [Scene], mcp_context: context(ctx)],
                 %{tenant_ref: Ash.UUID.generate(), stage_ref: "stage-1"}
               )

      assert sentence =~ "scene"
      assert sentence =~ "cannot confine"
      refute_received {:launched, _opts}
      assert FakeMcpServer.stdin(Path.join(ctx.dir, "fake-mcp-script.json")) == []
      refute File.exists?(Path.join(ctx.dir, "fake-mcp-env.json"))
    end

    test "the boot check warns, naming the server, and does not stop the release" do
      assert {:warn, message} = Servers.check([Scene], Unconfinable)
      assert message =~ "scene"
      assert Servers.check([Scene], Confinement) == :ok
      assert Servers.check([], Unconfinable) == :ok
    end
  end

  defp wait_until(fun, tries \\ 100) do
    cond do
      fun.() -> :ok
      tries == 0 -> flunk("condition never held")
      true -> receive after: (50 -> wait_until(fun, tries - 1))
    end
  end
end
