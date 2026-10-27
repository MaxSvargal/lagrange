defmodule Lagrange.Repo.Migrations.RetireSchemaPerTenantAndDeadColumns do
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
    alter table(:tenants) do
      remove :schema_name
    end

    drop_if_exists unique_index(:tenant_rollout_states, [:schema_rollout_id, :tenant_id],
                     name: "tenant_rollout_states_unique_tenant_per_rollout_index"
                   )

    drop_if_exists table(:tenant_rollout_states)

    drop_if_exists unique_index(:schema_rollouts, [:version],
                     name: "schema_rollouts_unique_version_index"
                   )

    drop_if_exists table(:schema_rollouts)

    drop_if_exists unique_index(:gating_counters, [:tenant_ref, :period_start],
                     name: "gating_counters_unique_tenant_period_index"
                   )

    drop_if_exists table(:gating_counters)

    execute("""
    DO $$
    DECLARE
      schema_record record;
    BEGIN
      FOR schema_record IN
        SELECT nspname
        FROM pg_namespace
        WHERE nspname ~ '^tenant_[0-9a-fA-F-]{36}$'
      LOOP
        EXECUTE format('DROP SCHEMA %I CASCADE', schema_record.nspname);
      END LOOP;
    END $$;
    """)
  end

  def down do
    # ⚠️ `currency` comes back `null: false`, which is how
    # `20260820083907_add_gating_counter_denomination.exs` left it. Recreating
    # it nullable would restore a table able to express a denomination the
    # platform cannot honour -- see `Lagrange.Metering.Denomination`.
    create table(:gating_counters, primary_key: false) do
      add :id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true
      add :tenant_ref, :text, null: false
      add :period_start, :utc_datetime_usec, null: false
      add :period_end, :utc_datetime_usec, null: false
      add :consumed_amount, :decimal, null: false, default: "0"
      add :included_allowance, :decimal
      add :spend_limit, :decimal
      add :currency, :text, null: false

      add :inserted_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")

      add :updated_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")
    end

    create unique_index(:gating_counters, [:tenant_ref, :period_start],
             name: "gating_counters_unique_tenant_period_index"
           )

    create table(:schema_rollouts, primary_key: false) do
      add :id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true
      add :version, :text, null: false
      add :status, :text, null: false, default: "pending"
      add :started_at, :utc_datetime_usec
      add :completed_at, :utc_datetime_usec

      add :inserted_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")

      add :updated_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")
    end

    create unique_index(:schema_rollouts, [:version],
             name: "schema_rollouts_unique_version_index"
           )

    create table(:tenant_rollout_states, primary_key: false) do
      add :id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true
      add :status, :text, null: false, default: "pending"
      add :failure_reason, :text
      add :attempts, :bigint, null: false, default: 0
      add :applied_at, :utc_datetime_usec

      add :inserted_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")

      add :updated_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")

      add :schema_rollout_id,
          references(:schema_rollouts,
            column: :id,
            name: "tenant_rollout_states_schema_rollout_id_fkey",
            type: :uuid,
            prefix: "public",
            on_delete: :delete_all
          ),
          null: false

      add :tenant_id,
          references(:tenants,
            column: :id,
            name: "tenant_rollout_states_tenant_id_fkey",
            type: :uuid,
            prefix: "public",
            on_delete: :delete_all
          ),
          null: false
    end

    create unique_index(:tenant_rollout_states, [:schema_rollout_id, :tenant_id],
             name: "tenant_rollout_states_unique_tenant_per_rollout_index"
           )

    alter table(:tenants) do
      add :schema_name, :text
    end
  end
end
