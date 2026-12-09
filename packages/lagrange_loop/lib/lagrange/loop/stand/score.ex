defmodule Lagrange.Loop.Stand.Score do
  @moduledoc """
  One score per loop run, derived from the store (`coding-loop/FR-2191`):
  outcome, turns, tokens and dollars per model, wall time, review
  send-backs, closed tasks and liveness failures, with its source
  `stand:<scenario>` or `host:<loop>`. `summary/1` folds a group and marks
  one of fewer than 5 runs `too_few`; `compare/2` gives each figure's change.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Store.{Event, Loop}

  @few 5
  @figures [:usd_per_landed_task, :sendbacks_per_change, :turns_per_run, :wall_s_per_run]

  @doc "The scores of the finished loops under `opts`: `:since` (a `DateTime`), `:scenario`, `:root`."
  def all(opts \\ []) do
    since = opts[:since] || ~U[1970-01-01 00:00:00Z]

    loops =
      Loop
      |> Ash.Query.filter(outcome not in [:running, :waiting] and inserted_at >= ^since)
      |> then(&if(r = opts[:root], do: Ash.Query.filter(&1, repo_root == ^r), else: &1))
      |> Ash.read!()

    ids = Enum.map(loops, & &1.id)

    events =
      Event |> Ash.Query.filter(loop_id in ^ids) |> Ash.read!() |> Enum.group_by(& &1.loop_id)

    scores = for l <- loops, do: of(l, Map.get(events, l.id, []))

    case opts[:scenario] do
      nil -> scores
      name -> Enum.filter(scores, &(&1.source == "stand:" <> name))
    end
  end

  @doc "The score of `loop` from its events."
  def of(loop),
    do: of(loop, Event |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id}) |> Ash.read!())

  @doc "The score of `loop` from `events`, its events."
  def of(loop, events) do
    turns = for %{kind: "turn", data: d} <- events, do: d
    coder = Enum.reject(turns, &(&1["role"] == "reviewer"))
    stand = Enum.find(events, &(&1.kind == "stand"))

    %{
      loop: loop.id,
      source:
        if(stand,
          do: "stand:" <> stand.data["scenario"],
          else: "host:" <> String.slice(loop.id, 0, 8)
        ),
      outcome: loop.outcome,
      changes: length(loop.changes),
      turns: length(coder),
      tokens: per_model(turns, &tokens/1),
      usd: per_model(turns, &(&1["cost_usd"] || 0)),
      wall_ms: Enum.sum(for t <- turns, do: t["wall_ms"] || 0),
      sendbacks: Enum.count(events, &(&1.kind == "reviewed" and &1.data["verdict"] != "pass")),
      landed: Enum.count(events, &(&1.kind == "closed")),
      liveness: Enum.count(events, &(&1.kind == "stand" and &1.data["failure"] != nil)),
      settings: settings(turns)
    }
  end

  defp tokens(t),
    do: Enum.sum(for k <- ~w(input cache_creation cache_read output), do: t[k] || 0)

  defp per_model(turns, figure) do
    turns
    |> Enum.group_by(&(&1["model"] || "unknown"))
    |> Map.new(fn {model, ts} -> {model, Enum.sum(Enum.map(ts, figure))} end)
  end

  # The setting values the run's turns read, by key `<role>_effort` and
  # `<role>_model`, the last turn of each role winning.
  defp settings(turns) do
    for t <- turns, role = t["role"], field <- ~w(effort model), t[field] != nil, into: %{} do
      {"#{role}_#{field}", to_string(t[field])}
    end
  end

  @doc "`scores` by the value of the setting `key`, a missing value as `\"-\"`."
  def group(scores, key), do: Enum.group_by(scores, &Map.get(&1.settings, key, "-"))

  @doc "The figures of a group: its size, `too_few` under #{@few} runs, and each figure."
  def summary(scores) do
    n = length(scores)
    landed = sum(scores, :landed)
    usd = Enum.sum(for s <- scores, {_m, v} <- s.usd, do: v)

    %{
      runs: n,
      too_few: n < @few,
      usd_per_landed_task: ratio(usd, landed),
      sendbacks_per_change: ratio(sum(scores, :sendbacks), sum(scores, :changes)),
      turns_per_run: ratio(sum(scores, :turns), n),
      wall_s_per_run: ratio(sum(scores, :wall_ms) / 1000, n),
      liveness: sum(scores, :liveness)
    }
  end

  @doc "Each figure of summaries `a` and `b` with its change from `a` to `b`, `nil` when one is unknown."
  def compare(a, b) do
    for f <- @figures do
      {f, a[f], b[f], if(a[f] && b[f], do: Float.round(b[f] - a[f], 4))}
    end
  end

  @doc "One run's figure `metric` (a summary figure name), for a tuning's guard."
  def metric(score, metric), do: summary([score])[String.to_existing_atom(metric)]

  @doc "The figure names a guard may name."
  def figures, do: Enum.map(@figures, &Atom.to_string/1)

  defp sum(scores, key), do: Enum.sum(Enum.map(scores, &Map.fetch!(&1, key)))

  defp ratio(_x, 0), do: nil
  defp ratio(x, y), do: Float.round(x / y, 4)
end
