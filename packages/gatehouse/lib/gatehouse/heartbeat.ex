defmodule Gatehouse.Heartbeat do
  @moduledoc """
  The line a gate prints when it has been quiet for `interval_ms/1` while it
  waits (`testing/FR-1399`): `gate: 12m30s; waiting on a 9m (last output 4m
  ago), b 3m`.
  """
  @moduledoc tier: :internal

  @interval_ms 60_000

  @doc "The quiet interval: the `:heartbeat_ms` option, else 60 s."
  @spec interval_ms(keyword()) :: pos_integer()
  def interval_ms(opts), do: Keyword.get(opts, :heartbeat_ms, @interval_ms)

  @doc """
  The heartbeat line of `gate` after `elapsed_ms`, for `waiting`, a list of
  `{name, age_ms, since_output_ms | nil}`.
  """
  @spec line(String.t(), non_neg_integer(), [
          {String.t(), non_neg_integer(), non_neg_integer() | nil}
        ]) ::
          String.t()
  def line(gate, elapsed_ms, waiting) do
    "#{gate}: #{duration(elapsed_ms)}; waiting on " <>
      Enum.map_join(waiting, ", ", fn
        {name, age, nil} -> "#{name} #{duration(age)}"
        {name, age, since} -> "#{name} #{duration(age)} (last output #{duration(since)} ago)"
      end)
  end

  @doc "`12m30s`, `9m`, `45s`."
  @spec duration(non_neg_integer()) :: String.t()
  def duration(ms) do
    seconds = div(ms, 1000)

    case {div(seconds, 60), rem(seconds, 60)} do
      {0, s} -> "#{s}s"
      {m, 0} -> "#{m}m"
      {m, s} -> "#{m}m#{s}s"
    end
  end
end
