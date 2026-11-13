defmodule Gatehouse.OpenSpec.NeedsPersonQuestionTest do
  # protects: every person item carries its blast radius, and --question asks the recommended ones as one numbered message, critical first (verification/FR-1120)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Mix.Tasks.Gatehouse.NeedsPerson

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @today ~D[2026-11-06]

  @patch """
  Recommended: apply it
  Blast-radius: critical

  diff --git a/guarded.txt b/guarded.txt
  --- a/guarded.txt
  +++ b/guarded.txt
  @@ -1 +1 @@
  -one
  +two
  """

  @scr """
  # SCR-001: the lookup cannot be met

  Status: proposed

  Recommended: keep the lookup in the controller.

  ## Blast radius

  `contained`: one change reads it.
  """

  @proposal """
  ## Why

  The settings need a new key, and the reason is long enough to read.

  Recommended: approve it as written.
  """

  defp base(root) do
    git_init(root)

    put(
      root,
      ".gatehouse.exs",
      inspect(extensions: [Gatehouse.OpenSpec], openspec: [trees: ["lib"]])
    )

    put(root, "guarded.txt", "one\n")
    change(root, "a", %{"tasks.md" => "## 1. Work\n\n- [ ] 1.1 Write the code\n"})
    put(root, "openspec/changes/a/.openspec.yaml", "status: approved\nblast_radius: contained\n")
  end

  defp patch(root), do: put(root, "openspec/changes/a/person/001-guarded.patch", @patch)
  defp scr(root, text \\ @scr), do: put(root, "openspec/changes/a/scr/001-lookup.md", text)

  defp draft(root) do
    change(root, "settings", %{
      "proposal.md" => @proposal,
      "tasks.md" => "## 1. Work\n\n- [ ] 1.1 Add the key to `openspec/config.yaml`\n"
    })

    put(
      root,
      "openspec/changes/settings/.openspec.yaml",
      "status: draft\nblast_radius: coupled\n"
    )
  end

  defp out(root, args), do: NeedsPerson.output(root, args, today: @today)

  @tag scenario: "verification/FR-1120/S1"
  test "the radius comes from the source", %{tmp_dir: root} do
    base(root)
    patch(root)
    scr(root)
    draft(root)
    commit(root, "tree")

    radii =
      for item <- root |> out(["--json"]) |> JSON.decode!() |> Map.fetch!("items"),
          into: %{},
          do: {item["type"], item["blast_radius"]}

    assert radii == %{
             "protected-edit" => "critical",
             "scr" => "contained",
             "approve" => "coupled"
           }
  end

  @tag scenario: "verification/FR-1120/S2"
  test "one question, critical first", %{tmp_dir: root} do
    base(root)
    scr(root)
    patch(root)
    draft(root)
    commit(root, "tree")

    items = root |> out(["--json"]) |> JSON.decode!() |> Map.fetch!("items")
    id = fn type -> Enum.find(items, &(&1["type"] == type))["id"] end
    lines = root |> out(["--question"]) |> String.split("\n", trim: true)

    assert hd(lines) =~ "1 critical"
    assert hd(lines) =~ "1 coupled"
    assert hd(lines) =~ "1 contained"

    assert Enum.slice(lines, 1..3) == [
             "1. [critical] a patch to guarded.txt waits for a person - recommended: apply it (#{id.("protected-edit")})",
             "2. [coupled] the orchestrator may not approve it: edits the OpenSpec settings - recommended: approve it as written. (#{id.("approve")})",
             "3. [contained] SCR-001: the lookup cannot be met - recommended: keep the lookup in the controller. (#{id.("scr")})"
           ]

    assert List.last(lines) ==
             ~s|Reply "all as recommended", or give the numbers you answer differently.|

    assert length(lines) == 5
  end

  @tag scenario: "verification/FR-1120/S3"
  test "an item without a recommendation is not asked", %{tmp_dir: root} do
    base(root)
    patch(root)
    scr(root, String.replace(@scr, "Recommended: keep the lookup in the controller.\n", ""))
    commit(root, "tree")

    lines = root |> out(["--question"]) |> String.split("\n", trim: true)

    assert hd(lines) =~ "1 needs a recommendation"
    assert [numbered] = Enum.filter(lines, &(&1 =~ ~r/^\d+\. /))
    assert numbered =~ "[critical] a patch to guarded.txt"
    refute Enum.any?(lines, &(&1 =~ "SCR-001"))

    text = out(root, [])
    assert text =~ ~r/\Aneeds a recommendation \(1\)\n.*001-lookup\.md/
  end
end
