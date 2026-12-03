defmodule Lagrange.ModelAccess.BridgeDirSweepTest do
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Launch

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag subject: "Lagrange.ModelAccess/stale-empty-bridge-dir-swept"
  test "an empty bridge directory older than a minute is removed", %{tmp_dir: tmp} do
    now = System.os_time(:second)
    stale = bridge_dir(tmp, "stale", now - 3600)

    assert :ok = Launch.sweep_bridge_dirs(tmp, now)

    refute File.exists?(stale)
  end

  @tag subject: "Lagrange.ModelAccess/live-bridge-dir-kept"
  test "a recent, a non-empty and an unrelated directory are kept", %{tmp_dir: tmp} do
    now = System.os_time(:second)
    recent = bridge_dir(tmp, "recent", now - 5)
    live = bridge_dir(tmp, "live", now - 3600)
    File.write!(Path.join(live, "egress.sock"), "")
    File.touch!(live, now - 3600)
    unrelated = Path.join(tmp, "other-dir")
    File.mkdir_p!(unrelated)
    File.touch!(unrelated, now - 3600)

    assert :ok = Launch.sweep_bridge_dirs(tmp, now)

    assert File.dir?(recent)
    assert File.dir?(live)
    assert File.dir?(unrelated)
  end

  @tag subject: "Lagrange.ModelAccess/bridge-dir-sweep-without-tmp-dir"
  test "no temp dir is a no-op" do
    assert :ok = Launch.sweep_bridge_dirs(nil)
  end

  defp bridge_dir(tmp, suffix, mtime) do
    dir = Path.join(tmp, "ex_sandbox-#{suffix}")
    File.mkdir_p!(dir)
    File.touch!(dir, mtime)
    dir
  end
end
