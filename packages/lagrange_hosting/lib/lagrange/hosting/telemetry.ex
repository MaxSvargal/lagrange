defmodule Lagrange.Hosting.Telemetry do
  @moduledoc """
  What sandbox emits, and why each event exists.

  Declares no emitters of its own — every event below is emitted directly by
  the module named in "Emitted by". It exists so the two emitting modules
  that make up this slice of the sandbox domain have one list a test or an
  operator can attach to, matching `Lagrange.Accounts.Telemetry` and
  `Lagrange.Hosting.Routing.Telemetry`'s declared-list pattern.

  ## Events

  | Event | When | Emitted by | Metadata |
  |---|---|---|---|
  | `[:lagrange, :hosting, :storage, :reaped]` | a storage-reap pass completes | `Lagrange.Hosting.ReapStorage` | reclamation counts, `grace_seconds`, `reclaim?` |
  | `[:lagrange, :hosting, :idle_sweep, :refused]` | the idle sweep refuses to run (its activity signal is not fresh) | `Lagrange.Hosting.Workers.IdleSandboxSweepWorker` | `count`, `reason` |
  | `[:lagrange, :hosting, :idle_sweep, :swept]` | the idle sweep runs, whether or not it stopped anything | `Lagrange.Hosting.Workers.IdleSandboxSweepWorker` | `stopped`, `idle` |
  | `[:lagrange, :hosting, :preview, :status_checked]` | a status watcher reads an environment's live state | `Lagrange.Hosting.StatusWatcher` | `project_id`, `environment_id`, `sandbox_state`, `checked_at`, `tenant_id` |
  | `[:lagrange, :hosting, :preview, :mechanism_resolved]` | a status watcher resolves an environment's mechanism | `Lagrange.Hosting.StatusWatcher` | `project_id`, `environment_id`, `mechanism`, `tenant_id` |
  | `[:lagrange, :hosting, :preview, :read]` | a status watcher's read lands, news or not | `Lagrange.Hosting.StatusWatcher` | `project_id`, `environment_id`, `sandbox_state`, `tenant_id` |
  | `[:lagrange, :hosting, :preview, :reachability_changed]` | reachability is checked (never emitted while it is a constant) | `Lagrange.Hosting.StatusWatcher` | `project_id`, `environment_id`, `reachability`, `tenant_id` |
  | `[:lagrange, :hosting, :default_secret_refused]` | a declared secret's platform default is a live key and is withheld | `Lagrange.Hosting.ApplicationEnv` | the secret's name, never its value |
  | `[:lagrange, :hosting, :data_store, :creating]` | a sandbox's database is about to be created | `Lagrange.Hosting.DataStore` | `name` |
  | `[:lagrange, :hosting, :placement, :renewed]` | a run's holder extends its placement's lease (`sandbox/FR-307`) | `Lagrange.Hosting.Beam.Placements` | `sandbox_id` |
  | `[:lagrange, :hosting, :start_gate, :queued]` | a sandbox or application start is held back (`sandbox/FR-313`) | `Lagrange.Hosting.StartGate` | `priority`, `kind`, `reason`, `limit` |
  | `[:lagrange, :hosting, :start_gate, :floor_passed]` | a start queued 5 minutes starts under the memory floor (`sandbox/FR-313`) | `Lagrange.Hosting.StartGate` | `priority`, `kind`, `reason`, `limit` |
  | `[:lagrange, :hosting, :boot_recovery, :batch]` | boot recovery queues a batch of owed starts (`deployment/FR-344`) | `Lagrange.Hosting.BootRecovery` | `index`, `of`, `environments` |
  | `[:lagrange, :hosting, :wake, :sandbox_running]` | a cold start's sandbox runs (`sandbox/FR-333`) | `Lagrange.Hosting.Wakes` | `duration_ms`; `environment_id`, `cause`, `waited` |
  | `[:lagrange, :hosting, :wake, :ready]` | a woken sandbox's application first answers (`sandbox/FR-333`) | `Lagrange.Hosting.Wakes` | `duration_ms`; `environment_id`, `cause`, `waited` |
  """
  @moduledoc tier: :public

  @doc """
  Every event this slice of the sandbox domain emits. Exposed so
  `010-observability` can attach without duplicating the list, and so a test
  can assert none was dropped.
  """
  @spec events() :: [[atom()]]
  def events do
    [
      [:lagrange, :hosting, :storage, :reaped],
      [:lagrange, :hosting, :idle_sweep, :refused],
      [:lagrange, :hosting, :idle_sweep, :swept],
      [:lagrange, :hosting, :default_secret_refused],
      [:lagrange, :hosting, :data_store, :creating],
      [:lagrange, :hosting, :placement, :renewed],
      [:lagrange, :hosting, :start_gate, :queued],
      [:lagrange, :hosting, :start_gate, :floor_passed],
      [:lagrange, :hosting, :boot_recovery, :batch],
      [:lagrange, :hosting, :wake, :sandbox_running],
      [:lagrange, :hosting, :wake, :ready]
    ] ++ preview_events()
  end

  @doc "The status watcher's events, `[:lagrange, :hosting, :preview, _]`."
  @spec preview_events() :: [[atom()]]
  def preview_events do
    [
      [:lagrange, :hosting, :preview, :status_checked],
      [:lagrange, :hosting, :preview, :mechanism_resolved],
      [:lagrange, :hosting, :preview, :read],
      [:lagrange, :hosting, :preview, :reachability_changed]
    ]
  end

  alias Lagrange.Scope

  @doc """
  Emitted every time the product port's `preview/2` checks a sandbox's live state.
  """
  @spec preview_status_checked(Scope.t() | String.t(), struct(), atom(), DateTime.t(), map()) ::
          :ok
  def preview_status_checked(scope, environment, sandbox_state, checked_at, extra \\ %{}) do
    metadata = %{
      project_id: environment.project_id,
      environment_id: environment.id,
      sandbox_state: sandbox_state,
      checked_at: checked_at
    }

    emit([:lagrange, :hosting, :preview, :status_checked], scope, Map.merge(metadata, extra))
  end

  @doc "Emitted each time a status watcher's read lands, whether or not its state is news."
  @spec preview_read(String.t(), struct(), atom()) :: :ok
  def preview_read(tenant_id, environment, sandbox_state) do
    emit([:lagrange, :hosting, :preview, :read], tenant_id, %{
      project_id: environment.project_id,
      environment_id: environment.id,
      sandbox_state: sandbox_state
    })
  end

  @doc """
  Emitted every time the product port's `preview/2` resolves an environment's
  active mechanism.
  """
  @spec preview_mechanism_resolved(Scope.t() | String.t(), struct(), module(), map()) :: :ok
  def preview_mechanism_resolved(scope, environment, mechanism, extra \\ %{}) do
    metadata = %{
      project_id: environment.project_id,
      environment_id: environment.id,
      mechanism: mechanism
    }

    emit([:lagrange, :hosting, :preview, :mechanism_resolved], scope, Map.merge(metadata, extra))
  end

  @doc """
  Emitted every time the product port's `preview/2` checks reachability.

  Recorded as `:reachability_unknown` until an embedded frame can report real
  reachability.
  """
  @spec preview_reachability_changed(Scope.t() | String.t(), struct(), atom(), map()) :: :ok
  def preview_reachability_changed(scope, environment, reachability, extra \\ %{}) do
    metadata = %{
      project_id: environment.project_id,
      environment_id: environment.id,
      reachability: reachability
    }

    emit(
      [:lagrange, :hosting, :preview, :reachability_changed],
      scope,
      Map.merge(metadata, extra)
    )
  end

  defp emit(event, scope, metadata) do
    :telemetry.execute(
      event,
      %{count: 1},
      Map.put(metadata, :tenant_id, tenant_id(scope))
    )
  end

  # `Lagrange.Hosting.StatusWatcher` holds no scope, only the tenant id, which is
  # all these events read from a scope.
  defp tenant_id(%Scope{} = scope), do: Scope.tenant_id(scope)
  defp tenant_id(tenant_id) when is_binary(tenant_id), do: tenant_id
end
