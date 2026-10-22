defmodule Gatehouse.OpenSpec.PromotedPointersTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.PromotedPointers

  @moduletag :tmp_dir
  @pointer "openspec/changes/archive/2026-01-01-a/contract/a_test.exs"

  setup %{tmp_dir: root} do
    git_init(root)
    put(root, @pointer, "# promoted-to: test/promoted/a_test.exs\ndefmodule A do\nend\n")
    put(root, "test/promoted/a_test.exs", "defmodule A.PromotedTest do\n  use ExUnit.Case\nend\n")
    commit(root, "seed")
    :ok
  end

  defp pointer(root),
    do: root |> Path.join(@pointer) |> File.read!() |> String.split("\n") |> hd()

  test "a renamed target's pointer is rewritten to its last name", %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "test/moved"))
    git(root, ["mv", "test/promoted/a_test.exs", "test/moved/a_test.exs"])
    commit(root, "move once")
    git(root, ["mv", "test/moved/a_test.exs", "test/moved/b_test.exs"])
    commit(root, "move twice")

    assert [_] = PromotedPointers.stale(root)
    PromotedPointers.fix(root)

    assert pointer(root) == "# promoted-to: test/moved/b_test.exs"
    assert PromotedPointers.stale(root) == []
  end

  test "a deleted target's pointer is left and still reported", %{tmp_dir: root} do
    git(root, ["rm", "-q", "test/promoted/a_test.exs"])
    commit(root, "delete")

    PromotedPointers.fix(root)

    assert pointer(root) == "# promoted-to: test/promoted/a_test.exs"
    assert [%{file: @pointer}] = PromotedPointers.stale(root)
  end
end
