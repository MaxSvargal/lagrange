defmodule Axonn.Engine.Workers.BudgetLiftWorker do
  @moduledoc """
  Resumes runs parked at an unpaid plan's hard limit once their tenant is
  past it (`agents/FR-426/S4`): an upgrade, recorded as the upgrade's lift,
  or the period's renewal. A sweep rather than a billing hook, so billing
  does not depend on the run engine; each lift is idempotent.
  """
  use Oban.Worker, queue: :run_reconcile, max_attempts: 3, unique: [period: 50]

  alias Axonn.Engine.Budget

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    Enum.each(Budget.tenants_at_limit(), &Budget.lift_parked(&1, lifter(&1)))
  end

  defp lifter(tenant_id) do
    case Axonn.Engine.Tenants.fetch(tenant_id) do
      {:ok, tenant} ->
        if Axonn.Engine.Meter.paid_plan?(Map.get(tenant, :plan_override) || tenant.plan),
          do: :upgrade,
          else: :renewal

      {:error, _unreadable} ->
        :renewal
    end
  end
end
