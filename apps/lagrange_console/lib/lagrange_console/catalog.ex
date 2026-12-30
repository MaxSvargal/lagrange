defmodule LagrangeConsole.Catalog do
  @moduledoc """
  Every figure the platform knows how to record (`monitoring-console/FR-009`),
  grouped by area, as a metric name, an event kind or a state kind with the
  module that writes it, or nil when nothing writes it yet, and per figure
  its record count and last record in a range. A state figure counts its
  changes in the range (`monitoring-console/FR-023`).
  """

  @sampler "Lagrange.Observability.Agent.Sampler"
  @reporter "Lagrange.Loop.StateReporter"
  @runner "Lagrange.Loop.Runner"
  @catches "Gatehouse.Catches"
  @lanes "Lagrange.Observability.Lanes"

  @figures [
    {"machines", "cpu", "CPU busy", {:metric, "system.cpu.utilization"}, @sampler},
    {"machines", "cores", "Cores", {:metric, "system.cpu.logical.count"}, @sampler},
    {"machines", "load", "Load average", {:metric, "system.cpu.load_average.1m"}, @sampler},
    {"machines", "memory", "Memory used", {:metric, "system.memory.usage"}, @sampler},
    {"machines", "disk", "Disk use", {:metric, "system.filesystem.usage"}, @sampler},
    {"machines", "disk-size", "Disk size", {:metric, "system.filesystem.limit"}, @sampler},
    {"machines", "load5", "Load average, 5 min", {:metric, "system.cpu.load_average.5m"},
     @sampler},
    {"machines", "load15", "Load average, 15 min", {:metric, "system.cpu.load_average.15m"},
     @sampler},
    {"machines", "cpu-mode", "CPU busy by mode", {:metric, "system.cpu.mode.utilization"},
     @sampler},
    {"machines", "memory-size", "Memory size", {:metric, "system.memory.limit"}, @sampler},
    {"machines", "page-cache", "Page cache", {:metric, "system.memory.page_cache"}, @sampler},
    {"machines", "memory-alarm", "Memory alarm", {:metric, "system.memory.alarm"}, @sampler},
    {"machines", "network", "Network", {:metric, "system.network.io"}, @sampler},
    {"machines", "uptime", "Uptime", {:metric, "system.uptime"}, @sampler},
    {"work", "task-runs", "Task runs", {:state, "loop.task_run"}, @reporter},
    {"work", "gate-runs", "Gate runs", {:state, "gate.run"},
     "Gatehouse.GateRuns, sent by #{@reporter}"},
    {"work", "agent-runs", "Subagent runs", {:state, "agent.run"},
     "#{@runner} and agent-run.sh, sent by #{@reporter} or derived by Lagrange.Observability.Runs"},
    {"work", "seat-runs", "Heavy-run seat runs", {:state, "seat.run"}, @reporter},
    {"work", "lane-runs", "Orchestrator lanes", {:state, "lane.run"}, @lanes},
    {"work", "gate-medians", "Gate medians", {:state, "gate.median"}, @lanes},
    {"work", "slots", "Loop slots", {:state, "loop.slots"}, @reporter},
    {"checks", "gate-steps", "Gate steps", {:event, "gate_step"}, @catches},
    {"checks", "gate-step-summaries", "Gate step summaries", {:event, "gate_steps"},
     "Lagrange.Observability.Agent.Summary"},
    {"checks", "gate-verdicts", "Gate runs", {:event, "gate_run"}, @catches},
    {"checks", "step-flakes", "Step flakes", {:event, "step_flake"}, @catches},
    {"checks", "seat-medians", "Seat medians", {:state, "seat.median"}, @reporter},
    {"landing", "land-queue", "Land queue", {:state, "land.entry"}, @reporter},
    {"landing", "tasks-landed", "Tasks landed", {:event, "task_landed"},
     "mix lagrange.land and #{@runner}"},
    {"landing", "land-batches", "Train landings", {:event, "land"}, nil},
    {"deploy", "deploys", "Deploys", {:state, "deploy.run"},
     "mix host.deploy, derived by Lagrange.Observability.Runs"},
    {"waiting", "holds", "Holds", {:state, "loop.hold"}, @reporter},
    {"waiting", "asks", "Asks", {:state, "loop.ask"}, @reporter},
    {"waiting", "items", "Items", {:state, "loop.item"}, @reporter},
    {"waiting", "plan-items", "Plan items", {:state, "loop.plan"}, @reporter},
    {"spend", "turns", "Agent turns", {:event, "loop_turn"}, @runner},
    {"spend", "outcomes", "Task outcomes", {:event, "loop_outcome"}, @runner},
    {"spend", "repairs", "Loop repairs", {:event, "loop_repair"}, @runner},
    {"spend", "usage", "Agent usage by model", {:event, "agent_usage"}, "mix gatehouse.sessions"},
    {"spend", "limits", "Account limits", {:state, "account.limit"}, @reporter},
    {"delivery", "lane-setup", "Lane setup", {:event, "lane_setup"}, "mix gatehouse.lane.new"},
    {"delivery", "lane-starts", "Lane starts", {:event, "lane_started"}, nil},
    {"OpenSpec", "changes", "Changes", {:state, "openspec.change"}, @reporter},
    {"platform", "run-queue", "BEAM run queue", {:metric, "lagrange.beam.run_queue"},
     "Lagrange.Observability.Telemetry"},
    {"platform", "processes", "BEAM processes", {:metric, "lagrange.beam.processes"}, @sampler}
  ]

  @doc "The state kinds the catalog names."
  @spec state_kinds() :: [String.t()]
  def state_kinds, do: for({_area, _id, _name, {:state, kind}, _writer} <- @figures, do: kind)

  @doc "Every metric name, event kind and state kind the catalog names."
  @spec keys() :: [String.t()]
  def keys, do: for({_area, _id, _name, {_kind, key}, _writer} <- @figures, do: key)

  @doc """
  The figures grouped by area in catalog order, each with its writer and its
  count and last record in `{from, to}`: a metric or event from `counts` (the
  domain's record counts), a state from its `changes` in the range and the
  current `states` first set in it; `nil` count when none.
  """
  @spec figures(map(), [struct()], [struct()], {DateTime.t(), DateTime.t()}) ::
          [{String.t(), [map()]}]
  def figures(counts, states, changes, range) do
    @figures
    |> Enum.map(fn {area, id, name, {kind, key}, writer} ->
      found =
        if kind == :state, do: state_count(states, changes, key, range), else: counts[{kind, key}]

      %{area: area, id: id, name: name, kind: kind, key: key, writer: writer, found: found}
    end)
    |> Enum.chunk_by(& &1.area)
    |> Enum.map(&{hd(&1).area, &1})
  end

  # A state's records in the range: each change of its subjects, and each
  # subject whose first value, which leaves no change, was set in it.
  defp state_count(states, changes, kind, {from, to}) do
    changed =
      for %{subject_kind: ^kind, changed_at: at} <- changes, inside?(at, from, to), do: at

    seen =
      MapSet.new(for %{subject_kind: ^kind} = c <- changes, do: {c.subject_key, c.changed_at})

    first =
      for %{subject_kind: ^kind, changed_at: at} = s <- states,
          inside?(at, from, to),
          not MapSet.member?(seen, {s.subject_key, at}),
          do: at

    case changed ++ first do
      [] -> nil
      times -> %{count: length(times), last: Enum.max(times, DateTime)}
    end
  end

  defp inside?(at, from, to),
    do: DateTime.compare(at, from) != :lt and DateTime.compare(at, to) != :gt
end
