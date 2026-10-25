defmodule AxonnAdminWeb.CreditPackLive do
  @moduledoc """
  `/billing/credit-packs`: the credit packs on sale, read-only. Packs are
  seeded at release by `Axonn.Billing.CreditPacks.seed/1`, as plans are.
  """
  @moduledoc tier: :internal
  use AxonnAdminWeb.LiveResource

  backpex do
    resource Axonn.Billing.CreditPack
    layout {AxonnAdminWeb.AdminLayout, :admin}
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
