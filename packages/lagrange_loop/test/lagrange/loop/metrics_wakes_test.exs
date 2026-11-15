defmodule Lagrange.Loop.MetricsWakesTest do
  # protects: coding-loop/FR-369 metrics counts the orchestrator's wakes and
  # their tokens per day, compares them per ISO week, and opens one item for
  # a week that did not fall until the policy's floor.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Inbox, Repo, Status}
  alias Lagrange.Loop.Steward.Wakes
  alias Lagrange.Loop.Store.Event

  defp turn!(root, session, started_by, weighted, at) do
    e =
      Ash.create!(
        Event,
        %{
          repo_root: root,
          kind: "turn",
          data: %{"session" => session, "started_by" => started_by, "weighted" => weighted}
        },
        action: :record
      )

    Repo.query!("update events set inserted_at = $1 where seq = $2", [at, e.seq])
  end

  defp policy!(dir, wakes) do
    path = Path.join(dir, "steward.exs")
    File.write!(path, inspect([allow: [], wakes: wakes], limit: :infinity))
    path
  end

  @tag scenario: "coding-loop/FR-369/S2"
  test "a day's wakes and their cost leave the person's turn out", %{dir: dir} do
    root = repo!(dir, %{})
    policy = policy!(dir, orchestrator: ["orch-1"])

    for {tokens, hour} <- [{20_000, 2}, {50_000, 5}, {90_000, 9}],
        do:
          turn!(
            root,
            "orch-1",
            "host",
            tokens,
            DateTime.new!(~D[2026-11-10], Time.new!(hour, 0, 0))
          )

    turn!(root, "orch-1", "person", 300_000, ~U[2026-11-10 12:00:00Z])
    turn!(root, "coder-7", "host", 70_000, ~U[2026-11-10 13:00:00Z])

    stream = Path.join(dir, "verdicts/stream.jsonl")

    assert [day, total] =
             Status.metrics(root, 1, ~U[2026-11-10 23:00:00Z], stream: stream, policy: policy)

    assert Map.take(day, ~w(wakes tokens_per_wake_median tokens_per_wake_max)) == %{
             "wakes" => 3,
             "tokens_per_wake_median" => 50_000,
             "tokens_per_wake_max" => 90_000
           }

    assert total["wakes"] == 3
  end

  defp week!(root, monday, wakes, tokens) do
    for d <- 0..6, i <- 1..wakes do
      turn!(
        root,
        "orch-1",
        "host",
        tokens,
        DateTime.new!(Date.add(monday, d), Time.new!(i, 0, 0))
      )
    end
  end

  @tag scenario: "coding-loop/FR-369/S3"
  test "a week whose tokens per wake rose opens one item naming them", %{dir: dir} do
    root = repo!(dir, %{})
    policy = policy!(dir, orchestrator: ["orch-1"], wakes_per_day_floor: 2)
    week!(root, ~D[2026-11-09], 6, 40_000)
    week!(root, ~D[2026-11-16], 6, 45_000)

    assert [w46, w47] = Wakes.weeks(root, 2, ~U[2026-11-22 23:30:00Z], policy: policy)

    assert {w46["week"], w46["wakes_per_day"], w46["tokens_per_wake"]} ==
             {"2026-W46", 6.0, 40_000}

    assert Map.take(w47, ~w(week wakes_per_day tokens_per_wake wakes_change tokens_change)) == %{
             "week" => "2026-W47",
             "wakes_per_day" => 6.0,
             "tokens_per_wake" => 45_000,
             "wakes_change" => 0.0,
             "tokens_change" => 12.5
           }

    assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "wakes"))
    assert item.reason =~ "tokens per wake"
    assert item.key == "wakes:2026-W47"

    Wakes.weeks(root, 2, ~U[2026-11-22 23:30:00Z], policy: policy)
    assert [_] = Enum.filter(Inbox.items(root), &(&1.kind == "wakes"))
  end

  test "a week that fell opens no item", %{dir: dir} do
    root = repo!(dir, %{})
    policy = policy!(dir, orchestrator: ["orch-1"])
    week!(root, ~D[2026-11-09], 6, 40_000)
    week!(root, ~D[2026-11-16], 4, 30_000)

    assert [_, w47] = Wakes.weeks(root, 2, ~U[2026-11-22 23:30:00Z], policy: policy)
    assert w47["tokens_change"] == -25.0
    assert Enum.filter(Inbox.items(root), &(&1.kind == "wakes")) == []
  end

  test "the change is against the week before, not the best earlier one", %{dir: dir} do
    root = repo!(dir, %{})
    policy = policy!(dir, orchestrator: ["orch-1"])
    week!(root, ~D[2026-11-02], 2, 20_000)
    week!(root, ~D[2026-11-09], 6, 40_000)
    week!(root, ~D[2026-11-16], 6, 45_000)

    assert [_, _, w47] = Wakes.weeks(root, 3, ~U[2026-11-22 23:30:00Z], policy: policy)
    assert {w47["wakes_change"], w47["tokens_change"]} == {0.0, 12.5}
  end

  test "a figure at its floor is not named", %{dir: dir} do
    root = repo!(dir, %{})
    policy = policy!(dir, orchestrator: ["orch-1"], wakes_per_day_floor: 6)
    week!(root, ~D[2026-11-09], 6, 40_000)
    week!(root, ~D[2026-11-16], 6, 30_000)

    Wakes.weeks(root, 2, ~U[2026-11-22 23:30:00Z], policy: policy)
    assert Enum.filter(Inbox.items(root), &(&1.kind == "wakes")) == []
  end
end
