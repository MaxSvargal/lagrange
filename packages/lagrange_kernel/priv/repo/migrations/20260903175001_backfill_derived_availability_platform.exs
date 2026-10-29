defmodule Lagrange.Repo.Migrations.BackfillDerivedAvailabilityPlatform do
  @moduledoc """
  Every account becomes `:free`: the platform's part of
  `Axonn.Repo.Migrations.BackfillDerivedAvailability`
  (`derive-availability-from-plan-and-purpose` 3.3, design D4).
  """

  use Ecto.Migration

  @doc "The statement `up/0` runs."
  def statement, do: "UPDATE tenants SET plan = 'free'"

  def up, do: execute(statement())

  def down, do: :ok
end
