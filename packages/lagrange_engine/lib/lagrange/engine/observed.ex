defmodule Lagrange.Engine.Observed do
  @moduledoc """
  What observability reads from the engine (`observability/FR-001`,
  `observability/FR-002`, `observability/FR-006`), named by the host
  application's observability config so observability never
  names the engine: its flows' declarations, the run facts the health sweep
  counts, and the flow and step a stage ran.
  """
  @moduledoc tier: :internal

  @typedoc "One flow's declared names, as metric names point at them."
  @type flow :: %{
          name: atom(),
          module: module(),
          steps: [atom()],
          checks: [atom()],
          gates: [atom()],
          tools: [atom()],
          slos: [struct()]
        }

  @doc "Every registered flow."
  @callback flows() :: [flow()]

  @doc "The engine's ports, each with the module configured for it or `nil`."
  @callback ports() :: [{port :: atom(), module() | nil}]

  @doc "How many active runs have not moved since `cutoff`."
  @callback stuck_runs(cutoff :: DateTime.t()) :: non_neg_integer()

  @doc "How many compensations failed since `since`."
  @callback failed_compensations(since :: DateTime.t()) :: non_neg_integer()

  @doc "The `{flow, step}` the stage `stage_ref` ran, or `nil`."
  @callback step(stage_ref :: String.t()) :: {atom(), atom()} | nil
end
