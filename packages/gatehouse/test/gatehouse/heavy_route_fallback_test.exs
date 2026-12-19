defmodule Gatehouse.HeavyRouteFallbackTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-9184, a fallback seat takes a run only when no other seat has room

  alias Gatehouse.HeavyRun.Route

  @primary %{name: "check-178", host: "gate@178", repo: "resher", remote: "r"}
  @fallback %{name: "check-130", host: "gate@130", repo: "resher", remote: "r", fallback: true}
  @local %{"seat" => "here", "cpus" => 64, "load" => 173, "ceiling" => 96}

  defp report(load, ceiling, cpus \\ 64),
    do: {:ok, %{"cpus" => cpus, "load" => load, "ceiling" => ceiling, "heavy_seats" => 1}}

  @tag scenario: "testing/FR-9184/S1"
  test "the fallback seat takes the run while the primary is over its ceiling" do
    {choice, line} =
      Route.decide("mix precommit", @local, [], [
        {@primary, report(173, 96)},
        {@fallback, report(4, 24, 16)}
      ])

    assert choice == {:remote, @fallback}
    assert line =~ "-> check-130 (fallback: no other seat has room)"
  end

  @tag scenario: "testing/FR-9184/S2"
  test "a primary with room keeps the run although the fallback has more free cores" do
    {choice, _line} =
      Route.decide("mix precommit", @local, [], [
        {@fallback, report(0, 24, 16)},
        {@primary, report(90, 96)}
      ])

    assert choice == {:remote, @primary}
  end

  @tag scenario: "testing/FR-9184/S3"
  test "with no seat under its ceiling the run stays here" do
    {choice, line} =
      Route.decide("mix precommit", @local, [], [
        {@primary, report(173, 96)},
        {@fallback, report(30, 24, 16)}
      ])

    assert choice == :local
    assert line =~ "(overflow: no seat has room)"
  end
end
