defmodule Lagrange.Tenancy.Telemetry do
  @moduledoc """
  The telemetry events the tenancy domain emits, as one list to attach to.
  Each is emitted by the module named in "Emitted by".

  | Event | When | Emitted by | Metadata |
  |---|---|---|---|
  | `[:axonn, :tenancy, :transitioned]` | a tenant transitions state | `Lagrange.Tenancy.Changes.EmitLifecycleTelemetry` | `event`, `tenant_id`, `state`, `actor_id` |
  | `[:axonn, :tenancy, :scope, :built]` | `Lagrange.Scope.for_tenant/1` succeeds | `Lagrange.Scope` | `tenant_id` |
  | `[:axonn, :tenancy, :scope, :refused]` | `Lagrange.Scope.for_tenant/1` refuses | `Lagrange.Scope` | `reason`, `tenant_id` (when known) |
  | `[:axonn, :tenancy, :tenant_stranded]` | a stranded tenant is reported, per row | `Lagrange.Tenancy` | `tenant_id`, `state`, `inserted_at`, `conditions` |
  | `[:axonn, :tenancy, :reconciled]` | the reconcile sweep completes a pass | `Lagrange.Tenancy.Workers.TenancyReconciler` | `stranded_tenants`, `discards_queued`, `queue_failures` |
  | `[:axonn, :tenancy, :worker, :executed]` | a `TenantWorker`-based job runs its tenant-scoped work | `Lagrange.Tenancy.Workers.TenantWorker` | `worker`, `tenant_id` |
  | `[:axonn, :tenancy, :worker, :refused]` | a `TenantWorker`-based job refuses to run | `Lagrange.Tenancy.Workers.TenantWorker` | `worker`, `tenant_id`, `reason` |
  """
  @moduledoc tier: :internal

  @doc """
  Every event the tenancy domain emits, so observers attach without
  duplicating the list.
  """
  @spec events() :: [[atom()]]
  def events do
    [
      [:axonn, :tenancy, :transitioned],
      [:axonn, :tenancy, :scope, :built],
      [:axonn, :tenancy, :scope, :refused],
      [:axonn, :tenancy, :tenant_stranded],
      [:axonn, :tenancy, :reconciled],
      [:axonn, :tenancy, :worker, :executed],
      [:axonn, :tenancy, :worker, :refused]
    ]
  end
end
