defmodule MyApp.Billing.Notice do
  @moduledoc "What a subscriber is told about their billing (design D7), shown whether or not mail is set up."

  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Billing,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "billing_notices"
    repo MyApp.Repo
  end

  actions do
    defaults [:read]

    create :post do
      description "Tells the subscriber about a failure, a lapse, a receipt or a trial's end."
      accept [:subscriber_id, :kind, :text, :link]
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

    attribute :kind, :atom,
      allow_nil?: false,
      public?: true,
      constraints: [one_of: [:failed, :action, :lapsed, :receipt, :trial_ended]]

    attribute :text, :string, allow_nil?: false, public?: true
    attribute :link, :string, public?: true
    timestamps()
  end
end
