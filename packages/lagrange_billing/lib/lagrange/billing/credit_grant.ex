defmodule Lagrange.Billing.CreditGrant do
  @moduledoc """
  A tenant's paid credit pack (`billing/FR-022`): the credits bought, the
  credits left and when they expire, keyed by the payment that paid for it,
  so a payment confirmed twice is one grant. Consumption past the plan's
  allowance draws from it (`billing/FR-023`); a refund takes back what is
  left and refunds the payment at the provider (`billing/FR-025`).
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, Lagrange.Resource.Effects]

  postgres do
    table("billing_credit_grants")

    check_constraints do
      check_constraint(:credits_left, "credits_left_within_credits",
        check: "credits_left >= 0 AND credits_left <= credits",
        message: "must stay between 0 and the credits bought"
      )
    end

    custom_indexes do
      index([:tenant_id, :expires_at])
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type([:create, :update, :destroy]) do
      forbid_unless(actor_attribute_equals(:platform_admin?, true))
      authorize_if(always())
    end
  end

  operator_access do
    sensitive_actions([:refund])
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
    kept("tenancy/FR-014: paid credits stay reconcilable")
  end

  effects do
    effect(:refund_credit_payment,
      on: [:refund],
      run: Lagrange.Billing.Effects.RefundCreditPayment,
      key: &"refund-grant-#{&1.id}",
      payload:
        &%{
          provider: &1.provider,
          payment_ref: &1.payment_ref,
          amount: &1.amount,
          currency: &1.currency
        },
      retry: 8
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :pack_key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :credits, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    attribute :credits_left, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :expires_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :provider, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :payment_ref, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :amount, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :currency, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :returned_from_id, :uuid do
      public?(true)
    end

    attribute :refunded_at, :utc_datetime_usec do
      public?(true)
    end

    attribute :refund_reason, :string do
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    defaults([])

    read :read do
      primary?(true)
      description("The tenant's grants.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :spendable do
      description(
        "The tenant's unexpired, unrefunded grants with credits left, soonest-expiring first."
      )

      argument(:now, :utc_datetime_usec, allow_nil?: false)
      filter(expr(credits_left > 0 and is_nil(refunded_at) and expires_at > ^arg(:now)))
      prepare(build(sort: [expires_at: :asc, inserted_at: :asc]))
    end

    create :grant do
      description("""
      The grant a confirmed payment makes, keyed on the payment: a second
      confirmation of one payment returns the first grant unchanged.
      """)

      accept([
        :tenant_id,
        :pack_key,
        :credits,
        :expires_at,
        :provider,
        :payment_ref,
        :amount,
        :currency,
        :returned_from_id
      ])

      change(fn changeset, _context ->
        Ash.Changeset.force_change_attribute(
          changeset,
          :credits_left,
          Ash.Changeset.get_attribute(changeset, :credits)
        )
      end)

      upsert?(true)
      upsert_identity(:one_per_payment)
      upsert_fields([])
      upsert_condition(expr(false))
      return_skipped_upsert?(true)
    end

    update :draw do
      description("Takes `credits` from what is left; never below zero.")
      require_atomic?(true)
      argument(:credits, :integer, allow_nil?: false, constraints: [min: 1])
      validate(compare(:credits_left, greater_than_or_equal_to: arg(:credits)))
      change(atomic_update(:credits_left, expr(credits_left - ^arg(:credits))))
    end

    update :give_back do
      description("Puts `credits` held by a reservation back; never above the credits bought.")
      require_atomic?(true)
      argument(:credits, :integer, allow_nil?: false, constraints: [min: 1])

      change(
        atomic_update(
          :credits_left,
          expr(fragment("LEAST(? + ?, ?)", credits_left, ^arg(:credits), credits))
        )
      )
    end

    update :refund do
      description("""
      Takes back the credits left and records the refund with its reason;
      the payment is refunded at the provider after the commit. Credits
      already spent stay spent.
      """)

      require_atomic?(false)
      argument(:reason, :string, allow_nil?: false, constraints: [min_length: 1])
      validate(attribute_equals(:refunded_at, nil), message: "is already refunded")
      change(set_attribute(:credits_left, 0))
      change(set_attribute(:refunded_at, &DateTime.utc_now/0))
      change(set_attribute(:refund_reason, arg(:reason)))
      change(Lagrange.Billing.Changes.TakeBackReturned)
    end

    update :take_back do
      description("Takes back the credits left of a grant its source's refund covers.")
      require_atomic?(false)
      argument(:reason, :string, allow_nil?: false, constraints: [min_length: 1])
      change(set_attribute(:credits_left, 0))
      change(set_attribute(:refunded_at, &DateTime.utc_now/0))
      change(set_attribute(:refund_reason, arg(:reason)))
    end
  end

  identities do
    identity(:one_per_payment, [:provider, :payment_ref], all_tenants?: true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    global?(true)
  end
end
