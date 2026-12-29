defmodule Gatehouse.OpenSpec.BacklogHygiene do
  @moduledoc """
  The open changes that may be duplicates of each other, and those nothing
  has touched for 30 days (`verification/FR-9125`). Reads only.
  """

  alias Gatehouse.OpenSpec.{Related, Tree}

  @shared_words 3
  @stale_days 30

  @type pair :: %{a: String.t(), b: String.t(), scores: {float(), float()}}
  @type stale :: %{change: String.t(), last: Date.t()}

  @doc """
  The report's lines, pairs first. `ran:` names the changes a loop ran in
  the last 30 days; `now:` and `pair_threshold:` stand in for the clock and
  the setting.
  """
  @spec lines(Path.t(), keyword()) :: [String.t()]
  def lines(root, opts \\ []) do
    for(
      %{a: a, b: b, scores: {ab, ba}} <- pairs(root, opts),
      do: "pair #{a} #{b} #{number(ab)} #{number(ba)}"
    ) ++
      for %{change: change, last: last} <- stale(root, opts),
          do: "stale #{change} last commit #{last}"
  end

  @doc """
  Each pair of open changes whose names share a leading run of three words,
  or of which one's proposal scores above the threshold against the other,
  once, by name; `scores` are of `a`'s text against `b` and of `b`'s against `a`.
  """
  @spec pairs(Path.t(), keyword()) :: [pair()]
  def pairs(root, opts \\ []) do
    threshold =
      opts[:pair_threshold] || Gatehouse.OpenSpec.settings(root)[:pair_threshold]

    scores = Related.pair_scores(root)
    named = root |> ids() |> named()

    scored = for {{a, b}, score} <- scores, score > threshold, do: Enum.min_max([a, b])

    for {a, b} <- Enum.sort(Enum.uniq(named ++ scored)),
        do: %{a: a, b: b, scores: {scores[{a, b}] || 0.0, scores[{b, a}] || 0.0}}
  end

  @doc "Each open change with no commit to its directory and no loop run in 30 days, by name."
  @spec stale(Path.t(), keyword()) :: [stale()]
  def stale(root, opts \\ []) do
    now = opts[:now] || DateTime.utc_now()
    ran = MapSet.new(opts[:ran] || [])
    since = DateTime.add(now, -@stale_days, :day)

    for change <- Tree.load(root, Gatehouse.OpenSpec.settings(root)).changes,
        change.id not in ran,
        %DateTime{} = last <- [last_commit(root, change.dir)],
        DateTime.before?(last, since),
        do: %{change: change.id, last: DateTime.to_date(last)}
  end

  defp ids(root),
    do: Enum.map(Tree.load(root, Gatehouse.OpenSpec.settings(root)).changes, & &1.id)

  defp named(ids) do
    for {[_, _, _], group} <-
          Enum.group_by(ids, &(&1 |> String.split("-") |> Enum.take(@shared_words))),
        a <- group,
        b <- group,
        a < b,
        do: {a, b}
  end

  # nil for a folder no commit holds yet: it was only just written.
  defp last_commit(root, dir) do
    with {out, 0} <-
           System.cmd("git", ["log", "-1", "--format=%ct", "--", dir],
             cd: root,
             stderr_to_stdout: true
           ),
         {seconds, _} <- Integer.parse(out) do
      DateTime.from_unix!(seconds)
    else
      _ -> nil
    end
  end

  defp number(score), do: :erlang.float_to_binary(score / 1, decimals: 1)
end
