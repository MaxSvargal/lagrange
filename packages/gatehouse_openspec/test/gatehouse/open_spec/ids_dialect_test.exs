defmodule Gatehouse.OpenSpec.IdsDialectTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.{Ids, ScenarioLinks, Status, Tree, TreeFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  describe "a bare id at the start of a requirement heading" do
    @tag scenario: "verification/FR-999/S1"
    test "is a requirement, reported when a second spec claims it", %{tmp_dir: root} do
      TreeFixture.put(
        root,
        "openspec/specs/fixture-orders/spec.md",
        "### Requirement: fixture-orders/FR-001 Title\n"
      )

      TreeFixture.put(
        root,
        "openspec/specs/sales/spec.md",
        "### Requirement: `fixture-orders/FR-001` Other\n"
      )

      File.mkdir_p!(Path.join(root, "openspec/changes"))

      assert Ids.collisions(Tree.load(root)) == [
               {"fixture-orders/FR-001", :duplicate_across,
                ["openspec/specs/fixture-orders/spec.md", "openspec/specs/sales/spec.md"]}
             ]
    end

    @tag scenario: "verification/FR-999/S1"
    test "is claimed by a change that adds it", %{tmp_dir: root} do
      TreeFixture.put(
        root,
        "openspec/specs/fixture-orders/spec.md",
        "### Requirement: fixture-orders/FR-001 Title\n"
      )

      TreeFixture.change(root, "add-orders", %{
        "specs/fixture-orders/spec.md" =>
          "## ADDED Requirements\n\n### Requirement: fixture-orders/FR-001 Again\n"
      })

      assert Ids.collisions(Tree.load(root)) == [
               {"fixture-orders/FR-001", :also_in_spec, ["add-orders"]}
             ]
    end

    @tag scenario: "verification/FR-999/S1"
    test "a prose title that only mentions an id later is not one", %{tmp_dir: root} do
      TreeFixture.put(root, "openspec/specs/fixture-orders/spec.md", """
      ### Requirement: Orders keep fixture-orders/FR-001 apart
      ### Requirement: Orders keep fixture-orders/FR-001 apart
      """)

      File.mkdir_p!(Path.join(root, "openspec/changes"))

      assert Ids.collisions(Tree.load(root)) == []
    end
  end

  describe "a check that read nothing" do
    # The grader references list the tree's modules through git, as a gate in
    # a checkout does; the tmp folder is fenced from the enclosing one.
    setup %{tmp_dir: root} do
      {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
      TreeFixture.config(root, trees: ["."])
      File.mkdir_p!(Path.join(root, "openspec/specs"))
      File.mkdir_p!(Path.join(root, "openspec/changes"))
      :ok
    end

    @tag scenario: "verification/FR-1001/S1"
    test "Ids over no requirement is warned and says it read 0 requirements", %{tmp_dir: root} do
      assert {:ok, text} = Gatehouse.Gates.run_check(Ids, root)
      assert text =~ "read 0 requirements"

      assert [%{rule: "requirement ids", blocking: false, message: message}] =
               Enum.filter(Gatehouse.OpenSpec.findings(root), &(&1.rule == "requirement ids"))

      assert message =~ "read 0 requirements"
    end

    @tag scenario: "verification/FR-1001/S1"
    test "Ids over one requirement says nothing", %{tmp_dir: root} do
      TreeFixture.put(
        root,
        "openspec/specs/fixture-orders/spec.md",
        "### Requirement: fixture-orders/FR-001 T\n"
      )

      assert Gatehouse.Gates.run_check(Ids, root) == {:ok, ""}
    end

    @tag scenario: "verification/FR-1001/S1"
    test "Status over no change, open or archived, is warned", %{tmp_dir: root} do
      assert {:ok, text} = Gatehouse.Gates.run_check(Status, root)
      assert text =~ "read 0 changes"

      File.mkdir_p!(Path.join(root, "openspec/changes/archive/2026-01-01-old"))
      assert Gatehouse.Gates.run_check(Status, root) == {:ok, ""}
    end

    @tag scenario: "verification/FR-1001/S1"
    test "ScenarioLinks over no scenario and no keyed test is warned", %{tmp_dir: root} do
      assert {:ok, text} = Gatehouse.Gates.run_check(ScenarioLinks, root)
      assert text =~ "read 0 scenarios"
      assert text =~ "read 0 keyed tests"
    end
  end
end
