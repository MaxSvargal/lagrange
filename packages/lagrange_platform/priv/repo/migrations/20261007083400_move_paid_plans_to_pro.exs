defmodule Lagrange.Repo.Migrations.MovePaidPlansToPro do
  @moduledoc "Moves every record on the former `paid` plan to `pro` (`tenancy/FR-012`)."

  use Ecto.Migration

  @doc "The statements `up/0` runs."
  def statements do
    [
      "UPDATE tenants SET plan = 'pro' WHERE plan = 'paid'",
      "UPDATE tenants SET plan_override = 'pro' WHERE plan_override = 'paid'",
      "UPDATE billing_plans SET tier = 'pro' WHERE tier = 'paid'"
    ]
  end

  def up, do: Enum.each(statements(), &execute/1)

  def down do
    execute("UPDATE tenants SET plan = 'paid' WHERE plan NOT IN ('free', 'paid')")

    execute(
      "UPDATE tenants SET plan_override = 'paid' WHERE plan_override NOT IN ('free', 'paid')"
    )

    execute("UPDATE billing_plans SET tier = 'paid' WHERE tier NOT IN ('free', 'paid')")
  end
end
