# protects: coding-loop/FR-2173 pick skips a task an open SCR names, and the later open tasks of its group
defmodule Lagrange.Loop.TasksScrTest do
  use ExUnit.Case, async: true

  import Lagrange.Loop.Case, only: [repo!: 2, write!: 3, planned: 2, tasks: 1]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.Tasks

  defp change,
    do:
      planned("status: approved\n", %{
        tasks:
          tasks([
            "2.1 Edit `lib/a.ex` {tokens: 1000}",
            "2.2 Edit `lib/b.ex` {tokens: 1000}",
            "3.1 Edit `lib/c.ex` {tokens: 1000}"
          ])
      })

  @tag scenario: "coding-loop/FR-2173/S1"
  test "coding-loop/FR-2173/S1 the SCR-named task and its group are skipped", %{tmp_dir: dir} do
    root = repo!(dir, %{"c" => change()})
    write!(root, "openspec/changes/c/scr/001-x.md", "# SCR\n\nTasks: 2.1\n")

    assert {[%{id: "3.1"}], skipped} = Tasks.pick(root, "c")
    assert [{%{id: "2.1"}, first}, {%{id: "2.2"}, second}] = skipped
    assert first =~ "scr/001-x.md"
    assert second =~ "scr/001-x.md"
  end

  test "an accepted SCR holds nothing", %{tmp_dir: dir} do
    root = repo!(dir, %{"c" => change()})
    write!(root, "openspec/changes/c/scr/001-x.md", "# SCR\n\nStatus: accepted\n\nTasks: 2.1\n")

    assert {[%{id: "2.1"}, %{id: "2.2"}, %{id: "3.1"}], []} = Tasks.pick(root, "c")
  end
end
