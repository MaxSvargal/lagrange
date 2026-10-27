defmodule LagrangeAdminWeb.TenantLive.Suspend do
  @moduledoc """
  Stops the tenant being served. Its members see "This organization is
  suspended." and never the reason, which is for the audit log alone.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :suspend,
    label: "Suspend",
    icon: "hero-pause-circle"
end

defmodule LagrangeAdminWeb.TenantLive.Resume do
  @moduledoc "Returns a suspended tenant to service."
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :resume,
    label: "Resume",
    icon: "hero-play-circle"
end

defmodule LagrangeAdminWeb.TenantLive.Offboard do
  @moduledoc """
  Begins the tenant's teardown. The operator types the
  organization's name exactly, so a slip of the row cannot end the wrong one.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :offboard,
    label: "Offboard",
    icon: "hero-archive-box-x-mark"

  @impl Backpex.ItemAction
  def confirm(_assigns) do
    "Offboarding stops the organization being served at once and begins its " <>
      "teardown: its projects, designs and data are removed when teardown " <>
      "finishes, and its members lose access. Type the organization's name " <>
      "and say why. The reason goes into the audit log."
  end

  def extra_fields do
    [
      confirm_name: %{
        module: Backpex.Fields.Text,
        label: "Organization name, typed exactly",
        type: :string
      }
    ]
  end
end

defmodule LagrangeAdminWeb.TenantLive.OverridePlan do
  @moduledoc """
  Fixes the tenant's plan whatever its subscription says, until cleared. The
  reason is shown beside the plan and goes into the audit log.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :override_plan,
    label: "Set plan",
    icon: "hero-adjustments-horizontal"

  @impl Backpex.ItemAction
  def confirm(_assigns) do
    "The plan you choose applies whatever the subscription says, until you " <>
      "clear it. Say why. The reason is shown beside the plan and goes into " <>
      "the audit log."
  end

  def extra_fields do
    [
      plan: %{
        module: Backpex.Fields.Select,
        label: "Plan",
        type: :string,
        prompt: "Choose a plan",
        options: fn _assigns ->
          for key <- Lagrange.Tenancy.Plans.keys(),
              do: {Lagrange.Tenancy.Plans.label(key), Atom.to_string(key)}
        end
      }
    ]
  end
end

defmodule LagrangeAdminWeb.TenantLive.ClearPlanOverride do
  @moduledoc """
  Removes the operator's plan override, so the plan follows the subscription
  again.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :clear_plan_override,
    label: "Clear plan override",
    icon: "hero-x-circle"

  @impl Backpex.ItemAction
  def confirm(_assigns) do
    "The plan follows the subscription again. Say why. The reason goes into " <>
      "the audit log."
  end
end

defmodule LagrangeAdminWeb.TenantLive.Resend do
  @moduledoc """
  Replaces a pending invitation's link with a fresh one and mails it.
  Offered on the tenant's page.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.ItemAction,
    action: :resend,
    label: "Resend",
    icon: "hero-paper-airplane"
end

defmodule LagrangeAdminWeb.TenantLive.Open do
  @moduledoc """
  Opens `LagrangeAdminWeb.TenantLive.Page` in place of Backpex's generic show.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.OpenAction, path: "/tenants"
end
