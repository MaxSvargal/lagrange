defmodule Gatehouse.OpenSpec.DeferredTest do
  # protects: a {later:} task and a deferred change hold nothing and leave the totals (verification/FR-9162, verification/FR-9163)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.{ArchiveReady, Chains, Ready, Roadmap, Status, Tree}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp open(root, id, yaml, files) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
    for {file, body} <- files, do: put(root, "openspec/changes/#{id}/#{file}", body)
  end

  defp row(roadmap, id), do: Enum.find(roadmap.changes, &(&1.id == id))

  defp later_task(root) do
    config(root, validate: ["true"], tick_requires: ["Fault-injection:"])
    put(root, "lib/a.ex", "")

    open(root, "A", "status: approved\n", %{
      "tasks.md" =>
        "- [x] 1.1 Build it\n  Fault-injection: lib/a.ex -- dropped it\n- [ ] 1.2 Check the live feed {later: v3}\n"
    })

    open(root, "B", "status: approved\ndepends_on: [A]\n", %{"tasks.md" => "- [ ] 1.1 Use it\n"})
  end

  @tag scenario: "verification/FR-9162/S1"
  test "verification/FR-9162/S1 a later task does not hold a dependent", %{tmp_dir: root} do
    later_task(root)

    assert %{wave: 0, state: :startable, unmet_dependencies: []} = row(Roadmap.build(root), "B")
    assert for(%{kind: :depends} = f <- Ready.change(root, "B"), do: f) == []
  end

  @tag scenario: "verification/FR-9162/S1"
  test "verification/FR-9162/S1 a cited id whose only open task is deferred has landed",
       %{tmp_dir: root} do
    config(root, [])

    open(root, "A", "status: approved\n", %{
      "specs/cap/spec.md" =>
        "## ADDED Requirements\n\n### Requirement: `fixture-cap/FR-10` - a rule\n\nThe system SHALL hold.\n",
      "tasks.md" =>
        "- [x] 1.1 Build `fixture-cap/FR-10`\n- [ ] 1.2 Live check `fixture-cap/FR-10` {later: live check example.org}\n- [ ] 2.1 Other\n"
    })

    open(root, "B", "status: approved\ndepends_on: [A]\n", %{
      "tasks.md" => "- [ ] 1.1 Read `fixture-cap/FR-10`\n"
    })

    assert %{state: :startable} = row(Roadmap.build(root), "B")
  end

  @tag scenario: "verification/FR-9162/S2"
  test "verification/FR-9162/S2 totals leave a later task out", %{tmp_dir: root} do
    later_task(root)
    roadmap = Roadmap.build(root)

    assert %{tasks: %{ticked: 1, total: 1, deferred: 1}} = row(roadmap, "A")
    assert %{finished: ["A"], deferred_tasks: 1} = Chains.figures(roadmap, :met)

    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))
    assert %{open: 0, deferred: 1} = Enum.find(Status.waiting(tree), &(&1.id == "A"))
  end

  @tag scenario: "verification/FR-9162/S3"
  test "verification/FR-9162/S3 a change with a later task can be archived", %{tmp_dir: root} do
    later_task(root)

    refute Enum.any?(ArchiveReady.reasons(root, "A"), &(&1 =~ "not ticked"))
    assert ArchiveReady.reasons(root, "B") |> Enum.any?(&(&1 =~ "1 of 1 tasks"))
  end

  @tag scenario: "verification/FR-9162/S4"
  test "verification/FR-9162/S4 a later marker states its reason", %{tmp_dir: root} do
    config(root, [])
    open(root, "A", "status: approved\n", %{"tasks.md" => "- [ ] 1.1 Probe {later: }\n"})

    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))

    assert [%{message: message}] = Status.marker_findings(tree)
    assert message =~ "1.1 Probe"
    assert message =~ "`{later: }` with no reason"
  end

  defp deferred_change(root) do
    config(root, [])

    open(root, "A", "status: approved\ndeferred: v3\n", %{"tasks.md" => "- [ ] 1.1 Build it\n"})
    open(root, "B", "status: approved\ndepends_on: [A]\n", %{"tasks.md" => "- [ ] 1.1 Use it\n"})
  end

  @tag scenario: "verification/FR-9163/S1"
  test "verification/FR-9163/S1 a deferred change is not startable and its dependent is reported",
       %{tmp_dir: root} do
    deferred_change(root)
    roadmap = Roadmap.build(root)

    assert %{state: :deferred, deferred: "v3"} = row(roadmap, "A")

    assert %{state: :waiting, waiting_reasons: %{"A" => "is deferred until v3"}} =
             row(roadmap, "B")

    assert roadmap.deferred == [%{id: "A", until: "v3", dependents: ["B"]}]
    assert Roadmap.render(roadmap, :text) =~ "deferred until v3: A, waited on by B"
  end

  @tag scenario: "verification/FR-9163/S2"
  test "verification/FR-9163/S2 a deferred change leaves the open count", %{tmp_dir: root} do
    deferred_change(root)
    figures = Chains.figures(Roadmap.build(root), :met)

    assert %{open: 1, deferred_changes: ["A"], by_status: %{"approved" => 1}} = figures
    assert Chains.render(figures) =~ "deferred: 1 changes (A), 0 tasks"
  end
end
