defmodule Lagrange.Repo.Migrations.RouteAndExperimentRuns do
  @moduledoc """
  A run's route, who decided it, why, its origin and its arm
  (`agents/FR-282`). Existing runs are backfilled from `starting_stage`,
  decided by `rule` for `backfill`.
  """

  use Ecto.Migration

  def up do
    alter table(:agent_runs) do
      add :route, :text
      add :route_decided_by, :text
      add :route_reason, :text
      add :route_facts, :map, null: false, default: %{}
      add :origin, :text, null: false, default: "live"
      add :experiment_arm_id, :uuid
    end

    execute("""
    UPDATE agent_runs SET
      route = CASE starting_stage
                WHEN 'briefer' THEN 'brief'
                WHEN 'coder' THEN 'app_tweak'
                ELSE 'app_change'
              END,
      route_decided_by = 'rule',
      route_reason = 'backfill'
    """)

    alter table(:agent_runs) do
      modify :route, :text, null: false
      modify :route_decided_by, :text, null: false
      modify :route_reason, :text, null: false
    end

    create index(:agent_runs, [:inserted_at], name: "agent_runs_inserted_at")

    create index(:agent_runs, [:route, :inserted_at], name: "agent_runs_route_inserted_at")

    create index(:agent_runs, [:experiment_arm_id],
             name: "agent_runs_experiment_arm",
             where: "experiment_arm_id IS NOT NULL"
           )
  end

  def down do
    drop_if_exists index(:agent_runs, [:experiment_arm_id], name: "agent_runs_experiment_arm")

    drop_if_exists index(:agent_runs, [:route, :inserted_at],
                     name: "agent_runs_route_inserted_at"
                   )

    drop_if_exists index(:agent_runs, [:inserted_at], name: "agent_runs_inserted_at")

    alter table(:agent_runs) do
      remove :experiment_arm_id
      remove :origin
      remove :route_facts
      remove :route_reason
      remove :route_decided_by
      remove :route
    end
  end
end
