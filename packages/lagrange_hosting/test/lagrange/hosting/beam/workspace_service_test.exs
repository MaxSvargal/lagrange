defmodule Lagrange.Hosting.Beam.WorkspaceServiceTest do
  @moduledoc "The gateway's workspace service refuses a path outside the workspace (`sandbox/FR-1559`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Storage.Backend.Service, as: WorkspaceService

  setup %{tmp_dir: tmp_dir} do
    tenants = Path.join(tmp_dir, "tenants")
    workspace = Path.join([tenants, "tenant-a", "workspaces", "env-a"])
    other = Path.join([tenants, "tenant-a", "workspaces", "other"])
    File.mkdir_p!(Path.join(workspace, "lib"))
    File.mkdir_p!(other)
    File.write!(Path.join(workspace, "lib/app.ex"), "app")
    File.write!(Path.join(other, "secret"), "secret")
    File.ln_s!(other, Path.join(workspace, "outside"))
    File.ln_s!(Path.join(other, "secret"), Path.join(workspace, "lib/leak"))
    {:ok, tenants: tenants, workspace: workspace, other: other}
  end

  defp entries(dir), do: dir |> Path.join("**") |> Path.wildcard(match_dot: true) |> Enum.sort()

  @tag scenario: "sandbox/FR-1559/S3"
  test "a parent path, an absolute path and an escaping symlink are refused, naming the path",
       ctx do
    before = {entries(ctx.workspace), entries(ctx.other)}

    for rel <- ["../other/secret", Path.join(ctx.other, "secret"), "outside/secret", "lib/leak"] do
      assert {:error, {:path_escapes_workspace, [^rel]}} =
               WorkspaceService.handle(ctx.tenants, {:read, ctx.workspace, rel})

      assert {:error, {:path_escapes_workspace, [^rel]}} =
               WorkspaceService.handle(ctx.tenants, {:write, ctx.workspace, rel, "x", nil})

      assert {:error, {:path_escapes_workspace, [^rel]}} =
               WorkspaceService.handle(ctx.tenants, {:rm_rf, ctx.workspace, rel})
    end

    assert {:error, {:path_escapes_workspace, ["outside/new"]}} =
             WorkspaceService.handle(
               ctx.tenants,
               {:write_many, ctx.workspace, [{"lib/ok.ex", "ok", nil}, {"outside/new", "x", nil}]}
             )

    assert {:error, {:path_escapes_workspace, ["../other"]}} =
             WorkspaceService.handle(ctx.tenants, {:run, ctx.workspace, ["ls"], cd: "../other"})

    assert before == {entries(ctx.workspace), entries(ctx.other)}
    assert File.read!(Path.join(ctx.other, "secret")) == "secret"
  end

  test "a root outside the tenants root or not a workspace is refused", ctx do
    assert {:error, {:path_escapes_workspace, _}} =
             WorkspaceService.handle(ctx.tenants, {:read, Path.dirname(ctx.tenants), "x"})

    assert {:error, {:path_escapes_workspace, _}} =
             WorkspaceService.handle(
               ctx.tenants,
               {:read, Path.join(ctx.workspace, "lib"), "app.ex"}
             )
  end

  test "a path inside the workspace, through a symlink that stays inside, is answered", ctx do
    File.ln_s!(Path.join(ctx.workspace, "lib"), Path.join(ctx.workspace, "src"))

    assert {:ok, "app"} =
             WorkspaceService.handle(ctx.tenants, {:read, ctx.workspace, "lib/app.ex"})

    assert {:ok, "app"} =
             WorkspaceService.handle(ctx.tenants, {:read, ctx.workspace, "src/app.ex"})

    assert :ok =
             WorkspaceService.handle(ctx.tenants, {:write, ctx.workspace, "lib/new.ex", "n", nil})

    assert File.read!(Path.join(ctx.workspace, "lib/new.ex")) == "n"
  end

  test "the socket answers framed requests", ctx do
    socket = Path.join(System.tmp_dir!(), "lgs-#{System.unique_integer([:positive])}.sock")
    start_supervised!({WorkspaceService, socket: socket, tenants_root: ctx.tenants})
    on_exit(fn -> File.rm(socket) end)

    {:ok, conn} = :gen_tcp.connect({:local, socket}, 0, [:binary, packet: 4, active: false])
    ref = make_ref()
    :ok = :gen_tcp.send(conn, :erlang.term_to_binary({ref, {:read, ctx.workspace, "lib/app.ex"}}))
    {:ok, frame} = :gen_tcp.recv(conn, 0, 5_000)

    assert {^ref, {:ok, "app"}} = :erlang.binary_to_term(frame)
  end
end
