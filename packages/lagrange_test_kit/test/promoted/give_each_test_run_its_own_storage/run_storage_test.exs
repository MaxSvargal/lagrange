defmodule Lagrange.Promoted.GiveEachTestRunItsOwnStorage.RunStorageTest do
  @moduledoc """
  Promoted out of the archived change give-each-test-run-its-own-storage.

  `testing/FR-065`: a run's files go with the run.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @kit Module.concat([LagrangeTestKit, Storage])

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  defp folder!(root, name) do
    path = Path.join(root, name)
    File.mkdir_p!(path)
    File.write!(Path.join(path, "file"), "x")
    path
  end

  @tag scenario: "testing/FR-065/S1"
  test "a run writes under a folder named for its OS process", %{tmp_dir: root} do
    folder = apply(@kit, :provision, [root])
    assert Path.dirname(folder) == root
    assert Path.basename(folder) =~ ~r/^run-#{System.pid()}-\w+$/
    assert File.dir?(folder)
  end

  @tag scenario: "testing/FR-065/S2"
  test "a dead run's folder is removed at start", %{tmp_dir: root} do
    dead = folder!(root, "run-#{dead_pid()}-abcd")
    apply(@kit, :provision, [root])
    refute File.exists?(dead)
  end

  @tag scenario: "testing/FR-065/S3"
  test "a live run's folder is kept", %{tmp_dir: root} do
    live = folder!(root, "run-#{System.pid()}-live")
    apply(@kit, :provision, [root])
    assert File.read!(Path.join(live, "file")) == "x"
  end

  @tag scenario: "testing/FR-065/S4"
  test "entries from before run folders are removed", %{tmp_dir: root} do
    tenant = folder!(root, "0199a8f2-0000-7000-8000-000000000000")
    apply(@kit, :provision, [root])
    refute File.exists?(tenant)
  end
end
