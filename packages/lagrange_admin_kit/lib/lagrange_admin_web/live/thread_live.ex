defmodule LagrangeAdminWeb.ThreadLive do
  @moduledoc """
  `/threads`: every tenant's conversations, newest first, filterable by
  tenant, start day and latest run's outcome. Read-only. Listing is
  cross-tenant and leaves no audit entry; opening a thread does.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  alias LagrangeAdminWeb.ThreadLive.{Filters, Open}

  backpex do
    resource Lagrange.Engine.Thread
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    load [:run_count, :last_run_state]
    singular_name "Thread"
    plural_name "Threads"
    init_order %{by: :inserted_at, direction: :desc}

    fields do
      field :title do
        module Backpex.Fields.Text
        searchable(true)
      end

      field :tenant_id do
        module Backpex.Fields.Text
        label "Tenant"
        render(&LagrangeAdminWeb.Links.tenant/1)
      end

      field :run_count do
        module Backpex.Fields.Number
        label "Runs"
      end

      field :last_run_state do
        module Backpex.Fields.Text
        label "Latest run"
      end

      field :inserted_at do
        label "Started"
      end
    end

    filters do
      filter :tenant_id do
        module Filters.Tenant
      end

      filter :inserted_at do
        module Filters.Started
      end

      filter :last_run_state do
        module Filters.Outcome
      end
    end

    item_actions do
      action :show, Open
    end
  end
end
