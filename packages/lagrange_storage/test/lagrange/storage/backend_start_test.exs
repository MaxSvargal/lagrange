defmodule Lagrange.Storage.BackendStartTest do
  @moduledoc "A program started with a live input behaves the same where the workspace lives (`sandbox/FR-1560`)."
  # Sync: node_global -- the fixture homes resolve through node-wide persistent terms
  use ExUnit.Case, async: false
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Storage.Backend
  alias Lagrange.Storage.Backend.Service
  alias Lagrange.Storage.Filesystem

  defmodule Transport do
    @moduledoc false
    def socket(path), do: {:ok, path}
  end

  defmodule Homes do
    @moduledoc false
    def home(key) do
      case :persistent_term.get({__MODULE__, key}, nil) do
        nil -> nil
        ref -> {:gateway, Lagrange.Storage.BackendStartTest.Transport, ref}
      end
    end
  end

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

    socket = Path.join(System.tmp_dir!(), "lgs-#{System.unique_integer([:positive])}.sock")
    start_supervised!({Service, socket: socket, tenants_root: root})
    on_exit(fn -> File.rm(socket) end)
    key = Backend.workspace_key(remote)
    :persistent_term.put({Homes, key}, socket)
    on_exit(fn -> :persistent_term.erase({Homes, key}) end)

    {:ok, local: local, remote: remote}
  end

  defp collect(handle, acc \\ "") do
    receive do
      {^handle, {:data, chunk}} -> collect(handle, acc <> chunk)
      {^handle, {:exit_status, status}} -> {status, acc}
    after
      10_000 -> flunk("no exit status; got #{inspect(acc)}")
    end
  end

  @script ~S(pwd; echo "token=$LG_SECRET"; while read -r line; do echo "got:$line"; done; echo eof)

  for home <- [:local, :remote] do
    @tag scenario: "sandbox/FR-1560/S1"
    test "input lines, EOF, cwd and environment reach the child at the #{home} home", ctx do
      workspace = Map.fetch!(ctx, unquote(home))
      Backend.mkdir_p(Path.join(workspace, "app"))

      {:ok, handle} =
        Backend.start(Path.join(workspace, "app"), ["/bin/sh", "-c", @script],
          env: [{"LG_SECRET", "s3"}],
          clean_env: true
        )

      send(handle, {:write, ["one\n"]})
      send(handle, {:write, "two\n"})
      send(handle, :close)

      assert {0, output} = collect(handle)
      assert output =~ Path.join(workspace, "app")
      assert output =~ "token=s3"
      assert output =~ "got:one\ngot:two\neof"
    end
  end

  @tag scenario: "sandbox/FR-1560/S1"
  test "terminate ends a child that reads input forever", %{remote: remote} do
    {:ok, handle} = Backend.start(remote, ["/bin/sh", "-c", "while :; do sleep 1; done"])
    send(handle, :terminate)
    assert {status, _output} = collect(handle)
    assert status != 0
  end

  @tag scenario: "sandbox/FR-1560/S2"
  test "the environment a run carries is written to no file", %{remote: remote, tmp_dir: tmp_dir} do
    {:ok, handle} =
      Backend.start(remote, ["/bin/sh", "-c", "cat >/dev/null"],
        env: [{"LG_SECRET", "hunter2-xyz"}]
      )

    send(handle, :close)
    assert {0, _output} = collect(handle)

    files = Path.wildcard(Path.join(tmp_dir, "**/*"), match_dot: true)

    assert for(f <- files, File.regular?(f), File.read!(f) =~ "hunter2-xyz", do: f) == []
  end
end
