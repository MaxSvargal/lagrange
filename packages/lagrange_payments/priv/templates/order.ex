defmodule MyApp.Content.Order do
  @moduledoc """
  What a shopper checked out. `:pending` until its provider reports a
  payment that succeeded for the order's total; nothing the browser
  sends makes it `:paid`. `mark_paid` writes `paid_at` only on a pending
  order, in the one `UPDATE`, so two confirmations of one payment write
  one `paid_at`. `checkout_token` is the checkout form that placed it, so
  a form submitted twice pays one order.
  """

  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Content,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "orders"
    repo MyApp.Repo

    MY_APP_BACKFILL
  end

  actions do
    defaults [:read]

    create :place do
      description "Places a pending order for the lines a checkout form submitted."
      accept [:lines, :total_cents, :currency, :email, :checkout_token]
    end

    update :start_payment do
      description "Records the payment a provider opened for the order."

      accept [
        :provider,
        :provider_ref,
        :payment_url,
        :attempt,
        :stripe_session_id,
        :payment_started_at,
        :next_check_at,
        :earlier_refs
      ]
    end

    update :schedule_check do
      description "Records when the order's payments and refunds are next asked about."
      accept [:next_check_at, :earlier_refs]
    end

    update :mark_paid do
      description "Marks a pending order paid by the payment that paid it."
      accept []
      argument :provider, :string, allow_nil?: false
      argument :provider_ref, :string, allow_nil?: false
      change atomic_update(:paid_at, expr(if state == :pending, do: now(), else: paid_at))

      change atomic_update(
               :provider,
               expr(if state == :pending, do: ^arg(:provider), else: provider)
             )

      change atomic_update(
               :provider_ref,
               expr(if state == :pending, do: ^arg(:provider_ref), else: provider_ref)
             )

      change set_attribute(:state, :paid)
    end

    read :newest_first do
      description "Every order, the newest first."
      prepare build(sort: [inserted_at: :desc])
    end

    read :by_session do
      description "The order a Stripe Checkout Session was opened for."
      get? true
      argument :session_id, :string, allow_nil?: false
      filter expr(stripe_session_id == ^arg(:session_id))
    end

    read :by_payment do
      description "The order whose current payment is the provider's `ref`."
      get? true
      argument :provider, :string, allow_nil?: false
      argument :ref, :string, allow_nil?: false

      filter expr(
               (provider == ^arg(:provider) and provider_ref == ^arg(:ref)) or
                 (^arg(:provider) == "stripe" and stripe_session_id == ^arg(:ref))
             )
    end

    read :unsettled do
      description "Orders whose payments or refunds are due to be asked about again."
      argument :now, :utc_datetime_usec, allow_nil?: false
      filter expr(not is_nil(next_check_at) and next_check_at <= ^arg(:now))
      prepare build(sort: [next_check_at: :asc], load: [:refunds])
    end

    read :by_checkout do
      description "The order a checkout form placed."
      get? true
      argument :token, :string, allow_nil?: false
      filter expr(checkout_token == ^arg(:token))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :state, :atom do
      allow_nil? false
      public? true
      default :pending
      constraints one_of: [:pending, :paid]
    end

    attribute :lines, {:array, MyApp.Content.OrderLine} do
      allow_nil? false
      public? true
    end

    attribute :total_cents, :integer do
      allow_nil? false
      public? true
      constraints min: 0
    end

    attribute :currency, :string do
      allow_nil? false
      public? true
      default "usd"
    end

    attribute :email, :string, public?: true
    attribute :provider, :string, public?: true
    attribute :provider_ref, :string, public?: true

    attribute :attempt, :integer do
      allow_nil? false
      public? true
      default 1
      constraints min: 1
    end

    attribute :payment_url, :string
    attribute :checkout_token, :string
    attribute :stripe_session_id, :string, public?: true
    attribute :paid_at, :utc_datetime_usec, public?: true
    attribute :payment_started_at, :utc_datetime_usec
    attribute :next_check_at, :utc_datetime_usec

    attribute :earlier_refs, {:array, :map} do
      allow_nil? false
      default []
    end

    create_timestamp :inserted_at, public?: true
  end

  relationships do
    has_many :refunds, MyApp.Content.OrderRefund
  end

  aggregates do
    sum :refunded_cents, :refunds, :amount_cents do
      filter expr(state != :canceled)
      default 0
    end

    count :refund_count, :refunds
  end

  identities do
    identity :unique_stripe_session, [:stripe_session_id]
    identity :unique_payment, [:provider, :provider_ref]
    identity :unique_checkout, [:checkout_token]
  end
end
