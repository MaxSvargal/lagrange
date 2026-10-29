defmodule Lagrange.Tenancy.Telemetry do
  @moduledoc """
  The telemetry events the tenancy domain emits, as one list to attach to.
  Each is emitted by the module named in "Emitted by".

  | Event | When | Emitted by | Metadata |
  |---|---|---|---|
  | `[:lagrange, :tenancy, :transitioned]` | a tenant transitions state | `Lagrange.Tenancy.Changes.EmitLifecycleTelemetry` | `event`, `tenant_id`, `state`, `actor_id` |
  | `[:lagrange, :tenancy, :scope, :built]` | `Lagrange.Scope.for_tenant/1` succeeds | `Lagrange.Scope` | `tenant_id` |
  | `[:lagrange, :tenancy, :scope, :refused]` | `Lagrange.Scope.for_tenant/1` refuses | `Lagrange.Scope` | `reason`, `tenant_id` (when known) |
  | `[:lagrange, :tenancy, :tenant_stranded]` | a stranded tenant is reported, per row | `Lagrange.Tenancy` | `tenant_id`, `state`, `inserted_at`, `conditions` |
  | `[:lagrange, :tenancy, :reconciled]` | the reconcile sweep completes a pass | `Lagrange.Tenancy.Workers.TenancyReconciler` | `stranded_tenants`, `discards_queued`, `queue_failures` |
  | `[:lagrange, :tenancy, :worker, :executed]` | a `TenantWorker`-based job runs its tenant-scoped work | `Lagrange.Tenancy.Workers.TenantWorker` | `worker`, `tenant_id` |
  | `[:lagrange, :tenancy, :worker, :refused]` | a `TenantWorker`-based job refuses to run | `Lagrange.Tenancy.Workers.TenantWorker` | `worker`, `tenant_id`, `reason` |
  | `[:lagrange, :tenancy, :export_failed]` | an organization's export fails for good; the purge proceeds | `Lagrange.Tenancy.Export` | `tenant_id`, `export_id`, `reason` |
  """
  @moduledoc tier: :internal

  @doc """
  Every event the tenancy domain emits, so observers attach without
  duplicating the list.
  """
  @spec events() :: [[atom()]]
  def events do
    [
      [:lagrange, :tenancy, :transitioned],
      [:lagrange, :tenancy, :scope, :built],
      [:lagrange, :tenancy, :scope, :refused],
      [:lagrange, :tenancy, :tenant_stranded],
      [:lagrange, :tenancy, :reconciled],
      [:lagrange, :tenancy, :worker, :executed],
      [:lagrange, :tenancy, :worker, :refused],
      [:lagrange, :tenancy, :export_failed]
    ]
  end
end
