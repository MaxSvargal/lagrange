defmodule MyApp.Content.OrderRefund do
  @moduledoc """
  Money the owner gave back on a paid order. `n` numbers an order's
  refunds from 0, and one `n` is one refund however often its form is
  sent; `:pending` until the provider reports it `:succeeded` or
  `:canceled`.
  """

  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Content,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "order_refunds"
    repo MyApp.Repo
  end

  actions do
    defaults [:read]

    create :request do
      description "Records a refund the owner asked for, before the provider is asked."
      accept [:order_id, :n, :amount_cents, :currency]
    end

    update :record do
      description "Records what the provider says of the refund."
      accept [:provider_ref, :state]
    end

    read :numbered do
      description "Refund `n` of an order."
      get? true
      argument :order_id, :uuid, allow_nil?: false
      argument :n, :integer, allow_nil?: false
      filter expr(order_id == ^arg(:order_id) and n == ^arg(:n))
    end

    read :pending do
      description "Refunds the provider has not settled yet, with their orders."
      filter expr(state == :pending)
      prepare build(load: [:order], sort: [n: :asc])
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :n, :integer do
      allow_nil? false
      public? true
      constraints min: 0
    end

    attribute :amount_cents, :integer do
      allow_nil? false
      public? true
      constraints min: 1
    end

    attribute :currency, :string, allow_nil?: false, public?: true

    attribute :state, :atom do
      allow_nil? false
      public? true
      default :pending
      constraints one_of: [:pending, :succeeded, :canceled]
    end

    attribute :provider_ref, :string, public?: true

    create_timestamp :inserted_at, public?: true
  end

  relationships do
    belongs_to :order, MyApp.Content.Order do
      allow_nil? false
      attribute_writable? true
    end
  end

  identities do
    identity :unique_number, [:order_id, :n]
  end
end
