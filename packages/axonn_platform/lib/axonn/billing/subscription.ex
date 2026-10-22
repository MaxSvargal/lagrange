defmodule Axonn.Billing.Subscription do
  @moduledoc """
  A mirror of a tenant's subscription at the payment provider.

  `apply_provider_state` is an upsert on `(provider, subscription_ref)`
  that skips a row already at or past the event's provider time, so a late
  event never rolls the mirror back. `reconcile` writes the state the
  provider answered when an event tied with the stored one
  (`billing/FR-013`). Both re-derive the tenant's plan in the same
  transaction.

  Operator plan changes, cancellations and credits only ask the provider;
  the mirror moves when the provider's event lands.

  The row has no foreign key to its tenant and remains after the tenant is
  removed (`tenancy/FR-014`).
  """
  use Ash.Resource,
    otp_app: :axonn,
    domain: Axonn.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Axonn.Resource.OperatorAccess, Axonn.Resource, Axonn.Resource.Effects]

  @statuses [:trialing, :active, :past_due, :canceled, :incomplete]

  @doc "The statuses a provider's subscription maps onto."
  def statuses, do: @statuses

  postgres do
    table("billing_subscriptions")

    references do
      reference(:plan, on_delete: :restrict)
      reference(:tenant, ignore?: true)
    end

    custom_indexes do
      index([:plan_id], name: "billing_subscriptions_plan_id_index", all_tenants?: true)

      index([:status])
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type([:create, :update, :destroy, :action]) do
      forbid_unless(actor_attribute_equals(:platform_admin?, true))
      authorize_if(always())
    end
  end

  operator_access do
    # Each moves money or ends a customer's terms.
    sensitive_actions([:request_plan_change, :request_cancel, :request_credit])
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
    kept("tenancy/FR-014: invoices and disputes stay resolvable")
  end

  # Recorded by `Axonn.Billing.Actions.RequestAtProvider`, keyed by the
  # request's audit entry.
  effects do
    effect(:request_at_provider,
      on: [:request_plan_change, :request_cancel, :request_credit],
      run: Axonn.Billing.Effects.RequestAtProvider,
      retry: 8
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :provider, :string do
      allow_nil?(false)
      public?(true)
    end

    # A provider-owned subscription's id there; nil for one the platform owns.
    attribute :subscription_ref, :string do
      public?(true)
    end

    attribute :status, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: @statuses)
    end

    attribute :current_period_start, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :current_period_end, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    # The provider's time of the last event applied: the out-of-order guard.
    attribute :provider_updated_at, :utc_datetime_usec do
      public?(true)
    end

    attribute :method_ref, :string do
      public?(true)
    end

    attribute :currency, :string do
      allow_nil?(false)
      public?(true)
      default("USD")
    end

    attribute :renewal_attempt, :integer do
      allow_nil?(false)
      public?(true)
      default(1)
      constraints(min: 1)
    end

    attribute :cancel_at_period_end, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    attribute :retry_at, :utc_datetime_usec do
      public?(true)
    end

    attribute :action_url, :string do
      public?(true)
    end

    attribute :failure_reason, :string do
      public?(true)
    end

    attribute :converted_at, :utc_datetime_usec do
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :plan, Axonn.Billing.Plan do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :tenant, Axonn.Tenancy.Tenant do
      source_attribute(:tenant_id)
      define_attribute?(false)
      public?(true)
    end

    # The overage reports of this subscription's current period.
    has_many :period_usage_reports, Axonn.Billing.UsageReport do
      source_attribute(:tenant_id)
      destination_attribute(:tenant_id)
      filter(expr(period_start == parent(current_period_start)))
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("The tenant's subscriptions as the provider last reported them.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :unended_for_tenant do
      description("The organization's subscriptions the provider has not confirmed canceled.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and status != :canceled))
    end

    create :apply_provider_state do
      description("""
      Applies the state a provider event reported. A row that already reflects
      a provider time at or after this event's is left as it is, so events
      applied in any order end in the newest one's state, and a converted
      row ignores them (`billing/FR-021`). Re-derives the
      tenant's plan in the same transaction and tells the tenant's open pages.
      """)

      accept([
        :tenant_id,
        :provider,
        :subscription_ref,
        :status,
        :plan_id,
        :current_period_start,
        :current_period_end,
        :provider_updated_at
      ])

      upsert?(true)
      upsert_identity(:unique_ref)

      upsert_fields([
        :status,
        :plan_id,
        :current_period_start,
        :current_period_end,
        :provider_updated_at,
        :updated_at
      ])

      upsert_condition(
        expr(is_nil(converted_at) and provider_updated_at < upsert_conflict(:provider_updated_at))
      )

      return_skipped_upsert?(true)

      change(Axonn.Billing.Changes.DeriveTenantPlan)
    end

    create :start do
      description("""
      Starts a subscription from a checkout payment confirmed paid: the plan,
      the saved method and the first period. Marks that payment's charge paid
      and re-derives the tenant's plan in the same transaction.
      """)

      accept([
        :tenant_id,
        :plan_id,
        :provider,
        :method_ref,
        :currency,
        :current_period_start,
        :current_period_end
      ])

      argument(:payment_ref, :string, allow_nil?: false)

      change(set_context(%{warn_on_transaction_hooks?: false}))
      change(set_attribute(:status, :active))
      change(set_attribute(:renewal_attempt, 1))
      change(Axonn.Billing.Changes.SettleStartCharge)
      change(Axonn.Billing.Changes.DeriveTenantPlan)
    end

    update :renew do
      description("""
      Charges the next period once it is due, the plan's price plus the
      closed period's overage, under a key derived from the period and the
      attempt. Paid moves the period on; declined makes the subscription
      past due with the next attempt scheduled; past the grace period it
      ends. A rerun confirms the charge already made.
      """)

      require_atomic?(false)
      accept([:method_ref])
      change(get_and_lock_for_update())
      change(Axonn.Billing.Changes.Renew)
      change(Axonn.Billing.Changes.DeriveTenantPlan)
    end

    update :change_plan do
      description("""
      Moves the subscription to another plan. The prorated difference is
      charged to the saved method, and the plan changes once it is paid; a
      declined charge leaves the plan as it was.
      """)

      require_atomic?(false)
      argument(:plan_id, :uuid, allow_nil?: false)
      change(set_context(%{warn_on_transaction_hooks?: false}))
      change(get_and_lock_for_update())
      change(Axonn.Billing.Changes.ChangePlan)
      change(Axonn.Billing.Changes.DeriveTenantPlan)
    end

    update :cancel do
      description(
        "Ends the subscription at the end of its period; its last overage is charged then."
      )

      require_atomic?(false)
      change(set_context(%{warn_on_transaction_hooks?: false}))
      change(set_attribute(:cancel_at_period_end, true))
      change(Axonn.Billing.Changes.DeriveTenantPlan)
    end

    update :convert do
      description("""
      Takes over a provider-owned subscription at its period end: stops the
      provider's renewal and keeps its method, currency and period, so the
      platform charges the next period itself. Converting twice changes
      nothing.
      """)

      require_atomic?(false)
      accept([:method_ref, :currency, :current_period_start, :current_period_end])
      change(get_and_lock_for_update())
      change(Axonn.Billing.Changes.Convert)
    end

    update :reconcile do
      description("""
      Applies the state the provider answered when asked for the subscription,
      for an event that tied with the stored one. Leaves the stored provider
      time as it is, so a later event still orders against it. Re-derives the
      tenant's plan in the same transaction and tells the tenant's open pages.
      """)

      require_atomic?(false)
      accept([:status, :plan_id, :current_period_start, :current_period_end])

      change(Axonn.Billing.Changes.DeriveTenantPlan)
    end

    action :request_plan_change do
      description("""
      An operator's move of the subscription to another plan, audited. One
      the platform owns is charged the prorated difference and moved once it
      is paid; a declined charge is refused with its reason.
      """)

      argument(:subscription_id, :uuid, allow_nil?: false)
      argument(:plan_id, :uuid, allow_nil?: false)
      argument(:reason, :string, allow_nil?: false, constraints: [min_length: 1])

      transaction?(true)
      run(Axonn.Billing.Actions.RequestAtProvider)
    end

    action :request_cancel do
      description("""
      An operator's cancellation, audited: the subscription ends at its
      period end.
      """)

      argument(:subscription_id, :uuid, allow_nil?: false)
      argument(:reason, :string, allow_nil?: false, constraints: [min_length: 1])

      transaction?(true)
      run(Axonn.Billing.Actions.RequestAtProvider)
    end

    action :request_credit do
      description("""
      An operator's credit to the customer, in the currency's minor unit,
      audited: refunded from the subscription's latest payment.
      """)

      argument(:subscription_id, :uuid, allow_nil?: false)
      argument(:amount, :integer, allow_nil?: false, constraints: [min: 1])
      argument(:reason, :string, allow_nil?: false, constraints: [min_length: 1])

      transaction?(true)
      run(Axonn.Billing.Actions.RequestAtProvider)
    end
  end

  identities do
    identity(:unique_ref, [:provider, :subscription_ref], all_tenants?: true)
  end

  aggregates do
    max :overage_so_far, :period_usage_reports, :cumulative_tokens do
      description("The period's overage as last reported to the provider, in tokens.")
      public?(true)
      default(0)
    end
  end

  calculations do
    # Shown wherever the plan is: an override hides what
    # the subscription alone would derive.
    calculate :plan_override, :atom, expr(tenant.plan_override) do
      description("The tenant's operator override of its derived plan, if any.")
      public?(true)
    end
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # The admin lists every tenant's subscriptions.
    global?(true)
  end
end
