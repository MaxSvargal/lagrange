defmodule Lagrange.ModelAccess.TestSupport.Eventually do
  @moduledoc "Polls a condition until it holds or a timeout elapses, without sleeping (`testing/FR-009`)."

  @default_timeout_ms 5_000
  @default_interval_ms 50

  @doc "Polls `fun` until it returns a truthy value; `false` once `:timeout` (ms) elapses."
  def holds?(fun, opts \\ []) when is_function(fun, 0) do
    deadline =
      System.monotonic_time(:millisecond) + Keyword.get(opts, :timeout, @default_timeout_ms)

    poll(fun, deadline, Keyword.get(opts, :interval, @default_interval_ms))
  end

  @doc """
  Polls `read` until `done?` accepts its value and returns that value; raises
  naming `:label` and the last value read once `:timeout` (ms) elapses.
  """
  def value!(read, done?, opts \\ []) when is_function(read, 0) and is_function(done?, 1) do
    timeout = Keyword.get(opts, :timeout, @default_timeout_ms)
    last = make_ref()

    found =
      holds?(
        fn ->
          value = read.()
          Process.put(last, value)
          done?.(value)
        end,
        opts
      )

    value = Process.delete(last)

    if found do
      value
    else
      raise "waited #{timeout}ms for #{Keyword.get(opts, :label, "a condition to hold")}; " <>
              "the last value read was #{inspect(value, pretty: true, limit: :infinity)}"
    end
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
