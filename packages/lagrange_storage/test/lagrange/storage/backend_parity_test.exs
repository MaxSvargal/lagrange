defmodule Lagrange.Storage.BackendParityTest do
  @moduledoc "A workspace behind its gateway's service answers as a local one (`sandbox/FR-1558`, `sandbox/FR-1559`)."
  # Sync: node_global -- the fixture homes resolve through node-wide persistent terms
  use ExUnit.Case, async: false
  use ExUnitProperties
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Storage.Backend
  alias Lagrange.Storage.Backend.Gateway
  alias Lagrange.Storage.Backend.Service
  alias Lagrange.Storage.Filesystem

  defmodule Transport do
    @moduledoc false
    def socket({path, observer}) do
      send(observer, {:connected, path})
      {:ok, path}
    end
  end

  defmodule Homes do
    @moduledoc false
    def home(key) do
      case :persistent_term.get({__MODULE__, key}, nil) do
        nil -> nil
        ref -> {:gateway, Lagrange.Storage.BackendParityTest.Transport, ref}
      end
    end
  end

  @git_env [
    {"GIT_AUTHOR_NAME", "t"},
    {"GIT_AUTHOR_EMAIL", "t@example.com"},
    {"GIT_COMMITTER_NAME", "t"},
    {"GIT_COMMITTER_EMAIL", "t@example.com"},
    {"GIT_AUTHOR_DATE", "2026-01-01T00:00:00Z"},
    {"GIT_COMMITTER_DATE", "2026-01-01T00:00:00Z"}
  ]

  setup %{tmp_dir: tmp_dir} do
    root = Path.join(tmp_dir, "tenants")

    LagrangeTestKit.Config.with_config(:lagrange_storage, %{
      Filesystem => [root: root],
      Backend => [homes: Homes]
    })

    local = Path.join([root, "tenant-local", "workspaces", "env"])
    remote = Path.join([root, "tenant-remote", "workspaces", "env"])
    File.mkdir_p!(local)
    File.mkdir_p!(remote)

    socket = Path.join(System.tmp_dir!(), "lgp-#{System.unique_integer([:positive])}.sock")
    start_supervised!({Service, socket: socket, tenants_root: root})
    on_exit(fn -> File.rm(socket) end)
    key = Backend.workspace_key(remote)
    :persistent_term.put({Homes, key}, {socket, self()})
    on_exit(fn -> :persistent_term.erase({Homes, key}) end)

    {:ok, root: root, local: local, remote: remote, socket: socket}
  end

  defp file, do: member_of(["a.txt", "lib/b.ex", "lib/c/d.md", "priv/.hidden"])

  defp operation do
    one_of([
      tuple(
        {constant(:write), file(), binary(max_length: 64), member_of([nil, 0o600, 0o644, 0o755])}
      ),
      tuple({constant(:read), file()}),
      tuple({constant(:rm), file()}),
      tuple({constant(:ls), member_of(["", "lib", "priv"])}),
      constant(:tree),
      tuple({constant(:commit), string(:alphanumeric, min_length: 1, max_length: 12)})
    ])
  end

  defp apply_op(workspace, {:write, rel, bytes, mode}) do
    path = Path.join(workspace, rel)
    Backend.mkdir_p(Path.dirname(path))
    {:write, Backend.write(path, bytes, mode: mode)}
  end

  defp apply_op(workspace, {:read, rel}), do: {:read, Backend.read(Path.join(workspace, rel))}
  defp apply_op(workspace, {:rm, rel}), do: {:rm, Backend.rm(Path.join(workspace, rel))}

  defp apply_op(workspace, {:ls, rel}) do
    {:ls,
     case Backend.ls(Path.join(workspace, rel)) do
       {:ok, names} -> {:ok, Enum.sort(names)}
       other -> other
     end}
  end

  defp apply_op(workspace, :tree) do
    {:tree,
     case Backend.tree(workspace, skip: [".git"]) do
       {:ok, entries} -> {:ok, Enum.map(entries, &Map.take(&1, [:path, :type, :size, :mode]))}
       other -> other
     end}
  end

  defp apply_op(workspace, {:commit, message}) do
    Backend.git(workspace, ["add", "-A"], @git_env)
    Backend.git(workspace, ["commit", "-q", "--allow-empty", "-m", message], @git_env)
    {log, status} = Backend.git(workspace, ["log", "--format=%s %T"], @git_env)
    {:log, status, log}
  end

  defp files({:ok, lines}), do: Enum.reject(lines, &String.starts_with?(&1, ".git/"))

  defp reset(workspace) do
    File.rm_rf!(workspace)
    File.mkdir_p!(workspace)
    {_, 0} = Backend.git(workspace, ["init", "-q"], @git_env)
  end

  @tag scenario: "sandbox/FR-1559/S1"
  property "every sequence answers the same locally and behind the gateway service", ctx do
    assert {Gateway, _, _, _} = Backend.resolve(ctx.remote)

    check all(operations <- list_of(operation(), max_length: 12), max_runs: 40) do
      reset(ctx.local)
      reset(ctx.remote)

      for op <- operations do
        assert apply_op(ctx.local, op) == apply_op(ctx.remote, op)
      end

      assert files(Backend.manifest(ctx.local)) == files(Backend.manifest(ctx.remote))
    end
  end

  @tag scenario: "sandbox/FR-1559/S2"
  test "a tree of 12,000 files is one request to the gateway", ctx do
    for dir <- 1..120 do
      parent = Path.join([ctx.remote, "lib", "d#{dir}"])
      File.mkdir_p!(parent)
      for n <- 1..100, do: File.write!(Path.join(parent, "f#{n}.ex"), "x")
    end

    assert {:ok, entries} = Backend.tree(ctx.remote)
    assert Enum.count(entries, &(&1.type == :regular)) == 12_000

    socket = ctx.socket
    assert_received {:connected, ^socket}
    refute_received {:connected, _}
  end

  @tag scenario: "sandbox/FR-1558/S1"
  test "a workspace homed on a remote gateway resolves there and its local path is never opened",
       ctx do
    platform_path = Path.join([ctx.root, "tenant-acme", "workspaces", "env"])

    gateway_socket =
      Path.join(System.tmp_dir!(), "acme-gw2-#{System.unique_integer([:positive])}.sock")

    on_exit(fn -> File.rm(gateway_socket) end)

    {:ok, listen} =
      :gen_tcp.listen(0, [:binary, packet: 4, ifaddr: {:local, gateway_socket}, active: false])

    test = self()

    spawn_link(fn ->
      {:ok, conn} = :gen_tcp.accept(listen)
      {:ok, frame} = :gen_tcp.recv(conn, 0)
      {tag, request} = :erlang.binary_to_term(frame)
      send(test, {:request, request})
      :gen_tcp.send(conn, :erlang.term_to_binary({tag, {:ok, "from acme-gw2"}}))
    end)

    key = Backend.workspace_key(platform_path)
    :persistent_term.put({Homes, key}, {gateway_socket, self()})
    on_exit(fn -> :persistent_term.erase({Homes, key}) end)

    assert {Gateway, {Transport, {^gateway_socket, _}}, ^platform_path, "lib/app.ex"} =
             Backend.resolve(Path.join(platform_path, "lib/app.ex"))

    assert Backend.read(Path.join(platform_path, "lib/app.ex")) == {:ok, "from acme-gw2"}
    assert_received {:request, {:read, ^platform_path, "lib/app.ex"}}
    refute File.exists?(platform_path)
  end
end
