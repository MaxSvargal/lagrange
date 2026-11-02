defmodule MyApp.Billing.PaymentMethod do
  @moduledoc "A subscriber's saved payment method: the provider's reference to it, never card data."

  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Billing,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "billing_payment_methods"
    repo MyApp.Repo
  end

  actions do
    defaults [:read]

    create :save do
      description "Saves the method a provider returned with a paid checkout."
      accept [:subscriber_id, :provider, :ref]
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if MyApp.Billing.Checks.Subscriber
    end
  end

  attributes do
    uuid_primary_key :id
    attribute :subscriber_id, :uuid, allow_nil?: false, public?: true
    attribute :provider, :string, allow_nil?: false, public?: true
    attribute :ref, :string, allow_nil?: false, public?: true, sensitive?: true
    timestamps()
  end
end
