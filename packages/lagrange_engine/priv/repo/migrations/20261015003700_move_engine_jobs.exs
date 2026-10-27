defmodule Lagrange.Repo.Migrations.MoveEngineJobs do
  @moduledoc """
  Moves every stored Oban job, in every state, from its `Axonn.Agents` worker
  name to its `Lagrange.Engine` one and from queue `agent_runs` to `stages`
  (`engine/FR-427`).
  """

  use Ecto.Migration

  @renamed [
    {"Workers.RunStageWorker", "Workers.StageWorker"},
    {"AgentRun", "Run"},
    {"RunStage", "Stage"},
    {"DecisionGate", "Gate"},
    {"Experiment", "Evals.Experiment"},
    {"ExperimentArm", "Evals.ExperimentArm"},
    {"ExperimentAssignment", "Evals.ExperimentAssignment"},
    {"GoldenSet", "Evals.GoldenSet"},
    {"Replay", "Evals.Replay"},
    {"ReplayPair", "Evals.ReplayPair"},
    {"Experiments", "Evals.Experiments"},
    {"Replays", "Evals.Replays"},
    {"Profiles.Layer", "Profiles.LoadedLayer"},
    {"ProfileLayer", "Profiles.Layer"},
    {"PromptVersion", "Prompt.Version"},
    {"", ""}
  ]

  def up, do: Enum.each(statements(), &execute/1)

  def down, do: Enum.each(down_statements(), &execute/1)

  @doc false
  def statements do
    pairs =
      Enum.map(@renamed, fn {old, new} ->
        {name("Axonn.Agents", old), name("Lagrange.Engine", new)}
      end)

    Enum.map(pairs, &rename_worker/1) ++ [move_queue("agent_runs", "stages")]
  end

  @doc false
  def down_statements do
    pairs =
      Enum.map(@renamed, fn {old, new} ->
        {name("Lagrange.Engine", new), name("Axonn.Agents", old)}
      end)

    Enum.map(pairs, &rename_worker/1) ++ [move_queue("stages", "agent_runs")]
  end

  defp name(namespace, ""), do: namespace
  defp name(namespace, relative), do: namespace <> "." <> relative

  defp rename_worker({from, to}) do
    """
    UPDATE oban_jobs
    SET worker = '#{to}' || substr(worker, #{String.length(from) + 1})
    WHERE worker = '#{from}' OR left(worker, #{String.length(from) + 1}) = '#{from}.'
    """
  end

  defp move_queue(from, to), do: "UPDATE oban_jobs SET queue = '#{to}' WHERE queue = '#{from}'"
end
