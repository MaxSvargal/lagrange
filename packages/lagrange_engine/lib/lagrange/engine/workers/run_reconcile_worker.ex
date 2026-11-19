defmodule Lagrange.Engine.Workers.RunReconcileWorker do
  @moduledoc """
  Converges runs onto what the rest of the platform already decided.

  ## Concurrency 1

  Like the platform's `maintenance: 1` queue: two overlapping sweeps
  would each find work the other had started, and this one destroys sandboxes.

  ⚠️ The limit is per node, so two nodes run two sweeps. That is safe only
  because every step is idempotent; do not read the number as protection.

  ## What this sweep catches

  Live runs of non-active tenants, and each tenant's slot counter. Abandoned
  runs are `Run`'s own `AshOban` trigger (`:abandoned`) and unreleased
  sandboxes hosting's release sweep, not passes here.

  ## ⚠️ Tenant suspension has no fast path

  A hook on the tenant's `:suspend` would make tenancy depend on
  the agent runtime, and a broadcast fires once, missing a run admitted in
  between. Execution already stops at the next stage:
  `Lagrange.Engine.Roles.Context.scope_for/1` goes through
  `Lagrange.Scope.for_tenant/2`, which refuses a suspended tenant. This sweep
  converges the bookkeeping, so no run sits `:running` forever.

  ## Order: cancel first, converge second

  Cancelling frees the slot `converge_slots/0` counts; counting first would
  recount next pass.
  """
  @moduledoc tier: :public
  use Oban.Worker, queue: :run_reconcile, max_attempts: 3

  require Ash.Query
  require Logger

  import Ash.Expr, only: [expr: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.TenantAdmission
  alias Lagrange.Engine.Cancellation

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    inactive = cancel_inactive_tenants()
    # Last: ending a run frees the slot this pass counts (see the moduledoc).
    slots = converge_slots()

    # The event counts these two passes only: abandoned runs are converged by
    # `Run.:abandoned`'s own `AshOban` trigger, which reports nothing back here.
    :telemetry.execute(
      [:lagrange, :engine, :reconciled],
      %{inactive: inactive, slots: slots},
      %{}
    )

    :ok
  end

  # The live runs whose tenant is not an active one, asked of each live
  # run's own tenant, so a run whose tenant row is gone entirely is caught too.
  defp cancel_inactive_tenants do
    with {:ok, tenants} <- live_tenants(),
         active = MapSet.new(Lagrange.Engine.Tenants.active()),
         [_ | _] = inactive <- Enum.reject(tenants, &MapSet.member?(active, &1)),
         {:ok, runs} <-
           Engine.list_live_runs(
             query: [filter: expr(tenant_id in ^inactive)],
             authorize?: false
           ) do
      Enum.count(runs, &cancel(&1, :cancelled_tenant_inactive))
    else
      [] ->
        0

      {:error, reason} ->
        Logger.warning("agents: reconcile could not sweep inactive tenants: #{inspect(reason)}")
        0
    end
  end

  defp live_tenants do
    with {:ok, runs} <-
           Engine.list_live_runs(
             query: [
               filter: expr(not is_nil(tenant_id)),
               distinct: [:tenant_id],
               select: [:tenant_id]
             ],
             authorize?: false
           ),
         do: {:ok, Enum.map(runs, & &1.tenant_id)}
  end

  # Sets each wrong `active_runs` to the number of its tenant's runs that
  # actually hold a slot, in one `UPDATE`, so a run starting or ending mid-pass
  # is not counted against a stale read.
  #
  # ⚠️ This sweep makes the counter safe to be wrong: a crash between
  # `Lagrange.Engine.Admission.claim/2` and `:start`, or a failed decrement in
  # `Lagrange.Engine.Changes.ReleaseTenantSlot`, leaves it high.
  #
  # Returns the number of tenants rewritten: those whose counter differed.
  defp converge_slots do
    wrong =
      TenantAdmission
      |> Ash.Query.filter(
        active_runs !=
          count(Lagrange.Engine.Run,
            filter: expr(tenant_id == parent(tenant_id) and holds_tenant_slot? == true)
          )
      )

    case Ash.bulk_update(wrong, :converge, %{},
           strategy: :atomic,
           authorize?: false,
           return_records?: true,
           return_errors?: true,
           select: [:id]
         ) do
      %Ash.BulkResult{status: :success, records: records} ->
        length(records)

      %Ash.BulkResult{errors: errors} ->
        Logger.warning("agents: reconcile could not converge run slots: #{inspect(errors)}")
        0
    end
  end

  defp cancel(run, cause) do
    case Cancellation.cancel(run, cause, authorize?: false) do
      {:ok, _run} ->
        true

      {:error, reason} ->
        Logger.warning(
          "agents: reconcile could not cancel run #{run.id} (#{cause}): #{inspect(reason)}"
        )

        false
    end
  end
end
