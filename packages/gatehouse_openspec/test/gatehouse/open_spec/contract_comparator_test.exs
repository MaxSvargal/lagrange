defmodule Gatehouse.OpenSpec.ContractComparatorTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.ContractComparator.Lines

  @moduletag subject: "verification/FR-1212"

  test "equal values are additive" do
    assert Lines.section("requires", ["a"], ["a"]) == :additive
    assert Lines.section("level", "platform", "platform") == :additive
  end

  test "a list that keeps every approved element is additive, one that loses one is not" do
    assert Lines.section("non_goals", ["a", "b"], ["b", "a", "c"]) == :additive
    assert {:narrower, reason} = Lines.section("non_goals", ["a", "b"], ["a"])
    assert reason =~ "non_goals"
    assert reason =~ ~s("b")
  end

  test "a mapping that keeps every approved key is additive, one that loses one is not" do
    approved = %{"owner" => "ana", "tags" => ["x"]}

    assert Lines.section("meta", approved, Map.put(approved, "until", "2027")) == :additive
    assert {:narrower, lost} = Lines.section("meta", approved, Map.delete(approved, "owner"))
    assert lost =~ "meta loses owner"
    assert {:narrower, inner} = Lines.section("meta", approved, %{approved | "tags" => []})
    assert inner =~ "meta.tags"
  end

  test "a changed scalar is narrower" do
    assert {:narrower, reason} = Lines.section("level", "platform", "process")
    assert reason =~ "platform"
  end

  test "version may rise and may not fall" do
    assert Lines.section("version", 1, 2) == :additive
    assert {:narrower, reason} = Lines.section("version", 2, 1)
    assert reason =~ "below 2"
  end

  test "a file with appended lines is additive" do
    approved = "defmodule T do\n  test \"a\"\nend\n"
    proposed = "defmodule T do\n  test \"a\"\n  test \"b\"\nend\n"

    assert Lines.test_file("contract/t_test.exs", approved, proposed) == :additive
  end

  test "a file that lost a line is narrower and names it" do
    approved = "defmodule T do\n  test \"a\"\n  test \"b\"\nend\n"
    proposed = "defmodule T do\n  test \"a\"\nend\n"

    assert {:narrower, reason} = Lines.test_file("contract/t_test.exs", approved, proposed)
    assert reason =~ "contract/t_test.exs"
    assert reason =~ ~s(test \\"b\\")
  end

  test "a file whose approved lines swapped places is narrower" do
    approved = "a\nb\n"
    proposed = "b\na\n"

    assert {:narrower, _} = Lines.test_file("contract/t_test.exs", approved, proposed)
  end
end
