defmodule Lagrange.Billing.Subscription do
  @moduledoc """
  A tenant's subscription, which the platform owns (`billing/FR-003`): its
  plan, status, period and saved payment method change only through
  `start`, `renew`, `change_plan`, `cancel` and the operator's requests.

  A row converted from a Stripe-owned subscription (`convert`) keeps its
  `subscription_ref`. The row has no foreign key to its tenant and remains
  after the tenant is removed (`tenancy/FR-014`).
  """
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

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
    belongs_to :plan, Lagrange.Billing.Plan do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :tenant, Lagrange.Tenancy.Tenant do
      source_attribute(:tenant_id)
      define_attribute?(false)
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("The tenant's subscriptions.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :unended_for_tenant do
      description("The organization's subscriptions not yet canceled.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and status != :canceled))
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
      change(Lagrange.Billing.Changes.SettleStartCharge)
      change(Lagrange.Billing.Changes.DeriveTenantPlan)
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
      change(Lagrange.Billing.Changes.Renew)
      change(Lagrange.Billing.Changes.DeriveTenantPlan)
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
      change(Lagrange.Billing.Changes.ChangePlan)
      change(Lagrange.Billing.Changes.DeriveTenantPlan)
    end

    update :cancel do
      description(
        "Ends the subscription at the end of its period; its last overage is charged then."
      )

      require_atomic?(false)
      change(set_context(%{warn_on_transaction_hooks?: false}))
      change(set_attribute(:cancel_at_period_end, true))
      change(Lagrange.Billing.Changes.DeriveTenantPlan)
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
      change(Lagrange.Billing.Changes.Convert)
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
      run(Lagrange.Billing.Actions.RequestAtProvider)
    end

    action :request_cancel do
      description("""
      An operator's cancellation, audited: the subscription ends at its
      period end.
      """)

      argument(:subscription_id, :uuid, allow_nil?: false)
      argument(:reason, :string, allow_nil?: false, constraints: [min_length: 1])

      transaction?(true)
      run(Lagrange.Billing.Actions.RequestAtProvider)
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
      run(Lagrange.Billing.Actions.RequestAtProvider)
    end
  end

  identities do
    identity(:unique_ref, [:provider, :subscription_ref], all_tenants?: true)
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
