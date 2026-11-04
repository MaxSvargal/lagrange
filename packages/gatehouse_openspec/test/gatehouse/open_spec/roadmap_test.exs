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
end
