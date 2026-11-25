defmodule LagrangeConsole.Repo.Migrations.EmptyTheOperatorTables do
  @moduledoc "The console keeps no operator (`monitoring-console/FR-032`): its database's operator rows go, the kernel's tables stay."
  use Ecto.Migration

  Module.register_attribute(__MODULE__, :contraction, persist: true)
  @contraction true

  def up do
    execute(
      "TRUNCATE operator_audit_events, operator_passkey_challenges, operator_passkeys, operator_tokens, operators"
    )
  end

  def down, do: :ok
end
