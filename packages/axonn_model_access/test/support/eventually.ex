defmodule Axonn.ModelAccess.TestSupport.Eventually do
  @moduledoc "Polls a condition until it holds or a timeout elapses, without sleeping (`testing/FR-009`)."

  @default_timeout_ms 5_000
  @default_interval_ms 50

  @doc "Polls `fun` until it returns a truthy value; `false` once `:timeout` (ms) elapses."
  def holds?(fun, opts \\ []) when is_function(fun, 0) do
    deadline =
      System.monotonic_time(:millisecond) + Keyword.get(opts, :timeout, @default_timeout_ms)

    poll(fun, deadline, Keyword.get(opts, :interval, @default_interval_ms))
  end

  defp poll(fun, deadline, interval) do
    cond do
      fun.() ->
        true

      System.monotonic_time(:millisecond) >= deadline ->
        false

      true ->
        receive do
        after
          interval -> poll(fun, deadline, interval)
        end
    end
  end
end
