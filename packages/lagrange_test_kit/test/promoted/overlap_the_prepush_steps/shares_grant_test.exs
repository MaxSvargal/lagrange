defmodule Lagrange.Promoted.OverlapThePrepushSteps.SharesGrantTest do
  @moduledoc """
  Promoted out of the archived change overlap-the-prepush-steps.

  `testing/FR-027/S8`, `S9` -- a waiting claim does not block a later claim that fits, and an exclusive claim is not starved.
  """
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Shares

  setup do
    name = :"shares_#{System.unique_integer([:positive])}"
    start_supervised!({Shares, name: name, resources: [a: 2, b: 1, c: 1]})
    %{shares: name}
  end

  defp holder(shares, claim) do
    test = self()

    spawn(fn ->
      Shares.claim(shares, claim)
      send(test, {:granted, self()})

      receive do
        :release -> :ok
      end
    end)
  end

  defp granted(pid), do: assert_receive({:granted, ^pid}, 1_000)
  defp waiting(pid), do: refute_receive({:granted, ^pid}, 150)

  defp queued(shares, n, tries \\ 100) do
    cond do
      :queue.len(:sys.get_state(shares).queue) == n ->
        :ok

      tries == 0 ->
        flunk("the queue never held #{n} claims")

      true ->
        Process.sleep(10)
        queued(shares, n, tries - 1)
    end
  end

  describe "testing/FR-027/S8" do
    @describetag scenario: "testing/FR-027/S8"

    test "a blocked claim does not hold back a free resource", %{shares: shares} do
      held = holder(shares, c: 1)
      granted(held)
      blocked = holder(shares, c: 1)
      waiting(blocked)

      later = holder(shares, b: 1)
      granted(later)
      waiting(blocked)

      send(held, :release)
      granted(blocked)
    end
  end

  describe "testing/FR-027/S9" do
    @describetag scenario: "testing/FR-027/S9"

    test "an exclusive claim is not starved by later unit claims", %{shares: shares} do
      unit = holder(shares, [:a])
      granted(unit)
      exclusive = holder(shares, a: :exclusive)
      waiting(exclusive)

      later =
        for i <- 1..3 do
          pid = holder(shares, [:a])
          queued(shares, 1 + i)
          pid
        end

      Enum.each(later, &waiting/1)

      send(unit, :release)
      granted(exclusive)
      Enum.each(later, &waiting/1)

      send(exclusive, :release)
      [first, second, third] = later
      granted(first)
      granted(second)
      waiting(third)
    end
  end
end
