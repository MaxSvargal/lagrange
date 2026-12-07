defmodule Gatehouse.OpenSpec.ContractComparatorTest do
  # protects: the default comparator judges an amended contract section or test file additive only when it keeps the approved one (verification/FR-1212)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.ContractComparator.Lines

  describe "section/3" do
    test "equal values are additive" do
      assert Lines.section("level", "process", "process") == :additive
      assert Lines.section("non_goals", ["a"], ["a"]) == :additive
    end

    test "a list is additive when it keeps each approved element" do
      assert Lines.section("non_goals", ["a", "b"], ["b", "a", "c"]) == :additive
      assert {:narrower, why} = Lines.section("non_goals", ["a", "b"], ["a"])
      assert why =~ ~s("b")
    end

    test "a mapping is additive when it keeps each approved key with an additive value" do
      approved = %{"orders" => ["create"], "stock" => "read"}

      assert Lines.section("coverage_keys", approved, Map.put(approved, "users", "read")) ==
               :additive

      assert Lines.section("coverage_keys", approved, %{approved | "orders" => ["create", "list"]}) ==
               :additive

      assert {:narrower, why} =
               Lines.section("coverage_keys", approved, Map.delete(approved, "stock"))

      assert why =~ "stock"

      assert {:narrower, why} =
               Lines.section("coverage_keys", approved, %{approved | "orders" => []})

      assert why =~ "orders"
    end

    test "version: may go up and not down" do
      assert Lines.section("version", 1, 2) == :additive
      assert Lines.section("version", 2, 2) == :additive
      assert {:narrower, why} = Lines.section("version", 2, 1)
      assert why =~ "version 2 -> 1"
    end

    test "another scalar change is narrower" do
      assert {:narrower, _} = Lines.section("level", "process", "product")
    end
  end

  describe "test_file/3" do
    @approved "defmodule OrderTest do\n  test \"a\" do\n    assert 1\n  end\nend\n"

    test "a file with appended lines is additive" do
      appended =
        "defmodule OrderTest do\n  test \"a\" do\n    assert 1\n  end\n\n" <>
          "  test \"b\" do\n    assert 2\n  end\nend\n"

      assert Lines.test_file("contract/order_test.exs", @approved, appended) == :additive
    end

    test "a file with a removed line is narrower, naming the line" do
      removed = String.replace(@approved, "    assert 1\n", "")
      assert {:narrower, why} = Lines.test_file("contract/order_test.exs", @approved, removed)
      assert why =~ "line 3"
      assert why =~ "assert 1"
    end

    test "a file whose approved lines change order is narrower" do
      approved = "a\nb\n"
      assert {:narrower, why} = Lines.test_file("contract/x.exs", approved, "b\na\n")
      assert why =~ "line 2"
    end
  end
end

defmodule Gatehouse.OpenSpec.ContractComparatorCasesTest do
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
    assert reason =~ ~s(loses "b")
  end

  test "a mapping that keeps every approved key is additive, one that loses one is not" do
    approved = %{"owner" => "ana", "tags" => ["x"]}

    assert Lines.section("meta", approved, Map.put(approved, "until", "2027")) == :additive
    assert {:narrower, lost} = Lines.section("meta", approved, Map.delete(approved, "owner"))
    assert lost =~ "loses the key owner"
    assert {:narrower, inner} = Lines.section("meta", approved, %{approved | "tags" => []})
    assert inner =~ "tags: "
  end

  test "a changed scalar is narrower" do
    assert {:narrower, reason} = Lines.section("level", "platform", "process")
    assert reason =~ "platform"
  end

  test "version may rise and may not fall" do
    assert Lines.section("version", 1, 2) == :additive
    assert {:narrower, reason} = Lines.section("version", 2, 1)
    assert reason =~ "version 2 -> 1"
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
    assert reason =~ "approved line 3 is gone or out of order"
    assert reason =~ ~s(test "b")
  end

  test "a file whose approved lines swapped places is narrower" do
    approved = "a\nb\n"
    proposed = "b\na\n"

    assert {:narrower, _} = Lines.test_file("contract/t_test.exs", approved, proposed)
  end
end
