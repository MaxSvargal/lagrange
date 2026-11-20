defmodule Lagrange.Webhooks.Endpoint do
  @moduledoc """
  A tenant's webhook endpoint (`webhooks/FR-002`): a public URL, its signing
  secret (a declared secret, `webhooks/FR-007`), the declared event types it takes, and its run of failed attempts
  (`webhooks/FR-003`). Repeated failures disable it and mail the tenant.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Webhooks,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [
      Lagrange.Resource.OperatorAccess,
      Lagrange.Resource,
      Lagrange.Resource.Effects,
      Lagrange.Resource.Secrets
    ]

  require Lagrange.Resource.Secrets

  @overlap_seconds 24 * 60 * 60

  postgres do
    table("webhook_endpoints")

    custom_indexes do
      index([:tenant_id, :id], name: "webhook_endpoints_tenant_id_id_index", concurrently: true)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if(Lagrange.Webhooks.Checks.Member)
    end

    policy action_type([:update, :destroy]) do
      forbid_unless(Lagrange.Webhooks.Checks.Member)
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  effects do
    effect(:notify_endpoint_disabled,
      on: [:disable],
      run: Lagrange.Webhooks.Effects.NotifyEndpointDisabled,
      retry: 5
    )
  end

  secrets do
    secret(:secret)
    secret(:previous_secret)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :url, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :secret, :string do
      allow_nil?(false)
    end

    attribute :previous_secret, :string do
      allow_nil?(true)
    end

    attribute :previous_secret_expires_at, :utc_datetime_usec do
      allow_nil?(true)
    end

    attribute :event_types, {:array, :string} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    attribute :enabled, :boolean do
      allow_nil?(false)
      public?(true)
      default(true)
    end

    attribute :failure_count, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    read :read do
      primary?(true)
      description("A tenant's endpoints.")
    end

    read :subscribed do
      description("The tenant's enabled endpoints that take event `type`.")

      argument :type, :string do
        allow_nil?(false)
      end

      filter(expr(enabled == true and fragment("? = ANY(?)", ^arg(:type), event_types)))
    end

    create :register do
      description("""
      Registers an endpoint at a public URL for declared event types. The
      secret is generated here and shown once, as the result's `:secret`
      metadata.
      """)

      accept([:url, :event_types])
      change(Lagrange.Webhooks.Changes.GenerateSecret)
      validate(Lagrange.Webhooks.Validations.Destination)
      validate(Lagrange.Webhooks.Validations.EventTypes)
    end

    update :update do
      description("Changes an endpoint's URL or event types.")
      accept([:url, :event_types])
      require_atomic?(false)
      validate(Lagrange.Webhooks.Validations.Destination)
      validate(Lagrange.Webhooks.Validations.EventTypes)
    end

    update :enable do
      description("Enables an endpoint again and clears its run of failures.")
      accept([])
      change(set_attribute(:enabled, true))
      change(set_attribute(:failure_count, 0))
    end

    update :rotate_secret do
      description("""
      Replaces the signing secret. Deliveries carry both signatures for a day,
      so a receiver can switch without losing one. The new secret is shown
      once, as the result's `:secret` metadata.
      """)

      accept([])
      require_atomic?(false)
      change(Lagrange.Webhooks.Changes.RotateSecret)
      change(Lagrange.Webhooks.Changes.GenerateSecret)
    end

    update :succeeded do
      description("An attempt reached the endpoint: its run of failures ends.")
      accept([])
      change(set_attribute(:failure_count, 0))
    end

    update :failed do
      description("An attempt failed: the endpoint's run of failures grows by one.")
      accept([])
      change(atomic_update(:failure_count, expr(failure_count + 1)))
    end

    update :disable do
      description("""
      Disables an endpoint after its run of failures, discards its pending
      deliveries, kept for replay, and mails the tenant's members.
      """)

      accept([])
      require_atomic?(false)
      change(set_attribute(:enabled, false))
      change(Lagrange.Webhooks.Changes.DiscardPending)
    end

    destroy :destroy do
      description("Removes an endpoint. Its deliveries stay, for the record.")
      primary?(true)
    end
  end

  @doc "The secrets a delivery is signed with now: the current one, and the previous during its overlap."
  @spec signing_secrets(t()) :: [String.t()]
  def signing_secrets(%__MODULE__{} = endpoint) do
    current = Lagrange.Resource.Secrets.reveal!(endpoint, :secret)

    if endpoint.previous_secret_expires_at &&
         DateTime.after?(endpoint.previous_secret_expires_at, DateTime.utc_now()) do
      [current | List.wrap(Lagrange.Resource.Secrets.reveal!(endpoint, :previous_secret))]
    else
      [current]
    end
  end

  @doc false
  def overlap_seconds, do: @overlap_seconds

  @type t :: %__MODULE__{}

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # Delivery attempts and the admin read endpoints before a tenant is chosen.
    global?(true)
  end
end
