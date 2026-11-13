defmodule Lagrange.Platform.TestSupport.TenantNote do
  @moduledoc """
  A tenant-scoped resource that exists only for tests.

  Isolation has to be provable before any real tenant-scoped feature is built,
  and proving it needs something to store *under* a tenant. This is that
  something: the smallest possible resource carrying the platform's tenancy
  strategy, so that a test asserting one tenant cannot read another's rows is
  asserting the mechanism production actually runs on.

  ⚠️ **It used to declare `multitenancy do strategy :context end`**, which made
  AshPostgres route this table into a `tenant_<id>` PostgreSQL schema, and it
  was the last resource anywhere that did. `tenancy/FR-001` forbids schema-based
  multitenancy on the platform plane
  (`openspec/adr/0003-two-planes-two-logical-databases.md`), so the table is in
  the public schema and the tenant is a column.

  The isolation this proves is therefore weaker in exactly one way, and it is
  worth naming: a `:context` leak was impossible because the wrong rows were in
  a schema the connection could not see, while an `:attribute` leak is a missing
  `WHERE`. That is the trade `FR-001` accepts, and it is why Ash raising on a
  missing tenant (`FR-003`, still asserted below) matters more than it did.

  Lives in `test/support` and so is compiled only for tests.
  """
  use Ash.Resource,
    otp_app: :axonn,
    domain: Lagrange.Platform.TestSupport.Notes,
    fragments: [Lagrange.Resource.PlatformRepo],
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource]

  postgres do
    table("tenant_notes")
  end

  tenant_isolation do
    isolated?(:by_check)
    reason("attribute multitenancy filters every read to the scope's tenant")
  end

  tenant_content do
    key(:tenant_id)
    kept("test-support fixture table, never written in production")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
      writable?(true)
    end

    attribute :body, :string do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  relationships do
    has_many :marks, Lagrange.Platform.TestSupport.TenantNoteMark do
      destination_attribute(:note_id)
      public?(true)
    end
  end

  aggregates do
    count(:mark_count, :marks, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:body], update: [:body]])

    read :search do
      argument(:text, :string, allow_nil?: false)
      filter(expr(contains(body, ^arg(:text))))
      pagination(keyset?: true, required?: false)
    end
  end

  multitenancy do
    # `:attribute` means the tenant is a column, taken from the scope passed to
    # the call. With no scope, Ash raises rather than defaulting -- that raise
    # is FR-003, and it is unchanged by the move off `:context`.
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
