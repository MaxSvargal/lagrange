defmodule Gatehouse.OpenSpec.RoadmapTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.{Roadmap, Tree}

  @moduletag :tmp_dir

  defp open(root, id, yaml, files \\ []) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
    for file <- files, do: put(root, "openspec/changes/#{id}/#{file}", "x\n")
  end

  defp change(root, id) do
    settings = Gatehouse.OpenSpec.settings(root)
    tree = Tree.load(root, settings)
    {Enum.find(tree.changes, &(&1.id == id)), settings}
  end

  describe "a maintenance draft" do
    setup %{tmp_dir: root} do
      config(root, [])
      %{root: root}
    end

    @tag scenario: "verification/FR-1011/S4"
    test "with skip_specs, origin agent, a proposal and tasks it is planned and maintenance",
         %{root: root} do
      open(
        root,
        "tidy",
        "status: draft\nskip_specs: true\norigin: agent\nblast_radius: contained\n",
        ["proposal.md", "tasks.md"]
      )

      {change, settings} = change(root, "tidy")

      assert Roadmap.planned?(root, change, settings)
      assert Roadmap.maintenance?(root, change, settings)
    end

    @tag scenario: "verification/FR-1011/S4"
    test "a draft with specs is planned only with design, tasks and a contract", %{root: root} do
      open(root, "feature", "status: draft\n", ["proposal.md", "tasks.md", "specs/a/spec.md"])
      {change, settings} = change(root, "feature")

      refute Roadmap.planned?(root, change, settings)

      open(root, "feature", "status: draft\n", ["design.md", "contract.yaml"])
      {change, settings} = change(root, "feature")

      assert Roadmap.planned?(root, change, settings)
      refute Roadmap.maintenance?(root, change, settings)
    end

    @tag scenario: "verification/FR-1011/S4"
    test "the proposed contract counts, and plan: ready asks for a plan again", %{root: root} do
      config(root, proposed_contract: "draft/contract.yaml")
      open(root, "feature", "status: draft\n", ["design.md", "tasks.md", "draft/contract.yaml"])
      {change, settings} = change(root, "feature")

      assert Roadmap.planned?(root, change, settings)

      open(root, "feature", "status: draft\nplan: ready\n")
      {change, settings} = change(root, "feature")

      refute Roadmap.planned?(root, change, settings)
    end
  end

  defp archived(root, id) do
    put(root, "openspec/changes/archive/2026-01-01-#{id}/.openspec.yaml", "status: archived\n")
  end

  defp files(root) do
    for path <- Path.wildcard(Path.join(root, "**"), match_dot: true),
        File.regular?(path),
        into: %{},
        do: {path, File.read!(path)}
  end

  defp row(roadmap, id), do: Enum.find(roadmap.changes, &(&1.id == id))

  describe "three changes in order" do
    setup %{tmp_dir: root} do
      config(root, [])
      archived(root, "A")
      open(root, "B", "status: approved\ndepends_on: [A]\nblast_radius: contained\n")
      open(root, "C", "status: draft\ndepends_on: [B]\nstream: sales\n", ["proposal.md"])
      %{root: root}
    end

    @tag scenario: "verification/FR-1011/S1"
    test "B is in wave 0 and startable, C in wave 1 a draft, A archived, and no file changed",
         %{root: root} do
      before = files(root)
      roadmap = Roadmap.build(root)

      assert %{wave: 0, state: :startable, radius: "contained"} = row(roadmap, "B")

      assert %{wave: 1, state: :to_plan, stream: "sales", open_dependencies: ["B"]} =
               row(roadmap, "C")

      assert "A" in roadmap.archived
      assert [%{wave: 0, changes: ["B"]}, %{wave: 1, changes: ["C"]}] = roadmap.waves

      text = Roadmap.render(roadmap, :text)
      assert text =~ ~r/wave 0\n  B  approved, startable/
      assert text =~ ~r/wave 1\n  C  draft to plan/
      assert text =~ "archived: A"

      markdown = Roadmap.render(roadmap, :markdown)
      assert markdown =~ "| 1 | [C](openspec/changes/C/proposal.md) | draft to plan |"

      assert files(root) == before
    end

    @tag scenario: "verification/FR-1011/S1"
    test "an approved change waiting on an open one names it", %{root: root} do
      open(root, "D", "status: approved\ndepends_on: [C, A]\n")

      assert %{wave: 2, state: :waiting, open_dependencies: ["C"]} = row(Roadmap.build(root), "D")
      assert Roadmap.render(Roadmap.build(root), :text) =~ "D  approved, waiting on C"
    end
  end

  describe "a block list of dependencies" do
    @tag scenario: "verification/FR-1011/S2"
    test "names both and gives the waves a one-line list gives", %{tmp_dir: root} do
      config(root, [])
      open(root, "A", "status: approved\n")
      open(root, "B", "status: approved\n")
      open(root, "C", "status: approved\ndepends_on:\n  - A\n  - B\n")
      block = root |> Roadmap.build() |> Roadmap.render(:json) |> JSON.decode!()

      open(root, "C", "status: approved\ndepends_on: [A, B]\n")
      line = root |> Roadmap.build() |> Roadmap.render(:json) |> JSON.decode!()

      assert %{"depends_on" => ["A", "B"], "wave" => 1} =
               Enum.find(block["changes"], &(&1["id"] == "C"))

      assert block["waves"] == line["waves"]
    end
  end

  describe "a milestone" do
    @tag scenario: "verification/FR-1011/S3"
    test "is printed with its text waiting on B and what B depends on, then reached",
         %{tmp_dir: root} do
      config(root, milestones: [m1: "a company with its warehouses"])
      open(root, "A", "status: approved\n")
      open(root, "B", "status: draft\ndepends_on: [A]\nmilestone: m1\n")
      open(root, "X", "status: draft\n")

      assert [%{name: "m1", text: "a company with its warehouses", waiting_on: ["A", "B"]}] =
               Roadmap.build(root).milestones

      assert Roadmap.render(Roadmap.build(root), :text) =~
               "milestone m1 (a company with its warehouses): waiting on A, B"

      for id <- ["A", "B"] do
        File.rm_rf!(Path.join(root, "openspec/changes/#{id}"))
        archived(root, id)
      end

      assert [%{name: "m1", reached: true, waiting_on: []}] = Roadmap.build(root).milestones

      assert Roadmap.render(Roadmap.build(root), :text) =~
               "milestone m1 (a company with its warehouses): reached"
    end
  end

  describe "the task over a maintenance draft" do
    @tag scenario: "verification/FR-1011/S4"
    test "prints it planned, waiting for approval, and maintenance", %{tmp_dir: root} do
      config(root, [])

      open(
        root,
        "tidy",
        "status: draft\nskip_specs: true\norigin: agent\nblast_radius: contained\n",
        ["proposal.md", "tasks.md"]
      )

      roadmap = Roadmap.build(root)

      assert %{state: :awaiting_approval, maintenance: true, origin: "agent"} =
               row(roadmap, "tidy")

      assert Roadmap.render(roadmap, :text) =~ "tidy  planned, waiting for approval  maintenance"
    end
  end
end
