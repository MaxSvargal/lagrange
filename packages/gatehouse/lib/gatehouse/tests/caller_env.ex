defmodule Gatehouse.Tests.CallerEnv do
  @moduledoc """
  Clears the caller's gate and loop variables from a test VM before any
  test runs, keeping those the gate itself hands the suites it starts
  (`testing/FR-1404`).
  """

  @prefixes ["GATEHOUSE_", "LAGRANGE_LOOP_"]

  @kept ~w(
    GATEHOUSE_CLOSURE
    GATEHOUSE_COVERAGE_DIR
    GATEHOUSE_HEAP_CAP
    GATEHOUSE_HEAVY_NO_ROOM
    GATEHOUSE_HEAVY_PORT
    GATEHOUSE_HEAVY_ROUTE
    GATEHOUSE_HEAVY_RUN
    GATEHOUSE_KEEP_GOING
    GATEHOUSE_LANE_CASES
    GATEHOUSE_LANE_RUN
    GATEHOUSE_MACHINE_GLOBAL_AT_ONCE
    GATEHOUSE_MACHINE_SLOT
    GATEHOUSE_MUTANT
    GATEHOUSE_MUTANT_CATCH
    GATEHOUSE_SCRATCH_PROJECT
    GATEHOUSE_TEST_CASES
    GATEHOUSE_TEST_LANES
    GATEHOUSE_TEST_PARTITIONS
    GATEHOUSE_TEST_PASSES
    GATEHOUSE_TIER_SCENARIOS
    GATEHOUSE_TIERS
    GATEHOUSE_VM_CEILING
    GATEHOUSE_VM_SCHEDULERS
  )

  @doc "The variables the gate hands a suite, which `clear/0` keeps."
  @spec kept() :: [String.t()]
  def kept, do: @kept

  @doc "Deletes every `GATEHOUSE_` and `LAGRANGE_LOOP_` variable not in `kept/0`; returns the names deleted."
  @spec clear() :: [String.t()]
  def clear do
    names =
      for {name, _value} <- System.get_env(),
          String.starts_with?(name, @prefixes),
          name not in @kept,
          do: name

    Enum.each(names, &System.delete_env/1)
    Enum.sort(names)
  end
end
