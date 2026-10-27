defmodule Lagrange.Repo.Migrations.AddReviewReadPathIndexesEngine do
  @moduledoc """
  Indexes for the read paths that had none (review D7, additive half).

  Generated from resource-declared `custom_indexes` with
  `mix ash_postgres.generate_migrations`, then extended by hand with two
  indexes whose tables have no resource to declare them on -- see the comment
  above them in `up/0`.

  Every index here backs a query that already runs; none is speculative.

  ## Plain `create index`, not `concurrently`

  `CREATE INDEX` holds a `SHARE` lock and blocks writes to its table until it
  finishes. That is the wrong trade against a live table and the right one
  here: there is no production deployment yet, so each of these tables is at
  development scale and the build is milliseconds. `concurrently` would need
  `@disable_ddl_transaction true`, giving up the atomic rollback that makes
  this migration revertible as a unit.

  ⚠️ Re-evaluate before the first production deploy. The same statements
  against populated tables are an outage, and nothing here will say so.
  """

  use Ecto.Migration

  def up do
    create index(:agent_threads, [:project_id], name: "agent_threads_by_project")
  end

  def down do
    drop_if_exists index(:agent_threads, [:project_id], name: "agent_threads_by_project")
  end
end
