defmodule Lagrange.Platform.TestSupport.ProductNote do
  @moduledoc """
  A test-only resource shaped as a product's: attribute multitenancy on
  `tenant_id` and no `tenant_content` (`platform/FR-248`). Its domain is
  configured only by the test that reads it, as a product configures its own.
  """
  use Ash.Resource,
    domain: Lagrange.Platform.TestSupport.ProductNotes,
    fragments: [Lagrange.Resource.PlatformRepo],
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource]

  postgres do
    table("product_notes")
  end

  tenant_isolation do
    isolated?(:by_check)
    reason("attribute multitenancy filters every read to the scope's tenant")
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

defmodule Lagrange.Platform.TestSupport.ProductNotes do
  @moduledoc "Test-only domain of `Lagrange.Platform.TestSupport.ProductNote`, outside the static configuration."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Platform.TestSupport.ProductNote)
  end
end
