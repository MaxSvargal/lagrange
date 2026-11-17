defmodule Ops.GatesWorktreeCheckTest do
  # protects: the prepush reads the worktree's build first, so a missing dependency artifact is refused by name before any step compiles, and a check over its second fails itself (gates/FR-026)
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "gates/FR-026/S1"
  test "the first prepush step is worktree_check, which waits for nothing and compile waits for it" do
    [first | rest] = Ops.Gates.list(:prepush)

    assert first.name == "worktree_check"
    refute "compile" in first.needs
    assert first.after in [nil, []]

    compile = Enum.find(rest, &(&1.name == "compile"))
    assert "worktree_check" in compile.needs
    refute "worktree_check" in Enum.map(Ops.Gates.list(:precommit), & &1.name)
  end

  @tag scenario: "gates/FR-026/S2"
  test "a dangling link is refused naming the dependency and the fix", %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "_build/test/lib/picosat_elixir"))

    File.ln_s!(
      "../../../../deps/picosat_elixir/priv",
      Path.join(root, "_build/test/lib/picosat_elixir/priv")
    )

    error = assert_raise Mix.Error, fn -> Ops.Gates.WorktreeCheck.run(root) end
    assert Exception.message(error) =~ "picosat_elixir"
    assert Exception.message(error) =~ "mix gatehouse.worktree.warm"
  end

  @tag scenario: "gates/FR-026/S3"
  test "a check over the budget fails the step naming the budget", %{tmp_dir: root} do
    slow = fn _root ->
      receive do
      after
        60 -> []
      end
    end

    error =
      assert_raise Mix.Error, fn ->
        Ops.Gates.WorktreeCheck.run(root, check: slow, budget_ms: 10)
      end

    assert Exception.message(error) =~ "budget"
    assert Exception.message(error) =~ "10 ms"
  end

  test "a warm tree passes in silence", %{tmp_dir: root} do
    assert :ok = Ops.Gates.WorktreeCheck.run(root)
  end
end
