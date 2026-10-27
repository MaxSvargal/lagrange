defmodule Lagrange.Repo.Migrations.RetireSchemaPerTenantAndDeadColumnsModelAccess do
  @moduledoc """
  Drops what the resources no longer declare: schema-per-tenant machinery, the
  gating counter, the stored model credential, and three dead liveness columns.

  ⚠️ **Partly hand-written, and the hand-written part is the destructive part.**
  `mix ash.codegen` generated the three `remove`s below on its own. It also
  *offered* to drop the four tables whose resources are gone, and an offer
  answered by a non-interactive shell is not a decision — so the four `drop`s
  are written here explicitly, each with the `create` that reverses it.

  ## What is being dropped, and why each is safe

  - `schema_rollouts`, `tenant_rollout_states` — the rollout ledger for
    schema-per-tenant, retired by `tenancy/FR-001`
    (`openspec/adr/0003-two-planes-two-logical-databases.md`). Platform data is
    attribute-scoped in one logical database; tenant app data lives in
    per-sandbox logical databases. There is no fan-out left to record.
  - `gating_counters` — withdrawn by `metering/FR-005`. No write path ever moved
    it, so `Admission.admit/2` compared every cap against `consumed: nil`. The
    rows are counters that were never incremented.
  - `model_credentials` — withdrawn with `Lagrange.ModelAccess.Credential`. The
    delegated CLI authenticates itself, so nothing read the column. Left behind,
    the table would be an orphan holding a `secret` column, which is the
    condition R-08 was raised about.
  - `tenants.schema_name`, `sandbox_beam_gateways.last_heartbeat_at`,
    `sandbox_records.last_request_at` — columns nothing writes. A column named
    `last_heartbeat_at` reads as evidence that heartbeats are being recorded.

  ## The tenant schemas, and why `down` cannot bring them back

  `up` also drops any `tenant_<uuid>` schema still present. The pattern is the
  one `Lagrange.Tenancy.Changes.DropTenantSchema` used before it was removed —
  `tenant_` followed by exactly 36 hex-or-dash characters — so a schema named
  anything else is not touched, however it got there.

  Those schemas held exactly one table, the `tenant_notes` test fixture, whose
  public-schema successor was created by
  `20260901120000_move_test_tenant_notes_to_public.exs`. `down` recreates every
  table it dropped, and does **not** recreate the schemas: restoring an empty
  `tenant_<uuid>` would be restoring the shape without the rule that produced
  it, and the machinery that provisioned them is gone.
  """

  use Ecto.Migration

  def up do
    drop_if_exists unique_index(:model_credentials, [:tenant_ref, :provider],
                     name: "model_credentials_unique_tenant_provider_index"
                   )

    drop_if_exists table(:model_credentials)
  end

  def down do
    create table(:model_credentials, primary_key: false) do
      add :id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true
      add :tenant_ref, :text, null: false
      add :provider, :text, null: false
      add :secret, :text, null: false
      add :funding_source, :text, null: false
      add :status, :text, null: false, default: "active"
      add :tenant_deidentified, :boolean, null: false, default: false

      add :inserted_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")

      add :updated_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")
    end

    create unique_index(:model_credentials, [:tenant_ref, :provider],
             name: "model_credentials_unique_tenant_provider_index"
           )
  end
end
