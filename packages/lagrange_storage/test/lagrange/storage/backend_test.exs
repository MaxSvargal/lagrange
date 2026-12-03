defmodule Lagrange.Storage.BackendTest do
  @moduledoc "A workspace without a home lives on this host and is read where it always was (`sandbox/FR-1558`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Storage.Backend
  alias Lagrange.Storage.Backend.Local
  alias Lagrange.Storage.Filesystem

  defmodule NoRows do
    @moduledoc false
    def home(_workspace_key), do: nil
  end

  defmodule OneRemote do
    @moduledoc false
    def home("tenant-remote/workspaces/env"), do: {:gateway, __MODULE__, "gw2"}
    def home(_workspace_key), do: nil
  end

  setup %{tmp_dir: tmp_dir} do
    root = Path.join(tmp_dir, "tenants")
    LagrangeTestKit.Config.with_config(:lagrange_storage, %{Filesystem => [root: root]})
    workspace = Path.join([root, "tenant-a", "workspaces", "env-a"])
    File.mkdir_p!(Path.join(workspace, "lib"))
    File.write!(Path.join(workspace, "lib/app.ex"), "defmodule App do end\n")
    {:ok, root: root, workspace: workspace}
  end

  @tag scenario: "sandbox/FR-1558/S2"
  test "a workspace with no home row resolves to this host and reads its local path", ctx do
    LagrangeTestKit.Config.with_config(:lagrange_storage, %{Backend => [homes: NoRows]})
    path = Path.join(ctx.workspace, "lib/app.ex")

    assert {Local, nil, root, "lib/app.ex"} = Backend.resolve(path)
    assert root == ctx.workspace
    refute Backend.remote?(path)
    assert Backend.read(path) == File.read(path)
  end

  @tag scenario: "sandbox/FR-1558/S2"
  @tag subject: "sandbox/FR-1558/S2/no-home-lookup-means-every-workspace-local"
  test "with no home lookup configured every workspace is local", ctx do
    path = Path.join(ctx.workspace, "lib/app.ex")

    assert {Local, nil, _root, "lib/app.ex"} = Backend.resolve(path)
    assert {:ok, "defmodule App do end\n"} = Backend.read(path)
  end

  @tag subject: "sandbox/FR-1558/path-outside-every-workspace-is-local"
  test "a path outside every workspace is local and names itself", ctx do
    planning = Path.join([ctx.root, "tenant-a", "planning", "run-1"])
    assert {Local, nil, ^planning, ""} = Backend.resolve(planning)
    assert Backend.workspace_key(planning) == nil
  end

  @tag subject: "sandbox/FR-1558/homed-workspace-resolves-to-its-gateway"
  test "a homed workspace resolves to its gateway, and only that one", ctx do
    LagrangeTestKit.Config.with_config(:lagrange_storage, %{Backend => [homes: OneRemote]})
    remote = Path.join([ctx.root, "tenant-remote", "workspaces", "env", "mix.exs"])

    assert {Lagrange.Storage.Backend.Gateway, {OneRemote, "gw2"}, _root, "mix.exs"} =
             Backend.resolve(remote)

    assert {Local, nil, _root, _rel} = Backend.resolve(Path.join(ctx.workspace, "mix.exs"))
  end

  @tag subject: "sandbox/FR-1558/git-call-through-the-seam-answers-as-git"
  test "a git call through the seam answers as git does", ctx do
    assert {:ok, _} = Lagrange.Storage.Repository.git(ctx.workspace, ["init", "-q"])

    assert {:ok, ".git\n"} =
             Lagrange.Storage.Repository.git(ctx.workspace, ["rev-parse", "--git-dir"])
  end

  @tag subject: "sandbox/FR-1558/manifest-names-an-unreadable-file"
  test "a manifest names a file it cannot read instead of raising", ctx do
    File.write!(Path.join(ctx.workspace, "lib/held.ex"), "held")
    File.chmod!(Path.join(ctx.workspace, "lib/held.ex"), 0o000)

    assert Local.call(nil, {:manifest, ctx.workspace}) ==
             {:error, {:unreadable, "lib/held.ex", :eacces}}
  end
end
