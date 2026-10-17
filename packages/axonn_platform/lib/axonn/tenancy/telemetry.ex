defmodule Axonn.Tenancy.Telemetry do
  @moduledoc """
  The telemetry events the tenancy domain emits, as one list to attach to.
  Each is emitted by the module named in "Emitted by".

  | Event | When | Emitted by | Metadata |
  |---|---|---|---|
  | `[:axonn, :tenancy, :lifecycle]` | a tenant transitions state | `Axonn.Tenancy.Changes.EmitLifecycleTelemetry` | `event`, `tenant_id`, `state`, `actor_id` |
  | `[:axonn, :tenancy, :scope, :built]` | `Axonn.Scope.for_tenant/1` succeeds | `Axonn.Scope` | `tenant_id` |
  | `[:axonn, :tenancy, :scope, :refused]` | `Axonn.Scope.for_tenant/1` refuses | `Axonn.Scope` | `reason`, `tenant_id` (when known) |
  | `[:axonn, :tenancy, :stranded_tenant]` | a stranded tenant is reported, per row | `Axonn.Tenancy` | `tenant_id`, `state`, `inserted_at`, `conditions` |
  | `[:axonn, :tenancy, :reconciled]` | the reconcile sweep completes a pass | `Axonn.Tenancy.Workers.TenancyReconciler` | `stranded_tenants`, `discards_queued`, `queue_failures` |
  | `[:axonn, :tenancy, :worker, :fanned_out]` | `AllTenantsWorker` enqueues its per-tenant jobs | `Axonn.Tenancy.Workers.AllTenantsWorker` | `worker`, `count` |
  | `[:axonn, :tenancy, :worker, :executed]` | a `TenantWorker`-based job runs its tenant-scoped work | `Axonn.Tenancy.Workers.TenantWorker` | `worker`, `tenant_id` |
  | `[:axonn, :tenancy, :worker, :refused]` | a `TenantWorker`-based job refuses to run | `Axonn.Tenancy.Workers.TenantWorker` | `worker`, `tenant_id`, `reason` |
  """

  @doc """
  Every event the tenancy domain emits, so observers attach without
  duplicating the list.
  """
  @spec events() :: [[atom()]]
  def events do
    [
      [:axonn, :tenancy, :lifecycle],
      [:axonn, :tenancy, :scope, :built],
      [:axonn, :tenancy, :scope, :refused],
      [:axonn, :tenancy, :stranded_tenant],
      [:axonn, :tenancy, :reconciled],
      [:axonn, :tenancy, :worker, :fanned_out],
      [:axonn, :tenancy, :worker, :executed],
      [:axonn, :tenancy, :worker, :refused]
    ]
  end
end
