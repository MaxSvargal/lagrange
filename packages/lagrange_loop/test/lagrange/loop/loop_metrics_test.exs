defmodule Lagrange.Loop.LoopMetricsTest do
  # protects: coding-loop/FR-275 metrics prints the loop's autonomy per UTC
  # day, and a manual command counts as an intervention.
  # protects: coding-loop/FR-314 metrics counts refused starts and crashed loops.
  # protects: coding-loop/FR-484 metrics --by-change gives a row per change.
  # protects: coding-loop/FR-562 metrics shows the seat's coding share and idle
  # slot-minutes by one cause each.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Inbox, Repo, Status}
  alias Lagrange.Loop.Store.Event

  defp event!(root, kind, at, data) do
    e = Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)
    Repo.query!("update events set inserted_at = $1 where seq = $2", [at, e.seq])
  end

  defp stall!(root, from, to) do
    item =
      Inbox.open(root, %{
        kind: "stall",
        addressee: "orchestrator",
        reason: "idle",
        key: "stall:" <> DateTime.to_iso8601(from),
        data: %{"since" => DateTime.to_iso8601(from)}
      })

    Repo.query!("update items set closed_at = $1 where id = $2", [to, Ecto.UUID.dump!(item.id)])
  end

  defp said do
    receive do
      {:mix_shell, :info, [text]} -> [text | said()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-275/S1"
  test "a day's figures", %{dir: dir} do
    root = repo!(dir, %{})
    stall!(root, ~U[2026-11-10 02:00:00Z], ~U[2026-11-10 05:30:00Z])
    event!(root, "base_red", ~U[2026-11-10 22:00:00Z], %{"sha" => "abc", "why" => "x"})
    event!(root, "orphaned", ~U[2026-11-10 10:00:00Z], %{"unit" => "lagrange-loop-1"})
    event!(root, "orphaned", ~U[2026-11-10 11:00:00Z], %{"owner" => "123"})
    event!(root, "intervention", ~U[2026-11-10 12:00:00Z], %{"command" => "resume"})

    assert [day, total] = Status.health_metrics(root, 1, ~U[2026-11-10 23:00:00Z])

    assert day == %{
             "day" => "2026-11-10",
             "idle_hours" => 3.5,
             "idle_parked_minutes" => 0,
             "red_hours" => 1.0,
             "failed_units" => 1,
             "parked" => 0,
             "interventions" => 1,
             "oom_killed" => 0,
             "refused" => 0,
             "crashed" => 0,
             "unattended" => false,
             "wait" => nil,
             "tools_per_message" => nil,
             "cache_per_task" => nil,
             "misses" => [],
             "checkout_lag_commits" => 0,
             "checkout_lag_hours" => 0.0
           }

    assert total["day"] == "total"
  end

  @tag scenario: "coding-loop/FR-275/S2"
  test "a period over midnight is split", %{dir: dir} do
    root = repo!(dir, %{})
    stall!(root, ~U[2026-11-09 23:00:00Z], ~U[2026-11-10 01:00:00Z])

    assert [one, two, total] = Status.health_metrics(root, 2, ~U[2026-11-10 12:00:00Z])
    assert {one["day"], one["idle_hours"]} == {"2026-11-09", 1.0}
    assert {two["day"], two["idle_hours"]} == {"2026-11-10", 1.0}
    assert total["idle_hours"] == 2.0
  end

  @tag scenario: "coding-loop/FR-275/S3"
  test "a manual command counts", %{dir: dir} do
    root = repo!(dir, %{})
    LagrangeTestKit.Shell.capture()

    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["resume"]) end)

    assert [%{data: %{"command" => "resume"}}] =
             Event
             |> Ash.Query.for_read(:in_repo, %{repo_root: root})
             |> Ash.read!()
             |> Enum.filter(&(&1.kind == "intervention"))

    said()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "1", "--json"]) end)
    assert [json] = said()
    assert [%{"interventions" => 1, "unattended" => false}, _total] = JSON.decode!(json)
  end

  test "a day with nothing to report is unattended", %{dir: dir} do
    root = repo!(dir, %{})

    assert [%{"unattended" => true}, _] =
             Status.health_metrics(root, 1, ~U[2026-11-10 12:00:00Z])
  end

  defp refusals!(root) do
    event!(root, "refused_start", ~U[2026-11-10 08:00:00Z], %{"reasons" => ["no"]})
    event!(root, "refused_start", ~U[2026-11-10 09:00:00Z], %{"reasons" => ["no"]})
    event!(root, "crashed", ~U[2026-11-10 10:00:00Z], %{"reason" => "exit 1"})
    event!(root <> "-other", "refused_start", ~U[2026-11-10 08:30:00Z], %{"reasons" => ["no"]})
  end

  @tag scenario: "coding-loop/FR-314/S1"
  test "a day of refusals and a crash", %{dir: dir} do
    root = repo!(dir, %{})
    refusals!(root)

    assert [day, total] = Status.health_metrics(root, 1, ~U[2026-11-10 23:00:00Z])
    assert {day["refused"], day["crashed"], day["idle_hours"]} == {2, 1, 0.0}
    assert day["unattended"] == false
    assert {total["refused"], total["crashed"]} == {2, 1}
  end

  @tag scenario: "coding-loop/FR-314/S2"
  test "the printed line names both", %{dir: dir} do
    root = repo!(dir, %{})
    date = Date.utc_today()
    today = DateTime.new!(date, ~T[00:00:01], "Etc/UTC")
    event!(root, "refused_start", today, %{"reasons" => ["no"]})
    event!(root, "refused_start", today, %{"reasons" => ["no"]})
    event!(root, "crashed", today, %{"reason" => "exit 1"})
    LagrangeTestKit.Shell.capture()

    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "2"]) end)
    lines = said()
    day = Date.to_iso8601(date)
    before = Date.to_iso8601(Date.add(date, -1))

    assert [line] = Enum.filter(lines, &String.starts_with?(&1, day))
    assert line =~ "refused 2  crashed 1"
    refute line =~ "unattended"
    assert [quiet] = Enum.filter(lines, &String.starts_with?(&1, before))
    assert quiet =~ "refused 0  crashed 0"
    assert quiet =~ "unattended"

    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "2", "--json"]) end)
    assert [json] = said()

    assert [%{"refused" => 0, "crashed" => 0}, %{"refused" => 2, "crashed" => 1}, _total] =
             JSON.decode!(json)
  end

  @tag scenario: "coding-loop/FR-482/S3"
  test "a day's wait and batching against the targets", %{dir: dir} do
    root = repo!(dir, %{})
    date = Date.utc_today()
    today = DateTime.new!(date, ~T[00:00:01], "Etc/UTC")

    for {wall, wait, calls, messages} <- [{10_000, 6000, 4, 4}, {30_000, 18_000, 6, 4}] do
      event!(root, "turn", today, %{
        "role" => "coder",
        "wall_ms" => wall,
        "tool_wait_ms" => wait,
        "tool_calls" => calls,
        "tool_messages" => messages
      })
    end

    # An older turn holds neither figure: it is left out, not read as zero.
    event!(root, "turn", today, %{"role" => "coder", "wall_ms" => 50_000, "tool_calls" => 9})
    for read <- [100_000, 300_000], do: event!(root, "closed", today, %{"cache_read" => read})
    LagrangeTestKit.Shell.capture()

    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "1", "--json"]) end)
    assert [json] = said()
    assert [day, total] = JSON.decode!(json)

    for row <- [day, total] do
      assert {row["wait"], row["tools_per_message"], row["cache_per_task"]} ==
               {60.0, 1.25, 200_000}

      assert row["misses"] == ["wait", "tools/msg"]
    end

    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "1"]) end)

    assert [line] =
             Enum.filter(said(), &String.starts_with?(&1, Date.to_iso8601(date)))

    assert line =~ "wait 60.0%!  tools/msg 1.25!  cache/task 200000"
  end

  @tag scenario: "coding-loop/FR-484/S2"
  test "a row per change", %{dir: dir} do
    root = repo!(dir, %{})
    today = DateTime.new!(Date.utc_today(), ~T[00:00:01], "Etc/UTC")

    turn = fn change, calls, messages, polls ->
      e =
        Ash.create!(
          Event,
          %{
            repo_root: root,
            change: change,
            kind: "turn",
            data: %{
              "role" => "coder",
              "tool_calls" => calls,
              "tool_messages" => messages,
              "refused_waits" => 0,
              "polls" => polls
            }
          },
          action: :record
        )

      Repo.query!("update events set inserted_at = $1 where seq = $2", [today, e.seq])
    end

    turn.("a", 4, 3, 0)
    turn.("a", 2, 1, 0)
    turn.("b", 4, 4, 2)
    LagrangeTestKit.Shell.capture()

    File.cd!(root, fn ->
      Mix.Tasks.Lagrange.Loop.run(["metrics", "--by-change", "--days", "1", "--json"])
    end)

    assert [json] = said()
    assert [a, b] = JSON.decode!(json)

    assert {a["change"], a["turns"], a["tools_per_message"], a["polls"], a["misses"]} ==
             {"a", 2, 1.5, 0, []}

    assert {b["change"], b["tools_per_message"], b["polls"]} == {"b", 1.0, 2}
    assert b["misses"] == ["tools/msg", "polls"]

    File.cd!(root, fn ->
      Mix.Tasks.Lagrange.Loop.run(["metrics", "--by-change", "--days", "1"])
    end)

    assert [line_a, line_b] = Enum.sort(said())
    assert line_a =~ "tools/msg 1.5  "
    assert line_b =~ "tools/msg 1.0!"
    assert line_b =~ "polls 2!"
  end

  test "a day with no turn figures prints n/a and gives null", %{dir: dir} do
    root = repo!(dir, %{})
    assert [day, _total] = Status.health_metrics(root, 1, ~U[2026-11-10 12:00:00Z])
    assert {day["wait"], day["tools_per_message"], day["cache_per_task"]} == {nil, nil, nil}
    assert day["misses"] == []
  end

  @tag scenario: "coding-loop/FR-562/S1"
  test "the seat's coding share and its idle minutes by cause", %{dir: dir} do
    root = repo!(dir, %{})
    start = ~U[2026-11-10 10:00:00Z]

    for minute <- 0..59 do
      idle =
        Lagrange.Loop.Seat.idle(%{
          lanes: 2,
          running: 1,
          parked: if(minute < 40, do: 0, else: 1),
          waiting: []
        })

      Lagrange.Loop.Seat.record(root, %{
        "seat" => "mac",
        "at" => DateTime.to_iso8601(DateTime.add(start, minute * 60)),
        "lanes" => 2,
        "target" => 2,
        "running" => 1,
        "idle" => idle
      })
    end

    assert [day, total] =
             Lagrange.Loop.Seat.days(root, [~D[2026-11-10]], DateTime.add(start, 3600))

    assert day["coding_share"] == 50
    assert day["idle_minutes"] == %{"no_work" => 40, "ask" => 20}
    assert day["idle_minutes"] |> Map.values() |> Enum.sum() == 60
    assert total == day
  end

  test "a tick's idle slot counts under one cause, the first that applies" do
    seat = %{lanes: 3, running: 1, parked: 0}

    assert Lagrange.Loop.Seat.idle(Map.put(seat, :waiting, [])) == %{"no_work" => 2}

    assert Lagrange.Loop.Seat.idle(
             Map.put(seat, :waiting, [
               "waiting on the claim held by the server's loop",
               "waiting: the seat's target of 3 loops, narrowed from 5 under load",
               "waiting on x, a draft"
             ])
           ) == %{"load" => 1, "dependency" => 1}
  end
end
