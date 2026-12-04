defmodule Lagrange.Engine.Telemetry do
  @moduledoc """
  What the agents domain's workers emit, and why each event exists.

  Declares no emitters of its own: each event is emitted by the module named
  below. It is the one list a test or an operator attaches to.

  Metering is a call to `Lagrange.ModelAccess.Consumption.record_delegated/3`, not an event.

  ## Events

  | Event | When | Emitted by | Metadata |
  |---|---|---|---|
  | `[:lagrange, :engine, :artifact, :recorded]` | a declared artifact is recorded | `Lagrange.Engine.Artifacts` | `stage_id`, `gate_id`, `type`; measurements `count` |
  | `[:lagrange, :engine, :artifact, :record_failed]` | a declared artifact could not be recorded | `Lagrange.Engine.Artifacts` | `stage_id`, `gate_id`, `type`; measurements `count` |
  | `[:lagrange, :engine, :artifact, :reuse_unreadable]` | a stored artifact offered for reuse cannot be read | `Lagrange.Engine.Reuse` | `stage_id`, `artifact_id`, `type`, `reason`; measurements `count` |
  | `[:lagrange, :engine, :recording, :served]` | a replay is served an executor recording | `Lagrange.Engine.Executor.Recording` | `tenant_id`, `recording_id`, `run_id`; measurements `count` |
  | `[:lagrange, :engine, :raw_capture, :swept]` | the raw-capture retention sweep completes | `Lagrange.Engine.Workers.RawCaptureSweepWorker` | `count`, `cutoff`, `retention_days` |
  | `[:lagrange, :engine, :reconciled]` | the run-reconcile sweep completes a pass | `Lagrange.Engine.Workers.RunReconcileWorker` | `inactive`, `slots` |
  | `[:lagrange, :engine, :run_history, :compacted]` | a compaction pass over idle runs completes | `Lagrange.Engine.Workers.CompactRunHistoryWorker` | `idle_since`; measurements `count`, `events` |
  | `[:lagrange, :engine, :signal, :refused]` | a run refuses a signal for a reason other than having finished | `Lagrange.Engine.Flow.Signals` | `sender`, `run_id`, `reason`; measurements `count` |
  | `[:lagrange, :engine, :stage_leases, :renewed]` | a lease keeper renews the leases of the stages its node runs | `Lagrange.Engine.StageLeases` | `holder`; measurements `duration`, `running`, `renewed` |
  | `[:lagrange, :executor, :call]` | an executor call returns | `Lagrange.Engine.Executor` | `run_id`, `stage_id`, `tenant_id`, `flow`, `step`, `model` or `tool`; measurements `duration` |
  """
  @moduledoc tier: :public

  @doc """
  Every event this slice of the agents domain emits, so observability can attach
  without duplicating the list.
  """
  @spec events() :: [[atom()]]
  def events do
    [
      [:lagrange, :engine, :artifact, :recorded],
      [:lagrange, :engine, :artifact, :record_failed],
      [:lagrange, :engine, :artifact, :reuse_unreadable],
      [:lagrange, :engine, :raw_capture, :swept],
      [:lagrange, :engine, :recording, :served],
      [:lagrange, :engine, :reconciled],
      [:lagrange, :engine, :run_history, :compacted],
      [:lagrange, :engine, :signal, :refused],
      [:lagrange, :engine, :stage_leases, :renewed],
      [:lagrange, :executor, :call]
    ]
  end
end
