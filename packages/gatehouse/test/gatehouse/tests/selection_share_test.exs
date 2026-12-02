# protects: testing/FR-1594
defmodule Gatehouse.Tests.SelectionShareTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, GitFixture, Verdicts}
  alias Gatehouse.Tests.Affected

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp recorded(root) do
    tree = Gates.tree_hash(root)
    Gates.record_tree_pass(root, tree)
    Verdicts.fetch(root, tree, "precommit")
  end

  @tag scenario: "testing/FR-1594/S1"
  test "a precommit's record carries its selection", %{tmp_dir: root} do
    GitFixture.repo!(root, %{"lib/a.ex" => "defmodule A do\nend\n"})
    Affected.clear_selection(root)
    Affected.record_selection(root, 3, 501)

    assert recorded(root)["selected"] == "3/501"
  end

  test "the parts of one run add up and a new run starts empty", %{tmp_dir: root} do
    GitFixture.repo!(root, %{"lib/a.ex" => "defmodule A do\nend\n"})
    Affected.record_selection(root, 9, 9)
    Affected.clear_selection(root)
    Affected.record_selection(root, 2, 501)
    Affected.record_selection(root, 1, 501)

    assert Affected.selected(root) == "3/501"

    Affected.clear_selection(root)
    assert Affected.selected(root) == nil
    refute Map.has_key?(recorded(root), "selected")
  end

  @tag scenario: "testing/FR-1594/S2"
  test "the weekly share counts the whole selections" do
    week = List.duplicate("501/501", 4) ++ List.duplicate("3/501", 5) ++ ["500/501"]

    share = Affected.whole_share(week)

    assert share == %{precommits: 10, whole: 4}
    assert Affected.share_line(share) == "whole selections 4 of 10 precommits (40%)"
  end
end
