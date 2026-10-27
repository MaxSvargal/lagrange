defmodule LagrangeAdminWeb.TenantLive.Badges do
  @moduledoc "How the tenant list shows a tenant's owner, plan and state."
  @moduledoc tier: :internal
  use Phoenix.Component

  import LagrangeAdminWeb.CoreComponents, only: [status_badge: 1]

  @doc "The platform's badge on the house tenant, and nothing on a customer's."
  def house(assigns) do
    ~H"""
    <span>
      <span :if={@item.house?} class="badge badge-primary badge-sm">Platform</span>
    </span>
    """
  end

  @doc "The plan, marked where an operator set it by hand (`admin-console/FR-056`)."
  def plan(assigns) do
    item = assigns.item

    assigns =
      assign(assigns,
        plan: item.plan,
        override: item.plan_override,
        reason: item.plan_override_reason
      )

    ~H"""
    <span>
      {@plan}
      <span :if={@override} class="badge badge-warning badge-sm" title={@reason}>
        Set by an operator
      </span>
    </span>
    """
  end

  @doc "The lifecycle state, coloured by what it means for the tenant's members."
  def state(assigns) do
    assigns = assign(assigns, :state, assigns.item.state)

    ~H"""
    <span>
      <.status_badge state={@state} class="badge-sm">{@state}</.status_badge>
    </span>
    """
  end
end
