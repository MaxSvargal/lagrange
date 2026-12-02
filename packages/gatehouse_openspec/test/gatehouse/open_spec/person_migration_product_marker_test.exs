defmodule Gatehouse.OpenSpec.PersonMigrationProductMarkerTest do
  # protects: the person migration rewrites a product's own person marker to a person file (coding-loop/FR-891)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Mix.Tasks.Gatehouse.NeedsPerson

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @today ~D[2026-11-25]
  @dir "openspec/changes/a"

  @tasks """
  ## 2. Baseline

  - [x] 2.3 Build it
  - [ ] 2.4 Lower the baseline (PERSON-COMMIT)
  """

  defp tree(root, markers) do
    git_init(root)
    config(root, trees: ["lib"], person_markers: markers)
    change(root, "a", %{"tasks.md" => @tasks})
    commit(root, "tree")
  end

  defp tasks(root), do: File.read!(Path.join([root, @dir, "tasks.md"]))

  @tag scenario: "coding-loop/FR-891/S3"
  test "coding-loop/FR-891/S3 the migration rewrites the product marker", %{tmp_dir: root} do
    tree(root, ["PERSON-COMMIT"])
    NeedsPerson.output(root, ["--migrate", "--write"], today: @today)

    assert tasks(root) =~
             "- [ ] 2.4 {person: person/001-lower-the-baseline.md} Lower the baseline\n"

    refute tasks(root) =~ "PERSON-COMMIT"
    assert File.exists?(Path.join([root, @dir, "person/001-lower-the-baseline.md"]))
  end

  test "without the setting the marker stays as written", %{tmp_dir: root} do
    tree(root, [])
    NeedsPerson.output(root, ["--migrate", "--write"], today: @today)

    assert tasks(root) == @tasks
  end
end
