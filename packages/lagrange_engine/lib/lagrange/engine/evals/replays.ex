defmodule Lagrange.Engine.Evals.Replays do
  @moduledoc """
  A replay's cost estimate (`agents/FR-284`): each item's route at
  its median cost per live run over 30 days, times the arms. A route with no
  figure takes the median over every route, and the estimate says so.
  """
  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Artifact
  alias Lagrange.Engine.Evals.Experiments.Figures
  alias Lagrange.Engine.Evals.Replay
  alias Lagrange.Engine.Evals.Replays.ReplayWorker
  alias Lagrange.Engine.Evals.Replays.Rerun
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.RunEvent

  @days 30

  @doc """
  Prepares, as `operator`, a replay of `experiment_id` over `golden_set_id`.
  `opts`: `:mode` (`:live`, `:record`, `:recorded`), `:recorded_from_id`,
  `:arm_b_id` and `:reason`.
  """
  @spec prepare(struct(), Ash.UUID.t(), Ash.UUID.t(), keyword()) ::
          {:ok, Replay.t()} | {:error, term()}
  def prepare(operator, experiment_id, golden_set_id, opts \\ []) do
    %{
      experiment_id: experiment_id,
      golden_set_id: golden_set_id,
      mode: Keyword.get(opts, :mode, :live),
      recorded_from_id: opts[:recorded_from_id],
      arm_b_id: opts[:arm_b_id],
      reason: Keyword.get(opts, :reason, "replay")
    }
    |> Map.reject(fn {_field, value} -> is_nil(value) end)
    |> Engine.prepare_replay(actor: operator)
  end

  @doc "Starts the prepared replay `replay_id` as `operator` and answers it once finished."
  @spec start_and_await(struct(), Ash.UUID.t(), keyword()) ::
          {:ok, Replay.t()} | {:error, term()}
  def start_and_await(operator, replay_id, opts \\ []) do
    with {:ok, replay} <- Engine.get_replay(replay_id, actor: operator),
         {:ok, _running} <-
           Engine.start_replay(replay, %{reason: Keyword.get(opts, :reason, "replay")},
             actor: operator
           ) do
      advance(replay_id)
    end
  end

  defp advance(replay_id) do
    replay = Ash.get!(Replay, replay_id, authorize?: false, load: [:golden_set, :arm_a, :arm_b])

    case ReplayWorker.advance(replay) do
      :ok ->
        Ash.get(Replay, replay_id, authorize?: false)

      {:snooze, _seconds} ->
        replay_id |> run_ids() |> Rerun.await()
        advance(replay_id)

      error ->
        error
    end
  end

  defp run_ids(replay_id) do
    replay_id
    |> Engine.replay_pairs!(authorize?: false)
    |> Enum.flat_map(&[&1.run_a_id, &1.run_b_id])
    |> Enum.reject(&is_nil/1)
  end

  @doc """
  Each pair of `replay`, by item key, with `fields` of both runs' figures
  (`outcome/1`): `%{item: key, a: %{...}, b: %{...}}`.
  """
  @spec pair_figures(Replay.t(), [atom()]) :: [map()]
  def pair_figures(%Replay{id: id}, fields) do
    id
    |> Engine.replay_pairs!(authorize?: false)
    |> Enum.sort_by(& &1.item_key)
    |> Enum.map(fn pair ->
      %{
        item: pair.item_key,
        a: pair.run_a_id |> outcome() |> Map.take(fields),
        b: pair.run_b_id |> outcome() |> Map.take(fields)
      }
    end)
  end

  @doc """
  What a replay compares of a run: its state and terminal cause, whether it
  completed (`built?`), the keys of the artifacts it kept (its recordings
  aside) and each check's verdict, in order.
  """
  @spec outcome(Ash.UUID.t() | Run.t() | nil) :: map()
  def outcome(nil), do: %{}

  def outcome(run_id) when is_binary(run_id),
    do: outcome(Ash.get!(Run, run_id, authorize?: false))

  def outcome(%Run{} = run) do
    %{
      state: run.state,
      terminal_cause: run.terminal_cause,
      built?: run.state == :completed,
      artifact_keys: artifact_keys(run),
      verdict: verdicts(run)
    }
  end

  defp artifact_keys(run) do
    Artifact
    |> Ash.Query.filter(
      run_id == ^run.id and type != :executor_recording and not is_nil(key) and
        is_nil(forgotten_at)
    )
    |> Ash.Query.select([:key])
    |> Ash.read!(tenant: run.tenant_id, authorize?: false)
    |> Enum.map(& &1.key)
    |> Enum.sort()
  end

  defp verdicts(run) do
    RunEvent
    |> Ash.Query.filter(run_id == ^run.id and kind == :check_judged)
    |> Ash.Query.sort(seq: :asc)
    |> Ash.read!(tenant: run.tenant_id, authorize?: false)
    |> Enum.map(fn %{payload: payload} ->
      [
        to_string(payload["check"] || payload[:check]),
        to_string(payload["verdict"] || payload[:verdict])
      ]
    end)
  end

  @doc "The estimate of `items` run once per arm, `arms` times, from the live figures."
  @spec estimate([map()], pos_integer()) :: map()
  def estimate(items, arms) do
    {medians, global} = medians()
    estimate(items, arms, medians, global)
  end

  @doc """
  The estimate, pure: `medians` is each route's median cost per run (a route
  name string to USD), `global` the median over every route, or `nil`.
  """
  @spec estimate([map()], pos_integer(), %{String.t() => float()}, float() | nil) :: map()
  def estimate(items, arms, medians, global) do
    routes =
      items
      |> Enum.frequencies_by(& &1["route"])
      |> Map.new(fn {route, count} ->
        {per_run, source} =
          case {Map.get(medians, route), global} do
            {nil, nil} -> {0.0, "none"}
            {nil, global} -> {global, "global"}
            {median, _global} -> {median, "route"}
          end

        {route,
         %{
           "items" => count,
           "per_run" => per_run,
           "source" => source,
           "cost" => count * arms * per_run
         }}
      end)

    %{
      "items" => length(items),
      "arms" => arms,
      "runs" => length(items) * arms,
      "routes" => routes,
      "cost_usd" => routes |> Map.values() |> Enum.map(& &1["cost"]) |> Enum.sum() |> round_usd()
    }
  end

  defp round_usd(value), do: Float.round(value * 1.0, 4)

  @doc "An estimate in words: `$19.20 for 24 runs`."
  @spec describe(map()) :: String.t()
  def describe(estimate),
    do: "#{usd(estimate["cost_usd"])} for #{estimate["runs"]} runs"

  @doc "One line per route of an estimate: its items, cost per run and where that came from."
  @spec route_lines(map()) :: [String.t()]
  def route_lines(estimate) do
    estimate
    |> Map.get("routes", %{})
    |> Enum.sort()
    |> Enum.map(fn {route, row} ->
      "  #{route}: #{row["items"]} items at #{usd(row["per_run"])} a run (#{source(row["source"])})"
    end)
  end

  defp usd(value), do: "$" <> :erlang.float_to_binary((value || 0) * 1.0, decimals: 2)

  defp source("route"), do: "the route's median over #{@days} days"
  defp source("global"), do: "no runs on this route; the median over every route"
  defp source(_none), do: "no runs to estimate from"

  defp medians do
    from = DateTime.add(Lagrange.Engine.Clock.now(), -@days * 86_400, :second)

    runs =
      Run
      |> Ash.Query.filter(
        origin == :live and inserted_at >= ^from and not is_nil(route) and
          state in ^Run.terminal_states()
      )
      |> Ash.Query.select([:id, :route])
      |> Ash.read!(authorize?: false)

    costs = Figures.run_costs(Enum.map(runs, & &1.id))
    cost = &Map.get(costs, &1.id, 0.0)

    medians =
      runs
      |> Enum.group_by(&to_string(&1.route))
      |> Map.new(fn {route, runs} -> {route, Figures.median(Enum.map(runs, cost))} end)

    global = if runs == [], do: nil, else: Figures.median(Enum.map(runs, cost))
    {medians, global}
  end
end
