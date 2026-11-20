defmodule KitTest.Examples.FixturesOnceTest do
  use KitTest.Case, async: true

  setup_all do
    LagrangeTestKit.Fixtures.once(:tree, build: fn -> %{files: ["a.ex", "b.ex"]} end)
  end

  test "a test reads the fixture its module built once", %{tree: tree} do
    assert tree.files == ["a.ex", "b.ex"]
  end
end
