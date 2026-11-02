defmodule MyApp.Billing.Charge do
  @moduledoc """
  One charge of a subscription: unique per
  period and kind, so a period is charged once whatever runs twice.
  `ref` is the provider's payment, recorded before it is confirmed.
  """

  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Billing,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "billing_charges"
    repo MyApp.Repo
  end

  actions do
    defaults [:read]

    create :open do
      description "Opens a charge for a period, with the amount its plan costs then."

      accept [
        :subscription_id,
        :subscriber_id,
        :kind,
        :plan,
        :period_start,
        :provider,
        :amount,
        :currency,
        :seats
      ]
    end

    update :record do
      description "Records what the provider answered about the charge."
      accept [:status, :attempt, :ref, :action_url, :paid_at]
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if MyApp.Billing.Checks.Subscriber
    end
  end

  attributes do
    uuid_primary_key :id
    attribute :subscription_id, :uuid, allow_nil?: false, public?: true
    attribute :subscriber_id, :uuid, allow_nil?: false, public?: true

    attribute :kind, :atom,
      allow_nil?: false,
      public?: true,
      constraints: [one_of: [:first, :renewal, :upgrade]]

    attribute :plan, :string, allow_nil?: false, public?: true
    attribute :period_start, :utc_datetime_usec, allow_nil?: false, public?: true

    attribute :status, :atom,
      allow_nil?: false,
      default: :pending,
      public?: true,
      constraints: [one_of: [:pending, :requires_action, :paid, :declined]]

    attribute :attempt, :integer, allow_nil?: false, default: 1, public?: true
    attribute :ref, :string, public?: true
    attribute :provider, :string, allow_nil?: false, public?: true
    attribute :amount, :integer, allow_nil?: false, public?: true, constraints: [min: 0]
    attribute :currency, :string, allow_nil?: false, public?: true
    attribute :seats, :integer, allow_nil?: false, default: 1, public?: true
    attribute :action_url, :string, public?: true
    attribute :paid_at, :utc_datetime_usec, public?: true
    timestamps()
  end

  identities do
    identity :one_per_period, [:subscription_id, :kind, :period_start]
  end
end
