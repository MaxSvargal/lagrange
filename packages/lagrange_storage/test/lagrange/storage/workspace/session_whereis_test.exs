defmodule Lagrange.Storage.Workspace.SessionWhereisTest do
  @moduledoc "A stopped session is gone from `Session.whereis/1` before its registry entry is."
  # Sync: named_process -- suspends the session registry's partition, which every session shares
  use ExUnit.Case, async: false

  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Workspace.Session

  setup do
    root = Path.join(Filesystem.root(), "whereis-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root}
  end

  @tag subject: "Lagrange.Storage.Workspace.Session/stopped-session-is-nil"
  test "a stopped session is not returned while the registry still holds it", %{root: root} do
    assert {:ok, _} = Session.ensure(root)
    pid = Session.whereis(root)
    assert is_pid(pid)

    [partition] = for {_, p, _, _} <- Supervisor.which_children(Session.Registry), do: p
    :ok = :sys.suspend(partition)

    try do
      :ok = GenServer.stop(pid, :normal)
      assert Registry.lookup(Session.Registry, Path.expand(root)) == [{pid, nil}]
      assert Session.whereis(root) == nil
    after
      :sys.resume(partition)
    end
  end
end
