defmodule Gatehouse.OpenSpec.PromotedPointersTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.PromotedPointers

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @ledger "openspec/promoted.tsv"

  setup %{tmp_dir: root} do
    git_init(root)

    put(
      root,
      @ledger,
      "# change\ttest\tlive\n" <>
        "2026-01-01-a\tcontract/a_test.exs\ttest/promoted/a_test.exs\n" <>
        "2026-01-01-a\tcontract/b_test.exs\ttest/kept_test.exs\n"
    )

    put(root, "test/promoted/a_test.exs", "defmodule A.PromotedTest do\n  use ExUnit.Case\nend\n")
    put(root, "test/kept_test.exs", "defmodule KeptTest do\n  use ExUnit.Case\nend\n")
    commit(root, "seed")
    :ok
  end

  defp ledger(root), do: File.read!(Path.join(root, @ledger))

  @tag subject: [
         "Gatehouse.OpenSpec.PromotedPointers/promoted-pointers-a-renamed-target-s-pointer-is-rewritten",
         "testing/FR-023/S1"
       ]
  test "a renamed target's row is rewritten to its last name, and no other line", %{
    tmp_dir: root
  } do
    File.mkdir_p!(Path.join(root, "test/moved"))
    git(root, ["mv", "test/promoted/a_test.exs", "test/moved/a_test.exs"])
    commit(root, "move once")
    git(root, ["mv", "test/moved/a_test.exs", "test/moved/b_test.exs"])
    commit(root, "move twice")

    assert [%{change: "2026-01-01-a", test: "contract/a_test.exs"}] = PromotedPointers.stale(root)

    assert [%{from: "test/promoted/a_test.exs", to: "test/moved/b_test.exs"}] =
             PromotedPointers.fix(root)

    assert ledger(root) ==
             "# change\ttest\tlive\n" <>
               "2026-01-01-a\tcontract/a_test.exs\ttest/moved/b_test.exs\n" <>
               "2026-01-01-a\tcontract/b_test.exs\ttest/kept_test.exs\n"

    assert PromotedPointers.stale(root) == []
  end

  @tag subject: [
         "Gatehouse.OpenSpec.PromotedPointers/promoted-pointers-a-deleted-target-s-pointer-is-left",
         "testing/FR-023/S2"
       ]
  test "a deleted target's row is left and still reported", %{tmp_dir: root} do
    git(root, ["rm", "-q", "test/promoted/a_test.exs"])
    commit(root, "delete")
    before = ledger(root)

    assert PromotedPointers.fix(root) == []

    assert ledger(root) == before
    assert [%{test: "contract/a_test.exs", line: 2}] = PromotedPointers.stale(root)
  end

  test "a missing ledger has no rows", %{tmp_dir: root} do
    File.rm!(Path.join(root, @ledger))

    assert PromotedPointers.read(root, "openspec") == []
    assert PromotedPointers.fix(root) == []
  end
end
