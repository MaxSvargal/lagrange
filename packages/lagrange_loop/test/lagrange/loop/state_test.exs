defmodule Lagrange.Loop.StateTest do
  # protects: coding-loop/FR-228 each kind of orchestration state has one
  # class, one home and one schema, and every writer has a row.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.State

  @moduletag tmp_dir: true

  defp skill!(dir, text) do
    skill = Path.join(dir, "skill")
    File.mkdir_p!(Path.join(skill, "references"))
    File.write!(Path.join(skill, "SKILL.md"), text)
    skill
  end

  defp table!(dir, extra) do
    path = Path.join(dir, "state_classes.tsv")
    File.write!(path, File.read!(State.table()) <> extra)
    path
  end

  @tag scenario: "coding-loop/FR-228/S1"
  test "the table is printed" do
    rows = State.rows()

    classes = rows |> Enum.map(& &1.class) |> Enum.uniq()
    assert ~w(truth run preference view) -- classes == []
    assert classes -- State.classes() == []

    for row <- rows, column <- [:lifetime, :reader, :home, :schema] do
      assert row[column] not in [nil, ""], "#{row.kind} has no #{column}"
    end

    output = capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["state", "classes"]) end)
    for class <- classes, do: assert(output =~ class)
    assert State.check(rows) == []
  end

  @tag scenario: "coding-loop/FR-228/S2"
  test "a writer with no class is named", %{tmp_dir: dir} do
    skill = skill!(dir, "Record it with `ledger put queue-note KEY TEXT`.\n")

    assert [failure] = State.check(State.rows(), skill)
    assert failure =~ "queue-note"
    assert failure =~ "SKILL.md"

    row =
      "queue-note\trun\tuntil archived\tthe orchestrators\tloop store\tledger entry\tledger put queue-note\n"

    assert State.check(State.rows(table!(dir, row)), skill) == []
  end

  @tag scenario: "coding-loop/FR-228/S3"
  test "run state outside the store is refused", %{tmp_dir: dir} do
    rows =
      for row <- State.rows(),
          do: if(row.kind == "decision", do: %{row | home: "~/.claude/orchestrator"}, else: row)

    assert [failure] = State.check(rows, skill!(dir, ""))
    assert failure =~ "decision"
    assert failure =~ "~/.claude/orchestrator"
  end

  test "an unknown state command prints the usage" do
    assert_raise Mix.Error, ~r/state classes \| state check/, fn ->
      Mix.Tasks.Lagrange.Loop.run(["state", "nope"])
    end
  end
end
