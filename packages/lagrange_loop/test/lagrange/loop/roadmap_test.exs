# protects: coding-loop/FR-039 the loop's roadmap is the gatehouse roadmap, unchanged
defmodule Lagrange.Loop.RoadmapTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import Lagrange.Loop.Case, only: [repo!: 2, planned: 0, planned: 1, unplanned: 0, git!: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "coding-loop/FR-039/S1 roadmap prints what gatehouse.openspec.roadmap --json prints",
       %{tmp_dir: dir} do
    root =
      repo!(dir, %{
        "b" => planned(),
        "c" => planned("status: approved\ndepends_on: [b]\n"),
        "d" => unplanned()
      })

    {loop, gatehouse} =
      File.cd!(root, fn ->
        {capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["roadmap", "--json"]) end),
         capture_io(fn -> Mix.Task.rerun("gatehouse.openspec.roadmap", ["--json"]) end)}
      end)

    assert loop == gatehouse
    assert %{} = JSON.decode!(loop)
    assert git!(root, ["status", "--porcelain"]) == ""
  end
end
