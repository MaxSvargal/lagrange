defmodule Lagrange.Loop.LoopMetricsTest do
  # protects: coding-loop/FR-275 metrics prints the loop's autonomy per UTC
  # day, and a manual command counts as an intervention.
  # protects: coding-loop/FR-314 metrics counts refused starts and crashed loops.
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
             "red_hours" => 1.0,
             "failed_units" => 1,
             "parked" => 0,
             "interventions" => 1,
             "oom_killed" => 0,
             "refused" => 0,
             "crashed" => 0,
             "unattended" => false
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
    today = DateTime.new!(Date.utc_today(), ~T[00:00:01], "Etc/UTC")
    event!(root, "refused_start", today, %{"reasons" => ["no"]})
    event!(root, "refused_start", today, %{"reasons" => ["no"]})
    event!(root, "crashed", today, %{"reason" => "exit 1"})
    LagrangeTestKit.Shell.capture()

    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "2"]) end)
    lines = said()
    day = Date.to_iso8601(Date.utc_today())
    before = Date.to_iso8601(Date.add(Date.utc_today(), -1))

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
end
