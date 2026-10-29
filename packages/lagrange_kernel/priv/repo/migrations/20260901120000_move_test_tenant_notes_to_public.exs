defmodule Lagrange.Repo.Migrations.MoveTestTenantNotesToPublic do
  @moduledoc """
  Puts `tenant_notes` in the public schema, keyed by `tenant_id`
  (`tenancy/FR-001`).

  ⚠️ **Hand-written, and deliberately so.** `Axonn.TestSupport.TenantNote` is
  compiled only in the test environment, so `mix ash.codegen` — which runs in
  dev — has never seen it and holds no snapshot for it. Its predecessor,
  `priv/repo/tenant_migrations/20260815181737_add_test_tenant_notes.exs`, was
  hand-placed for the same reason and is removed with this.

  The table ships in the production migration set even though only tests write
  to it. That is not new: the tenant-schema version was created inside every
  tenant schema the platform ever provisioned. What is new is that there is one
  copy of it rather than one per tenant.

  `up` creates rather than moves. The old table only ever existed inside
  `tenant_<id>` schemas, which `tenancy/FR-001` removed
  (`openspec/adr/0003-two-planes-two-logical-databases.md`), so there is nothing
  in the public schema to migrate from and nothing left in any tenant schema to
  migrate out of.
  """

  use Ecto.Migration

  def up do
    create table(:tenant_notes, primary_key: false) do
      add(:id, :uuid, null: false, default: fragment("uuid_generate_v7()"), primary_key: true)
      add(:tenant_id, :uuid, null: false)
      add(:body, :text, null: false)

      add(:inserted_at, :utc_datetime_usec,
        null: false,
        default: fragment("(now() AT TIME ZONE 'utc')")
      )
    end

    # Every read of this table is tenant-scoped by construction -- that is what
    # `strategy :attribute` means -- so the tenant column is the leading key
    # rather than an afterthought.
    create(index(:tenant_notes, [:tenant_id]))
  end

  def down do
    drop(table(:tenant_notes))
  end
end
