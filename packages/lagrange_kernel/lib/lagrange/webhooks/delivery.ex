defmodule Lagrange.Webhooks.Delivery do
  @moduledoc """
  One event sent to one endpoint (`webhooks/FR-003`): recorded in the
  publisher's transaction, attempted by the `:deliver_webhook` effect, and
  replayable under its `webhook-id`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Webhooks,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, Lagrange.Resource.Effects]

  @statuses [:pending, :delivered, :failed, :discarded]

  @doc "The closed set of delivery states."
  @spec statuses() :: [atom()]
  def statuses, do: @statuses

  postgres do
    table("webhook_deliveries")

    custom_indexes do
      index([:endpoint_id, :status], all_tenants?: true)

      index([:inserted_at],
        name: "webhook_deliveries_inserted_at_index",
        all_tenants?: true,
        concurrently: true
      )

      index([:tenant_id, :id], name: "webhook_deliveries_tenant_id_id_index", concurrently: true)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type([:create, :update]) do
      authorize_if(Lagrange.Webhooks.Checks.Member)
    end

    policy action(:operator_replay) do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  effects do
    effect(:deliver_webhook,
      on: [:publish, :replay],
      run: Lagrange.Webhooks.Effects.DeliverWebhook,
      retry: 8
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :endpoint_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :event_id, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :type, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :payload, :map do
      allow_nil?(false)
      public?(true)
    end

    attribute :status, :atom do
      allow_nil?(false)
      public?(true)
      default(:pending)
      constraints(one_of: @statuses)
    end

    attribute :attempts, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
    end

    attribute :response_code, :integer do
      allow_nil?(true)
      public?(true)
    end

    attribute :last_error, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :last_attempt_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    attribute :next_attempt_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("A tenant's deliveries.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :recent do
      description("A tenant's deliveries, newest first.")
      prepare(build(sort: [inserted_at: :desc]))

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :publish do
      description("Records one event for one endpoint; its effect sends it.")
      accept([:endpoint_id, :event_id, :type, :payload])
    end

    create :replay do
      description("Sends a delivery's event to its endpoint again, under the same `webhook-id`.")

      argument :delivery_id, :uuid do
        allow_nil?(false)
      end

      change(Lagrange.Webhooks.Changes.CopyDelivery)
    end

    action :operator_replay, :struct do
      description("An operator's replay of any tenant's delivery, with the reason audited.")
      constraints(instance_of: __MODULE__)

      argument :delivery_id, :uuid do
        allow_nil?(false)
      end

      argument :reason, :string do
        allow_nil?(false)
      end

      run(fn input, _context ->
        with {:ok, source} <-
               Ash.get(__MODULE__, input.arguments.delivery_id, authorize?: false) do
          __MODULE__
          |> Ash.Changeset.for_create(:replay, %{delivery_id: source.id},
            tenant: source.tenant_id,
            authorize?: false
          )
          |> Ash.create()
        end
      end)
    end

    update :attempted do
      description("Records the outcome of one attempt.")

      accept([
        :status,
        :attempts,
        :response_code,
        :last_error,
        :last_attempt_at,
        :next_attempt_at
      ])
    end

    update :discard do
      description("Stops a pending delivery; it stays for replay.")
      accept([])
      change(set_attribute(:status, :discarded))
    end
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # The effect attempts a delivery before any tenant is chosen.
    global?(true)
  end
end
