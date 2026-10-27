defmodule Lagrange.Repo.Migrations.RenameEngineTables do
  @moduledoc """
  Renames the engine's tables with their indexes, constraints and sequences,
  and leaves an updatable view under each old name that also exposes
  `xmax`, which an `AshPostgres` upsert returns (`engine/FR-427`).
  """

  use Ecto.Migration

  @tables [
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

  @long_index {"agent_experiment_assignments_one_assignment_per_project_index",
               "engine_eval_experiment_assignments_one_per_project_index"}

  def up, do: Enum.each(statements(), &execute/1)

  def down, do: Enum.each(down_statements(), &execute/1)

  @doc false
  def statements do
    {old_index, new_index} = @long_index

    ["ALTER INDEX #{old_index} RENAME TO #{new_index}"] ++
      Enum.flat_map(@tables, fn {old, new} ->
        [
          "ALTER TABLE #{old} RENAME TO #{new}",
          rename_owned(new, old, new),
          "CREATE VIEW #{old} AS SELECT *, xmax FROM #{new}"
        ]
      end)
  end

  @doc false
  def down_statements do
    {old_index, new_index} = @long_index

    Enum.map(@tables, fn {old, _new} -> "DROP VIEW #{old}" end) ++
      ["ALTER INDEX #{new_index} RENAME TO #{old_index}"] ++
      Enum.flat_map(@tables, fn {old, new} ->
        ["ALTER TABLE #{new} RENAME TO #{old}", rename_owned(old, new, old)]
      end)
  end

  defp rename_owned(table, from, to) do
    prefix = from <> "_"
    keep = String.length(from) + 1

    """
    DO $$
    DECLARE r record;
    BEGIN
      FOR r IN
        SELECT conname AS name FROM pg_constraint
        WHERE conrelid = 'public.#{table}'::regclass
          AND contype NOT IN ('p', 'u', 'x')
          AND left(conname, #{String.length(prefix)}) = '#{prefix}'
      LOOP
        EXECUTE format('ALTER TABLE %I RENAME CONSTRAINT %I TO %I',
          '#{table}', r.name, '#{to}' || substr(r.name, #{keep}));
      END LOOP;

      FOR r IN
        SELECT i.relname AS name FROM pg_index x JOIN pg_class i ON i.oid = x.indexrelid
        WHERE x.indrelid = 'public.#{table}'::regclass
          AND left(i.relname, #{String.length(prefix)}) = '#{prefix}'
      LOOP
        EXECUTE format('ALTER INDEX %I RENAME TO %I', r.name, '#{to}' || substr(r.name, #{keep}));
      END LOOP;

      FOR r IN
        SELECT s.relname AS name FROM pg_class s JOIN pg_depend d ON d.objid = s.oid
        WHERE s.relkind = 'S' AND d.refobjid = 'public.#{table}'::regclass
          AND d.deptype IN ('a', 'i')
          AND left(s.relname, #{String.length(prefix)}) = '#{prefix}'
      LOOP
        EXECUTE format('ALTER SEQUENCE %I RENAME TO %I', r.name, '#{to}' || substr(r.name, #{keep}));
      END LOOP;
    END $$
    """
  end
end
