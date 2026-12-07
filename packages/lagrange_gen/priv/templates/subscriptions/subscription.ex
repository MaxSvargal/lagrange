defmodule MyApp.Billing.Subscription do
  @moduledoc """
  A subscriber's subscription: its plan,
  period and state. `:renew` runs when `due_at` passes on the renewals
  clock, through `MyApp.Billing.Subscriptions.renew/1`.
  """

  use Ash.Resource,
    otp_app: :my_app,
    domain: MyApp.Billing,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshOban, AshStateMachine]

  require Ash.Query

  postgres do
    table("billing_subscriptions")
    repo(MyApp.Repo)
  end

  state_machine do
    initial_states([:incomplete])
    default_initial_state(:incomplete)

    transitions do
      transition(:advance, from: [:incomplete, :lapsed, :canceled], to: [:incomplete, :active])
      transition(:advance, from: :incomplete, to: :trialing)
      transition(:advance, from: :trialing, to: [:trialing, :active, :past_due, :canceled])
      transition(:advance, from: :active, to: [:active, :past_due, :canceled])
      transition(:advance, from: :past_due, to: [:active, :past_due, :lapsed, :canceled])
    end
  end

  oban do
    triggers do
      trigger :renew do
        action(:renew)
        read_action(:due)
        worker_read_action(:read)
        stream_with(:full_read)
        lock_for_update?(false)
        queue(:billing)
        max_attempts(3)
        worker_module_name(MyApp.Billing.Subscription.Workers.Renew)
        scheduler_module_name(MyApp.Billing.Subscription.Schedulers.Renew)
      end
    end
  end

  actions do
    defaults([:read])

    read :due do
      description("Subscriptions whose renewal, retry or end is due on the renewals clock.")
      pagination(keyset?: true, required?: false)

      prepare(fn query, _context ->
        now = PaymentProviders.Providers.Fake.now()

        Ash.Query.filter(
          query,
          not is_nil(due_at) and due_at <= ^now and state in [:trialing, :active, :past_due]
        )
      end)
    end

    create :open do
      description("Opens a subscriber's subscription, before its first payment or trial.")
      accept([:subscriber_id])
    end

    update :advance do
      description("Moves the subscription to state `to`, with its plan, period and schedule.")
      require_atomic?(false)

      accept([
        :plan,
        :provider,
        :payment_method_id,
        :anchor_at,
        :current_period_start,
        :current_period_end,
        :trial_ends_at,
        :cancel_at_period_end,
        :next_plan,
        :seats,
        :due_at,
        :failures
      ])

      argument(:to, :atom)

      change(fn changeset, _context ->
        case Ash.Changeset.get_argument(changeset, :to) do
          nil -> changeset
          state -> AshStateMachine.transition_state(changeset, state)
        end
      end)
    end

    update :renew do
      description("Renews, retries, ends or lapses the subscription when it is due.")
      require_atomic?(false)
      transaction?(false)
      manual(MyApp.Billing.Renew)
    end
  end

  policies do
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(always())
    end

    policy action_type(:read) do
      authorize_if(MyApp.Billing.Checks.Subscriber)
    end
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:subscriber_id, :uuid, allow_nil?: false, public?: true)
    attribute(:plan, :string, public?: true)
    attribute(:provider, :string, public?: true)
    attribute(:payment_method_id, :uuid, public?: true)
    attribute(:anchor_at, :utc_datetime_usec, public?: true)
    attribute(:current_period_start, :utc_datetime_usec, public?: true)
    attribute(:current_period_end, :utc_datetime_usec, public?: true)
    attribute(:trial_ends_at, :utc_datetime_usec, public?: true)
    attribute(:cancel_at_period_end, :boolean, allow_nil?: false, default: false, public?: true)
    attribute(:next_plan, :string, public?: true)
    attribute(:seats, :integer, allow_nil?: false, default: 1, public?: true)
    attribute(:due_at, :utc_datetime_usec, public?: true)
    attribute(:failures, :integer, allow_nil?: false, default: 0, public?: true)
    timestamps()
  end

  identities do
    identity(:one_per_subscriber, [:subscriber_id])
  end
end
