defmodule Lagrange.Poll do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Asks a question again until it is answered or a deadline passes.

  `fun` answers `{:halt, value}` when it has its answer, or `{:cont, last}` when
  it does not have one yet, where `last` is what it saw this time. `until/2`
  returns `value`, or `{:timeout, last}` carrying the most recent `last` once
  the deadline has passed. Each caller turns that into its own answer: a
  timeout with the last status seen, a route that never answered, a process
  killed at its cap.

  ⚠️ A deadline, not a countdown: it is fixed on the monotonic clock when `until/2`
  is called, so the budget is the same wall-clock time whatever each attempt cost.

  `fun` is always asked at least once, and never again after an attempt made at
  or past the deadline.

  ## Options

    * `:timeout_ms` -- the budget. Required.
    * `:every_ms` -- the pause between attempts. Required.
    * `:clock` and `:sleep` -- a zero-arity clock in milliseconds and a
      one-arity sleeper. For tests; they default to
      `System.monotonic_time(:millisecond)` and `Process.sleep/1`.
  """

  @spec until((-> {:halt, value} | {:cont, last}), keyword()) :: value | {:timeout, last}
        when value: term(), last: term()
  def until(fun, opts) when is_function(fun, 0) do
    timeout_ms = Keyword.fetch!(opts, :timeout_ms)
    every_ms = Keyword.fetch!(opts, :every_ms)
    clock = Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end)
    sleep = Keyword.get(opts, :sleep, &Process.sleep/1)

    loop(fun, clock.() + timeout_ms, every_ms, clock, sleep)
  end

  defp loop(fun, deadline, every_ms, clock, sleep) do
    case fun.() do
      {:halt, value} ->
        value

      {:cont, last} ->
        if clock.() >= deadline do
          {:timeout, last}
        else
          sleep.(every_ms)
          loop(fun, deadline, every_ms, clock, sleep)
        end
    end
  end
end
