defmodule Lagrange.Platform.Kernel do
  use Boundary, top_level?: true, check: [in: false, out: false]
  @moduledoc """
  The platform services every product runs and never registers
  (`platform/FR-072`): their supervisor, the queues their workers run on
  (`platform/FR-071`) and their contexts' crontab.
  """
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def children(_options), do: [Lagrange.Platform.Supervisor]

  @impl Lagrange.Extension
  def queues do
    [
      tenant_work: 10,
      notifications: 5,
      identity_mail: 2,
      effects: 5,
      metering_write: 10,
      billing_events: 2,
      tenancy_reconcile: 1,
      tenant_purge: 1,
      content_backfill: 1,
      maintenance: 1
    ]
  end

  @impl Lagrange.Extension
  def crontab do
    Lagrange.Tenancy.crontab() ++
      Lagrange.Accounts.crontab() ++
      Lagrange.Operators.crontab() ++ Lagrange.Billing.crontab()
  end

end
