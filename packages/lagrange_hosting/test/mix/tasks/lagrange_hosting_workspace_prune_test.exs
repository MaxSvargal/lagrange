defmodule Mix.Tasks.Lagrange.Hosting.Workspace.PruneTest do
  @moduledoc "The old copies of moved workspaces are removed only with `--yes` (design D7)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import ExUnit.CaptureIO

  alias Mix.Tasks.Lagrange.Hosting.Workspace.Prune

  setup %{tmp_dir: tmp_dir} do
    workspaces = Path.join([tmp_dir, "tenant-a", "workspaces"])
    old = Path.join(workspaces, "env-a.moved-#{Date.add(Date.utc_today(), -10)}")
    recent = Path.join(workspaces, "env-b.moved-#{Date.add(Date.utc_today(), -2)}")
    live = Path.join(workspaces, "env-c")

    for dir <- [old, recent, live] do
      File.mkdir_p!(dir)
      File.write!(Path.join(dir, "file"), "x")
    end

    {:ok, root: tmp_dir, old: old, recent: recent, live: live}
  end

  test "without --yes it lists the old copies and removes nothing", ctx do
    output = capture_io(fn -> Prune.run(["--older-than", "7d", "--root", ctx.root]) end)

    assert output =~ ctx.old
    refute output =~ ctx.recent
    assert File.dir?(ctx.old)
    assert File.dir?(ctx.recent)
    assert File.dir?(ctx.live)
  end

  test "with --yes it removes only the copies older than the window", ctx do
    capture_io(fn -> Prune.run(["--older-than", "7d", "--root", ctx.root, "--yes"]) end)

    refute File.exists?(ctx.old)
    assert File.dir?(ctx.recent)
    assert File.dir?(ctx.live)
  end
end
