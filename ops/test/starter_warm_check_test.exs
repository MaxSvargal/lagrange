defmodule Ops.StarterWarmCheckTest do
  # protects: the starter check refuses a tree with a missing dependency artifact before it generates anything (testing/FR-1327/S5)
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "testing/FR-1327/S5"
  test "a dangling dependency link raises with the check's findings and generates nothing", %{
    tmp_dir: root
  } do
    File.mkdir_p!(Path.join(root, "_build/test/lib/picosat_elixir"))

    File.ln_s!(
      "../../../../deps/picosat_elixir/priv",
      Path.join(root, "_build/test/lib/picosat_elixir/priv")
    )

    error = assert_raise Mix.Error, fn -> Ops.Starter.check(root) end
    assert Exception.message(error) =~ "picosat_elixir"
    assert Exception.message(error) =~ "mix gatehouse.worktree.warm"
    refute File.exists?(Path.join(root, "tmp/starter"))
  end
end
