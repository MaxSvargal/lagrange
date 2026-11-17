defmodule Lagrange.Loop.GateSpendTest do
  # protects: coding-loop/FR-527, once per UTC day the watch records the day
  # before's gate time by outcome and the coder turns that made no edit, and
  # `status` prints the share of gate time that was not green.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Repo, Status, Watch}
  alias Lagrange.Loop.Store.Event
  require Ash.Query

  @now ~U[2026-11-18 03:00:00Z]
  @hour 3_600_000

  # An event of `kind` recorded at noon of the day before `@now`.
  defp yesterday!(root, kind, data) do
    e =
      Ash.create!(Event, %{repo_root: root, change: "c", kind: kind, data: data}, action: :record)

    Repo.query!("update events set inserted_at = $1 where seq = $2", [
      ~U[2026-11-17 12:00:00Z],
      e.seq
    ])
  end

  defp gate!(root, outcome, hours, exit),
    do:
      yesterday!(root, "gate_run", %{
        "gate" => "precommit",
        "exit" => exit,
        "duration_ms" => hours * @hour,
        "outcome" => outcome
      })

  defp spends(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "gate_spend")
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-527/S1"
  test "one day's figures", %{dir: dir} do
    root = repo!(dir, %{})
    gate!(root, "green", 2, 0)
    gate!(root, "red_agent", 3, 1)
    gate!(root, "red_person", 1, 1)
    gate!(root, "capped", 1, 75)

    for edited <- [true, false, false, false],
        do:
          yesterday!(root, "turn", %{"role" => "coder", "edited" => edited, "wall_ms" => 60_000})

    Watch.gate_spend(root, @now)

    assert [%{data: data}] = spends(root)
    assert data["day"] == "2026-11-17"
    assert data["outcomes"]["green"]["wall_ms"] == 2 * @hour
    assert data["outcomes"]["red_agent"]["wall_ms"] == 3 * @hour
    assert data["outcomes"]["red_person"]["wall_ms"] == 1 * @hour
    assert data["outcomes"]["capped"]["wall_ms"] == 1 * @hour
    assert %{"turns" => 4, "no_edit" => 3} = data

    line = Status.report(root)
    assert line =~ "71% of gate time not green"
    assert line =~ "75% of 4 coder turns made no edit"
    assert line =~ "red_agent 3.0 h"
  end

  @tag scenario: "coding-loop/FR-527/S2"
  test "once per day", %{dir: dir} do
    root = repo!(dir, %{})
    gate!(root, "green", 1, 0)

    Watch.gate_spend(root, @now)
    Watch.gate_spend(root, DateTime.add(@now, 3600, :second))

    assert [_] = spends(root)
  end

  @tag scenario: "coding-loop/FR-527/S3"
  test "events from before this change count by their exit", %{dir: dir} do
    root = repo!(dir, %{})

    for {exit, hours} <- [{0, 1}, {1, 2}, {75, 4}],
        do:
          yesterday!(root, "gate_run", %{
            "gate" => "precommit",
            "exit" => exit,
            "duration_ms" => hours * @hour
          })

    Watch.gate_spend(root, @now)

    assert [%{data: %{"outcomes" => outcomes}}] = spends(root)
    assert outcomes["green"] == %{"runs" => 1, "wall_ms" => 1 * @hour}
    assert outcomes["red_agent"] == %{"runs" => 1, "wall_ms" => 2 * @hour}
    assert outcomes["capped"] == %{"runs" => 1, "wall_ms" => 4 * @hour}
  end

  test "the figures are a pure function of the day's events" do
    events = [
      %{kind: "gate_run", data: %{"exit" => 1, "duration_ms" => 5}},
      %{kind: "turn", data: %{"role" => "reviewer", "edited" => false, "wall_ms" => 9}},
      %{kind: "turn", data: %{"role" => "coder", "edited" => true, "wall_ms" => 3}}
    ]

    assert %{"turns" => 1, "no_edit" => 0, "turns_wall_ms" => 3} = Status.gate_spend(events)
  end
end
