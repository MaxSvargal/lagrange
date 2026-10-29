defmodule Lagrange.Platform.TestSupport.TokenCounter do
  @moduledoc """
  A test-only tenant resource keyed by its parent rather than an `id`, as
  `Lagrange.Engine.RunCursor` is, so the export and the purge meet a primary
  key other than `id` (`tenancy/FR-031`).
  """
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Platform.TestSupport.Notes,
    fragments: [Lagrange.Resource.PlatformRepo],
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource]

  postgres do
    table("test_token_counters")

    references do
      reference(:api_token, on_delete: :delete)
    end
  end

  tenant_isolation do
    isolated?(:by_check)
    reason("attribute multitenancy filters every read to the scope's tenant")
  end

  tenant_content do
    key(:tenant_id)
    removed_with(:api_token)
  end

  attributes do
    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :uses, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
    end
  end

  relationships do
    belongs_to :api_token, Lagrange.Accounts.ApiToken do
      primary_key?(true)
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    defaults([:read])
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
