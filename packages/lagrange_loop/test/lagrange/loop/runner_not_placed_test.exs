# protects: coding-loop/FR-667 a loop whose worktree cannot be made or prepared ends as a recorded failure naming why, not as a crash on the worktree attribute
defmodule Lagrange.Loop.RunnerNotPlacedTest do
  @moduledoc """
  On dev1 on 2026-11-21 RESHER run 91 failed to prepare its slot ("could not
  touch .../_build/test/lib/gatehouse/.mix/compile.elixir: not owner") and
  change 152 started `--from` a deleted branch ("fatal: invalid reference");
  both crashed with `Ash.Error.Invalid` "Invalid value provided for worktree",
  since the failure was written into the loop's `worktree`.
  """
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Loop

  defp loop!(result) do
    assert {:ok, :failed, %Loop{} = loop} = result
    loop = Ash.get!(Loop, loop.id)
    assert loop.worktree == nil
    assert loop.outcome == :failed
    loop
  end

  describe "coding-loop/FR-667/S1" do
    @describetag scenario: "coding-loop/FR-667/S1"

    test "a start from a branch that is gone ends failed with git's reason", %{dir: dir} do
      root = repo!(dir, %{"a" => planned()})
      {result, _script} = run_loop(root, ["a"], [], from: %{"a" => "loop/a-gone/501ac85f"})

      loop = loop!(result)
      assert [event] = events(loop, "worktree_failed")
      assert event.data["reason"] =~ "loop/a-gone/501ac85f"
      assert [%{data: %{"outcome" => "failed"}}] = events(loop, "loop_ended")
    end

    test "a worktree that does not prepare ends failed with the reason", %{dir: dir} do
      root = repo!(dir, %{"a" => planned()})
      {result, _script} = run_loop(root, ["a"], [], prepare: true)

      loop = loop!(result)
      assert [event] = events(loop, "worktree_failed")
      assert event.data["reason"] != ""
      assert event.data["environment"] == "placement"
    end
  end
end
