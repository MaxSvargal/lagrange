defmodule Lagrange.Hosting.Publish.EstimateTest do
  @moduledoc "`Estimate.medians/1`: phase medians from stamped times (`sandbox/FR-257`)."
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Publish.Estimate

  @start ~U[2026-10-21 08:00:00Z]

  @tag subject: "Lagrange.Hosting.Publish.Estimate/sandbox-fr-257-s2-five-live"
  test "sandbox/FR-257/S2: five live deployments give each phase its median" do
    times = for build <- [60, 70, 80, 90, 400], do: walk(build)

    medians = Estimate.medians(times)

    assert medians.building == 80_000
    assert medians.proving == 10_000
    assert medians.smoking == 10_000
  end

  @tag subject: [
         "Lagrange.Hosting.Publish.Estimate/fewer-than-five-samples-keep-fixed-shares",
         "sandbox/FR-257/S2"
       ]
  test "fewer than five samples keep the fixed shares" do
    assert Estimate.medians(for build <- [60, 70], do: walk(build)) == Estimate.fixed()
    assert Estimate.medians([]) == Estimate.fixed()
  end

  @tag subject: "Lagrange.Hosting.Publish.Estimate/state-never-stamped-gives-neither-neighbour"
  test "a state never stamped gives neither neighbour a duration" do
    times = for _ <- 1..5, do: walk(60) |> Map.delete("migrating")

    medians = Estimate.medians(times)

    assert medians.building == Estimate.fixed().building
    assert medians.migrating == Estimate.fixed().migrating
    assert medians.applying == 10_000
  end

  defp walk(build) do
    [
      proving: 0,
      building: 10,
      migrating: 10 + build,
      applying: 20 + build,
      smoking: 30 + build,
      live: 40 + build
    ]
    |> Map.new(fn {state, s} ->
      {to_string(state), @start |> DateTime.add(s) |> DateTime.to_iso8601()}
    end)
  end
end
