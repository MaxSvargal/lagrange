defmodule Lagrange.Loop.StoresTest do
  use Lagrange.Loop.Case, async: false, reason: "writes ledger entries of a scratch repository"

  alias Gatehouse.{Events, Lessons}
  alias Lagrange.Loop.Orchestrator

  @tag scenario: "coding-loop/FR-705/S1"
  test "the shipped stores are listed with their class, writer, readers, retention and merge",
       %{tmp_dir: root} do
    {:ok, rows} =
      Gatehouse.Store.rows(root,
        config: [extensions: [Gatehouse.OpenSpec, Lagrange.Loop.Config]]
      )

    by = fn match -> Enum.find(rows, &(&1.path =~ match)) end

    assert %{class: "telemetry"} = by.("events.jsonl")
    assert %{class: "run", path: "table:ledger_entries"} = by.("ledger_entries")
    assert %{class: "truth", merge: "union"} = by.("openspec/lessons.tsv")
    assert %{class: "local"} = by.("hosts.json")

    for row <- rows, field <- [:writer, :readers, :retention, :merge] do
      assert row[field] != "", "store #{row.id} has no #{field}"
    end

    assert Gatehouse.Store.check(root, rows, sources: []) == []
  end

  @tag scenario: "coding-loop/FR-706/S1"
  test "a lane entry, a gate event and a lesson row of one task join on change, task and session",
       %{tmp_dir: dir} do
    root = repo!(dir, %{"x" => %{tasks: tasks(["1.1 One"])}}, config: "[]")
    File.write!(Lessons.ledger(root), "")

    env = %{
      "GATEHOUSE_CHANGE" => "x",
      "GATEHOUSE_TASK" => "1.1",
      "GATEHOUSE_ACTOR" => "orchestrator",
      "LAGRANGE_SESSION_ID" => "s-1"
    }

    {:ok, lane} = Orchestrator.put(root, "lane", "x-1", "lane of x", env: env, session: "s-1")
    :ok = Events.append(root, "gate", %{"step" => "format"}, env: env, source: "precommit")

    Lessons.write(Lessons.ledger(root), [
      Lessons.line(
        DateTime.utc_now(),
        "format fails",
        "agent-correction",
        1,
        "-",
        "open",
        Lessons.identity(root, env)
      )
    ])

    [event] = Events.read(root, with_test: true, kind: "gate")
    [lesson] = Lessons.read(Lessons.ledger(root))

    records = [
      %{change: lane.data["change"], task: lane.data["task"], session: lane.session},
      %{change: event["change"], task: event["task"], session: event["session"]},
      %{
        change: lesson.identity["change"],
        task: lesson.identity["task"],
        session: lesson.identity["session"]
      }
    ]

    assert Enum.group_by(records, & &1) |> Map.keys() == [
             %{change: "x", task: "1.1", session: "s-1"}
           ]

    assert Map.has_key?(lane.data, "requirement") and Map.has_key?(event, "requirement")
    assert lesson.identity["kind"] == "lesson"
  end
end
