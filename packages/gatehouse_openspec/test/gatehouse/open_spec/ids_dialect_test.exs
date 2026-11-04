defmodule Gatehouse.OpenSpec.IdsDialectTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.{Ids, Tree, TreeFixture}

  @moduletag :tmp_dir

  describe "a bare id at the start of a requirement heading" do
    @tag scenario: "verification/FR-999/S1"
    test "is a requirement, reported when a second spec claims it", %{tmp_dir: root} do
      TreeFixture.put(
        root,
        "openspec/specs/orders/spec.md",
        "### Requirement: orders/FR-001 Title\n"
      )

      TreeFixture.put(
        root,
        "openspec/specs/sales/spec.md",
        "### Requirement: `orders/FR-001` Other\n"
      )

      File.mkdir_p!(Path.join(root, "openspec/changes"))

      assert Ids.collisions(Tree.load(root)) == [
               {"orders/FR-001", :duplicate_across,
                ["openspec/specs/orders/spec.md", "openspec/specs/sales/spec.md"]}
             ]
    end

    @tag scenario: "verification/FR-999/S1"
    test "is claimed by a change that adds it", %{tmp_dir: root} do
      TreeFixture.put(
        root,
        "openspec/specs/orders/spec.md",
        "### Requirement: orders/FR-001 Title\n"
      )

      TreeFixture.change(root, "add-orders", %{
        "specs/orders/spec.md" =>
          "## ADDED Requirements\n\n### Requirement: orders/FR-001 Again\n"
      })

      assert Ids.collisions(Tree.load(root)) == [{"orders/FR-001", :also_in_spec, ["add-orders"]}]
    end

    @tag scenario: "verification/FR-999/S1"
    test "a prose title that only mentions an id later is not one", %{tmp_dir: root} do
      TreeFixture.put(root, "openspec/specs/orders/spec.md", """
      ### Requirement: Orders keep orders/FR-001 apart
      ### Requirement: Orders keep orders/FR-001 apart
      """)

      File.mkdir_p!(Path.join(root, "openspec/changes"))

      assert Ids.collisions(Tree.load(root)) == []
    end
  end
end
