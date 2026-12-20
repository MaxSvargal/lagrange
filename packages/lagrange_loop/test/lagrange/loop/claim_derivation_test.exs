defmodule Lagrange.Loop.ClaimDerivationTest do
  @moduledoc """
  `coding-loop/FR-402`: a change's claim holds a `path:` lock for each path
  its open tasks name and a `req:` lock for each requirement its spec
  deltas modify, remove or rename; paths conflict on a prefix, added
  requirements are not claimed.
  """
  # protects: coding-loop/FR-402, coding-loop/FR-2050, coding-loop/FR-10153
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Locks

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp change(root, name, tasks, spec \\ nil) do
    dir = Path.join([root, "openspec", "changes", name])
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "tasks.md"), "## 1. Work\n\n" <> tasks)

    if spec do
      File.mkdir_p!(Path.join([dir, "specs", "verification"]))
      File.write!(Path.join([dir, "specs", "verification", "spec.md"]), spec)
    end

    name
  end

  defp requirement(section, id),
    do: """
    ## #{section} Requirements

    ### Requirement: `#{id}` - a requirement

    Text SHALL hold.

    #### Scenario: one {##{id}/S1}
    - **WHEN** it runs
    - **THEN** it holds
    """

  @tag scenario: "coding-loop/FR-402/S1"
  @tag subject: "coding-loop/FR-402/S1/two-changes-on-one-file"
  test "a task's file and another task's directory conflict, naming both paths", %{tmp_dir: root} do
    a = change(root, "a", "- [ ] 1.1 Edit `packages/lagrange_loop/lib/lagrange/loop/locks.ex`.\n")
    b = change(root, "b", "- [ ] 1.1 Edit `packages/lagrange_loop/lib/lagrange/loop` modules.\n")

    assert "path:packages/lagrange_loop/lib/lagrange/loop/locks.ex" in Locks.claim(root, a)

    assert {lock, "lane/b"} =
             Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}])

    assert lock =~ "path:packages/lagrange_loop/lib/lagrange/loop/locks.ex"
    assert lock =~ "path:packages/lagrange_loop/lib/lagrange/loop"
    assert Locks.describe(lock) =~ "packages/lagrange_loop/lib/lagrange/loop/locks.ex"
  end

  @tag scenario: "coding-loop/FR-402/S2"
  @tag subject: "coding-loop/FR-402/S2/two-changes-modify-one-requirement"
  test "two changes modifying one requirement conflict on its req lock", %{tmp_dir: root} do
    a =
      change(
        root,
        "a",
        "- [ ] 1.1 Edit `ops/a.ex`.\n",
        requirement("MODIFIED", "verification/FR-005")
      )

    b =
      change(
        root,
        "b",
        "- [ ] 1.1 Edit `ops/b.ex`.\n",
        requirement("MODIFIED", "verification/FR-005")
      )

    assert {"req:verification/FR-005", "lane/b"} =
             Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}])
  end

  @tag scenario: "coding-loop/FR-402/S3"
  @tag subject: "coding-loop/FR-402/S3/added-requirements-do-not-conflict"
  test "changes that only add requirements on disjoint paths do not conflict", %{tmp_dir: root} do
    a =
      change(
        root,
        "a",
        "- [ ] 1.1 Edit `ops/a.ex`.\n",
        requirement("ADDED", "fixture-verification/FR-9001")
      )

    b =
      change(
        root,
        "b",
        "- [ ] 1.1 Edit `ops/b.ex`.\n- [x] 1.2 Edit `ops/a.ex`.\n",
        requirement("ADDED", "fixture-verification/FR-9002")
      )

    refute Enum.any?(Locks.claim(root, a), &String.starts_with?(&1, "req:"))
    assert Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}]) == nil
  end

  defp repo!(root, attributes, files) do
    {_, 0} = System.cmd("git", ["-C", root, "init", "-q"])
    File.write!(Path.join(root, ".gitattributes"), attributes)

    for file <- files do
      File.mkdir_p!(Path.dirname(Path.join(root, file)))
      File.write!(Path.join(root, file), "| row |\n")
    end

    root
  end

  @log "docs/agents/measurements.md"

  @tag scenario: "coding-loop/FR-2050/S1"
  @tag subject: "coding-loop/FR-2050/S1/a-union-log-is-not-locked"
  test "a file the repository merges by union takes no path lock", %{tmp_dir: root} do
    repo!(root, "#{@log} merge=union\n", [@log])
    a = change(root, "a", "- [ ] 1.1 Append a row to `#{@log}`.\n")

    refute "path:#{@log}" in Locks.claim(root, a)
  end

  @tag scenario: "coding-loop/FR-2050/S2"
  @tag subject: "coding-loop/FR-2050/S2/two-changes-append-to-one-union-log"
  test "two changes naming one union log do not conflict; a text file still does",
       %{tmp_dir: root} do
    repo!(root, "#{@log} merge=union\nlib/a.ex merge=text\n", [@log, "lib/a.ex"])
    a = change(root, "a", "- [ ] 1.1 Append a row to `#{@log}`.\n")
    b = change(root, "b", "- [ ] 1.1 Append a row to `#{@log}`.\n")
    c = change(root, "c", "- [ ] 1.1 Edit `lib/a.ex`.\n")
    d = change(root, "d", "- [ ] 1.1 Edit `lib/a.ex`.\n")

    assert Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}]) == nil

    assert {"path:lib/a.ex", "lane/d"} =
             Locks.conflict(Locks.claim(root, c), [{"lane/d", Locks.claim(root, d)}])
  end

  @tag subject: "Lagrange.Loop.Locks.claims/2"
  test "the claims of many changes read together equal each change's own claim",
       %{tmp_dir: root} do
    repo!(root, "#{@log} merge=union\nlib/a.ex merge=text\n", [@log, "lib/a.ex"])
    a = change(root, "a", "- [ ] 1.1 Append a row to `#{@log}`.\n")
    c = change(root, "c", "- [ ] 1.1 Edit `lib/a.ex` and `#{@log}`.\n")

    assert Locks.claims(root, [a, c]) == %{a => Locks.claim(root, a), c => Locks.claim(root, c)}
    assert Locks.claims(root, [a, c])[c] == ["path:lib/a.ex"]
  end

  @tag scenario: "coding-loop/FR-2050/S3"
  @tag subject: "coding-loop/FR-2050/S3/a-directory-and-a-missing-file-keep-their-locks"
  test "a directory and a missing file under a union pattern keep their path locks",
       %{tmp_dir: root} do
    repo!(root, "docs/** merge=union\n", [@log])
    e = change(root, "e", "- [ ] 1.1 Edit the files of `docs/agents/runbooks`.\n")
    f = change(root, "f", "- [ ] 1.1 Write `docs/agents/runbooks/new.md`.\n")

    assert "path:docs/agents/runbooks" in Locks.claim(root, e)
    assert "path:docs/agents/runbooks/new.md" in Locks.claim(root, f)

    assert {lock, "lane/f"} =
             Locks.conflict(Locks.claim(root, e), [{"lane/f", Locks.claim(root, f)}])

    assert lock =~ "path:docs/agents/runbooks"
  end

  defp root_dirs!(root, dirs), do: for(d <- dirs, do: File.mkdir_p!(Path.join(root, d)))

  @tag scenario: "coding-loop/FR-10153/S1"
  @tag subject: "coding-loop/FR-10153/S1/change-relative-paths-do-not-collide"
  test "a path outside the root's entries claims the change's own file", %{tmp_dir: root} do
    root_dirs!(root, ["lib", "docs"])
    tasks = "- [ ] 1.1 Write the SCR under `scr/` and cite `notes/legal-sources.md`.\n"
    a = change(root, "24-a", tasks)
    b = change(root, "25-b", tasks)

    assert "path:openspec/changes/24-a/scr" in Locks.claim(root, a)
    assert "path:openspec/changes/24-a/notes/legal-sources.md" in Locks.claim(root, a)
    refute "path:scr" in Locks.claim(root, a)
    assert Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}]) == nil
  end

  @tag scenario: "coding-loop/FR-10153/S2"
  @tag subject: "coding-loop/FR-10153/S2/a-glob-claims-its-directory"
  test "a glob claims the directory before its wildcard", %{tmp_dir: root} do
    root_dirs!(root, ["lib"])
    a = change(root, "a", "- [ ] 1.1 Edit `lib/resher/purchasing/**`.\n")
    b = change(root, "b", "- [ ] 1.1 Edit `lib/resher/purchasing/order.ex`.\n")

    assert "path:lib/resher/purchasing" in Locks.claim(root, a)

    assert {lock, "lane/b"} =
             Locks.conflict(Locks.claim(root, a), [{"lane/b", Locks.claim(root, b)}])

    assert lock =~ "path:lib/resher/purchasing/order.ex"
  end
end
