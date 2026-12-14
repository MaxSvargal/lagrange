defmodule Lagrange.Loop.WatchBlockerLineTest do
  # protects: coding-loop/FR-2064 the watch's journal names every blocker of a
  # waiting change, in lines under the journal's line limit, split only
  # between blockers.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Watch

  @tag scenario: "coding-loop/FR-2064/S1"
  test "forty blockers all reach the journal" do
    blockers = for n <- 1..40, do: "blocking-change-number-#{n}-with-a-long-descriptive-name"
    assert byte_size(Enum.join(blockers, ", ")) > Watch.line_limit()

    summary =
      Watch.summary(%{
        commit: "0123456789abcdef",
        start: [],
        plan: [],
        waiting: [
          {"other", "waiting on a, a draft"},
          {"c", "waiting on " <> Enum.join(blockers, ", ")}
        ]
      })

    lines = String.split(summary, "\n")
    assert Enum.all?(lines, &(byte_size(&1) < Watch.line_limit()))

    mine =
      Enum.filter(
        lines,
        &(String.starts_with?(&1, "  c: ") or String.starts_with?(&1, "  c (cont.) "))
      )

    assert length(mine) > 1
    assert ["  c: waiting on " <> _ | rest] = mine
    assert Enum.all?(rest, &String.starts_with?(&1, "  c (cont.) "))

    named =
      mine
      |> Enum.map(&String.replace(&1, ~r/^  c(: waiting on| \(cont\.\)) /, ""))
      |> Enum.flat_map(&String.split(&1, ","))
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    assert named == blockers
    assert "  other: waiting on a, a draft" in lines
  end
end
