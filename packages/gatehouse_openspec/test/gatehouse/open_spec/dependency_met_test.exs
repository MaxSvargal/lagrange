defmodule Gatehouse.OpenSpec.DependencyMetTest do
  # protects: a dependency is met once what the dependent cites from it has landed (verification/FR-1293)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.{Ready, Roadmap}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp open(root, id, yaml, files \\ %{}) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
    for {file, body} <- files, do: put(root, "openspec/changes/#{id}/#{file}", body)
  end

  defp delta(ids) do
    "## ADDED Requirements\n\n" <>
      Enum.map_join(ids, "\n", fn id ->
        "### Requirement: `#{id}` - a rule\n\nThe system SHALL hold.\n\n" <>
          "#### Scenario: it holds {##{id}/S1}\n- **WHEN** read\n- **THEN** it holds\n"
      end)
  end

  defp row(roadmap, id), do: Enum.find(roadmap.changes, &(&1.id == id))

  defp depends(root, id), do: for(%{kind: :depends} = f <- Ready.change(root, id), do: f)

  @tag scenario: "verification/FR-1293/S1"
  test "verification/FR-1293/S1 a dependency with every task ticked is met", %{tmp_dir: root} do
    config(root, [])
    open(root, "A", "status: approved\n", %{"tasks.md" => "- [x] 1.1 One\n- [x] 1.2 Two\n"})
    open(root, "B", "status: approved\ndepends_on: [A]\n", %{"tasks.md" => "- [ ] 1.1 Use it\n"})

    roadmap = Roadmap.build(root)

    assert %{wave: 0, state: :startable, open_dependencies: ["A"], unmet_dependencies: []} =
             row(roadmap, "B")

    assert depends(root, "B") == []
  end

  @tag scenario: "verification/FR-1293/S1"
  test "verification/FR-1293/S1 a dependency with no task at all has not landed",
       %{tmp_dir: root} do
    config(root, [])
    open(root, "A", "status: draft\n")
    open(root, "B", "status: approved\ndepends_on: [A]\n")

    assert %{state: :waiting, unmet_dependencies: ["A"]} = row(Roadmap.build(root), "B")
  end

  describe "cited requirements" do
    setup %{tmp_dir: root} do
      config(root, [])

      open(root, "A", "status: approved\n", %{
        "specs/cap/spec.md" => delta(["fixture-cap/FR-10", "fixture-cap/FR-20"]),
        "tasks.md" =>
          "- [x] 1.1 Build `fixture-cap/FR-10`\n- [ ] 2.1 Build `fixture-cap/FR-20/S1`\n"
      })

      open(root, "B", "status: approved\ndepends_on: [A]\n", %{
        "tasks.md" => "- [ ] 1.1 Read `fixture-cap/FR-10` and use it\n"
      })

      open(root, "C", "status: approved\ndepends_on: [A]\n", %{
        "design.md" => "C builds on `fixture-cap/FR-20`.\n",
        "tasks.md" => "- [ ] 1.1 Use it\n"
      })

      %{root: root}
    end

    @tag scenario: "verification/FR-1293/S2"
    test "verification/FR-1293/S2 a cited requirement whose tasks are ticked is met, an open one waits",
         %{root: root} do
      roadmap = Roadmap.build(root)

      assert %{state: :startable, wave: 0} = row(roadmap, "B")

      assert %{state: :waiting, wave: 1, unmet_dependencies: ["A"], waiting_reasons: reasons} =
               row(roadmap, "C")

      assert reasons["A"] =~ "fixture-cap/FR-20"
      assert reasons["A"] =~ "2.1"
      assert Roadmap.render(roadmap, :text) =~ "C  approved, waiting on A"

      assert [%{message: message}] = depends(root, "C")
      assert message =~ "depends on A, which has not landed"
      assert message =~ "fixture-cap/FR-20"
      assert depends(root, "B") == []
    end

    @tag scenario: "verification/FR-1293/S2"
    test "verification/FR-1293/S2 an id matches as a whole id only", %{root: root} do
      open(root, "D", "status: approved\ndepends_on: [A]\n", %{
        "tasks.md" => "- [ ] 1.1 Use `fixture-cap/FR-100` and `x/fixture-cap/FR-10`\n"
      })

      assert %{state: :waiting, waiting_reasons: %{"A" => "has not landed"}} =
               row(Roadmap.build(root), "D")
    end

    @tag scenario: "verification/FR-1293/S2"
    test "verification/FR-1293/S2 a cited id no task of the dependency names waits",
         %{root: root} do
      open(root, "A", "status: approved\n", %{
        "specs/cap/spec.md" =>
          delta(["fixture-cap/FR-10", "fixture-cap/FR-20", "fixture-cap/FR-30"])
      })

      open(root, "E", "status: approved\ndepends_on: [A]\n", %{
        "proposal.md" => "E reads `fixture-cap/FR-10` and `fixture-cap/FR-30`.\n"
      })

      assert %{state: :waiting, waiting_reasons: %{"A" => reason}} = row(Roadmap.build(root), "E")
      assert reason =~ "fixture-cap/FR-30"
      refute reason =~ "fixture-cap/FR-10"
    end

    @tag scenario: "verification/FR-1293/S2"
    test "verification/FR-1293/S2 a short citation resolves in the one capability that defines it",
         %{root: root} do
      open(root, "F", "status: approved\n", %{
        "specs/cap/spec.md" => delta(["fixture-cap/FR-40"]),
        "tasks.md" => "- [x] 1.1 Build FR-40/S1, S2\n"
      })

      open(root, "G", "status: approved\ndepends_on: [F]\n", %{
        "tasks.md" => "- [ ] 1.1 Use `fixture-cap/FR-40`\n"
      })

      assert %{state: :startable} = row(Roadmap.build(root), "G")
    end

    @tag scenario: "verification/FR-1293/S2"
    test "verification/FR-1293/S2 a short citation two capabilities define stays held as ambiguous",
         %{root: root} do
      open(root, "F", "status: approved\n", %{
        "specs/cap/spec.md" => delta(["fixture-cap/FR-40", "fixture-other-cap/FR-40"]),
        "tasks.md" => "- [ ] 1.1 Build FR-40/S1\n- [x] 1.2 Done\n"
      })

      open(root, "G", "status: approved\ndepends_on: [F]\n", %{
        "tasks.md" => "- [ ] 1.1 Use `fixture-cap/FR-40`\n"
      })

      assert %{state: :waiting, waiting_reasons: %{"F" => reason}} = row(Roadmap.build(root), "G")
      assert reason =~ "ambiguous"
    end
  end

  describe "a cited module" do
    setup %{tmp_dir: root} do
      config(root, sources: ["lib"])

      open(root, "A", "status: approved\n", %{
        "contract.yaml" =>
          "status: draft\nresources:\n  - module: App.Ledger\n    app: app\nscenarios: []\n",
        "tasks.md" => "- [ ] 1.1 Build the ledger\n"
      })

      open(root, "B", "status: approved\ndepends_on: [A]\n", %{
        "tasks.md" => "- [ ] 1.1 Post through `App.Ledger.post/2`\n"
      })

      %{root: root}
    end

    @tag scenario: "verification/FR-1293/S3"
    test "verification/FR-1293/S3 a cited module the tree defines is met", %{root: root} do
      put(root, "lib/ledger.ex", "defmodule App.Ledger do\n  def post(a, b), do: {a, b}\nend\n")

      assert %{state: :startable, wave: 0} = row(Roadmap.build(root), "B")
    end

    @tag scenario: "verification/FR-1293/S3"
    test "verification/FR-1293/S3 a cited module the tree does not define waits, and a submodule is no citation",
         %{root: root} do
      assert %{state: :waiting, waiting_reasons: %{"A" => reason}} = row(Roadmap.build(root), "B")
      assert reason =~ "App.Ledger"

      put(root, "lib/ledger.ex", "defmodule App.Ledger do\nend\n")

      open(root, "C", "status: approved\ndepends_on: [A]\n", %{
        "tasks.md" => "- [ ] 1.1 Add `App.Ledger.Entry`\n"
      })

      assert %{state: :waiting, waiting_reasons: %{"A" => "has not landed"}} =
               row(Roadmap.build(root), "C")
    end
  end

  @tag scenario: "verification/FR-1293/S4"
  test "verification/FR-1293/S4 nothing cited waits for the whole dependency", %{tmp_dir: root} do
    config(root, [])

    open(root, "A", "status: approved\n", %{
      "specs/cap/spec.md" => delta(["fixture-cap/FR-10"]),
      "tasks.md" => "- [x] 1.1 Build `fixture-cap/FR-10`\n- [ ] 1.2 More\n"
    })

    open(root, "B", "status: approved\ndepends_on: [A]\n", %{"tasks.md" => "- [ ] 1.1 Other\n"})

    assert %{state: :waiting, wave: 1, unmet_dependencies: ["A"]} = row(Roadmap.build(root), "B")
    assert [%{level: :error, message: message}] = depends(root, "B")
    assert message == "depends on A, which has not landed"
  end
end
