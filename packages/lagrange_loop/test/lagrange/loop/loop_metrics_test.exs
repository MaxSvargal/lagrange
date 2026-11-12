defmodule Lagrange.Loop.LoopMetricsTest do
  # protects: coding-loop/FR-275 metrics prints the loop's autonomy per UTC
  # day, and a manual command counts as an intervention.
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
end
