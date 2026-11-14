defmodule Lagrange.Loop.Steward.Budget do
  @moduledoc """
  The steward's budget (`coding-loop/FR-367`, design D5), kept in its state
  file: the turns and tokens its actions report, summed per UTC day against
  the policy's caps, and the tries of each trigger, which count only while
  no new row of the trigger's subject (its commit, else its run, else the
  row itself) has landed. Tries are counted per policy entry and trigger, so
  a trigger that thrashes stops only itself.
  """
  @moduledoc tier: :internal

  @thrash 3

  @doc "The UTC day of `now`, `YYYY-MM-DD`."
  @spec day(DateTime.t()) :: String.t()
  def day(now), do: now |> DateTime.to_date() |> Date.to_iso8601()

  @doc "Why the steward stops for the rest of the UTC day of `now`, or nil."
  @spec capped(map(), map(), DateTime.t()) :: String.t() | nil
  def capped(caps, state, now) do
    day = day(now)
    spent = get_in(state, ["spend", day]) || %{}

    Enum.find_value([turns: :turns_per_day, tokens: :tokens_per_day], fn {what, cap} ->
      used = spent[Atom.to_string(what)] || 0
      limit = caps[cap]

      if limit && used >= limit,
        do:
          "the steward stopped at its cap of #{limit} #{what} a day " <>
            "(#{used} spent on #{day}) until 00:00 UTC"
    end)
  end

  @doc "`state` with `usage` (`%{turns:, tokens:}` or nil) added to the day of `now`."
  @spec spend(map(), DateTime.t(), map() | nil) :: map()
  def spend(state, _now, nil), do: state

  def spend(state, now, usage) do
    day = day(now)
    spent = get_in(state, ["spend", day]) || %{}

    today = %{
      "turns" => (spent["turns"] || 0) + (usage[:turns] || 0),
      "tokens" => (spent["tokens"] || 0) + (usage[:tokens] || 0)
    }

    Map.put(state, "spend", %{day => today})
  end

  @doc "The tries of `key` on `trigger` since the last row of its subject in `rows`."
  @spec tries(map(), String.t(), [map()], map()) :: non_neg_integer()
  def tries(state, key, rows, trigger) do
    case get_in(state, ["tries", key]) do
      %{"count" => n, "seen" => seen} when is_integer(n) ->
        if seen == last_of_subject(rows, trigger), do: n, else: 0

      _ ->
        0
    end
  end

  @doc "`state` with `n` tries of `key` recorded against the last row of its subject."
  @spec tried(map(), String.t(), [map()], map(), pos_integer()) :: map()
  def tried(state, key, rows, trigger, n),
    do: put_in(state, ["tries", key], %{"count" => n, "seen" => last_of_subject(rows, trigger)})

  @doc "Whether `key` was tried three times on `trigger` with no new row since."
  @spec thrash?(map(), String.t(), [map()], map()) :: boolean()
  def thrash?(state, key, rows, trigger), do: tries(state, key, rows, trigger) >= @thrash

  # The id of the last row, not the steward's own, about what `trigger` is about.
  defp last_of_subject(rows, trigger) do
    same =
      cond do
        is_binary(trigger["commit"]) -> &(&1["commit"] == trigger["commit"])
        is_binary(trigger["run"]) -> &(&1["run"] == trigger["run"])
        true -> &(&1["id"] == trigger["id"])
      end

    rows
    |> Enum.filter(&(&1["row"] != "steward" and &1["repo"] == trigger["repo"] and same.(&1)))
    |> List.last(%{})
    |> Map.get("id")
  end
end
