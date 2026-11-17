defmodule Lagrange.Repo.Migrations.AddPlanCapFastOutput do
  @moduledoc """
  Adds whether a plan's cap grants fast output (`model-access/FR-077`).
  """

  use Ecto.Migration

  def up do
    alter table(:model_plan_caps) do
      add(:fast_output, :boolean, null: false, default: false)
    end
  end

  def down do
    alter table(:model_plan_caps) do
      remove(:fast_output)
    end
  end
end
