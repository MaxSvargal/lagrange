defmodule AxonnAdminWeb.ProviderEventLive do
  @moduledoc """
  `/billing/events`: the stored provider events and what processing made of
  each, filterable by outcome. Read-only.
  """
  @moduledoc tier: :internal
  use AxonnAdminWeb.LiveResource

  alias AxonnAdminWeb.Filters.OneOf

  backpex do
    resource Axonn.Billing.ProviderEvent
    layout {AxonnAdminWeb.AdminLayout, :admin}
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
        render(&AxonnAdminWeb.Links.tenant/1)
      end
    end

    filters do
      filter :outcome do
        module OneOf
      end
    end
  end
end
