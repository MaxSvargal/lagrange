defmodule Lagrange.Repo.Migrations.DropTheOldEngineNames do
  @moduledoc """
  Moves the jobs an old node stored after `MoveEngineJobs` ran, then drops the
  views under the old engine table names (`engine/FR-427`).
  """

  use Ecto.Migration

  @move "20261015003700_move_engine_jobs.exs"

  @views [
    {"agent_runs", "engine_runs"},
    {"agent_run_stages", "engine_stages"},
    {"agent_decision_gates", "engine_gates"},
    {"agent_run_stage_tool_counts", "engine_stage_tool_counts"},
    {"agent_experiments", "engine_eval_experiments"},
    {"agent_experiment_arms", "engine_eval_experiment_arms"},
    {"agent_experiment_assignments", "engine_eval_experiment_assignments"},
    {"agent_golden_sets", "engine_eval_golden_sets"},
    {"agent_replays", "engine_eval_replays"},
    {"agent_replay_pairs", "engine_eval_replay_pairs"},
    {"agent_project_plans", "project_plans"},
    {"reply_suggestions", "engine_reply_suggestions"},
    {"agent_messages", "engine_messages"},
    {"agent_threads", "engine_threads"},
    {"agent_run_events", "engine_run_events"},
    {"agent_run_cursors", "engine_run_cursors"},
    {"agent_run_directives", "engine_run_directives"},
    {"agent_run_walls", "engine_run_walls"},
    {"agent_profile_layers", "engine_profile_layers"},
    {"agent_prompt_versions", "engine_prompt_versions"},
    {"agent_tenant_admissions", "engine_tenant_admissions"}
  ]

  def up, do: Enum.each(statements(), &execute/1)

  def down do
    Enum.each(@views, fn {old, new} ->
      execute("CREATE VIEW #{old} AS SELECT *, xmax FROM #{new}")
    end)
  end

  @doc false
  def statements do
    unless Code.ensure_loaded?(Lagrange.Repo.Migrations.MoveEngineJobs) do
      Code.require_file(@move, __DIR__)
    end

    Lagrange.Repo.Migrations.MoveEngineJobs.statements() ++
      Enum.map(@views, fn {old, _new} -> "DROP VIEW IF EXISTS #{old}" end)
  end
end
