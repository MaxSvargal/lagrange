defmodule Lagrange.Repo.Migrations.RecordThatAProvisionIsRunning do
  @moduledoc """
  Adds `tenants.provision_claim_expires_at` (017 `FR-052`).

  Recorded evidence that something is provisioning a row, so that a provision
  that is merely slow can be told apart from one that died. See
  `Lagrange.Tenancy.Stranded`.

  ## The disposition of the rows that predate it

  ⚠️ Stated rather than left implicit, because `FR-054`'s amendment is about
  exactly this omission: every row already on disk gets `NULL`, and `NULL` is
  **tolerated on purpose**. It is the same answer the column gives for a
  provision that returned — *nothing is provisioning this* — which is true of
  every row that existed before this migration ran, since no process from before
  it is still running. Nothing needs backfilling and nothing is left ambiguous.

  Generated with `mix ash_postgres.generate_migrations`; the moduledoc is not.
  """

  use Ecto.Migration

  def up do
    alter table(:tenants) do
      add :provision_claim_expires_at, :utc_datetime_usec
    end
  end

  def down do
    alter table(:tenants) do
      remove :provision_claim_expires_at
    end
  end
end
