defmodule Lagrange.Engine.Test.RunStageTest do
  @moduledoc "`engine/FR-611`: the kit runs one stage of a run, keyed as the engine keys it."
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Test.ReuseRuns

  @moduletag given: [:tenant, scope: :platform_admin]

  defp calls do
    receive do
      {:executed, :counting, _role} -> 1 + calls()
    after
      0 -> 0
    end
  end

  @tag scenario: "engine/FR-611/S1"
  @tag subject: "engine/FR-611/S1/second-stage-same-inputs-served-from-first"
  test "a second stage with the same inputs is served from the first", %{scope: scope} do
    first = ReuseRuns.run!(scope, instruction: "render the same")
    second = ReuseRuns.run!(scope, instruction: "render the same")

    {:ok, one} = Lagrange.Engine.Test.run_stage(first, :render, scope)
    {:ok, two} = Lagrange.Engine.Test.run_stage(second, :render, scope)

    assert one.outcome == :ok
    assert two.outcome == :ok
    assert is_binary(one.key)
    assert one.key == two.key
    assert one.key == Lagrange.Engine.Test.stage_key(second, :render)
    assert calls() == 1
  end

  @tag scenario: "engine/FR-611/S2"
  @tag subject: "engine/FR-611/S2/underivable-key-is-nil"
  test "a stage whose consumed record cannot be fingerprinted has no key", %{scope: scope} do
    run = ReuseRuns.run!(scope, instruction: "snap the broken shot", start: :snap)

    assert Lagrange.Engine.Test.stage_key(run, :snap) == nil
    assert is_binary(Lagrange.Engine.Test.stage_key(run, :draft))
  end
end
