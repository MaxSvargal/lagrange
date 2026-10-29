defmodule Lagrange.Repo.Migrations.KeepPaidTenantsPaid do
  @moduledoc """
  Every tenant that is paid before billing exists stays paid (design D7): the
  plan becomes derived, and with no subscription behind it a paid tenant
  would otherwise be derived free. An override says why, and an operator can
  clear it once the tenant subscribes.
  """
  use Ecto.Migration

  def up do
    execute("""
    UPDATE tenants
       SET plan_override = 'paid', plan_override_reason = 'paid before billing'
     WHERE plan = 'paid' AND plan_override IS NULL AND NOT "house?"
    """)
  end

  def down do
    execute("""
    UPDATE tenants SET plan_override = NULL, plan_override_reason = NULL
     WHERE plan_override_reason = 'paid before billing'
    """)
  end
end
