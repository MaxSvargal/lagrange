defmodule Lagrange.Loop.Backoff do
  @moduledoc """
  The wait of a handed-back change whose loops keep failing
  (`coding-loop/FR-302`): with n the change's loops in a row, newest first,
  that ended `failed`, the watch starts the change again no sooner than
  10 s * 2^(n-1) after the newest one finished, at most 5 minutes. Only a
  change handed back (`coding-loop/FR-609`) waits; the restarts of
  `coding-loop/FR-273` and `coding-loop/FR-325` keep their own pace.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Handback
  alias Lagrange.Loop.Store.{Event, Loop}

  @first 10
  @cap 300

  @doc """
  The time before which a change handed back on its newest loop of `loops`
  (newest first) may not start, or nil.
  """
  @spec until([struct()]) :: DateTime.t() | nil
  def until([%{outcome: :failed, finished_at: %DateTime{} = at} | _] = loops) do
    n = Enum.count(Enum.take_while(loops, &(&1.outcome == :failed)))
    DateTime.add(at, min(@first * Integer.pow(2, n - 1), @cap), :second)
  end

  def until(_loops), do: nil

  @doc "The deadline of each handed-back change of `root` still backing off at `now`, by change."
  @spec deadlines(Path.t(), DateTime.t()) :: %{String.t() => DateTime.t()}
  def deadlines(root, now) do
    loops =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "code" and (is_nil(outcome) or outcome != :refused))
      |> Ash.read!()

    handed =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == ^Handback.kind())
      |> Ash.read!()
      |> MapSet.new(& &1.loop_id)

    by_change =
      for l <- loops,
          c <- l.changes,
          reduce: %{},
          do: (acc -> Map.update(acc, c, [l], &(&1 ++ [l])))

    for {change, [newest | _] = ls} <- by_change,
        MapSet.member?(handed, newest.id),
        at = until(ls),
        at != nil and DateTime.compare(now, at) == :lt,
        into: %{},
        do: {change, at}
  end

  @doc "`status`'s lines: each backing-off change with the time its next loop may start."
  @spec lines(Path.t(), DateTime.t()) :: [String.t()]
  def lines(root, now) do
    for {change, at} <- Enum.sort(deadlines(root, now)),
        do: "#{change}: backing off until #{stamp(at)}"
  end

  @doc "An instant as `status` and the watch print it."
  @spec stamp(DateTime.t()) :: String.t()
  def stamp(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
