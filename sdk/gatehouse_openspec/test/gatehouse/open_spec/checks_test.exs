defmodule Gatehouse.OpenSpec.ChecksTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{
    ArchivedScenarios,
    ChangeShape,
    ContractTestLocation,
    PendingGraders,
    Tree,
    Validity
  }

  @moduletag :tmp_dir

  describe "the tree" do
    test "reads changes, specs and archived deltas relative to the root", %{tmp_dir: root} do
      change(root, "real", %{"tasks.md" => "- [ ] 1.1 x\n", "specs/shop/spec.md" => "delta"})
      put(root, "openspec/specs/shop/spec.md", "spec")
      put(root, "openspec/changes/archive/2026-01-01-old/specs/shop/spec.md", "old")
      File.mkdir_p!(Path.join(root, "openspec/changes/stray"))

      tree = Tree.load(root)

      assert tree.entries == ["real", "stray"]

      assert [%{id: "real", tasks: "- [ ] 1.1 x\n", deltas: [{"shop", _, "delta"}]}] =
               tree.changes

      assert tree.specs == [{"shop", "openspec/specs/shop/spec.md", "spec"}]
      assert [{"2026-01-01-old", _, "old"}] = tree.archived_deltas
    end

    test "a project with no OpenSpec tree is absent, and every check passes", %{tmp_dir: root} do
      refute Tree.load(root).present?

      for check <- Gatehouse.OpenSpec.checks() -- [Gatehouse.OpenSpec.GraderRefs],
          do: assert(check.findings(root) == [], inspect(check))
    end

    test "the root comes from the openspec: section", %{tmp_dir: root} do
      config(root, root: "spec")
      put(root, "spec/changes/real/.openspec.yaml", "status: draft\n")

      assert [%{id: "real", dir: "spec/changes/real"}] = Tree.load(root).changes
    end
  end

  describe "change shape" do
    test "a directory with no .openspec.yaml is a stray, named with what it holds", %{
      tmp_dir: root
    } do
      change(root, "real")
      put(root, "openspec/changes/leftover/screenshots/a.png", "")

      assert [finding] = ChangeShape.findings(root)
      assert finding.file == "openspec/changes/leftover/"
      assert finding.message =~ "only screenshots"
    end

    test "archive/ is not a change", %{tmp_dir: root} do
      change(root, "real")
      File.mkdir_p!(Path.join(root, "openspec/changes/archive/2026-01-01-old"))

      assert ChangeShape.findings(root) == []
    end
  end

  describe "archived scenarios" do
    @archived "openspec/changes/archive/2026-01-01-old"

    setup %{tmp_dir: root} do
      put(root, "#{@archived}/contract.yaml", """
      scenarios:
        - id: shop/FR-001/S1
          test: contract/a_test.exs
      """)

      put(root, "test/live_test.exs", "")
      :ok
    end

    defp ledger(root, rows),
      do:
        put(
          root,
          "openspec/promoted.tsv",
          "# change\ttest\tlive\n" <> Enum.map_join(rows, &(Enum.join(&1, "\t") <> "\n"))
        )

    test "a declared test with a resolving row passes", %{tmp_dir: root} do
      ledger(root, [["2026-01-01-old", "contract/a_test.exs", "test/live_test.exs"]])

      assert ArchivedScenarios.findings(root) == []
    end

    test "a declared test with no row fails, naming the change and the test", %{tmp_dir: root} do
      assert [finding] = ArchivedScenarios.findings(root)
      assert finding.file == "#{@archived}/contract.yaml"
      assert finding.message =~ "2026-01-01-old declares contract/a_test.exs with no row"
    end

    test "a row naming a missing live test fails at its line", %{tmp_dir: root} do
      ledger(root, [["2026-01-01-old", "contract/a_test.exs", "test/gone_test.exs"]])

      assert [finding] = ArchivedScenarios.findings(root)
      assert {finding.file, finding.line} == {"openspec/promoted.tsv", 2}
      assert finding.message =~ "promoted to test/gone_test.exs, which does not exist"
    end

    test "a row for a missing change, a repeated key and a malformed line each fail",
         %{tmp_dir: root} do
      ledger(root, [
        ["2026-01-01-old", "contract/a_test.exs", "test/live_test.exs"],
        ["2026-01-01-old", "contract/a_test.exs", "test/live_test.exs"],
        ["2026-01-02-never", "contract/b_test.exs", "test/live_test.exs"],
        ["one column"]
      ])

      assert messages(ArchivedScenarios.findings(root)) == [
               "openspec/promoted.tsv:5: archived scenarios: is not `change<TAB>test<TAB>live`",
               "openspec/promoted.tsv:4: archived scenarios: 2026-01-02-never contract/b_test.exs names an archived change that does not exist",
               "openspec/promoted.tsv:3: archived scenarios: 2026-01-01-old contract/a_test.exs has more than one row"
             ]
    end

    test "any file left under an archived contract/ fails, named", %{tmp_dir: root} do
      ledger(root, [["2026-01-01-old", "contract/a_test.exs", "test/live_test.exs"]])
      put(root, "#{@archived}/contract/support/world.exs", "")

      assert [finding] = ArchivedScenarios.findings(root)
      assert finding.file == "#{@archived}/contract/support/world.exs"
    end
  end

  describe "pending graders" do
    test "a pending grader passes naming an unticked task, and fails naming a ticked one or archived",
         %{tmp_dir: root} do
      grader = ~s|  @tag pending: "2.1: waits on the drop"\n  test "x" do\n  end\n|

      change(root, "open", %{
        "tasks.md" => "- [ ] 2.1 Drop the columns.\n- [x] 2.2 Done.\n",
        "contract/x_test.exs" => grader
      })

      assert PendingGraders.findings(root) == []

      put(root, "openspec/changes/open/contract/x_test.exs", String.replace(grader, "2.1", "2.2"))
      assert [finding] = PendingGraders.findings(root)
      assert finding.message =~ "names no unticked task of open"

      put(root, "openspec/changes/open/contract/x_test.exs", "")
      put(root, "openspec/changes/archive/2026-01-01-old/contract/y_test.exs", grader)
      assert [finding] = PendingGraders.findings(root)
      assert finding.message =~ "in an archived change"
    end
  end

  describe "validity" do
    test "the validator's rejected names are read from its output" do
      output = "  ✓ change/fine\n  ✗ change/broken\n  ✗ spec/shop\n"
      assert Validity.failed(output) == ["change/broken", "spec/shop"]
    end

    test "each rejected name is a finding, and a tolerated one that validates again is one too",
         %{tmp_dir: root} do
      change(root, "broken")

      config(root,
        validate: ["sh", "-c", "printf '  \\342\\234\\227 change/broken\\n'"],
        tolerated_invalid: ["spec/fixed"]
      )

      assert [broken, fixed] = Validity.findings(root)
      assert broken.file == "change/broken"
      assert broken.message =~ "openspec validate broken --type change"
      assert fixed.file == "spec/fixed"
      assert fixed.message =~ "tolerated_invalid"
    end

    test "a validator not on PATH is noted, not failed", %{tmp_dir: root} do
      change(root, "real")
      config(root, validate: ["gatehouse-no-such-validator"])

      assert ExUnit.CaptureIO.capture_io(fn -> assert Validity.findings(root) == [] end) =~
               "did not run"
    end
  end

  describe "contract test location" do
    test "a contract test outside its change is misfiled, and a gone tolerated entry is stale",
         %{tmp_dir: root} do
      put(root, "test/contract/misfiled_test.exs", "")
      put(root, "test/contract/kept_test.exs", "")

      config(root,
        misfiled_contracts: ["test/contract/**/*_test.exs"],
        tolerated_contracts: ["test/contract/kept_test.exs", "test/contract/gone_test.exs"]
      )

      assert [misfiled, stale] = ContractTestLocation.findings(root)
      assert misfiled.file == "test/contract/misfiled_test.exs"
      assert misfiled.message =~ "openspec/changes/<change>/contract/"
      assert stale.file == "test/contract/gone_test.exs"
    end
  end
end
