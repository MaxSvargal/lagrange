defmodule Lagrange.Loop.Steward.Budget do
  @moduledoc """
  The steward's budget (`coding-loop/FR-367`, design D5), kept in its state
  file: the turns and tokens its actions report, summed per UTC day against
  the policy's caps, and the tries of each trigger, which count only while
  no new row of the trigger's subject (its commit, else its run, else the
  row itself) has landed. Tries are counted per policy entry and trigger, so
  a trigger that thrashes stops only itself. An entry whose action fails
  with one reason on three triggers in a row backs off as a whole
  (`coding-loop/FR-1613`).
  """
  @moduledoc tier: :internal

  @thrash 3
  @streak 3
  @backoff 15 * 60
  @backoff_max 16 * 3600
  @answers_per_day 60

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

  @doc """
  Why the steward stops the rule answers and closes of repository `repo` for
  the rest of the UTC day of `now` (`coding-loop/FR-1653`): the policy's
  `answers_per_day`, else #{@answers_per_day}, counted per repository so one
  repository cannot spend another's; or nil.
  """
  @spec answers_capped(map(), map(), DateTime.t(), String.t()) :: String.t() | nil
  def answers_capped(caps, state, now, repo) do
    day = day(now)
    used = get_in(state, ["spend", day, "repos", repo, "answers"]) || 0
    limit = caps[:answers_per_day] || @answers_per_day

    if used >= limit,
      do:
        "the steward stopped its rule answers of #{repo} at its cap of #{limit} a day " <>
          "(#{used} on #{day}) until 00:00 UTC"
  end

  @doc "How many times entry `id` answered or closed an ask of `run` (`coding-loop/FR-1653`)."
  @spec run_answers(map(), String.t(), String.t()) :: non_neg_integer()
  def run_answers(state, id, run), do: get_in(state, ["runs", id <> "|" <> run]) || 0

  @doc "`state` with one more answer of entry `id` to `run`."
  @spec answered(map(), String.t(), String.t()) :: map()
  def answered(state, id, run),
    do:
      Map.update(
        state,
        "runs",
        %{(id <> "|" <> run) => 1},
        &Map.update(&1, id <> "|" <> run, 1, fn n -> n + 1 end)
      )

  @doc """
  `state` with `usage` (`%{turns:, tokens:, answers:}` or nil) added to the
  day of `now`; answers count for repository `repo` too.
  """
  @spec spend(map(), DateTime.t(), map() | nil, String.t() | nil) :: map()
  def spend(state, now, usage, repo \\ nil)
  def spend(state, _now, nil, _repo), do: state

  def spend(state, now, usage, repo) do
    day = day(now)
    spent = get_in(state, ["spend", day]) || %{}

    today = %{
      "turns" => (spent["turns"] || 0) + (usage[:turns] || 0),
      "tokens" => (spent["tokens"] || 0) + (usage[:tokens] || 0)
    }

    answers = (spent["answers"] || 0) + (usage[:answers] || 0)
    today = if answers > 0, do: Map.put(today, "answers", answers), else: today
    repos = spent["repos"] || %{}

    repos =
      if is_binary(repo) and (usage[:answers] || 0) > 0,
        do: Map.update(repos, repo, %{"answers" => usage[:answers]}, &add_answers(&1, usage)),
        else: repos

    today = if repos == %{}, do: today, else: Map.put(today, "repos", repos)

    Map.put(state, "spend", %{day => today})
  end

  defp add_answers(spent, usage),
    do: Map.put(spent, "answers", (spent["answers"] || 0) + usage[:answers])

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

  @doc "When the backoff of entry `id` ends, while that is after `now` (`coding-loop/FR-1613`)."
  @spec backoff(map(), String.t(), DateTime.t()) :: DateTime.t() | nil
  def backoff(state, id, now) do
    with %{"until" => at} when is_binary(at) <- get_in(state, ["failing", id]),
         {:ok, until, _} <- DateTime.from_iso8601(at),
         :gt <- DateTime.compare(until, now) do
      until
    else
      _ -> nil
    end
  end

  @doc """
  `state` after entry `id` failed on `trigger_id` with `reason` at `now`,
  and the end of the backoff this failure starts, or nil: three distinct
  triggers failing with one reason start 15 minutes, and a probe after a
  backoff that fails the same way twice the last one, up to 16 hours.
  """
  @spec failed(map(), String.t(), String.t(), String.t(), DateTime.t()) ::
          {map(), DateTime.t() | nil}
  def failed(state, id, trigger_id, reason, now) do
    was = get_in(state, ["failing", id]) || %{}
    same = was["reason"] == reason
    triggers = if same, do: Enum.uniq((was["triggers"] || []) ++ [trigger_id]), else: [trigger_id]
    level = if same, do: was["level"] || 0, else: 0

    seconds =
      cond do
        same and is_binary(was["until"]) -> min(@backoff * Integer.pow(2, level), @backoff_max)
        length(triggers) >= @streak -> @backoff
        true -> nil
      end

    until = seconds && DateTime.add(now, seconds)

    failing = %{
      "reason" => reason,
      "triggers" => Enum.take(triggers, -@streak),
      "level" => if(seconds, do: level + 1, else: level),
      "until" => until && DateTime.to_iso8601(until)
    }

    {Map.update(state, "failing", %{id => failing}, &Map.put(&1, id, failing)), until}
  end

  @doc "`state` with the failure streak of entry `id` ended by a success."
  @spec succeeded(map(), String.t()) :: map()
  def succeeded(state, id), do: Map.update(state, "failing", %{}, &Map.delete(&1, id))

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
