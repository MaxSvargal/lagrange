defmodule LagrangeAdminWeb.AuditLive do
  @moduledoc """
  `/audit`: every act by or on an operator, newest first, filterable by
  operator, tenant and action. Read-only; the log is append-only in the
  database too. Opening it leaves a `read` entry of its own (`operators/FR-020`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  alias LagrangeAdminWeb.AuditLive.Filters

  backpex do
    resource Lagrange.Operators.AuditEvent
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    load [:operator]
    singular_name "Audit entry"
    plural_name "Audit log"
    init_order %{by: :inserted_at, direction: :desc}

    fields do
      field :inserted_at do
        label "When"
      end

      field :operator do
        display_field :email
        live_resource :"Elixir.LagrangeAdminWeb.OperatorLive"
      end

      field :action
      field :target_type
      field :target_id

      field :tenant_id do
        module Backpex.Fields.Text
        label "Tenant"
        render(&LagrangeAdminWeb.Links.tenant/1)
      end

      field :reason
    end

    filters do
      filter :operator_id do
        module Filters.Operator
      end

      filter :tenant_id do
        module Filters.Tenant
      end

      filter :action do
        module Filters.Action
      end
    end
  end
end
