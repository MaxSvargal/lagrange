defmodule LagrangeAdminWeb.TenantLive do
  @moduledoc """
  `/tenants`: every organization, searchable by its name or by any member's
  email, filterable by state and plan. A row opens
  `LagrangeAdminWeb.TenantLive.Page`.

  The house tenant offers no lifecycle or plan action: the resource refuses
  them anyway (`Lagrange.Tenancy.Validations.NotHouse`). Each row offers only the
  transition its state allows, setting the plan while the tenant is active or
  suspended, and clearing it where an override stands.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  alias LagrangeAdminWeb.Filters.OneOf

  alias LagrangeAdminWeb.TenantLive.{
    Badges,
    ClearPlanOverride,
    Filters,
    Offboard,
    Open,
    OverridePlan,
    Resume,
    Suspend
  }

  backpex do
    resource Lagrange.Tenancy.Tenant
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    load [:member_count, :period_platform_tokens, :plan_override, :plan_override_reason]
    singular_name "Tenant"
    plural_name "Tenants"
    init_order %{by: :inserted_at, direction: :desc}

    fields do
      # Searchable only so Backpex shows the search box; `search_text` is
      # not an index column.
      field :name do
        label "Organization"
        orderable(true)
        searchable(true)
      end

      field :house? do
        module Backpex.Fields.Boolean
        label "Owner"
        render(&Badges.house/1)
      end

      field :state do
        module Backpex.Fields.Text
        render(&Badges.state/1)
      end

      field :plan do
        module Backpex.Fields.Text
        render(&Badges.plan/1)
      end

      field :member_count do
        module Backpex.Fields.Number
        label "Members"
      end

      field :period_platform_tokens do
        module Backpex.Fields.Number
        label "Platform tokens this period"
      end

      field :inserted_at do
        label "Created"
      end

      # The name and every member's email. Never shown.
      field :search_text do
        module Backpex.Fields.Text
        searchable(true)
        except([:index, :show])
      end
    end

    filters do
      filter :state do
        module OneOf
      end

      filter :plan do
        module Filters.Plan
      end
    end

    item_actions do
      action :show, Open
      action :suspend, Suspend
      action :resume, Resume
      action :offboard, Offboard
      action :override_plan, OverridePlan
      action :clear_plan_override, ClearPlanOverride
    end
  end

  @impl true
  def offer?(_action, %{house?: true}), do: false
  def offer?(:suspend, %{state: state}), do: state == :active
  def offer?(:resume, %{state: state}), do: state == :suspended
  def offer?(:offboard, %{state: state}), do: state in [:active, :suspended]
  def offer?(:override_plan, %{state: state}), do: state in [:active, :suspended]
  def offer?(:clear_plan_override, %{plan_override: override}), do: not is_nil(override)
  def offer?(_action, _item), do: true
end
