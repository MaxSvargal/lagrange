defmodule LagrangeAdminWeb.SubscriptionLive do
  @moduledoc """
  `/billing/subscriptions`: every tenant's subscription, filterable by
  status.

  A plan change, cancellation or credit goes through the platform's own
  subscription actions, with a reason. All three are sensitive and ask for a
  fresh second factor.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  alias LagrangeAdminWeb.Filters.OneOf
  alias LagrangeAdminWeb.SubscriptionLive.{Cancel, ChangePlan, Credit}

  backpex do
    resource Lagrange.Billing.Subscription
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    load [:tenant, :plan, :plan_override]
    singular_name "Subscription"
    plural_name "Subscriptions"
    init_order %{by: :updated_at, direction: :desc}

    fields do
      field :tenant do
        display_field :name
      end

      field :plan do
        display_field :key
      end

      field :status

      field :plan_override do
        module Backpex.Fields.Text
        label "Plan override"
      end

      field :current_period_start do
        label "Period from"
      end

      field :current_period_end do
        label "Period to"
      end

      field :provider
      field :subscription_ref
    end

    filters do
      filter :status do
        module OneOf
      end
    end

    item_actions do
      action :change_plan, ChangePlan
      action :cancel, Cancel
      action :credit, Credit
    end
  end

  # A canceled subscription has no plan to change and nothing left to cancel;
  # a credit still applies.
  @impl true
  def offer?(action, %{status: :canceled}) when action in [:change_plan, :cancel], do: false
  def offer?(_action, _item), do: true
end
