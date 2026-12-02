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
