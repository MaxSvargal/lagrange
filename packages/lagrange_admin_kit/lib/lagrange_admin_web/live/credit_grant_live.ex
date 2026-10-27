defmodule LagrangeAdminWeb.CreditGrantLive do
  @moduledoc """
  `/billing/credit-grants`: every tenant's paid credit packs, newest first,
  with what is left of each (`billing/FR-025`). A refund takes back the
  credits left and refunds the payment at the provider, with a reason and a
  fresh second factor.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  alias LagrangeAdminWeb.CreditGrantLive.Refund

  backpex do
    resource Lagrange.Billing.CreditGrant
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    singular_name "Credit grant"
    plural_name "Credit grants"
    init_order %{by: :inserted_at, direction: :desc}

    fields do
      field :tenant_id do
        module Backpex.Fields.Text
        label "Tenant"
      end

      field :pack_key do
        label "Pack"
      end

      field :credits
      field :credits_left

      field :expires_at do
        label "Expires"
      end

      field :amount do
        label "Paid (minor units)"
      end

      field :currency
      field :payment_ref

      field :refunded_at do
        label "Refunded"
      end

      field :refund_reason
    end

    item_actions do
      action :refund, Refund
    end
  end

  @impl true
  def offer?(:refund, %{refunded_at: refunded_at}), do: is_nil(refunded_at)
  def offer?(_action, _item), do: true
end

defmodule LagrangeAdminWeb.CreditGrantLive.Refund do
  @moduledoc "Takes back a grant's credits left and refunds its payment at the provider."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :refund,
    label: "Refund",
    icon: "hero-receipt-refund"
end
