# protects: coding-loop/FR-887 metrics --autonomy prints the loop's autonomy vitals with their targets
defmodule Lagrange.Loop.AutonomyVitalsTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, Vitals}
  alias Lagrange.Loop.Store.{Event, Hold, Item}

  @root "/work/product"
  @now ~U[2026-12-01 12:00:00Z]

  defp targets, do: Config.validate([])[:vitals]
  defp total(days, now \\ @now), do: List.last(Vitals.report(targets(), days, now))

  defp at(hour, day \\ 1), do: DateTime.new!(Date.new!(2026, 12, day), Time.new!(hour, 0, 0))

  defp act!(time) do
    Ash.Seed.seed!(Event, %{
      repo_root: @root,
      kind: "act",
      data: %{"actor" => "orchestrator"},
      inserted_at: time
    })
  end

  defp ask!(attrs) do
    Ash.Seed.seed!(
      Item,
      Map.merge(
        %{repo_root: @root, kind: "question", addressee: "orchestrator", reason: "r"},
        attrs
      )
    )
  end

  @tag scenario: "coding-loop/FR-887/S1"
  test "coding-loop/FR-887/S1 hand acts and their longest gap" do
    for h <- [0, 1, 10], do: act!(at(h))

    r = total(1)
    assert r["hand_acts_per_day"] == 3.0
    assert r["longest_without_hand_h"] == 9.0
    assert r["current_without_hand_h"] == 2.0
    assert "hand_acts_per_day" in r["missed"]
    assert Enum.any?(Vitals.lines([r]), &(&1 =~ "hand acts per day 3.0! (target 2)"))

    later = total(1, at(20))
    assert later["current_without_hand_h"] == 10.0
    assert later["longest_without_hand_h"] == 10.0
  end

  @tag scenario: "coding-loop/FR-887/S2"
  test "coding-loop/FR-887/S2 the share closed by the loop" do
    ask!(%{closed_at: at(5), inserted_at: at(4)})
    for _ <- 1..3, do: ask!(%{closed_at: at(5), inserted_at: at(4), decided_surface: "cli"})
    ask!(%{inserted_at: at(4)})

    for by <- ["loop", "person"] do
      Ash.Seed.seed!(Hold, %{
        repo_root: @root,
        target: "stream:a",
        reason: "r",
        by: "x",
        lifted_by: by,
        lifted_at: at(6)
      })
    end

    r = total(1)
    assert r["asks_closed_by_loop"] == 0.25
    assert r["holds_lifted_by_loop"] == 0.5
  end

  @tag scenario: "coding-loop/FR-887/S3"
  test "coding-loop/FR-887/S3 stalled hours by class" do
    ask!(%{
      reason: "the base main moved and conflicts",
      inserted_at: DateTime.add(@now, -120 * 60)
    })

    ask!(%{reason: "zzz", inserted_at: DateTime.add(@now, -60 * 60)})

    assert total(1)["stalled_run_h"] == %{"git/base sync" => 2.0, "other" => 1.0}
  end
end
