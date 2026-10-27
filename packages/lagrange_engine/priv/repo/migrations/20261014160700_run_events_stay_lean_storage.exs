defmodule Lagrange.Repo.Migrations.RunEventsStayLeanStorage do
  @moduledoc """
  `lz4` for event payloads written from here on (metadata only, no rewrite),
  and each recorded stage's tool counts, once, from its `invoked` events.
  """
  use Ecto.Migration

  def up do
    execute("ALTER TABLE agent_run_events ALTER COLUMN payload SET COMPRESSION lz4")

    execute("""
    INSERT INTO agent_run_stage_tool_counts (id, run_id, stage_id, tool, calls)
    SELECT uuid_generate_v7(), run_id, stage_id, tool, calls
    FROM (
      SELECT run_id, stage_id, payload->>'name' AS tool,
             count(DISTINCT payload->>'tool_use_id') AS calls
      FROM agent_run_events
      WHERE kind = 'tool_call'
        AND payload->>'status' = 'invoked'
        AND stage_id IS NOT NULL
        AND payload->>'name' IS NOT NULL
      GROUP BY run_id, stage_id, payload->>'name'
    ) AS counted
    ON CONFLICT (stage_id, tool) DO NOTHING
    """)
  end

  def down do
    execute("ALTER TABLE agent_run_events ALTER COLUMN payload SET COMPRESSION default")
  end
end
