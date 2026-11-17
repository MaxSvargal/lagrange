defmodule Ops.BenchmarkTierTest do
  @moduledoc """
  A wall-clock bound is a benchmark, not a unit test: on a loaded machine it
  measures the machine. Such tests carry `:benchmark`, which no gate lane runs
  and `mix test.live` runs on request.
  """
  # guards: no wall-clock bound runs in a plain or gate test lane
  use ExUnit.Case, async: true

  @root Path.expand("../..", __DIR__)
  @suites [
    "packages/gatehouse",
    "packages/lagrange_engine",
    "packages/lagrange_kernel",
    "packages/lagrange_loop"
  ]
  @benchmarks [
    "packages/gatehouse/test/gatehouse/source_rules_test.exs",
    "packages/gatehouse/test/gatehouse/gate_preflight_test.exs",
    "packages/lagrange_engine/test/lagrange/engine/admission_concurrency_test.exs",
    "packages/lagrange_kernel/test/lagrange/http_test.exs",
    "packages/lagrange_loop/test/lagrange/loop/rehearse_preflight_test.exs"
  ]

  defp tier, do: Enum.find(LagrangeTestKit.Tiers.all(), &(&1[:tag] == :benchmark))

  @tag subject: "LagrangeTestKit.Lanes/benchmark-tier-held-back"
  test "the benchmark tier is off without its switch and no gate lane runs it" do
    assert tier()[:switch] == "LAGRANGE_BENCHMARK"
    refute tier()[:probe], "the benchmark tier turns on without its switch"

    for {tag, {name, _suite, _args, env}} <- LagrangeTestKit.Lanes.gate([]) do
      refute tag == :benchmark, "#{name} runs the benchmark tier"
      refute {"LAGRANGE_BENCHMARK", "1"} in env, "#{name} turns the benchmark tier on"
    end
  end

  @tag subject: "LagrangeTestKit.Lanes/benchmark-tier-runs-live"
  test "mix test.live runs each suite's benchmarks" do
    lanes = for {:benchmark, lane} <- LagrangeTestKit.Lanes.live([]), do: lane

    assert Enum.map(lanes, &elem(&1, 1)) == @suites
    assert Enum.all?(lanes, &(elem(&1, 2) == ["--only", "benchmark"]))
    assert Enum.all?(lanes, &({"LAGRANGE_BENCHMARK", "1"} in elem(&1, 3)))

    for test <- @benchmarks do
      source = File.read!(Path.join(@root, test))
      assert LagrangeTestKit.Lanes.tagged?(source, :benchmark), "#{test} has no benchmark"
    end
  end
end
