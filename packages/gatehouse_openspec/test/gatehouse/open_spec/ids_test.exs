defmodule Gatehouse.OpenSpec.IdsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.{Ids, Tree, TreeFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp_dir} do
    Process.put(:root, tmp_dir)
    :ok
  end

  defp root, do: Process.get(:root)

  defp change(id, capability, body) do
    dir = Path.join([root(), "openspec", "changes", id, "specs", capability])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "spec.md"), body)

    File.write!(
      Path.join([root(), "openspec", "changes", id, ".openspec.yaml"]),
      "status: draft\n"
    )
  end

  defp spec(capability, body) do
    dir = Path.join([root(), "openspec", "specs", capability])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "spec.md"), body)
    File.mkdir_p!(Path.join([root(), "openspec", "changes"]))
  end

  defp added(title), do: "## ADDED Requirements\n\n### Requirement: #{title}\n"
  defp modified(title), do: "## MODIFIED Requirements\n\n### Requirement: #{title}\n"

  describe "an id claimed by more than one in-flight change" do
    test "is a collision naming every claimant" do
      change("first", "fixture-studio", added("`fixture-studio/FR-058` Draw the rail"))
      change("second", "fixture-studio", added("`fixture-studio/FR-058` Fold the tool row"))

      assert Ids.collisions(Tree.load(root())) == [
               {"fixture-studio/FR-058", :two_changes, ["first", "second"]}
             ]
    end

    test "a single claimant is not" do
      change("first", "fixture-studio", added("`fixture-studio/FR-058` Draw the rail"))

      assert Ids.collisions(Tree.load(root())) == []
    end

    test "the claimants are listed once each, however many deltas repeat the id" do
      change("first", "fixture-studio", added("`fixture-studio/FR-058` Draw the rail"))
      change("first", "design", added("`fixture-studio/FR-058` Draw the rail"))
      change("second", "fixture-studio", added("`fixture-studio/FR-058` Fold the tool row"))

      assert Ids.collisions(Tree.load(root())) == [
               {"fixture-studio/FR-058", :two_changes, ["first", "second"]}
             ]
    end
  end

  describe "an id the source of truth already holds" do
    test "is a collision when a change ADDs it" do
      spec("fixture-studio", "### Requirement: `fixture-studio/FR-058` Draw the rail\n")

      change(
        "first",
        "fixture-studio",
        added("`fixture-studio/FR-058` Draw the rail differently")
      )

      assert Ids.collisions(Tree.load(root())) == [
               {"fixture-studio/FR-058", :also_in_spec, ["first"]}
             ]
    end

    # A MODIFIED block naming an id the spec holds is what replaces a
    # requirement. Charging it would make the gate red for doing the one thing
    # archive is able to apply.
    test "is not a collision when a change MODIFIES it" do
      spec("fixture-studio", "### Requirement: `fixture-studio/FR-058` Draw the rail\n")
      change("first", "fixture-studio", modified("`fixture-studio/FR-058` Draw the rail"))

      assert Ids.collisions(Tree.load(root())) == []
    end

    test "is not a collision when the same change REMOVES and re-ADDs it" do
      spec("fixture-studio", "### Requirement: `fixture-studio/FR-058` Draw the rail\n")

      change(
        "first",
        "fixture-studio",
        "## REMOVED Requirements\n\n### Requirement: `fixture-studio/FR-058` Draw the rail\n\n" <>
          added("`fixture-studio/FR-058` Fold the tool row")
      )

      assert Ids.collisions(Tree.load(root())) == []
    end

    test "is a collision when another change REMOVES it" do
      spec("fixture-studio", "### Requirement: `fixture-studio/FR-058` Draw the rail\n")

      change(
        "first",
        "fixture-studio",
        "## REMOVED Requirements\n\n### Requirement: `fixture-studio/FR-058` Draw the rail\n"
      )

      change("second", "fixture-studio", added("`fixture-studio/FR-058` Fold the tool row"))

      assert Ids.collisions(Tree.load(root())) == [
               {"fixture-studio/FR-058", :also_in_spec, ["second"]}
             ]
    end
  end

  describe "a MODIFIED or REMOVED delta filed under a capability" do
    # OPEN-031: the prefix is a namespace, so `fixture-studio/FR-058` may live in a
    # sibling's spec. A delta under `specs/fixture-studio/` would archive into the
    # wrong file.
    test "is misfiled when another capability's spec holds the id" do
      spec("fixture-studio-shell", "### Requirement: `fixture-studio/FR-058` Draw the rail\n")
      change("first", "fixture-studio", modified("`fixture-studio/FR-058` Draw the rail"))

      assert Ids.collisions(Tree.load(root())) == [
               {"fixture-studio/FR-058", :misfiled, ["first"]}
             ]
    end

    test "is misfiled for REMOVED the same way" do
      spec("fixture-studio-shell", "### Requirement: `fixture-studio/FR-058` Draw the rail\n")

      change(
        "first",
        "fixture-studio",
        "## REMOVED Requirements\n\n### Requirement: `fixture-studio/FR-058` Draw the rail\n"
      )

      assert Ids.collisions(Tree.load(root())) == [
               {"fixture-studio/FR-058", :misfiled, ["first"]}
             ]
    end

    test "is not misfiled under the capability that holds the id" do
      spec("fixture-studio-shell", "### Requirement: `fixture-studio/FR-058` Draw the rail\n")
      change("first", "fixture-studio-shell", modified("`fixture-studio/FR-058` Draw the rail"))

      assert Ids.collisions(Tree.load(root())) == []
    end

    test "an id no spec holds is not charged" do
      change("first", "fixture-studio", modified("`fixture-studio/FR-999` Nothing holds this"))

      assert Ids.collisions(Tree.load(root())) == []
    end
  end

  describe "an id on two headings inside one spec" do
    test "is a duplicate heading naming the spec" do
      spec("design", """
      ### Requirement: `fixture-x/FR-001` — the first rule

      ### Requirement: `fixture-x/FR-001` — a different rule
      """)

      assert Ids.collisions(Tree.load(root())) == [
               {"fixture-x/FR-001", :duplicate_heading, ["openspec/specs/design/spec.md"]}
             ]
    end

    test "one heading citing its own id twice is not one" do
      spec("design", "### Requirement: `fixture-x/FR-001` — replaces `fixture-x/FR-001`\n")

      assert Ids.collisions(Tree.load(root())) == []
    end

    test "two headings with different ids are not one" do
      spec("design", """
      ### Requirement: `fixture-x/FR-001` — the first rule

      ### Requirement: `fixture-x/FR-002` — a different rule
      """)

      assert Ids.collisions(Tree.load(root())) == []
    end
  end

  describe "an id on headings in two spec files" do
    test "is a duplicate across naming both specs" do
      spec("fixture-studio-shell", "### Requirement: `fixture-x/FR-001` — the gallery rule\n")
      spec("fixture-studio-composer", "### Requirement: `fixture-x/FR-001` — the composer rule\n")

      assert Ids.collisions(Tree.load(root())) == [
               {"fixture-x/FR-001", :duplicate_across,
                [
                  "openspec/specs/fixture-studio-composer/spec.md",
                  "openspec/specs/fixture-studio-shell/spec.md"
                ]}
             ]
    end

    test "an id twice in one file and once in another is reported once, as across" do
      spec("fixture-studio-shell", """
      ### Requirement: `fixture-x/FR-001` — the first rule

      ### Requirement: `fixture-x/FR-001` — a different rule
      """)

      spec("fixture-studio-composer", "### Requirement: `fixture-x/FR-001` — a third rule\n")

      assert Ids.collisions(Tree.load(root())) == [
               {"fixture-x/FR-001", :duplicate_across,
                [
                  "openspec/specs/fixture-studio-composer/spec.md",
                  "openspec/specs/fixture-studio-shell/spec.md"
                ]}
             ]
    end

    test "different ids in two files are not one" do
      spec("fixture-studio-shell", "### Requirement: `fixture-x/FR-001` — the gallery rule\n")
      spec("fixture-studio-composer", "### Requirement: `fixture-x/FR-002` — the composer rule\n")

      assert Ids.collisions(Tree.load(root())) == []
    end
  end

  describe "findings on a spec-side collision" do
    test "names the id for a duplicate heading" do
      spec("design", """
      ### Requirement: `fixture-x/FR-001` — the first rule

      ### Requirement: `fixture-x/FR-001` — a different rule
      """)

      assert [%{message: "fixture-x/FR-001" <> _}] = Ids.findings(root())
    end

    test "names the id for a duplicate across" do
      spec("fixture-studio-shell", "### Requirement: `fixture-x/FR-001` — the gallery rule\n")
      spec("fixture-studio-composer", "### Requirement: `fixture-x/FR-001` — the composer rule\n")

      assert [%{message: "fixture-x/FR-001" <> _}] = Ids.findings(root())
    end
  end

  describe "findings on an ADDED collision" do
    @tag scenario: "verification/FR-070/S1"
    test "name both changes, the id and the next free ids of the namespace" do
      spec(
        "fixture-platform",
        "### Requirement: `fixture-platform/FR-054` — the last held rule\n"
      )

      change("publish-packages-to-hex", "fixture-platform", """
      ## ADDED Requirements

      ### Requirement: `fixture-platform/FR-055` — a published package is ready to publish

      ### Requirement: `fixture-platform/FR-056` — a release publishes in dependency order
      """)

      change("split-the-framework-into-its-own-repo", "fixture-platform", """
      ## ADDED Requirements

      ### Requirement: `fixture-platform/FR-055` — no framework or platform code lives in an app

      ### Requirement: `fixture-platform/FR-056` — a package depends on nothing outside the package tree

      ### Requirement: `fixture-platform/FR-057` — the framework does not carry the product's name
      """)

      assert TreeFixture.messages(Ids.findings(root())) == [
               "requirement ids: fixture-platform/FR-055  claimed by publish-packages-to-hex, " <>
                 "split-the-framework-into-its-own-repo; next free: fixture-platform/FR-058",
               "requirement ids: fixture-platform/FR-056  claimed by publish-packages-to-hex, " <>
                 "split-the-framework-into-its-own-repo; next free: fixture-platform/FR-059"
             ]
    end

    test "an id the spec holds names the next free one past the archive" do
      spec("fixture-studio", "### Requirement: `fixture-studio/FR-058` Draw the rail\n")

      TreeFixture.put(
        root(),
        "openspec/changes/archive/2026-01-01-old/specs/fixture-studio/spec.md",
        added("`fixture-studio/FR-061` Archived and not yet promoted")
      )

      change(
        "first",
        "fixture-studio",
        added("`fixture-studio/FR-058` Draw the rail differently")
      )

      assert [
               %{
                 message:
                   "fixture-studio/FR-058  ADDED by first, already held by the spec; next free: fixture-studio/FR-062"
               }
             ] =
               Ids.findings(root())
    end

    test "a change-scoped id names no next free one" do
      change("first", "fixture-studio", added("`016-FR-061d` Edit on the canvas"))
      change("second", "fixture-studio", added("`016-FR-061d` Edit in the panel"))

      assert [%{message: "016-FR-061d  claimed by first, second"}] = Ids.findings(root())
    end
  end

  describe "the id forms this tree uses" do
    test "a three-digit change-scoped id collides the same way" do
      change("first", "fixture-studio", added("`016-FR-061d` Edit on the canvas"))
      change("second", "fixture-studio", added("`016-FR-061d` Edit in the panel"))

      assert Ids.collisions(Tree.load(root())) == [
               {"016-FR-061d", :two_changes, ["first", "second"]}
             ]
    end

    # Read from inside backticks or bare at the title's start
    # (`verification/FR-999`), so a title's prose cannot look like an id.
    test "an id-shaped phrase in a title's prose is not an id" do
      change("first", "fixture-studio", added("Without backticks fixture-studio/FR-058"))
      change("second", "fixture-studio", added("Without backticks fixture-studio/FR-058"))

      assert Ids.collisions(Tree.load(root())) == []
    end
  end

  test "an empty tree has no collisions" do
    File.mkdir_p!(Path.join(root(), "openspec/changes"))

    assert Ids.collisions(Tree.load(root())) == []
  end
end
