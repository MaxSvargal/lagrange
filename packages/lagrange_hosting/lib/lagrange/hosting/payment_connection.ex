defmodule Lagrange.Hosting.PaymentConnection do
  @moduledoc """
  The Stripe account a project is connected to and the webhook endpoint
  registered for it (`sandbox/FR-244`, `sandbox/FR-245`). Never the key: that
  is the project's `STRIPE_SECRET_KEY`. Owner-scoped like
  `Lagrange.Hosting.ApplicationSecret`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Hosting.ApplicationSecret.Changes

  postgres do
    table("hosting_payment_connections")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_payment_connections_owner_ref_id_index",
        concurrently: true
      )
    end
  end

  policies do
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :project_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :account_id, :string do
      description("Stripe's account id, `acct_...`.")
      allow_nil?(false)
      public?(true)
    end

    attribute :account_name, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :livemode, :boolean do
      description("Whether the key takes real payments.")
      allow_nil?(false)
      public?(true)
    end

    attribute :connected_by, :atom do
      description("`:oauth` for a Stripe sign-in, `:pasted_key` for a key a person pasted.")
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:oauth, :pasted_key])
    end

    attribute :webhook_endpoint_id, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :webhook_url, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :webhook_error, :string do
      description("Why the last registration did not succeed; nil once one has.")
      allow_nil?(true)
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every connection, across projects; policies narrow it to the actor's.")
    end

    read :for_project do
      description("The project's connection, if it has one.")
      get?(true)

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))
    end

    create :connect do
      description("""
      Records the account a project is connected to. Connecting again replaces
      the account and forgets the endpoint, which the registrar then moves.
      """)

      accept([:account_id, :account_name, :livemode, :connected_by])
      upsert?(true)
      upsert_identity(:one_per_project)

      upsert_fields([
        :account_id,
        :account_name,
        :livemode,
        :connected_by,
        :webhook_endpoint_id,
        :webhook_url,
        :webhook_error
      ])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(set_attribute(:webhook_endpoint_id, nil))
      change(set_attribute(:webhook_url, nil))
      change(set_attribute(:webhook_error, nil))
      change(Changes.OwnFromProject)
    end

    update :record_webhook do
      description("Records the endpoint registered for the connection, or why it was not.")
      accept([:webhook_endpoint_id, :webhook_url, :webhook_error])
    end

    destroy :disconnect do
      description("Forgets the connection; the caller has already removed its key and endpoint.")
    end
  end

  identities do
    identity(:one_per_project, [:project_ref])
  end
end
