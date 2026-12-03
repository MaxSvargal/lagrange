defmodule Lagrange.ModelAccess.Cli.ServersHostTest do
  @moduledoc """
  A declared server under the host's real confinement (`model-access/FR-074`):
  no network and no platform credential. Needs Linux with `bwrap`; skipped
  elsewhere.
  """
  # Sync: node_global -- it sets CLAUDE_CODE_OAUTH_TOKEN in the OS env of the node
  use ExUnit.Case, async: false

  @moduletag :capture_log
  @moduletag :requires_bwrap

  unless match?({:unix, :linux}, :os.type()) and System.find_executable("bwrap") do
    @moduletag skip: "needs Linux and bwrap"
  end

  alias Lagrange.ModelAccess.Cli.Grants
  alias Lagrange.ModelAccess.Cli.Servers

  defmodule Probe do
    @moduledoc false
    @behaviour Lagrange.Engine.McpServer
    @impl true
    def name, do: "probe"

    @impl true
    def spec(%{work: work}) do
      %{
        command: System.find_executable("bash"),
        args: [
          "-c",
          ~S"""
          read -r _line
          if (exec 3<>/dev/tcp/1.1.1.1/53) 2>/dev/null; then net=open; else net=refused; fi
          env > "$WORK/env.txt"
          printf '{"jsonrpc":"2.0","id":1,"result":{"net":"%s"}}\n' "$net"
          read -r _rest
          """
        ],
        env: [{"WORK", work}, {"PATH", "/usr/bin:/bin"}],
        write: [work],
        network: :none,
        timeout: 10_000
      }
    end
  end

  setup do
    start_supervised!(Grants)
    work = Path.join(System.tmp_dir!(), "servers-host-#{System.unique_integer([:positive])}")
    File.mkdir_p!(work)
    on_exit(fn -> File.rm_rf(work) end)
    {:ok, work: work}
  end

  @tag subject: "model-access/FR-074/a-confined-server-has-no-network-and-no-credential"
  test "a server under bwrap reaches no network and holds no platform credential", %{work: work} do
    previous = System.get_env("CLAUDE_CODE_OAUTH_TOKEN")
    System.put_env("CLAUDE_CODE_OAUTH_TOKEN", "platform-credential")

    on_exit(fn ->
      if previous,
        do: System.put_env("CLAUDE_CODE_OAUTH_TOKEN", previous),
        else: System.delete_env("CLAUDE_CODE_OAUTH_TOKEN")
    end)

    {:ok, opened} =
      Servers.open([Probe], Grants.token(), %{work: work}, ExSandbox.Hardening.Confinement)

    [{"probe", route}] = Servers.routes(opened)

    {200, reply} =
      Lagrange.Engine.Mcp.handle(
        "POST",
        route,
        JSON.encode!(%{"jsonrpc" => "2.0", "id" => 1, "method" => "tools/list"})
      )

    _records = Servers.close(opened)

    assert JSON.decode!(reply)["result"]["net"] == "refused"
    env = File.read!(Path.join(work, "env.txt"))
    refute env =~ "CLAUDE_CODE_OAUTH_TOKEN"
    refute env =~ "platform-credential"

    held =
      for line <- String.split(env, "\n", trim: true),
          [name, _value] <- [String.split(line, "=", parts: 2)],
          name not in ~w(WORK PATH PWD OLDPWD SHLVL _),
          into: MapSet.new(),
          do: name

    inherited = System.get_env() |> Map.keys() |> MapSet.new()
    assert MapSet.size(inherited) > 0
    assert MapSet.disjoint?(held, inherited), inspect(MapSet.intersection(held, inherited))
  end
end
