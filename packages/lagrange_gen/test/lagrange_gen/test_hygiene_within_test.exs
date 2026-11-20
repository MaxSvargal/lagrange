defmodule LagrangeGen.TestHygieneWithinTest do
  use ExUnit.Case, async: true

  alias LagrangeGen.TestHygiene

  @within """
  test "drains", %{queue: queue} do
    LagrangeTestKit.Within.until(fn -> Queue.depth(queue) == 0 end, label: "ready queue")
  end
  """

  @sleep """
  test "drains", %{queue: queue} do
    Process.#{"sleep"}(100)
    assert Queue.depth(queue) == 0
  end
  """

  @tag scenario: "testing/FR-1099/S4"
  test "a wait through Within.until is not flagged, a sleep is, and its hint names Within.until" do
    assert TestHygiene.findings(@within, [:sleep, :polls]) == []
    assert [%{rule: :sleep, line: 2, hint: hint}] = TestHygiene.findings(@sleep, [:sleep, :polls])
    assert hint =~ "Within.until/2"
  end
end
