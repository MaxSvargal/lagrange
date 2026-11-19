defmodule Lagrange.Integrations.Connection do
  @moduledoc """
  An organization's connection to one declared outside provider
  (`platform/FR-289` to `platform/FR-292`): its settings, its credentials (a
  declared secret, never returned by an action), and its state. A draft
  becomes active only when the provider's check passes; new settings or
  credentials return an active connection to draft.

  Who manages connections is the product's authority's answer, asked after
  the platform's member check (`Lagrange.Accounts.Checks.ProductAllows`).
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Integrations,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [
      AshStateMachine,
      Lagrange.Resource.OperatorAccess,
      Lagrange.Resource,
      Lagrange.Resource.Secrets
    ]

  alias Lagrange.Accounts.Checks.{ActorIsOrganizationMember, ProductAllows}
  alias Lagrange.Integrations.Changes

  @type t :: %__MODULE__{}

  postgres do
    table("integration_connections")

    custom_indexes do
      index([:tenant_id, :id],
        name: "integration_connections_tenant_id_id_index",
        concurrently: true
      )
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action(:connections) do
      authorize_if({ProductAllows, member: ActorIsOrganizationMember})
    end

    policy action_type(:create) do
      authorize_if({ProductAllows, member: ActorIsOrganizationMember})
    end

    policy action([:activate, :resume, :pause, :archive, :update_settings, :replace_credentials]) do
      forbid_unless({ProductAllows, member: ActorIsOrganizationMember})
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  secrets do
    secret(:credentials)
  end

  state_machine do
    initial_states([:draft])
    default_initial_state(:draft)

    transitions do
      transition(:activate, from: :draft, to: :active)
      transition(:resume, from: :paused, to: :active)
      transition(:pause, from: :active, to: :paused)
      transition(:archive, from: [:draft, :active, :paused], to: :archived)
      transition(:update_settings, from: [:draft, :active, :paused], to: [:draft, :paused])
      transition(:replace_credentials, from: [:draft, :active, :paused], to: [:draft, :paused])
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :provider, :atom do
      allow_nil?(false)
      public?(true)
      description("The declared provider this connection reaches.")
    end

    attribute :direction, :atom do
      allow_nil?(false)
      public?(true)
      description("The provider's direction, read from the product declaration.")
    end

    attribute :name, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :settings, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
      description("Validated by the provider's `settings_schema/0`.")
    end

    attribute :credentials, :map do
      allow_nil?(true)
    end

    attribute :default?, :boolean do
      source(:is_default)
      allow_nil?(false)
      public?(true)
      default(false)
    end

    attribute :failure_count, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
    end

    attribute :paused_reason, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :checked_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    read :read do
      description("Connections in the caller's organization.")
      primary?(true)
    end

    read :connections do
      description("An organization's connections, newest first.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and state != :archived))
      prepare(build(sort: [inserted_at: :desc]))
    end

    create :create do
      description("""
      Connects the organization to a provider the product declares, as a
      draft. Settings are validated by the provider's schema; credentials
      name only the provider's secret fields.
      """)

      accept([:provider, :name, :settings])

      argument :credentials, :map do
        sensitive?(true)
      end

      change(Changes.Provider)
      change(Changes.Inputs)
    end

    update :activate do
      description("Runs the provider's check and, when it passes, makes the draft active.")
      accept([])
      require_atomic?(false)
      change(Changes.RunCheck)
      change(transition_state(:active))
    end

    update :resume do
      description(
        "Runs the provider's check and, when it passes, makes the paused connection active."
      )

      accept([])
      require_atomic?(false)
      change(Changes.RunCheck)
      change(transition_state(:active))
      change(set_attribute(:paused_reason, nil))
      change(set_attribute(:failure_count, 0))
    end

    update :pause do
      description("Stops deliveries through the connection, with the reason.")
      accept([])

      argument :reason, :string do
        allow_nil?(false)
      end

      change(transition_state(:paused))
      change(set_attribute(:paused_reason, arg(:reason)))
    end

    update :archive do
      description("Retires the connection; it is no longer listed or used.")
      accept([])
      change(transition_state(:archived))
      change(set_attribute(:default?, false))
    end

    update :update_settings do
      description("Replaces the settings; an active connection returns to draft.")
      accept([:settings])
      require_atomic?(false)
      change(Changes.Inputs)
      change(Changes.BackToDraft)
    end

    update :replace_credentials do
      description("Replaces the credentials; an active connection returns to draft.")
      accept([])

      argument :credentials, :map do
        allow_nil?(false)
        sensitive?(true)
      end

      require_atomic?(false)
      change(Changes.Inputs)
      change(Changes.BackToDraft)
    end
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # A delivery resolves the connection for the tenant it names.
    global?(true)
  end
end
