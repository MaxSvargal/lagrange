defmodule Gatehouse.OpenSpec.NeedsPersonBranchesTest do
  # protects: mix gatehouse.needs_person lists every pending item of the base and the unlanded lanes once, from git objects (verification/FR-1119)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.PersonBranches
  alias Mix.Tasks.Gatehouse.NeedsPerson

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @today ~D[2026-11-06]
  @scr "openspec/changes/a/scr/001-x.md"

  @open_scr """
  # SCR-001: a requirement cannot be met

  Status: proposed

  Recommended: accept the proposed text.
  """

  @answered_scr """
  # SCR-001: a requirement cannot be met

  Status: accepted

  Recommended: accept the proposed text.

  ## Decision

  By: owner
  Date: 2026-11-06
  Rationale: as recommended
  """

  defp base(root) do
    git_init(root)

    put(
      root,
      ".gatehouse.exs",
      inspect(extensions: [Gatehouse.OpenSpec], openspec: [trees: ["lib"]])
    )

    change(root, "a", %{"tasks.md" => "## 1. Work\n\n- [ ] 1.1 Write the code\n"})
    put(root, "openspec/changes/a/.openspec.yaml", "status: draft\nblast_radius: contained\n")
    commit(root, "base")
  end

  defp lane(root, name, files) do
    git(root, ["checkout", "-q", "-b", name, "main"])
    for {path, body} <- files, do: put(root, path, body)
    commit(root, name)
    git(root, ~w(checkout -q main))
  end

  defp items(root), do: PersonBranches.items(root, today: @today)

  defp out(root, args), do: NeedsPerson.output(root, args, today: @today)

  @tag scenario: "verification/FR-1119/S1"
  test "an SCR written on a lane is listed with that lane", %{tmp_dir: root} do
    base(root)
    lane(root, "lane/a", %{@scr => @open_scr})

    assert [item] = items(root)
    assert item.type == "scr"
    assert item.anchor == @scr
    assert item.branches == ["lane/a"]
    assert out(root, []) =~ "lane/a"
  end

  @tag scenario: "verification/FR-1119/S2"
  test "an answer given on a lane is shown as not landed", %{tmp_dir: root} do
    base(root)
    put(root, @scr, @open_scr)
    commit(root, "scr")
    lane(root, "lane/b", %{@scr => @answered_scr})

    assert [item] = items(root)
    assert item.anchor == @scr
    assert item.branches == ["base"]
    assert item.note == "answered on lane/b, not landed"
    assert out(root, []) =~ "answered on lane/b, not landed"
  end

  @tag scenario: "verification/FR-1119/S3"
  test "one item open on the base and two lanes is listed once", %{tmp_dir: root} do
    base(root)
    put(root, "guarded.txt", "one\n")

    put(root, "openspec/changes/a/person/001-guarded.patch", """
    Recommended: apply it
    Blast-radius: critical

    diff --git a/guarded.txt b/guarded.txt
    --- a/guarded.txt
    +++ b/guarded.txt
    @@ -1 +1 @@
    -one
    +two
    """)

    commit(root, "patch")
    lane(root, "lane/a", %{"lib/a.txt" => "a\n"})
    lane(root, "lane/b", %{"lib/b.txt" => "b\n"})

    assert %{"items" => [item]} = root |> out(["--json"]) |> JSON.decode!()
    assert item["anchor"] == "openspec/changes/a/person/001-guarded.patch"
    assert item["branches"] == ["base", "lane/a", "lane/b"]
  end

  @tag scenario: "verification/FR-1119/S4"
  test "a landed lane is not read", %{tmp_dir: root} do
    base(root)
    lane(root, "lane/c", %{@scr => @open_scr})
    git(root, ~w(merge -q --ff-only lane/c))
    put(root, @scr, @answered_scr)
    commit(root, "answer")

    assert items(root) == []
    refute out(root, ["--json"]) =~ "lane/c"
  end

  @tag scenario: "verification/FR-1119/S5"
  test "the read writes no ref, index or worktree file, and reads no uncommitted file", %{
    tmp_dir: root
  } do
    base(root)
    lane(root, "lane/a", %{"lib/a.txt" => "a\n"})
    lane(root, "lane/b", %{@scr => @open_scr})
    worktree = Path.join(root, "wt-b")
    git(root, ["worktree", "add", "-q", worktree, "lane/b"])
    uncommitted = "openspec/changes/a/scr/009-uncommitted.md"
    put(worktree, uncommitted, String.replace(@open_scr, "SCR-001", "SCR-009"))

    before = snapshot(root, worktree)
    listed = items(root)
    assert snapshot(root, worktree) == before

    assert Enum.map(listed, & &1.anchor) == [@scr]
    refute Enum.any?(listed, &(&1.anchor == uncommitted))
  end

  defp snapshot(root, worktree) do
    {refs, 0} = System.cmd("git", ["for-each-ref", "--format=%(refname) %(objectname)"], cd: root)

    for dir <- [root, worktree], into: %{refs: refs} do
      {status, 0} = System.cmd("git", ~w(status --porcelain --untracked-files=all), cd: dir)
      {index, 0} = System.cmd("git", ~w(rev-parse --git-path index), cd: dir)
      {dir, {status, File.read!(Path.expand(String.trim(index), dir))}}
    end
  end
end
