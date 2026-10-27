defmodule Lagrange.Repo.Migrations.MovePaidPlansToProModelAccess do
  @moduledoc "Moves every model plan cap on the former `paid` plan to `pro` (`tenancy/FR-012`)."

  use Ecto.Migration

  @doc "The statements `up/0` runs."
  def statements, do: ["UPDATE model_plan_caps SET plan = 'pro' WHERE plan = 'paid'"]

  def up, do: Enum.each(statements(), &execute/1)

  def down, do: execute("UPDATE model_plan_caps SET plan = 'paid' WHERE plan = 'pro'")
end
