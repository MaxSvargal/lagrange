defmodule Gatehouse.OpenSpec.PersonQueueProductMarkerTest do
  # protects: verification/FR-10471 a task the loop skips for a product's person marker is a person item
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.PersonQueue

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks """
  ## 1. Tests

  - [ ] 1.1 Fold the local helpers into the kit. ЧЕЛОВЕК-КОММИТ. Verify: the suite is green.
  - [ ] 1.2 Write the code
  - [ ] 1.3 Delete the covered blocks
    ЧЕЛОВЕК-КОММИТ: the commit edits an existing test file.
  - [x] 1.4 Done already. ЧЕЛОВЕК-КОММИТ.
  """

  defp anchors(root, markers) do
    git_init(root)
    openspec = [trees: ["lib"]] ++ if(markers, do: [person_markers: markers], else: [])

    put(
      root,
      ".gatehouse.exs",
      inspect([extensions: [Gatehouse.OpenSpec], openspec: openspec], limit: :infinity)
    )

    change(root, "a", %{"tasks.md" => @tasks})
    commit(root, "tree")

    root |> PersonQueue.items(today: ~D[2026-12-20]) |> Enum.map(&{&1.type, &1.anchor})
  end

  @tag scenario: "verification/FR-10471/S1"
  test "an open task carrying a product marker, on its line or a note, is a person item",
       %{tmp_dir: root} do
    assert anchors(root, ["ЧЕЛОВЕК-КОММИТ"]) == [
             {"external-action", "openspec/changes/a/tasks.md#1.1"},
             {"external-action", "openspec/changes/a/tasks.md#1.3"}
           ]
  end

  @tag scenario: "verification/FR-10471/S2"
  test "without the setting the same tasks are no person items", %{tmp_dir: root} do
    assert anchors(root, nil) == []
  end
end
