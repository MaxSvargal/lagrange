defmodule Lagrange.Engine.Evals.Replays.Command do
  @moduledoc """
  A product's replay task (`admin-console/FR-031`): prepares a replay
  of an experiment over the current version of a golden set as an operator,
  prints its estimate, and starts it only when confirmed.
  """
  @moduledoc tier: :public
  alias Lagrange.Engine
  alias Lagrange.Engine.Evals.Replays

  @doc """
  Prepares the replay of experiment `key` over golden set `set` as the
  operator registered as `opts[:as]`, with `opts[:reason]`, and starts it
  when `opts[:confirm?]` is true. `opts[:mode]` is `:live` (the default),
  `:record` or `:recorded`, the last replaying the recordings of the replay
  `opts[:from]` names (`agents/FR-423`). Returns the lines to print.
  """
  @spec run(String.t(), String.t(), keyword()) :: {:ok, [String.t()]} | {:error, String.t()}
  def run(key, set, opts) do
    with {:ok, operator} <- operator(opts[:as]),
         {:ok, experiment} <- experiment(key, operator),
         {:ok, golden_set} <- golden_set(set, operator),
         {:ok, replay} <- prepare(experiment, golden_set, opts, operator) do
      estimate = [
        "replay #{replay.id} of #{experiment.key} over #{golden_set.name} v#{golden_set.version}",
        "estimate #{Replays.describe(replay.estimate)}"
        | Replays.route_lines(replay.estimate)
      ]

      if opts[:confirm?] == true,
        do: start(replay, opts[:reason], operator, estimate),
        else: {:ok, estimate ++ ["not started: run again with --confirm to start it"]}
    end
  end

  defp operator(email) do
    case Lagrange.Engine.Tenants.operator_by_email(email) do
      {:ok, operator} -> {:ok, operator}
      {:error, _missing} -> {:error, "no operator is registered as #{email}"}
    end
  end

  defp experiment(key, operator) do
    case Engine.list_experiments!(actor: operator, query: [filter: [key: key]]) do
      [experiment] -> {:ok, experiment}
      [] -> {:error, "no experiment is called #{key}"}
    end
  end

  defp golden_set(name, operator) do
    case Engine.current_golden_sets!(actor: operator, query: [filter: [name: name]]) do
      [golden_set] -> {:ok, golden_set}
      [] -> {:error, "no golden set is called #{name}"}
    end
  end

  defp prepare(experiment, golden_set, opts, operator) do
    %{
      experiment_id: experiment.id,
      golden_set_id: golden_set.id,
      reason: opts[:reason],
      mode: Keyword.get(opts, :mode, :live),
      recorded_from_id: opts[:from]
    }
    |> Engine.prepare_replay(actor: operator)
    |> refused("prepare")
  end

  defp start(replay, reason, operator, lines) do
    with {:ok, replay} <-
           replay
           |> Engine.start_replay(%{reason: reason}, actor: operator)
           |> refused("start"),
         do: {:ok, lines ++ ["started: replay #{replay.id} is #{replay.status}"]}
  end

  defp refused({:ok, record}, _act), do: {:ok, record}

  defp refused({:error, error}, act),
    do: {:error, "could not #{act} the replay: #{Exception.message(error)}"}
end
