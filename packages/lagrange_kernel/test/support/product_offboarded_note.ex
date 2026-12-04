defmodule Lagrange.Platform.TestSupport.ProductOffboardedNote do
  @moduledoc """
  A test-only tenant resource the product offboards itself, so the platform's
  export and removal leave its rows alone while it keeps its derived row
  policy (`tenancy/FR-035`).
  """
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Platform.TestSupport.Notes,
    fragments: [Lagrange.Resource.PlatformRepo],
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource]

  postgres do
    table("test_product_offboarded_notes")
  end

  tenant_isolation do
    isolated?(:by_check)
    reason("attribute multitenancy filters every read to the scope's tenant")
  end

  tenant_content do
    key(:tenant_id)
    offboarding(:product)
    offboarding_reason("test-support fixture: the product's own participant removes these rows")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :body, :string do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    defaults([:read, create: [:body]])
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
