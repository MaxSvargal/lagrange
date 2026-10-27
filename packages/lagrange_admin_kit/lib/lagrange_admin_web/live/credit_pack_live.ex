defmodule LagrangeAdminWeb.CreditPackLive do
  @moduledoc """
  `/billing/credit-packs`: the credit packs on sale, read-only. Packs are
  seeded at release by `Lagrange.Billing.CreditPacks.seed/1`, as plans are.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  backpex do
    resource Lagrange.Billing.CreditPack
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    singular_name "Credit pack"
    plural_name "Credit packs"
    init_order %{by: :credits, direction: :asc}

    fields do
      field :key
      field :credits

      field :validity_months do
        label "Valid for (months)"
      end

      field :updated_at
    end
  end
end
