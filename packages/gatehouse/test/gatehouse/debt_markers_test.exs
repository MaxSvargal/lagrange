defmodule Gatehouse.DebtMarkersTest do
  use ExUnit.Case, async: true

  alias Gatehouse.DebtMarkers

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @today ~D[2026-11-21]
  @todo "# " <> "TO" <> "DO"
  @skip "@tag :" <> "skip"
  @file_path "test/a_test.exs"

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp repo(dir, lines) do
    put(dir, "openspec/changes/fix-x/proposal.md", "## Why\n")
    put(dir, @file_path, Enum.join(lines, "\n") <> "\n")
    git(dir, ["init", "-b", "main", "-q"])
    git(dir, ["add", "-A"])
    git(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "base"])
  end

  defp edit(dir, lines), do: put(dir, @file_path, Enum.join(lines, "\n") <> "\n")

  @base [
    "defmodule ATest do",
    "  use ExUnit.Case",
    "",
    "  test \"one\" do",
    "    assert true",
    "  end",
    "end"
  ]

  defp insert(at, new), do: List.insert_at(@base, at, new)

  @tag scenario: "testing/FR-1440/S1"
  test "an unannotated skip fails naming the file, the line and the missing annotation",
       %{tmp_dir: dir} do
    repo(dir, @base)
    edit(dir, insert(3, "  " <> @skip))

    assert [finding] = DebtMarkers.findings(dir, @today)
    assert finding.file == @file_path
    assert finding.line == 4
    assert finding.blocking
    assert finding.message =~ "skip"
    assert finding.message =~ "debt: CLOSING YYYY-MM-DD"
  end

  @tag scenario: "testing/FR-1440/S2"
  test "an annotated marker, a handle closing and a quoted marker pass", %{tmp_dir: dir} do
    repo(dir, @base)

    edit(
      dir,
      @base
      |> List.insert_at(3, "  " <> @todo <> " split  debt: fix-x 2026-12-01")
      |> List.insert_at(4, "  # debt: @owner 2026-12-24")
      |> List.insert_at(5, "  " <> @skip)
      |> List.insert_at(6, "  @quoted \"" <> @todo <> " inside a string\"")
    )

    assert DebtMarkers.findings(dir, @today) == []
  end

  @tag scenario: "testing/FR-1440/S3"
  test "a closed or past annotation fails once each", %{tmp_dir: dir} do
    repo(dir, @base)

    edit(
      dir,
      @base
      |> List.insert_at(3, "  " <> @todo <> " a  debt: gone-change 2026-12-01")
      |> List.insert_at(4, "  " <> @todo <> " b  debt: fix-x 2026-11-20")
    )

    assert [unknown, past] = DebtMarkers.findings(dir, @today)
    assert unknown.line == 4
    assert unknown.message =~ "gone-change"
    assert past.line == 5
    assert past.message =~ "2026-11-20"
  end

  @tag scenario: "testing/FR-1440/S4"
  test "an old marker passes when another line of its file changes", %{tmp_dir: dir} do
    old = insert(3, "  " <> @todo <> " old")
    repo(dir, old)
    edit(dir, List.replace_at(old, 5, "    assert 1 == 1"))

    assert DebtMarkers.findings(dir, @today) == []
  end

  test "an untracked file is judged whole", %{tmp_dir: dir} do
    repo(dir, @base)
    put(dir, "test/b_test.exs", "  " <> @todo <> " new\n")

    assert [%{file: "test/b_test.exs", line: 1}] = DebtMarkers.findings(dir, @today)
  end
end
