defmodule Mix.Tasks.Lagrange.LessonsHeaderTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Lessons
  alias Gatehouse.Store.Journals
  alias Mix.Tasks.Lagrange.Lessons, as: Task

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @now ~U[2026-11-22 12:00:00Z]

  @row %{
    id: "lesson",
    path: "openspec/lessons.tsv",
    class: "truth",
    schema:
      "lesson v1: date signature source cost requirement status repo change task actor session kind",
    writer: "mix lagrange.lessons add",
    merge: "union"
  }

  @tag scenario: "coding-loop/FR-709/S1"
  test "a journal without its header fails, and one run of the command writes it keeping every row",
       %{tmp_dir: root} do
    rows = [
      Lessons.line(@now, "credo: x", "gate", 1, "-", "open", %{}),
      Lessons.line(@now, "claim: overstated", "review", 20, "-", "open", %{})
    ]

    File.mkdir_p!(Path.join(root, "openspec"))
    File.write!(Lessons.ledger(root), rows)

    File.write!(
      Path.join(root, ".gatehouse.exs"),
      inspect(stores: [@row], append_only: ["openspec/lessons.tsv"])
    )

    assert [finding] = Journals.findings(root)
    assert finding.file == "openspec/lessons.tsv"
    assert finding.message =~ "mix lagrange.lessons"

    Task.run([], root: root, dir: Path.join(root, "cache"), env: %{}, shell: Mix.Shell.Process)

    assert Journals.findings(root) == []
    assert File.read!(Lessons.ledger(root)) == "# schema: #{@row.schema}\n" <> Enum.join(rows)
    assert [_, _] = Lessons.read(Lessons.ledger(root))
  end
end
