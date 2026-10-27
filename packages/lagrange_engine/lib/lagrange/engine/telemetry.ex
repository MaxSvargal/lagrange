defmodule Lagrange.Engine.Telemetry do
  @moduledoc """
  What the agents domain's workers emit, and why each event exists.

  Declares no emitters of its own: each event is emitted by the module named
  below. It is the one list a test or an operator attaches to.

  Metering is a call to `Lagrange.ModelAccess.Consumption.record_delegated/3`, not an event.

  ## Events

  | Event | When | Emitted by | Metadata |
  |---|---|---|---|
  | `[:axonn, :engine, :artifact, :recorded]` | a declared artifact is recorded | `Lagrange.Engine.Artifacts` | `stage_id`, `gate_id`, `type`; measurements `count` |
  | `[:axonn, :engine, :artifact, :record_failed]` | a declared artifact could not be recorded | `Lagrange.Engine.Artifacts` | `stage_id`, `gate_id`, `type`; measurements `count` |
  | `[:axonn, :engine, :artifact, :reuse_unreadable]` | a stored artifact offered for reuse cannot be read | `Lagrange.Engine.Reuse` | `stage_id`, `artifact_id`, `type`, `reason`; measurements `count` |
  | `[:axonn, :engine, :recording, :served]` | a replay is served an executor recording | `Lagrange.Engine.Executor.Recording` | `tenant_id`, `recording_id`, `run_id`; measurements `count` |
  | `[:axonn, :engine, :raw_capture, :swept]` | the raw-capture retention sweep completes | `Lagrange.Engine.Workers.RawCaptureSweepWorker` | `count`, `cutoff`, `retention_days` |
  | `[:axonn, :engine, :reconciled]` | the run-reconcile sweep completes a pass | `Lagrange.Engine.Workers.RunReconcileWorker` | `inactive`, `slots` |
  | `[:axonn, :engine, :run_history, :compacted]` | a compaction pass over idle runs completes | `Lagrange.Engine.Workers.CompactRunHistoryWorker` | `idle_since`; measurements `count` |
  | `[:axonn, :engine, :stage_leases, :renewed]` | a lease keeper renews the leases of the stages its node runs | `Lagrange.Engine.StageLeases` | `holder`; measurements `duration`, `running`, `renewed` |
  | `[:axonn, :executor, :call]` | an executor call returns | `Lagrange.Engine.Executor` | `run_id`, `stage_id`, `tenant_id`, `flow`, `step`, `model` or `tool`; measurements `duration` |
  """

  @doc """
  Every event this slice of the agents domain emits, so observability can attach
  without duplicating the list.
  """
  @spec events() :: [[atom()]]
  def events do
    [
      [:axonn, :engine, :artifact, :recorded],
      [:axonn, :engine, :artifact, :record_failed],
      [:axonn, :engine, :artifact, :reuse_unreadable],
      [:axonn, :engine, :raw_capture, :swept],
      [:axonn, :engine, :recording, :served],
      [:axonn, :engine, :reconciled],
      [:axonn, :engine, :run_history, :compacted],
      [:axonn, :engine, :stage_leases, :renewed],
      [:axonn, :executor, :call]
    ]
  end
end
