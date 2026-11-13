defmodule Gatehouse.OpenSpec.PersonQueueEventsTest do
  # protects: each person-queue run records an item once when it opens and once when it closes (coding-loop/FR-169)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.PersonQueue

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.

  Recommended: approve it, the change is small.
  """

  setup %{tmp_dir: root} do
    git_init(root)

    put(
      root,
      ".gatehouse.exs",
      inspect([extensions: [Gatehouse.OpenSpec], openspec: [trees: ["lib"]]], limit: :infinity)
    )

    change(root, "risky", %{"proposal.md" => @proposal})
    put(root, "openspec/changes/risky/.openspec.yaml", "status: draft\nblast_radius: critical\n")
    commit(root, "tree")
    :ok
  end

  defp person(root, opts \\ []) do
    {text, {:ok, _counts}} = PersonQueue.run(root, opts)
    text
  end

  defp items(root) do
    for %{"kind" => "person_item", "data" => data} <-
          Gatehouse.Events.read(root, with_test: true),
        do: {data["item"], data["type"], data["state"]}
  end

  describe "coding-loop/FR-169/S3" do
    @tag subject: "coding-loop/FR-169/S3"
    test "person items open and close", %{tmp_dir: root} do
      assert person(root) =~ "approve (1)"
      assert person(root) =~ "approve (1)"

      put(
        root,
        "openspec/changes/risky/.openspec.yaml",
        "status: approved\nblast_radius: critical\n"
      )

      commit(root, "approve")
      assert person(root) == "no person items"
      person(root)

      assert [{id, "approve", "opened"}, {id, "approve", "closed"}] = items(root)
    end

    test "a run with its own window records nothing", %{tmp_dir: root} do
      person(root, within: 30)
      assert items(root) == []
    end
  end
end
