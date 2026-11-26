defmodule Gatehouse.OpenSpec.RoadmapChainsTest do
  # protects: the dependency chains are measured and their ceilings only fall (verification/FR-1295)
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2, git_init: 1, commit: 2, git: 2]

  alias Gatehouse.OpenSpec.{Status, Tree}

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

    config(root,
      chain_ceilings: [
        waiting_share: "ops/baselines/blocked_share.ceiling",
        longest_chain: "ops/baselines/longest_chain.ceiling"
      ]
    )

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

  defp ceiling(root, name), do: File.read!(Path.join(root, "ops/baselines/#{name}.ceiling"))

  defp chain_findings(root, actor), do: Status.chain_findings(Tree.load(root), actor, "main")

  @tag scenario: "verification/FR-1295/S3"
  test "verification/FR-1295/S3 a diff that raises a figure above its ceiling", %{tmp_dir: root} do
    # The status task reads the person's actor from the OS environment.
    actor = System.get_env("GATEHOUSE_ACTOR")
    System.put_env("GATEHOUSE_ACTOR", "person")

    on_exit(fn ->
      if actor,
        do: System.put_env("GATEHOUSE_ACTOR", actor),
        else: System.delete_env("GATEHOUSE_ACTOR")
    end)

    put(root, "ops/baselines/longest_chain.ceiling", "2\n")
    git_init(root)
    commit(root, "base")
    git(root, ~w(checkout -q -b lane))
    open(root, "F", "status: approved\ndepends_on: [C]\n", "- [ ] 1.1 Open\n")

    assert [agent] = chain_findings(root, :agent)
    assert [person] = chain_findings(root, :person)

    for finding <- [agent, person] do
      assert finding.file == "ops/baselines/longest_chain.ceiling"
      assert finding.message =~ "longest chain 3 is above its ceiling 2"
      assert finding.message =~ "the diff adds F -> C"
    end

    refute agent.advisory
    assert person.advisory

    output =
      Gatehouse.Base.with_ref("main", fn ->
        capture_io(fn -> Mix.Tasks.Gatehouse.Openspec.Status.run([]) end)
      end)

    assert output =~ "warning: " <> person.message
    assert output =~ "openspec status:"
  end

  @tag scenario: "verification/FR-1295/S3"
  test "verification/FR-1295/S3 a base already over the ceiling, and a diff that does not raise",
       %{tmp_dir: root} do
    put(root, "ops/baselines/longest_chain.ceiling", "1\n")
    put(root, "ops/baselines/blocked_share.ceiling", "10\n")
    git_init(root)
    commit(root, "base")
    git(root, ~w(checkout -q -b lane))
    open(root, "F", "status: approved\ndepends_on: [D]\n", "- [ ] 1.1 Open\n")

    assert chain_findings(root, :agent) == []

    open(root, "G", "status: approved\ndepends_on: [C]\n", "- [ ] 1.1 Open\n")

    assert [share, chain] = chain_findings(root, :agent)
    assert chain.message =~ "longest chain 3 is above its ceiling 1; the diff adds F -> D, G -> C"
    assert share.message =~ "waiting share 33% is above its ceiling 10%"
  end

  @tag scenario: "verification/FR-1295/S4"
  test "verification/FR-1295/S4 a ceiling only falls", %{tmp_dir: root} do
    put(root, "ops/baselines/longest_chain.ceiling", "3\n")

    assert roadmap(["--chains", "--write"]) =~ "longest_chain.ceiling: 3 -> 2"
    assert ceiling(root, "longest_chain") == "2\n"
    assert ceiling(root, "blocked_share") == "25\n"

    open(root, "F", "status: approved\ndepends_on: [C]\n", "- [ ] 1.1 Open\n")
    open(root, "G", "status: approved\ndepends_on: [F]\n", "- [ ] 1.1 Open\n")

    assert roadmap(["--chains", "--write"]) =~ "longest_chain.ceiling: 2, kept under 4"
    assert ceiling(root, "longest_chain") == "2\n"
    assert ceiling(root, "blocked_share") == "25\n"

    assert_raise Mix.Error, ~r/--write/, fn ->
      roadmap(["--chains", "--rule", "archived", "--write"])
    end
  end
end
