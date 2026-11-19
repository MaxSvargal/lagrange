defmodule LagrangeConsole.GateSteps do
  @moduledoc """
  What each gate step costs and catches (`monitoring-console/FR-004`),
  from its `gate_step` events per host: runs, outcomes, cache share,
  slot wait, duration, wall time and its share, CPU and peak memory, the
  failures it alone caught and the wall minutes per catch, the time cache
  and skips saved, and the failed runs newest first.
  """

  alias LagrangeConsole.Waits

  @passed ~w(ok warned)
  @cached ~w(cached)
  @unaffected ~w(unaffected skipped)

  @doc "The steps of `events` per host, by wall time, with totals and the failed runs; `hosts` maps a source id to its name."
  @spec build([map()], %{String.t() => String.t()}) :: map()
  def build(events, hosts) do
    events = Enum.map(events, &Map.put(&1, :host, hosts[&1.source_id] || "unknown"))
    alone = alone(events)
    total = Enum.sum(Enum.map(events, &seconds/1))

    steps =
      events
      |> Enum.group_by(&{&1.host, &1.data["step"]})
      |> Enum.map(fn {{host, step}, runs} -> step(host, step, runs, alone, total) end)
      |> Enum.sort_by(& &1.wall, :desc)

    %{
      steps: steps,
      wall: total,
      saved: Enum.sum(Enum.map(steps, & &1.saved)),
      catches: Enum.sum(Enum.map(steps, & &1.alone)),
      failed:
        events
        |> Enum.filter(&(&1.data["status"] == "failed"))
        |> Enum.sort_by(&DateTime.to_unix(&1.at, :microsecond), :desc)
    }
  end

  defp step(host, step, runs, alone, total) do
    count = length(runs)
    status = Enum.frequencies_by(runs, &outcome(&1.data["status"]))
    ran = for r <- runs, outcome(r.data["status"]) in [:passed, :failed], do: seconds(r)
    wall = Enum.sum(Enum.map(runs, &seconds/1))
    caught = Enum.count(runs, &MapSet.member?(alone, &1))
    p50 = Waits.quantile(ran, 0.5)
    skipped = Map.get(status, :cached, 0) + Map.get(status, :unaffected, 0)

    %{
      host: host,
      step: step,
      runs: count,
      passed: Map.get(status, :passed, 0),
      failed: Map.get(status, :failed, 0),
      cached: Map.get(status, :cached, 0),
      unaffected: Map.get(status, :unaffected, 0),
      cache_share: Map.get(status, :cached, 0) / count,
      fail_share: Map.get(status, :failed, 0) / count,
      wait: recorded(runs, "wait_s", &Waits.quantile(&1, 0.5)),
      p50: p50,
      p95: Waits.quantile(ran, 0.95),
      wall: wall,
      share: if(total > 0, do: wall / total),
      cpu: recorded(runs, "cpu_s", &Enum.sum/1),
      peak_mb: recorded(runs, "peak_mb", &Enum.max/1),
      alone: caught,
      per_catch: if(caught > 0, do: wall / 60 / caught),
      saved: if(p50, do: p50 * skipped, else: 0)
    }
  end

  defp alone(events) do
    events
    |> Enum.filter(&(&1.data["status"] == "failed"))
    |> Enum.group_by(&run_key/1)
    |> Enum.flat_map(fn
      {_run, [only]} -> [only]
      {{_source, _gate, nil}, failures} -> failures
      {_run, _failures} -> []
    end)
    |> MapSet.new()
  end

  defp run_key(event), do: {event.source_id, event.data["gate"], event.data["tree"]}

  defp recorded(runs, key, f) do
    case for(r <- runs, is_number(r.data[key]), do: r.data[key]) do
      [] -> :not_collected
      values -> f.(values)
    end
  end

  defp outcome(status) when status in @passed, do: :passed
  defp outcome("failed"), do: :failed
  defp outcome(status) when status in @cached, do: :cached
  defp outcome(status) when status in @unaffected, do: :unaffected
  defp outcome(_status), do: :other

  defp seconds(%{data: %{"seconds" => s}}) when is_number(s), do: s
  defp seconds(_event), do: 0
end
