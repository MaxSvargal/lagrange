defmodule Lagrange.Engine.Profiles.RungModelTest do
  @moduledoc """
  A ladder rung may name the model its attempt runs on, never one only a
  tier above the plan's cap binds (`agents/FR-549`).
  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Profiles
  alias Lagrange.Engine.Profiles.Context
  alias Lagrange.Engine.Profiles.LoadedLayer
  alias Lagrange.Engine.Profiles.Profile

  @arm "0b7c3f9e-0000-4000-8000-0000000000a1"

  # As in production: two tiers bind one model, and the repair model is bound by none.
  @tiers %{
    fast: %{model: "fake-fast", provider: :anthropic, version: 1},
    balanced: %{model: "fake-reasoning", provider: :anthropic, version: 1},
    reasoning: %{model: "fake-reasoning", provider: :anthropic, version: 1}
  }

  @ladder [%{"effort" => "medium"}, %{"effort" => "low", "model" => "fake-balanced"}]

  defp layer(scope, key, settings),
    do: %LoadedLayer{
      scope: scope,
      scope_key: key,
      subject: "coder",
      settings: settings,
      version: 1
    }

  defp resolve(fields),
    do: Profiles.resolve("coder.execute", struct(%Context{tiers: @tiers, plan: :paid}, fields))

  @tag scenario: "agents/FR-549/S1"
  test "an arm's rung runs attempts 2 and up on its model at its effort, control does not" do
    layers = [layer(:arm, @arm, %{"ladder" => @ladder})]

    first = resolve(layers: layers, arm: @arm, attempt: 1)
    assert {first.model, first.effort} == {"fake-reasoning", "medium"}

    for attempt <- [2, 3] do
      repair = resolve(layers: layers, arm: @arm, attempt: attempt)

      assert {repair.model, repair.effort, repair.provider} ==
               {"fake-balanced", "low", :anthropic}

      assert Profiles.launch_opts(repair)[:model] == "fake-balanced"
      assert Profiles.values_json(repair)["model"] == "fake-balanced"
    end

    control = resolve(layers: layers, arm: "another-arm", attempt: 2)
    assert control.model == "fake-reasoning"
  end

  @tag scenario: "agents/FR-549/S2"
  test "a rung model only a tier above the cap binds is not run" do
    tiers = %{@tiers | balanced: %{@tiers.balanced | model: "fake-balanced"}}
    cap = %{plan: :free, max_tier: :balanced, max_effort: "max", version: 1}

    layers = [
      layer(:global, nil, %{"ladder" => [%{"effort" => "high", "model" => "fake-reasoning"}]})
    ]

    resolved = resolve(layers: layers, tiers: tiers, plan: :free, cap: cap)

    assert resolved.tier == :balanced
    assert resolved.model == "fake-balanced"
  end

  @tag scenario: "agents/FR-549/S3"
  test "a rung naming a model the catalog does not hold is refused" do
    assert {:ok, %{ladder: [%{effort: "low", tier: nil, model: "fake-balanced"}]}} =
             Profile.cast(%{"ladder" => [%{"effort" => "low", "model" => "fake-balanced"}]})

    assert {:error, [{"ladder", message}]} =
             Profile.cast(%{"ladder" => [%{"effort" => "low", "model" => "fake-unknown"}]})

    assert message =~ "fake-unknown"
  end
end
