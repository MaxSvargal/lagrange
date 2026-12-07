defmodule Gatehouse.OpenSpec.ClaudePlugin.LaneProtocolTest do
  @moduledoc """
  The lane protocol skill says a task commit runs no gate and the lane ends
  with one `mix precommit` on the head (`testing/FR-2065`).
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-2065

  @skill Path.expand("../../priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md", __DIR__)

  @tag scenario: "testing/FR-2065/S1"
  test "testing/FR-2065/S1 the protocol names the one gate" do
    flat = @skill |> File.read!() |> String.replace(~r/\s+/, " ")

    assert flat =~ "a task commit runs no gate"
    assert flat =~ "End the lane with one `mix precommit` on the head"
    refute flat =~ "the commit is the gate."
    refute flat =~ "`mix precommit` is an optional dry run"
  end
end
