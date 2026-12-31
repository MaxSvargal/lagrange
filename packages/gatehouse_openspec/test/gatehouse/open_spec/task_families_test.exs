defmodule Gatehouse.OpenSpec.TaskFamiliesTest do
  # protects: an open task that plans a module of a declared family by hand is a finding, unless it carries the exit marker with a reason (verification/FR-12283)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.TaskFamilies

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @families [task_families: [{"screens", "*Live"}], task_family_exit: "by hand"]
  @planned "- [ ] 1.2 `Shop.Web.CartLive.render/1` - the list and the card\n"

  # `main` holds the settings, one screen and the change `a` with `held`; the
  # work branch then writes `tasks` into it.
  defp findings(root, tasks, opts \\ []) do
    git_init(root)
    config(root, opts[:settings] || @families)
    put(root, "apps/shop/lib/shop/web/home_live.ex", "defmodule Shop.Web.HomeLive do\nend\n")
    change(root, "a", %{"tasks.md" => opts[:held] || "- [ ] 1.1 Start\n"})
    commit(root, "base")
    git(root, ~w(checkout -q -b work))

    change(root, "a", %{
      "tasks.md" => tasks,
      ".openspec.yaml" => "status: draft\nlevel: #{opts[:level] || "product"}\n"
    })

    TaskFamilies.findings(root)
  end

  @tag scenario: "verification/FR-12283/S1"
  test "a new open task that plans a module of a family names change, task and family", %{
    tmp_dir: root
  } do
    assert [finding] = findings(root, "- [ ] 1.1 Start\n" <> @planned)
    assert finding.file == "openspec/changes/a/tasks.md"
    assert finding.line == 2
    assert finding.message =~ "a: task 1.2 plans Shop.Web.CartLive"
    assert finding.message =~ ~s("screens")
    assert finding.message =~ "{by hand: screens, REASON}"
    assert Gatehouse.Check.blocking?(TaskFamilies)
  end

  @tag scenario: "verification/FR-12283/S2"
  test "the exit marker frees the task when it names the family and a reason", %{tmp_dir: root} do
    marked = &String.replace(@planned, "\n", " #{&1}\n")

    for {mark, count} <- [
          {"{by hand: screens, the grid has no recipe}", 0},
          {"{by hand: screens, }", 1},
          {"{by hand: exports, no recipe}", 1},
          {"`{by hand: screens, the grid has no recipe}`", 1}
        ] do
      dir = Path.join(root, "#{:erlang.phash2(mark)}")
      File.mkdir_p!(dir)
      assert {mark, length(findings(dir, marked.(mark)))} == {mark, count}
    end
  end

  @tag scenario: "verification/FR-12283/S3"
  test "a ticked task, a module the base defines, in full or by its end, and a process change pass",
       %{tmp_dir: root} do
    for {name, tasks, opts} <- [
          {"ticked", String.replace(@planned, "[ ]", "[x]"), []},
          {"defined", "- [ ] 1.2 `Shop.Web.HomeLive` and HomeLive\n", []},
          {"process", @planned, [level: "process"]},
          {"held", @planned <> "  Note: under way\n", [held: @planned]}
        ] do
      dir = Path.join(root, name)
      File.mkdir_p!(dir)
      assert {name, findings(dir, tasks, opts)} == {name, []}
    end
  end

  test "a task that lost its marker is new again", %{tmp_dir: root} do
    held = String.replace(@planned, "\n", " {by hand: screens, no recipe}\n")
    assert [_] = findings(root, @planned, held: held)
  end

  @tag scenario: "verification/FR-12283/S4"
  test "with no families there is no finding, and the check is one of the openspec checks", %{
    tmp_dir: root
  } do
    assert findings(root, @planned, settings: [task_families: []]) == []
    assert TaskFamilies in Gatehouse.OpenSpec.checks()
  end

  test "a tree with no base says so and blocks nothing", %{tmp_dir: root} do
    config(root, @families)
    change(root, "a", %{"tasks.md" => @planned})
    assert [%{advisory: true}] = TaskFamilies.findings(root)
  end
end
