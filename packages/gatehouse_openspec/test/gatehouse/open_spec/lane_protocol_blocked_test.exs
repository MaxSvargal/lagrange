defmodule Gatehouse.OpenSpec.LaneProtocolBlockedTest do
  # protects: the loop branch of the lane protocol names what is never a blocker, as the coder's prompt does (coding-loop/FR-777)
  use ExUnit.Case, async: true

  @skill Path.expand(
           "../../../priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md",
           __DIR__
         )

  defp runner_branch(text) do
    [_, rest] = String.split(text, "- **Runner commits (your prompt says so)", parts: 2)
    rest |> String.split("\n- ", parts: 2) |> hd()
  end

  test "the runner-commits branch names the blocker kinds and what is never a blocker" do
    branch = @skill |> File.read!() |> runner_branch()

    assert branch =~ "set `blocked` to an object with its `kind`"

    for kind <-
          ~w(waits_on_task waits_on_change data_loss money security tenant_isolation irreversible spec_contradiction product_question),
        do: assert(branch =~ "`#{kind}`", kind)

    assert branch =~ "an escalation, the only kinds that ask a person"
    assert branch =~ "Any other kind is refused: decide with the best practice"
    refute branch =~ "`needs_person`"

    assert branch =~ "These are never blockers: a gate queued behind another run"
    assert branch =~ "end the turn: the runner gates your task's commit after it"
    refute branch =~ "gatehouse.heavy wait"
    assert branch =~ "a test result you have not seen"
    assert branch =~ "an edit to a test file that this change's tasks or contract declare"
  end
end
