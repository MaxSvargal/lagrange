defmodule Lagrange.Repo.Migrations.PlanIncludedTokensMayBeUnlimited do
  use Ecto.Migration

  def up do
    execute("ALTER TABLE billing_plans ALTER COLUMN included_tokens DROP NOT NULL")
  end

  def down do
    execute("ALTER TABLE billing_plans ALTER COLUMN included_tokens SET NOT NULL")
  end
end
