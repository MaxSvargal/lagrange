defmodule Ops.LiveTierTest do
  @moduledoc "`testing/FR-052/S5`: the real agent CLI's tests run only in `mix test.live`."
  use ExUnit.Case, async: true

  @root Path.expand("../..", __DIR__)
  @live_tests [
    "packages/lagrange_model_access/test/lagrange/model_access/delegated_live_launch_test.exs",
    "packages/lagrange_model_access/test/promoted/stop_a_run_at_once/cli_interrupt_live_test.exs",
    "ops/test/orchestrator_skill_live_test.exs"
  ]

  defp cli_tier, do: Enum.find(LagrangeTestKit.Tiers.all(), &(&1[:tag] == :integration_cli))

  describe "testing/FR-052/S5" do
    @describetag scenario: "testing/FR-052/S5"

    @tag subject: "testing/FR-052/S5"
    test "a plain run and the prepush lanes hold the CLI tier back" do
      assert cli_tier()[:switch] == "LAGRANGE_INTEGRATION_CLI"
      refute cli_tier()[:probe], "the CLI tier turns on without its switch"

      for {tag, {name, _suite, _args, env}} <- LagrangeTestKit.Lanes.gate([]) do
        refute tag == :integration_cli, "#{name} runs the CLI tier"
        refute {"LAGRANGE_INTEGRATION_CLI", "1"} in env, "#{name} turns the CLI tier on"
      end
    end

    @tag subject: "testing/FR-052/S5"
    test "mix test.live runs the tool-boundary, interrupt and orchestrator skill live tests" do
      lanes = for {:integration_cli, lane} <- LagrangeTestKit.Lanes.live([]), do: lane

      assert ["packages/lagrange_model_access", "ops"] = for({_, suite, _, _} <- lanes, do: suite)

      for {_name, _suite, args, env} <- lanes do
        assert args == ["--only", "integration_cli"]
        assert {"LAGRANGE_INTEGRATION_CLI", "1"} in env
      end

      for test <- @live_tests do
        source = File.read!(Path.join(@root, test))

        assert LagrangeTestKit.Lanes.tagged?(source, :integration_cli),
               "#{test} is not on the CLI tier"
      end
    end
  end
end
