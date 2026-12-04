# protects: coding-loop/FR-563 a seat below its target for refill_after minutes with the cause no_work, ask or dependency writes a seat_below_target row, and the steward runs the policy's refill entries on it, each act one decision row naming the seat, the cause and the slots
defmodule Lagrange.Loop.StewardRefillTest do
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.{Seat, Verdicts}

  @now ~U[2026-12-03 10:30:00Z]

  @refill [
    id: "refill-ask",
    action: :answer,
    repo: "product",
    trigger: [row: "seat_below_target", cause: "ask"],
    limits: [answer: "go on"]
  ]

  setup %{dir: dir}, do: {:ok, steward_setup(dir)}

  # One tick record a minute for `minutes` up to `@now`: target 7, running 6,
  # the empty slot held by a parked loop.
  defp below!(ctx, minutes) do
    for m <- minutes..0//-1 do
      Seat.record(ctx.root, %{
        "seat" => "mac",
        "at" => DateTime.to_iso8601(DateTime.add(@now, -m * 60)),
        "target" => 7,
        "lanes" => 7,
        "running" => 6,
        "idle" => %{"ask" => 1}
      })
    end
  end

  defp ask!(ctx) do
    row!(ctx, %{
      "row" => "ask",
      "id" => "ask:run-1",
      "run" => "run-1",
      "root" => ctx.root,
      "change" => "c1",
      "task" => "1.1",
      "ask" => "Which option?",
      "at" => DateTime.to_iso8601(DateTime.add(@now, -20 * 60))
    })
  end

  defp refill_rows(ctx),
    do: for(r <- Verdicts.read(ctx.stream), r["row"] == "seat_below_target", do: r)

  @tag scenario: "coding-loop/FR-563/S1"
  test "an answerable ask of a seat below target for 12 minutes is answered", ctx do
    policy!(ctx, [@refill])
    ask!(ctx)
    below!(ctx, 12)

    assert [row] = Seat.refill(ctx.root, @now, [], ctx.stream)
    assert %{"seat" => "mac", "cause" => "ask", "slots" => 1, "run" => "run-1"} = row
    assert row["minutes"] == 12
    assert refill_rows(ctx) == [row]

    id = row["id"]
    assert [{"refill-ask|" <> ^id, "answer done"}] = pass(ctx, now: @now)
    assert_received {:steward, {:answer, "go on"}, ^id}

    assert [result] = for(r <- log_rows(ctx), r["what"] =~ "result answer", do: r)
    assert result["what"] =~ "seat mac"
    assert result["what"] =~ "cause ask"
    assert result["what"] =~ "1 slot"

    assert pass(ctx, now: @now) == []
    refute_received {:steward, _, _}
  end

  @tag scenario: "coding-loop/FR-563/S2"
  test "a seat below target for 5 minutes is not refilled", ctx do
    policy!(ctx, [@refill])
    ask!(ctx)
    below!(ctx, 5)

    assert Seat.refill(ctx.root, @now, [], ctx.stream) == []
    assert refill_rows(ctx) == []

    assert pass(ctx, now: @now) == []
    refute_received {:steward, _, _}
    assert log_rows(ctx) == []
  end

  test "a seat below target for a cause the steward cannot refill writes no row", ctx do
    for m <- 12..0//-1 do
      Seat.record(ctx.root, %{
        "seat" => "mac",
        "at" => DateTime.to_iso8601(DateTime.add(@now, -m * 60)),
        "target" => 7,
        "lanes" => 7,
        "running" => 6,
        "idle" => %{"gate_wait" => 1}
      })
    end

    assert Seat.refill(ctx.root, @now, [], ctx.stream) == []
  end

  test "a seat at target writes no row", ctx do
    Seat.record(ctx.root, %{
      "seat" => "mac",
      "at" => DateTime.to_iso8601(@now),
      "target" => 7,
      "lanes" => 7,
      "running" => 7,
      "idle" => %{}
    })

    assert Seat.below(ctx.root, @now) == nil
    assert Seat.refill(ctx.root, @now, [], ctx.stream) == []
  end
end
