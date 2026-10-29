defmodule Lagrange.PollTest do
  @moduledoc """
  `Lagrange.Poll.until/2` against a model of the loop it replaced (task 4.6 of
  `delete-dead-code-and-keep-one-copy-of-each-helper`).

  The clock and the sleeper are injected, so nothing here waits: the clock is
  a counter in this process that only the sleeper advances. Attempt `i`
  (from 0) is therefore made at `i * every_ms`, and after a `:cont` the loop
  gives up exactly when that time is at or past the budget.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- Poll.until asks until halt or deadline, and returns the last answer
  use ExUnitProperties

  alias Lagrange.Poll

  # `fun` answers `{:cont, i}` for attempts 0..k-1 and `{:halt, :done}` at
  # attempt k, recording each attempt's clock reading.
  defp run(k, budget, every) do
    Process.put(:now, 0)
    Process.put(:attempts, [])

    fun = fn ->
      attempts = Process.get(:attempts)
      i = length(attempts)
      Process.put(:attempts, [Process.get(:now) | attempts])
      if i == k, do: {:halt, :done}, else: {:cont, i}
    end

    result =
      Poll.until(fun,
        timeout_ms: budget,
        every_ms: every,
        clock: fn -> Process.get(:now) end,
        sleep: fn ms -> Process.put(:now, Process.get(:now) + ms) end
      )

    {result, Enum.reverse(Process.get(:attempts))}
  end

  # The model: the first attempt whose `:cont` lands at or past the budget
  # ends the wait, unless attempt k halted first.
  defp expected(k, budget, every) do
    case Enum.find(0..(k - 1)//1, fn i -> i * every >= budget end) do
      nil -> {:done, k + 1}
      i -> {{:timeout, i}, i + 1}
    end
  end

  @tag subject: "Lagrange.Poll/halts-value-times-out-carrying"
  property "halts with the value, or times out carrying the last :cont, and asks no more" do
    check all(
            every <- integer(1..5),
            multiple <- integer(0..6),
            # Often an exact multiple, so an attempt lands ON the deadline.
            remainder <- one_of([constant(0), integer(0..4)]),
            k <- integer(0..8),
            max_runs: 300
          ) do
      budget = every * multiple + rem(remainder, every)
      {result, attempts} = run(k, budget, every)
      {want, calls} = expected(k, budget, every)

      assert result == want
      assert length(attempts) == calls
      # No attempt after one made at or past the deadline.
      assert Enum.all?(Enum.drop(attempts, -1), &(&1 < budget))
    end
  end

  @tag subject: "Lagrange.Poll/attempt-made-exactly-deadline-last"
  test "an attempt made exactly at the deadline is the last" do
    assert {{:timeout, 2}, [0, 5, 10]} = run(9, 10, 5)
  end

  @tag subject: "Lagrange.Poll/halt-value-returned-even-deadline"
  test "the halt value is returned even at the deadline" do
    assert {:done, [0, 5, 10]} = run(2, 10, 5)
  end

  @tag subject: "Lagrange.Poll/zero-budget-still-asks-once"
  test "a zero budget still asks once" do
    assert {{:timeout, 0}, [0]} = run(3, 0, 5)
    assert {:done, [0]} = run(0, 0, 5)
  end
end
