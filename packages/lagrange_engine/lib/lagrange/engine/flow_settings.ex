defmodule Lagrange.Engine.FlowSettings do
  @moduledoc """
  A tenant's settings for one flow (`engine/FR-552`): the values of the keys
  and choices the flow's `settings` section declares, as a versioned row. A
  row is never changed; each write is the next version for its tenant and
  flow, and `:current` is the newest. A run pins the current row when it is
  admitted (`engine/FR-553`).
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_engine,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("engine_flow_settings")

    custom_indexes do
      index([:tenant_id, :id])
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end

  policies do
    policy action_type(:read) do
      forbid_unless({Lagrange.Engine.FlowSettings.Checks.FlowPolicy, read?: true})
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action(:write) do
      authorize_if(Lagrange.Engine.FlowSettings.Checks.FlowPolicy)
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :flow, :atom do
      allow_nil?(false)
      public?(true)
      description("The flow's pipeline name.")
    end

    attribute :values, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
      description("The declared keys' values, as the flow's schema dumps them.")
    end

    attribute :version, :integer do
      allow_nil?(false)
      public?(true)
      writable?(false)
      constraints(min: 1)
    end

    attribute :digest, :string do
      allow_nil?(false)
      public?(true)
      writable?(false)
    end

    attribute :author_id, :uuid do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("Every version of the tenant's flow settings.")
    end

    create :write do
      description("""
      Writes the tenant's next settings for a flow: its values checked and
      cast through the flow's schema, numbered one above the tenant's newest.
      """)

      accept([:flow, :values])

      change(set_attribute(:author_id, actor(:id)))
      change(Lagrange.Engine.FlowSettings.Changes.CastValues)
      change({Lagrange.Engine.Profiles.Changes.Version, key: [:flow], content: [:values]})
    end

    read :current do
      description("The tenant's newest settings for one flow, or none.")
      get?(true)

      argument :flow, :atom do
        allow_nil?(false)
      end

      filter(expr(flow == ^arg(:flow)))
      prepare(build(sort: [version: :desc], limit: 1))
    end

    read :history do
      description("Every version of the tenant's settings for one flow, newest first.")

      argument :flow, :atom do
        allow_nil?(false)
      end

      filter(expr(flow == ^arg(:flow)))
      prepare(build(sort: [version: :desc]))
    end
  end

  identities do
    identity(:one_version_per_flow, [:flow, :version])
  end
end
