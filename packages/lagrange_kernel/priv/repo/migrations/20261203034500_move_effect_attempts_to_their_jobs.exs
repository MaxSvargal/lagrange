defmodule Lagrange.Workspace.Repo.Migrations.MoveEffectAttemptsToTheirJobs do
  @moduledoc """
  Makes `effect_runs` a receipt (`platform/FR-152`): `completed_at` becomes
  `done_at`, an open run's last error moves into each of its jobs that holds
  no error, an operator's discard cancels the run's jobs, and `state`,
  `attempts` and `last_error` go.
  """

  use Ecto.Migration

  Module.register_attribute(__MODULE__, :contraction, persist: true)
  @contraction true

  @worker "Lagrange.Outbox.Workers.RunEffect"

  def up do
    rename table(:effect_runs), :completed_at, to: :done_at

    execute("""
    UPDATE oban_jobs j
    SET errors = array_append(j.errors, jsonb_build_object('at', now(), 'attempt', r.attempts, 'error', r.last_error))
    FROM effect_runs r
    WHERE j.worker = '#{@worker}'
      AND j.args->>'run_id' = r.id::text
      AND r.state <> 'done'
      AND r.last_error IS NOT NULL
      AND coalesce(array_length(j.errors, 1), 0) = 0
    """)

    execute("""
    UPDATE oban_jobs j
    SET state = 'cancelled', cancelled_at = now()
    FROM effect_runs r
    WHERE j.worker = '#{@worker}'
      AND j.args->>'run_id' = r.id::text
      AND r.state = 'discarded'
      AND j.state NOT IN ('discarded', 'cancelled')
    """)

    drop_if_exists index(:effect_runs, [:state, :inserted_at],
                     name: "effect_runs_state_inserted_at_index"
                   )

    alter table(:effect_runs) do
      remove :state
      remove :attempts
      remove :last_error
    end

    create index(:effect_runs, [:done_at], name: "effect_runs_done_at_index")
  end

  def down do
    drop_if_exists index(:effect_runs, [:done_at], name: "effect_runs_done_at_index")

    alter table(:effect_runs) do
      add :state, :text, null: false, default: "pending"
      add :attempts, :bigint, null: false, default: 0
      add :last_error, :text
    end

    execute("UPDATE effect_runs SET state = 'done' WHERE done_at IS NOT NULL")

    rename table(:effect_runs), :done_at, to: :completed_at

    create index(:effect_runs, [:state, :inserted_at],
             name: "effect_runs_state_inserted_at_index"
           )
  end
end
