defmodule Lagrange.Tenancy.ExportDownload do
  @moduledoc """
  One download of an export's archive: who, when, from which address
  (`tenancy/FR-031`).
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Tenancy,
    data_layer: AshPostgres.DataLayer,
    extensions: [Lagrange.Resource]

  postgres do
    table("tenant_export_downloads")
    repo(&Lagrange.Tenancy.Export.repo/2)
  end

  tenant_isolation do
    isolated?(false)
    reason("an audit record read by operators, never by a tenant")
  end

  tenant_content do
    key(:tenant_id)
    kept("tenancy/FR-031: the audit of who downloaded an organization's archive outlives it")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :export_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute(:user_id, :uuid, public?: true)
    attribute(:ip, :string, public?: true)

    create_timestamp(:inserted_at)
  end

  changes do
    change(Lagrange.Tenancy.Changes.SetRowTenant, on: [:create, :update])
  end

  actions do
    read :read do
      primary?(true)
      description("Every recorded download of an export archive.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :record do
      description("Records who downloaded an export archive, and from where.")
      accept([:export_id, :tenant_id, :user_id, :ip])
    end
  end
end
