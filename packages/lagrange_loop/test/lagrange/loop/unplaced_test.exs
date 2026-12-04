defmodule Lagrange.Loop.UnplacedTest do
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.Loop

  setup %{dir: dir} do
    root =
      repo!(dir, %{
        "c" =>
          planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c.ex` {tokens: 1000}"])})
      })

    {:ok, root: root}
  end

  test "a worktree whose preparation fails ends the loop failed with the step named",
       %{root: root} do
    {{{:ok, outcome, loop}, _}, _out} =
      with_io(fn -> run_loop(root, ["c"], [], prepare: true) end)

    assert outcome == :failed
    assert Ash.get!(Loop, loop.id).outcome == :failed
    assert [unplaced] = events(loop, "worktree_failed")
    assert unplaced.data["reason"] =~ ~r/^prepare deps\.get: /
    assert events(loop, "loop_started") == []
  end
end
