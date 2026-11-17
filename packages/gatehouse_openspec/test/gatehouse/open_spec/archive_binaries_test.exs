defmodule Gatehouse.OpenSpec.ArchiveBinariesTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ArchiveBinaries

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @change "openspec/changes/archive/2026-10-01-dock-the-gallery"

  setup %{tmp_dir: root} do
    config(root, [])
    put(root, "#{@change}/proposal.md", "## Why\n\nDock it.\n")
    put(root, "#{@change}/evidence/census.tsv", "a\t1\n")
    %{root: root}
  end

  @tag subject: "verification/FR-076/S1"
  test "archiving a screenshot is refused", %{root: root} do
    put(root, "#{@change}/evidence/after.png", "\x89PNG")
    put(root, "#{@change}/evidence/dump.txt", "text\0more")

    assert [png, dump] = root |> ArchiveBinaries.findings() |> Enum.sort_by(& &1.file)
    assert png.file == "#{@change}/evidence/after.png"
    assert png.message =~ "#{@change}/evidence/README.md"
    assert png.message =~ "revision that holds it"
    assert dump.file == "#{@change}/evidence/dump.txt"
  end

  @tag subject: "verification/FR-076/S2"
  test "a removed binary is recoverable from the revision its row names", %{root: root} do
    git_init(root)
    put(root, "#{@change}/evidence/after.png", "\x89PNG")
    commit(root, "evidence")
    {revision, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: root)
    File.rm!(Path.join(root, "#{@change}/evidence/after.png"))
    commit(root, "drop it")

    row = fn revision ->
      put(root, "#{@change}/evidence/README.md", """
      # Removed evidence

      #{@change}/evidence/after.png\t#{String.trim(revision)}\t4
      """)
    end

    row.(revision)
    assert ArchiveBinaries.findings(root) == []

    {head, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: root)
    row.(head)
    assert [finding] = ArchiveBinaries.findings(root)
    assert finding.file == "#{@change}/evidence/README.md"
    assert finding.message =~ "does not hold #{@change}/evidence/after.png"
  end

  # guards: the git listing finds what a walk of the archive finds (gates/FR-028)
  @tag subject: "verification/FR-076/S1"
  test "in a checkout, tracked, untracked and ignored binaries are refused and text passes",
       %{root: root} do
    git_init(root)
    put(root, ".gitignore", "*.log\n")
    put(root, "#{@change}/evidence/tracked.dat", "a\0b")
    put(root, "#{@change}/evidence/carriage.txt", "one\rtwo\r")
    commit(root, "archive")
    put(root, "#{@change}/evidence/untracked.dat", "c\0d")
    put(root, "#{@change}/evidence/ignored.log", "e\0f")
    put(root, "#{@change}/evidence/after.png", "\x89PNG")

    assert root |> ArchiveBinaries.findings() |> Enum.map(&Path.basename(&1.file)) |> Enum.sort() ==
             ["after.png", "ignored.log", "tracked.dat", "untracked.dat"]
  end

  test "no archive directory finds nothing", %{root: root} do
    File.rm_rf!(Path.join(root, "openspec"))
    assert ArchiveBinaries.findings(root) == []
  end
end
