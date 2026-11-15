defmodule Gatehouse.OpenSpec.RoadmapChainsTest do
  # protects: the dependency chains are measured and their ceilings only fall (verification/FR-1295)
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp open(root, id, yaml, tasks) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
    put(root, "openspec/changes/#{id}/tasks.md", tasks)
  end

  defp files(root) do
    for path <- Path.wildcard(Path.join(root, "**"), match_dot: true),
        File.regular?(path),
        into: %{},
        do: {path, File.read!(path)}
  end

  defp roadmap(args) do
    Mix.Task.reenable("gatehouse.openspec.roadmap")
    capture_io(fn -> Mix.Tasks.Gatehouse.Openspec.Roadmap.run(args) end)
  end

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)

    config(root, [])
    put(root, "openspec/changes/archive/2026-01-01-A/.openspec.yaml", "status: archived\n")
    open(root, "B", "status: approved\ndepends_on: [A]\n", "- [ ] 1.1 Open\n")
    open(root, "C", "status: approved\ndepends_on: [B]\n", "- [ ] 1.1 Open\n")
    open(root, "D", "status: approved\n", "- [x] 1.1 Done\n")
    open(root, "E", "status: approved\ndepends_on: [D]\n", "- [ ] 1.1 Open\n")
    :ok
  end

  @tag scenario: "verification/FR-1295/S1"
  test "verification/FR-1295/S1 the figures of a tree", %{tmp_dir: root} do
    before = files(root)
    figures = ["--chains", "--json"] |> roadmap() |> JSON.decode!()

    assert %{
             "rule" => "met",
             "open" => 4,
             "by_status" => %{"approved" => 4},
             "waiting" => 1,
             "waiting_share" => 25,
             "waiting_changes" => ["C"],
             "depths" => %{"1" => 3, "2" => 1},
             "longest_chain" => %{"length" => 2, "from" => "C", "to" => "B"},
             "finished" => ["D"],
             "most_waited_on" => [
               %{"id" => "B", "waiting" => 1, "direct" => 1, "ticked" => 0, "tasks" => 1}
             ]
           } = figures

    text = roadmap(["--chains"])
    assert text =~ "waiting on an unmet dependency: 1 of 4 (25%)"
    assert text =~ "depths: 1:3 2:1"
    assert text =~ "longest chain: 2 links, from C to B"
    assert text =~ "every task ticked, not archived: 1 (D)"
    assert text =~ "  B  1 waiting, 1 direct, 0 of 1 tasks ticked"

    assert files(root) == before
  end

  @tag scenario: "verification/FR-1295/S2"
  test "verification/FR-1295/S2 today's rule reproduced", %{tmp_dir: root} do
    before = files(root)
    figures = ["--chains", "--rule", "archived", "--json"] |> roadmap() |> JSON.decode!()

    assert %{
             "rule" => "archived",
             "waiting" => 2,
             "waiting_share" => 50,
             "waiting_changes" => ["C", "E"],
             "longest_chain" => %{"length" => 2}
           } = figures

    assert roadmap(["--chains", "--rule", "archived"]) =~ "2 of 4 (50%)"
    assert_raise Mix.Error, ~r/--rule/, fn -> roadmap(["--chains", "--rule", "other"]) end
    assert files(root) == before
  end
end
