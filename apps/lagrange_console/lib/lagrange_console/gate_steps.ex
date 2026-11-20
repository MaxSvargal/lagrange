defmodule LagrangeConsole.GateSteps do
  @moduledoc """
  What each gate step costs and catches (`monitoring-console/FR-004`),
  from its `gate_step` records summed per host in the database: runs, outcomes, cache share,
  slot wait, duration, wall time and its share, CPU and peak memory, the
  failures it alone caught and the wall minutes per catch, the time cache
  and skips saved, and the failed runs newest first.
  """

  @doc """
  The steps of `summary` (`Lagrange.Observability.gate_steps/2`) per host,
  by wall time, with totals and the failed runs; `hosts` maps a source id
  to its name.
  """
  @spec build(%{steps: [map()], failed: [map()]}, %{String.t() => String.t()}) :: map()
  def build(%{steps: rows, failed: failed}, hosts) do
    alone = failed |> alone() |> Enum.frequencies_by(&{&1.source_id, &1.data["step"]})
    total = Enum.sum(Enum.map(rows, & &1.wall))

    steps =
      rows
      |> Enum.map(&step(&1, hosts[&1.source_id] || "unknown", alone, total))
      |> Enum.sort_by(& &1.wall, :desc)

    %{
      steps: steps,
      wall: total,
      saved: Enum.sum(Enum.map(steps, & &1.saved)),
      catches: Enum.sum(Enum.map(steps, & &1.alone)),
      failed: failed
    }
  end

  defp step(row, host, alone, total) do
    caught = Map.get(alone, {row.source_id, row.step}, 0)

    Map.merge(row, %{
      host: host,
      cache_share: row.cached / row.runs,
      fail_share: row.failed / row.runs,
      wait: row.wait || :not_collected,
      share: if(total > 0, do: row.wall / total),
      cpu: row.cpu || :not_collected,
      peak_mb: row.peak_mb || :not_collected,
      alone: caught,
      per_catch: if(caught > 0, do: row.wall / 60 / caught),
      saved: if(row.p50, do: row.p50 * (row.cached + row.unaffected), else: 0)
    })
  end

  defp alone(failed) do
    failed
    |> Enum.group_by(&{&1.source_id, &1.data["gate"], &1.data["tree"]})
    |> Enum.flat_map(fn
      {_run, [only]} -> [only]
      {{_source, _gate, nil}, failures} -> failures
      {_run, _failures} -> []
    end)
  end
end
