defmodule LagrangeAdminWeb.ProviderEventLive do
  @moduledoc """
  `/billing/events`: the stored provider events and what processing made of
  each, filterable by outcome. Read-only.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  alias LagrangeAdminWeb.Filters.OneOf

  backpex do
    resource Lagrange.Billing.ProviderEvent
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    singular_name "Provider event"
    plural_name "Provider events"
    init_order %{by: :inserted_at, direction: :desc}

    fields do
      field :occurred_at do
        label "When"
      end

      field :provider
      field :event_type
      field :event_ref
      field :outcome
      field :error

      field :tenant_id do
        module Backpex.Fields.Text
        label "Tenant"
        render(&LagrangeAdminWeb.Links.tenant/1)
      end
    end

    filters do
      filter :outcome do
        module OneOf
      end
    end
  end
end
