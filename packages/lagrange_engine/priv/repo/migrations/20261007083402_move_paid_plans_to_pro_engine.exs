defmodule Lagrange.Repo.Migrations.MovePaidPlansToProEngine do
  @moduledoc "Moves every profile layer scoped to the former `paid` plan to `pro` (`tenancy/FR-012`)."

  use Ecto.Migration

  @doc "The statements `up/0` runs."
  def statements do
    [
      "UPDATE agent_profile_layers SET scope_key = 'pro' " <>
        "WHERE scope_kind = 'plan' AND scope_key = 'paid'"
    ]
  end

  def up, do: Enum.each(statements(), &execute/1)

  def down do
    execute(
      "UPDATE agent_profile_layers SET scope_key = 'paid' " <>
        "WHERE scope_kind = 'plan' AND scope_key = 'pro'"
    )
  end
end
