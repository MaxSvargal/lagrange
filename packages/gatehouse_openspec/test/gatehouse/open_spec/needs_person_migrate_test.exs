defmodule Gatehouse.OpenSpec.NeedsPersonMigrateTest do
  # protects: one command moves old SCR statuses, patches and task markers to the person-file layout, and a second run changes nothing (verification/FR-1122)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{PersonQueue, ScrStatus}
  alias Mix.Tasks.Gatehouse.NeedsPerson

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @today ~D[2026-11-06]
  @dir "openspec/changes/a"

  @decided """
  # SCR-001: a fresh branch skips its first commit

  Status: decided
  Decision: accepted as proposed (owner, 2025-03-14); see `## Decision`.

  ## Trigger

  Signature: contradiction

  ## Decision

  Decided 2025-03-14: accepted as proposed. The text narrows to the
  design: the three steps skip on the base branch.
  """

  @free """
  # SCR-002: the platform has no magic-link sign-in

  Status: accepted by the orchestrator as reviewer, 2025-03-14. Applied to
  `specs/accounts/spec.md`.

  ## Trigger

  Signature: contradiction
  """

  @none """
  # SCR-003: a lookup cannot be met

  Recommended: keep the lookup in the controller.

  ## Trigger

  Signature: repeat-gap
  """

  @anonymous """
  # SCR-004: a name nobody signed

  Status: decided
  Decision: accepted as proposed.

  ## Trigger

  Signature: contradiction
  """

  @patch """
  Recommended: apply it as written

  diff --git a/.gatehouse.exs b/.gatehouse.exs
  --- a/.gatehouse.exs
  +++ b/.gatehouse.exs
  @@ -1 +1 @@
  -[]
  +[base: "main"]
  """

  @tasks """
  ## 4. Land

  - [x] 4.1 Land the brief
    Needs-person: apply `patches/gatehouse-brief.patch`
  - [ ] 4.2 (attended) Sign the `gh` CLI in on the host
  """

  defp tree(root) do
    git_init(root)

    put(
      root,
      ".gatehouse.exs",
      inspect(extensions: [Gatehouse.OpenSpec], openspec: [trees: ["lib"]])
    )

    change(root, "a", %{
      "scr/001-decided.md" => @decided,
      "scr/002-free.md" => @free,
      "scr/003-none.md" => @none,
      "scr/004-anonymous.md" => @anonymous,
      "patches/gatehouse-brief.patch" => @patch,
      "design.md" => "## Decisions\n\nThe brief waits in `patches/gatehouse-brief.patch`.\n",
      "tasks.md" => @tasks
    })

    commit(root, "tree")
  end

  defp migrate(root, args \\ ["--write"]),
    do: NeedsPerson.output(root, ["--migrate" | args], today: @today)

  defp read(root, path), do: File.read!(Path.join([root, @dir, path]))

  defp status(root) do
    {out, 0} = System.cmd("git", ~w(status --porcelain --untracked-files=all), cd: root)
    out
  end

  @tag scenario: "verification/FR-1122/S1"
  test "decided becomes accepted", %{tmp_dir: root} do
    tree(root)
    migrate(root)
    text = read(root, "scr/001-decided.md")

    assert ScrStatus.status(text) == {:ok, "accepted"}
    refute text =~ "Decision: accepted"
    assert %{"By" => "owner", "Date" => "2025-03-14"} = ScrStatus.decision(text)

    assert text =~
             "Rationale: Decided 2025-03-14: accepted as proposed. The text narrows to the\ndesign"

    assert ScrStatus.problems(text) == []
  end

  @tag scenario: "verification/FR-1122/S2"
  test "a free-text status", %{tmp_dir: root} do
    tree(root)
    migrate(root)
    text = read(root, "scr/002-free.md")

    assert ScrStatus.status(text) == {:ok, "accepted"}
    assert text =~ ~r/^Status: accepted\n\n## Trigger/m

    assert %{"By" => "the orchestrator as reviewer", "Date" => "2025-03-14"} =
             ScrStatus.decision(text)

    assert ScrStatus.problems(text) == []
  end

  @tag scenario: "verification/FR-1122/S3"
  test "no status at all", %{tmp_dir: root} do
    tree(root)
    migrate(root)

    assert read(root, "scr/003-none.md") ==
             String.replace(@none, "met\n\n", "met\n\nStatus: proposed\n\n", global: false)
  end

  @tag scenario: "verification/FR-1122/S4"
  test "a patch moves with its references", %{tmp_dir: root} do
    tree(root)
    migrate(root)

    refute File.exists?(Path.join([root, @dir, "patches/gatehouse-brief.patch"]))
    moved = read(root, "person/001-gatehouse-brief.patch")
    assert moved =~ ~r/\ARecommended: apply it as written\nBlast-radius: coupled\n\ndiff --git/

    assert read(root, "tasks.md") =~
             "- [x] 4.1 Land the brief\n  {person: person/001-gatehouse-brief.patch}\n"

    assert read(root, "tasks.md") =~
             "- [ ] 4.2 {person: person/002-sign-the-gh-cli-in-on.md} Sign the `gh` CLI in on the host"

    assert read(root, "person/002-sign-the-gh-cli-in-on.md") =~ "Recommended: none\n"

    {named, _} =
      System.cmd("git", ["grep", "-l", "patches/gatehouse-brief.patch", "--", @dir], cd: root)

    assert named == ""

    assert Gatehouse.OpenSpec.PersonFiles.findings(root) == []

    assert Enum.any?(
             PersonQueue.items(root, scope: :changes),
             &(&1.type == "approve" and &1.reason =~ "edits the OpenSpec settings")
           )
  end

  @tag scenario: "verification/FR-1122/S5"
  test "a dry run and a second run", %{tmp_dir: root} do
    tree(root)
    {head, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: root)

    dry = migrate(root, [])
    assert status(root) == ""
    assert {head, 0} == System.cmd("git", ~w(rev-parse HEAD), cd: root)
    assert dry =~ "decided -> accepted: #{@dir}/scr/001-decided.md"
    assert dry =~ "none -> proposed: #{@dir}/scr/003-none.md"

    assert dry =~
             "move #{@dir}/patches/gatehouse-brief.patch -> #{@dir}/person/001-gatehouse-brief.patch"

    assert dry =~ "write the person action: #{@dir}/person/002-sign-the-gh-cli-in-on.md"
    assert dry =~ "needs a person: #{@dir}/scr/004-anonymous.md"
    assert dry =~ "needs a recommendation: #{@dir}/person/002-sign-the-gh-cli-in-on.md"

    migrate(root)
    assert status(root) == ""
    {first, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: root)

    assert migrate(root) == "nothing to migrate"
    assert status(root) == ""
    assert {first, 0} == System.cmd("git", ~w(rev-parse HEAD), cd: root)
  end

  test "a dotted task number keeps its dot when its marker is rewritten", %{tmp_dir: root} do
    git_init(root)
    config(root, trees: ["lib"])
    change(root, "a", %{"tasks.md" => "## 1. Work\n\n- [ ] 1.2. (attended) Rotate the key\n"})
    commit(root, "tree")
    migrate(root)

    assert read(root, "tasks.md") ==
             "## 1. Work\n\n- [ ] 1.2. {person: person/001-rotate-the-key.md} Rotate the key\n"
  end
end
