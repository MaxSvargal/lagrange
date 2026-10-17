defmodule Axonn.Billing.UsageReport do
  @moduledoc """
  One overage report for a tenant's billing period.

  `cumulative_tokens` is the period's overage at report time and
  `reported_tokens` the difference sent. The idempotency key derives from the
  tenant, the period and that cumulative figure alone, so reruns and
  concurrent runs share it: one row, and the provider deduplicates.

  The row is written before the provider call; `sent_at` stays nil until the
  provider takes it. The next run repeats an unsent row exactly, so a crash
  before `sent_at` is never re-reported inside a larger figure.
  """
  use Ash.Resource,
    otp_app: :axonn,
    domain: Axonn.Billing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Axonn.Resource.OperatorAccess, Axonn.Resource]

  postgres do
    table("billing_usage_reports")

    custom_indexes do
      index([:tenant_id, :period_start])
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

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
    kept("tenancy/FR-014: reported usage stays reconcilable")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :period_start, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :cumulative_tokens, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0)
    end

    attribute :reported_tokens, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    attribute :idempotency_key, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :sent_at, :utc_datetime_usec do
      description("When the provider took the report; nil until then.")
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      primary?(true)
      description("The overage reports sent for the tenant.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    create :record do
      description("""
      Records one overage report. A second report with the same key is the
      same report: it is kept once and the caller is told it was skipped.
      """)

      accept([:tenant_id, :period_start, :cumulative_tokens, :reported_tokens, :idempotency_key])
      upsert?(true)
      upsert_identity(:unique_key)
      upsert_fields([])
      upsert_condition(expr(false))
      return_skipped_upsert?(true)
    end

    update :mark_sent do
      description("Records that the provider took the report.")
      accept([])
      change(set_attribute(:sent_at, &DateTime.utc_now/0))
    end
  end

  identities do
    identity(:unique_key, [:idempotency_key], all_tenants?: true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # The hourly report reads every subscribed tenant's reports.
    global?(true)
  end
end
