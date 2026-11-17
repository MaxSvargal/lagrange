defmodule Lagrange.Engine.Profiles.FastOutputTest do
  @moduledoc """
  A launch whose plan cap grants fast output asks for it
  (`model-access/FR-077`); every other launch, and its recorded values, stay
  as they were.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Context

  @tiers %{
    fast: %{model: "claude-haiku-4-5-20251001", provider: :anthropic, version: 1},
    balanced: %{model: "claude-sonnet-5-5", provider: :anthropic, version: 1},
    reasoning: %{model: "claude-opus-5-5", provider: :anthropic, version: 1}
  }

  defp cap(fast_output),
    do: %{
      plan: :enterprise,
      max_tier: :reasoning,
      max_effort: "max",
      stage_budget_usd: nil,
      fast_output: fast_output,
      version: 1
    }

  defp resolve(cap),
    do: Profiles.resolve("coder.execute", %Context{tiers: @tiers, plan: :enterprise, cap: cap})

  @tag scenario: "model-access/FR-077/S4"
  test "a cap granting fast output launches with fast: true, and no other does" do
    granted = resolve(cap(true))

    assert Profiles.launch_opts(granted)[:fast] == true
    assert Profiles.values_json(granted)["fast_output"] == true

    for ungranted <- [resolve(cap(false)), resolve(nil)] do
      refute Keyword.has_key?(Profiles.launch_opts(ungranted), :fast)
      refute Map.has_key?(Profiles.values_json(ungranted), "fast_output")
    end
  end
end
