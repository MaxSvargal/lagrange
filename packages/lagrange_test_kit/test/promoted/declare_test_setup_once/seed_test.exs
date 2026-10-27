defmodule Lagrange.Promoted.DeclareTestSetupOnce.SeedTest do
  @moduledoc "`testing/FR-071`: the kit's seeded rows do not collide on unique attributes."
  use KitTest.Case, async: true

  describe "two seeds of a resource with a unique required name" do
    @describetag scenario: "testing/FR-071/S1"

    test "both rows are written, with different names" do
      first = seed!(KitTest.Label)
      second = seed!(KitTest.Label)

      assert is_binary(first.name) and is_binary(second.name)
      assert first.name != second.name
    end
  end

  describe "a value the test passes" do
    @describetag scenario: "testing/FR-071/S2"

    test "is kept exactly" do
      assert seed!(KitTest.Label, name: "kept-name").name == "kept-name"
    end
  end
end
