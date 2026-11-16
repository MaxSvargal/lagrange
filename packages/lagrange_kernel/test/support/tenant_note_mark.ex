defmodule Lagrange.Platform.TestSupport.TenantNoteMark do
  @moduledoc """
  A test-only tenant child of `Lagrange.Platform.TestSupport.TenantNote`, so a
  note's read loads an aggregate over a tenant table (`platform/FR-249`).
  """
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Platform.TestSupport.Notes,
    fragments: [Lagrange.Resource.PlatformRepo],
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource]

  postgres do
    table("test_tenant_note_marks")

    references do
      reference(:note, on_delete: :delete)
    end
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
    end

    attribute :points, :integer do
      allow_nil?(false)
      public?(true)
    end
  end

  relationships do
    belongs_to :note, Lagrange.Platform.TestSupport.TenantNote do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    defaults([:read, create: [:points, :note_id]])
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
