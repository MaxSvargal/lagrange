defmodule LagrangeAdminWeb.PlanLive do
  @moduledoc """
  `/billing/plans`: the platform's price list, read-only. Plans are seeded
  from `priv/billing/plans.yaml` with `mix lagrange.billing.seed_plans`, so the
  list matches the provider's prices by construction.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  backpex do
    resource Lagrange.Billing.Plan
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    singular_name "Plan"
    plural_name "Plans"
    load [:unpriced?]
    init_order %{by: :included_tokens, direction: :asc}

    fields do
      field :key
      field :tier

      field :included_tokens do
        label "Included tokens per period"
      end

      field :unpriced? do
        module Backpex.Fields.Boolean
        label "Unpriced in the release's currency"
      end

      field :updated_at
    end
  end
end
