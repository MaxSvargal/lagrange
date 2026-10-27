defmodule Lagrange.Engine.Roles.ReaskTest do
  @moduledoc """
  The bound is the whole behaviour, so the bound is what is generated.

  A single worked example ("two attempts, second one succeeds") passes against
  an implementation that always asks exactly twice, against one that asks
  forever, and against one that ignores the bound it was given. The property
  below fails all three: for a model that cannot be read `n` times and then
  can, the loop succeeds if and only if `n < bound`, for every pair the
  generator produces.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a role re-asks an unreadable reply no more times than its bound
  use ExUnitProperties

  alias Lagrange.Engine.Roles.Reask

  # A model that returns an unreadable reply `refusals` times and then a
  # readable one. `Agent` rather than the process dictionary so the counter is
  # the stub's and not the test's.
  defp stub(refusals) do
    {:ok, counter} = Agent.start_link(fn -> 0 end)

    attempt = fn prompt ->
      asked = Agent.get_and_update(counter, &{&1, &1 + 1})

      if asked < refusals do
        {:error, :unreadable, prompt}
      else
        {:ok, prompt, asked + 1}
      end
    end

    again = fn
      {:error, :unreadable, prompt} -> {:reask, prompt <> "!"}
      _readable -> :settled
    end

    {attempt, again, counter}
  end

  @tag subject: "Lagrange.Engine.Roles.Reask#bound_fits"
  property "succeeds exactly when the refusals fit inside the bound" do
    check all(
            bound <- integer(1..6),
            refusals <- integer(0..8)
          ) do
      {attempt, again, counter} = stub(refusals)

      outcome = Reask.bounded("ask", bound, attempt, again)
      asked = Agent.get(counter, & &1)

      if refusals < bound do
        assert {:ok, _prompt, ^asked} = outcome
        assert asked == refusals + 1
      else
        assert {:error, :unreadable, _prompt} = outcome
        assert asked == bound
      end
    end
  end

  @tag subject: "Lagrange.Engine.Roles.Reask#bound_max"
  property "never asks more times than the bound" do
    check all(
            bound <- integer(1..6),
            refusals <- integer(0..8)
          ) do
      {attempt, again, counter} = stub(refusals)

      Reask.bounded("ask", bound, attempt, again)

      assert Agent.get(counter, & &1) <= bound
    end
  end

  @tag subject: "Lagrange.Engine.Roles.Reask#prompt"
  test "the prompt the re-ask returns is what the next attempt is asked" do
    {attempt, again, _counter} = stub(2)

    assert {:ok, "ask!!", 3} = Reask.bounded("ask", 3, attempt, again)
  end

  @tag subject: "Lagrange.Engine.Roles.Reask#settled"
  test "an outcome that settles is returned without another attempt" do
    {attempt, again, counter} = stub(0)

    assert {:ok, "ask", 1} = Reask.bounded("ask", 5, attempt, again)
    assert Agent.get(counter, & &1) == 1
  end
end
