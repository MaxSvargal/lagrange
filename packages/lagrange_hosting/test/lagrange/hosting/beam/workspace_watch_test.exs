defmodule Lagrange.Hosting.Beam.WorkspaceWatchTest do
  @moduledoc "File changes on a remote home reach the platform over the link (`sandbox/FR-1563`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Storage.Backend.Gateway
  alias Lagrange.Storage.Backend.Service, as: WorkspaceService

  def socket(path), do: {:ok, path}

  setup %{tmp_dir: tmp_dir} do
    tenants = Path.join(tmp_dir, "tenants")
    workspace = Path.join([tenants, "tenant-a", "workspaces", "env-a"])
    File.mkdir_p!(Path.join(workspace, "lib"))
    File.write!(Path.join(workspace, "lib/app.ex"), "app")

    socket = Path.join(System.tmp_dir!(), "lgw-#{System.unique_integer([:positive])}.sock")
    start_supervised!({WorkspaceService, socket: socket, tenants_root: tenants})
    on_exit(fn -> File.rm(socket) end)

    {:ok, workspace: workspace, home: {__MODULE__, socket}}
  end

  @tag scenario: "sandbox/FR-1563/S1"
  test "an edit on the gateway reaches the subscriber within one second", ctx do
    assert {:ok, watcher} = Gateway.watch(ctx.home, ctx.workspace, self())
    edited = Path.join(ctx.workspace, "lib/app.ex")

    File.write!(edited, "defmodule App do\nend\n")

    assert_receive {:file_event, ^watcher, {^edited, _events}}, 1_000
  end

  @tag scenario: "sandbox/FR-1563/S1"
  test "nothing arrives after the watch ends", ctx do
    assert {:ok, watcher} = Gateway.watch(ctx.home, ctx.workspace, self())
    edited = Path.join(ctx.workspace, "lib/app.ex")

    for n <- 1..20, do: File.write!(edited, String.duplicate("x", n))

    assert_receive {:file_event, ^watcher, {^edited, _events}}, 1_000
    Lagrange.Storage.Backend.unwatch(watcher)
    flush(watcher)

    File.write!(Path.join(ctx.workspace, "lib/later.ex"), "later")
    refute_receive {:file_event, ^watcher, _event}, 600
  end

  test "a workspace outside the tenants root is refused", ctx do
    assert {:error, {:path_escapes_workspace, _}} =
             Gateway.watch(ctx.home, Path.dirname(ctx.workspace), self())
  end

  defp flush(watcher) do
    receive do
      {:file_event, ^watcher, _event} -> flush(watcher)
    after
      300 -> :ok
    end
  end
end
