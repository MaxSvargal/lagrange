defmodule Lagrange.Tenancy.Workers.TenancyReconciler do
  @moduledoc """
  Sweeps for what a failed provision leaves behind. Runs from
  `Oban.Plugins.Cron` in `config/config.exs`.

  This sweep keeps the promise `Lagrange.Accounts.OrganizationCreation` makes to a
  stranger: a stranded name frees itself, without their submission destroying
  another account's row.

  It reports, and destroys nothing itself: it queues
  `Lagrange.Tenancy.Workers.StrandedTenantDiscard` for rows that pass
  `Lagrange.Tenancy.Stranded.stranded?/1` (never `abandoned_provision?/1`), and
  `:discard_stranded` re-checks them plus an actor.

      [:lagrange, :tenancy, :tenant_stranded]   one per row, with its conditions
      [:lagrange, :tenancy, :reconciled]        one per sweep, with the counts

  The per-sweep event tells "nothing stranded" from "never ran". Its counts are
  of queued discards, not of destroyed rows.
  """
  use Oban.Worker, queue: :tenancy_reconcile, max_attempts: 3

  require Logger

  alias Lagrange.Tenancy
  alias Lagrange.Tenancy.Stranded
  alias Lagrange.Tenancy.Workers.StrandedTenantDiscard

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    with {:ok, reports} <- Tenancy.stranded_tenant_reports() do
      {queued, failures} = queue_discards(reports)

      :telemetry.execute(
        [:lagrange, :tenancy, :reconciled],
        %{
          stranded_tenants: length(reports),
          discards_queued: length(queued),
          queue_failures: length(failures)
        },
        %{}
      )

      log(reports, queued, failures)
      :ok
    end
  end

  defp queue_discards(reports) do
    reports
    |> Enum.filter(fn {tenant, _conditions} -> Stranded.stranded?(tenant) end)
    |> Enum.reduce({[], []}, fn {tenant, conditions}, {queued, failures} ->
      case Oban.insert(StrandedTenantDiscard.job(tenant, conditions)) do
        {:ok, _job} -> {[tenant.id | queued], failures}
        {:error, error} -> {queued, [{tenant.id, error} | failures]}
      end
    end)
  end

  # Silent when nothing is found; otherwise a line naming the ids, which the
  # telemetry counts do not give.
  defp log([], [], []), do: :ok

  defp log(reports, queued, failures) do
    Logger.warning(fn ->
      "tenancy reconcile: #{length(reports)} stranded tenant row(s) " <>
        "#{inspect(Enum.map(reports, fn {tenant, _conditions} -> tenant.id end))}, " <>
        "queued discard of #{inspect(queued)}" <>
        failure_detail(failures)
    end)
  end

  defp failure_detail([]), do: ""

  defp failure_detail(failures) do
    ", could not queue discard of #{inspect(Enum.map(failures, &elem(&1, 0)))}"
  end
end
