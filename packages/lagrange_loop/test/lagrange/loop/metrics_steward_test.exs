defmodule Lagrange.Loop.MetricsStewardTest do
  # protects: coding-loop/FR-369 metrics shows per day the asks raised and
  # the age of those still open, the minutes a red verdict stood with
  # nothing queued or running, and the share of runs no person or
  # orchestrator touched.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Repo, Status, Verdicts}
  alias Lagrange.Loop.Store.Event

  @now ~U[2026-11-10 23:00:00Z]

  defp at(time), do: "2026-11-10T#{time}:00Z"

  defp row!(stream, fields), do: :ok = Verdicts.append(stream, Map.put(fields, "repo", "product"))

  defp ask!(stream, run, time),
    do: row!(stream, %{"row" => "ask", "id" => "ask:#{run}", "run" => run, "at" => at(time)})

  defp closed!(stream, run, time),
    do:
      row!(stream, %{"row" => "closed", "id" => "closed:#{run}", "run" => run, "at" => at(time)})

  defp answered!(root, run, data) do
    e =
      Ash.create!(
        Event,
        %{repo_root: root, task_run_id: run, kind: "answered", data: data},
        action: :record
      )

    Repo.query!("update events set inserted_at = $1 where seq = $2", [@now, e.seq])
  end

  defp steward_answer!(stream, run) do
    row!(stream, %{
      "row" => "steward",
      "id" => "steward:asks:ask:#{run}:1/result",
      "phase" => "result",
      "trigger" => "ask:#{run}",
      "action" => "answer",
      "what" => "ok: answered",
      "acted_by" => "steward",
      "at" => at("12:00")
    })
  end

  # Ten closed runs, three of them touched (two person answers and an
  # orchestrator row), seven by rules and the steward alone; twelve asks, three
  # open at 23:00 aged 2, 5 and 9 hours; a red prepush at 03:00 whose rerun
  # was queued at 03:40, started at 03:55 and went green at 04:20.
  defp day!(root, stream) do
    runs = for _ <- 1..12, do: Ecto.UUID.generate()
    {closed, open} = Enum.split(runs, 9)
    extra = Ecto.UUID.generate()

    for {run, i} <- Enum.with_index(closed), do: ask!(stream, run, "0#{i}:10")
    for {run, time} <- Enum.zip(open, ["14:00", "18:00", "21:00"]), do: ask!(stream, run, time)
    for run <- closed ++ [extra], do: closed!(stream, run, "10:00")

    [p1, p2, o1, r1, r2, s1, s2, s3, u1] = closed
    answered!(root, p1, %{"answer" => "yes"})
    answered!(root, p2, %{"answer" => "no"})
    row!(stream, %{"row" => "note", "id" => "note:#{o1}", "run" => o1, "by" => "orchestrator"})

    for run <- [r1, r2] do
      row!(stream, %{
        "row" => "rule_answer",
        "id" => "rule_answer:#{run}",
        "run" => run,
        "answered_by" => "rule:bring-base"
      })

      answered!(root, run, %{"answer" => "merged", "answered_by" => "rule:bring-base"})
    end

    for run <- [s1, s2, s3] do
      steward_answer!(stream, run)
      answered!(root, run, %{"answer" => "continue"})
    end

    _ = u1

    red = "prepush:#{String.duplicate("a", 40)}:r1"

    row!(stream, %{
      "row" => "verdict",
      "id" => red,
      "run" => red,
      "gate" => "prepush",
      "status" => "red",
      "started_at" => at("02:30"),
      "ended_at" => at("03:00")
    })

    row!(stream, %{
      "row" => "classified",
      "id" => red <> "/classified",
      "of" => red,
      "gate" => "prepush",
      "class" => "load",
      "at" => at("03:40")
    })

    rerun = "prepush:#{String.duplicate("a", 40)}:r2"

    row!(stream, %{
      "row" => "verdict",
      "id" => rerun,
      "run" => rerun,
      "gate" => "prepush",
      "status" => "green",
      "rerun_of" => red,
      "started_at" => at("03:55"),
      "ended_at" => at("04:20")
    })
  end

  @tag scenario: "coding-loop/FR-369/S1"
  test "a day's asks, red idle minutes and untouched share", %{dir: dir} do
    root = repo!(dir, %{})
    stream = Path.join(dir, "verdicts/stream.jsonl")
    day!(root, stream)

    assert [day, _total] = Status.metrics(root, 1, @now, stream: stream)

    assert Map.take(day, ~w(asks ask_age_median_hours ask_age_max_hours red_idle_minutes)) == %{
             "asks" => 12,
             "ask_age_median_hours" => 5.0,
             "ask_age_max_hours" => 9.0,
             "red_idle_minutes" => 40
           }

    assert day["untouched_share"] == 0.7
  end

  test "a red with nothing queued stands idle until its green", %{dir: dir} do
    root = repo!(dir, %{})
    stream = Path.join(dir, "verdicts/stream.jsonl")

    row!(stream, %{
      "row" => "verdict",
      "id" => "prepush:b:r1",
      "run" => "prepush:b:r1",
      "gate" => "prepush",
      "status" => "red",
      "ended_at" => at("05:00")
    })

    row!(stream, %{
      "row" => "verdict",
      "id" => "prepush:c:r1",
      "run" => "prepush:c:r1",
      "gate" => "prepush",
      "status" => "green",
      "started_at" => at("06:00"),
      "ended_at" => at("06:30")
    })

    assert [day, total] = Status.metrics(root, 1, @now, stream: stream)
    assert day["red_idle_minutes"] == 60
    assert {day["asks"], day["untouched_share"]} == {0, nil}
    assert total["red_idle_minutes"] == 60
  end

  # The verdict writer (`lagrange-verdict`) writes every key, an unknown time
  # as "": dev1's stream held 112 verdicts with `started_at` "" and 152
  # started rows with `ended_at` "", and metrics raised on them.
  test "an empty time is no time", %{dir: dir} do
    root = repo!(dir, %{})
    stream = Path.join(dir, "verdicts/stream.jsonl")

    row!(stream, %{
      "row" => "verdict",
      "id" => "prepush:b:r1",
      "run" => "prepush:b:r1",
      "gate" => "prepush",
      "status" => "red",
      "started_at" => "",
      "ended_at" => at("05:00")
    })

    row!(stream, %{
      "row" => "started",
      "id" => "prepush:c:r1/started",
      "run" => "prepush:c:r1",
      "gate" => "prepush",
      "started_at" => at("06:00"),
      "ended_at" => ""
    })

    row!(stream, %{"row" => "ask", "id" => "ask:y", "run" => "y", "at" => ""})

    assert [day, _total] = Status.metrics(root, 1, @now, stream: stream)
    assert day["red_idle_minutes"] == 60
    assert day["asks"] == 0
  end

  test "rows of another repository are not counted", %{dir: dir} do
    root = repo!(dir, %{})
    stream = Path.join(dir, "verdicts/stream.jsonl")

    :ok =
      Verdicts.append(stream, %{
        "row" => "ask",
        "id" => "ask:x",
        "run" => "x",
        "repo" => "other",
        "at" => at("08:00")
      })

    assert [%{"asks" => 0}, _] = Status.metrics(root, 1, @now, stream: stream)
  end
end
