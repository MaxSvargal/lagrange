defmodule LagrangeConsole.Catalog do
  @moduledoc """
  Every figure the platform knows how to record (`monitoring-console/FR-009`),
  grouped by area, as a metric name, an event kind or a state kind with
  its source, and per figure its record count and last record in a range.
  """

  @figures [
    {"machines", "cpu", "CPU busy", {:metric, "system.cpu.utilization"}, "host agent"},
    {"machines", "cores", "Cores", {:metric, "system.cpu.logical.count"}, "host agent"},
    {"machines", "load", "Load average", {:metric, "system.cpu.load_average.1m"}, "host agent"},
    {"machines", "memory", "Memory used", {:metric, "system.memory.usage"}, "host agent"},
    {"machines", "disk", "Disk use", {:metric, "system.filesystem.usage"}, "host agent"},
    {"machines", "disk-size", "Disk size", {:metric, "system.filesystem.limit"}, "host agent"},
    {"machines", "network", "Network", {:metric, "system.network.io"}, "host agent"},
    {"work", "task-runs", "Task runs", {:state, "loop.task_run"}, "loop state reporter"},
    {"work", "gate-runs", "Gate runs", {:state, "gate.run"}, "not reported yet"},
    {"work", "agent-runs", "Subagent runs", {:state, "agent.run"}, "not reported yet"},
    {"work", "seat-runs", "Heavy-run seat runs", {:state, "seat.run"}, "not reported yet"},
    {"work", "slots", "Loop slots", {:state, "loop.slots"}, "loop state reporter"},
    {"checks", "gate-steps", "Gate steps", {:event, "gate_step"}, "gatehouse events"},
    {"checks", "gate-verdicts", "Gate runs", {:event, "gate_run"}, "gatehouse events"},
    {"checks", "step-flakes", "Step flakes", {:event, "step_flake"}, "gatehouse events"},
    {"checks", "seat-medians", "Seat medians", {:state, "seat.median"}, "loop state reporter"},
    {"landing", "land-queue", "Land queue", {:state, "land.entry"}, "loop state reporter"},
    {"deploy", "deploys", "Deploys", {:state, "deploy.run"}, "not reported yet"},
    {"waiting", "holds", "Holds", {:state, "loop.hold"}, "loop state reporter"},
    {"waiting", "asks", "Asks", {:state, "loop.ask"}, "loop state reporter"},
    {"waiting", "items", "Items", {:state, "loop.item"}, "loop state reporter"},
    {"spend", "turns", "Agent turns", {:event, "loop_turn"}, "loop events"},
    {"spend", "outcomes", "Task outcomes", {:event, "loop_outcome"}, "loop events"},
    {"spend", "limits", "Account limits", {:state, "account.limit"}, "loop state reporter"},
    {"OpenSpec", "changes", "Changes", {:state, "openspec.change"}, "loop state reporter"},
    {"platform", "run-queue", "BEAM run queue", {:metric, "lagrange.beam.run_queue"},
     "node telemetry"}
  ]

  @doc "The state kinds the catalog names."
  @spec state_kinds() :: [String.t()]
  def state_kinds, do: for({_area, _id, _name, {:state, kind}, _source} <- @figures, do: kind)

  @doc """
  The figures grouped by area in catalog order, each with its count and last
  record in `{from, to}` from `counts` (the domain's record counts) and the
  current `states`; `nil` count when none.
  """
  @spec figures(map(), [struct()], {DateTime.t(), DateTime.t()}) :: [{String.t(), [map()]}]
  def figures(counts, states, range) do
    @figures
    |> Enum.map(fn {area, id, name, {kind, key}, source} ->
      found = if kind == :state, do: state_count(states, key, range), else: counts[{kind, key}]
      %{area: area, id: id, name: name, kind: kind, key: key, source: source, found: found}
    end)
    |> Enum.chunk_by(& &1.area)
    |> Enum.map(&{hd(&1).area, &1})
  end

  defp state_count(states, kind, {from, to}) do
    case for(%{subject_kind: ^kind, changed_at: at} <- states, inside?(at, from, to), do: at) do
      [] -> nil
      times -> %{count: length(times), last: Enum.max(times, DateTime)}
    end
  end

  defp inside?(at, from, to),
    do: DateTime.compare(at, from) != :lt and DateTime.compare(at, to) != :gt
end
