# protects: testing/FR-1422/S4 an overload rerun that cannot end before GATEHOUSE_RERUNS_UNTIL starts anyway and runs the gate into its wall stop, hiding the step's red
defmodule Gatehouse.GatesOverloadUntilTest do
  @moduledoc """
  On 2026-12-01 a RESHER precommit (loop a5c730fc, tree 1d5b821) failed its
  `precommit` step after 2857 s at load 26.98 over ceiling 24, reran it once,
  and lane-gate stopped the run at its wall time of 3600 s: the loop read a
  wall stop with no test result instead of the step's red. A rerun as long
  as the first run cannot end before `GATEHOUSE_RERUNS_UNTIL`, the time
  lane-gate leaves for reruns (`deployment/FR-1679`), so it does not start.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Result, Step}
  alias Gatehouse.Gates.Overload

  defp state(load) do
    {:ok, loads} = Agent.start_link(fn -> %{"precommit" => load} end)
    %{sampler: nil, loads: loads, ceiling: 24.0, seat: "seat-3", gate: :precommit}
  end

  defp red(seconds),
    do: %Result{
      step: %Step{name: "precommit", run: nil, fix: nil},
      status: :failed,
      seconds: seconds,
      message: "1 closure miss(es)"
    }

  defp overload(until, seconds) do
    Config.put_scoped(:env, %{"GATEHOUSE_RERUNS_UNTIL" => until && Integer.to_string(until)})
    me = self()

    rerun = fn result, _first, _root ->
      send(me, :rerun)
      %{result | status: :environment, kind: :overload}
    end

    [result] = Overload.apply([red(seconds)], state(26.98), "/nonexistent", rerun: rerun)
    result
  end

  describe "testing/FR-1422/S4" do
    @describetag scenario: "testing/FR-1422/S4"

    test "a red as long as the time left before the rerun time stays red, not rerun" do
      result = overload(System.os_time(:second) + 143, 2857.4)

      refute_received :rerun
      assert result.status == :failed
      assert result.message =~ "1 closure miss(es)"

      assert result.message =~
               "not rerun: a rerun of 2857 s cannot end before the rerun time GATEHOUSE_RERUNS_UNTIL"
    end

    test "a red past the rerun time stays red, not rerun" do
      result = overload(System.os_time(:second) - 5, 3.0)

      refute_received :rerun
      assert result.status == :failed
    end

    test "a red that fits before the rerun time, or with no rerun time, reruns" do
      assert overload(System.os_time(:second) + 600, 30.0).status == :environment
      assert_received :rerun
      assert overload(nil, 2857.4).status == :environment
      assert_received :rerun
    end
  end
end
