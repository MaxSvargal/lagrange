defmodule Lagrange.Loop.Gate.Route do
  @moduledoc """
  Where a loop task gate runs (`coding-loop/FR-723`, design D2): the seats
  `Gatehouse.HeavyRun.Remote.seats/1` gives for the worktree, decided by
  `Gatehouse.HeavyRun.Route.decide/4`. The local report carries the local
  seat's duration for the kind from its seat history, else from its passed
  gate runs. A decision that stays local only because no seat knows a
  duration, while the local load is at or over its ceiling, goes to the
  remote seat under its own ceiling with the most free cores. A heavy kind
  (`prepush`, `coding-loop/FR-729`) counts the local heavy queue ahead of it,
  as the queue's admission does. No seats
  (`GATEHOUSE_LOCAL_ONLY=1` among them) is local with no line.
  On an agents-only host (`checks: :gate_host`, `coding-loop/FR-1891`) every
  kind decides a remote seat while one exists.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.{Remote, Seat}

  @type decision :: :local | {:remote, Remote.seat()}

  @doc "The decision for a run of `kind` in `dir` and its route line, nil with no seats."
  @spec choose(Path.t(), String.t()) :: {decision(), String.t() | nil}
  def choose(dir, kind) do
    case Remote.seats(dir) do
      [] ->
        {:local, nil}

      seats ->
        local = local(dir, kind)
        remotes = for seat <- seats, do: {seat, Remote.report(seat)}

        {decision, line} =
          Gatehouse.HeavyRun.Route.decide(kind, local, ahead(kind, local), remotes,
            gate_host: Gatehouse.HeavyRun.GateHost.on?()
          )

        fallback(decision, line, kind, local, remotes)
    end
  end

  defp local(dir, kind) do
    report = Seat.report(dir)

    case Seat.duration(kind, dir) || Seat.duration(gate(kind), dir) do
      nil ->
        report

      duration ->
        Map.update(report, "durations", %{kind => duration}, &Map.put(&1, kind, duration))
    end
  end

  # A heavy kind run here joins the end of the local heavy queue
  # (`coding-loop/FR-729`); a precommit waits in no heavy queue
  # (`testing/FR-935`).
  defp ahead("mix precommit", _local), do: []
  defp ahead(_kind, local), do: for(run <- local["queued"] || [], do: run["kind"])

  defp gate("mix " <> gate), do: gate
  defp gate(kind), do: kind

  defp fallback(:local, line, kind, local, remotes) do
    with true <- over?(local),
         true <- Enum.all?(remotes, &unknown?(&1, kind)) and unknown?({nil, {:ok, local}}, kind),
         [_ | _] = under <-
           for({seat, {:ok, report}} <- remotes, under?(report), do: {seat, report}) do
      {seat, _report} = Enum.max_by(under, fn {_seat, report} -> free(report) end)

      {{:remote, seat},
       String.replace_suffix(line, "-> local", "") <>
         "-> #{seat.name} (local load #{Seat.number(local["load"])} is over its ceiling " <>
         "#{Seat.number(local["ceiling"])} and no seat knows a duration)"}
    else
      _ -> {:local, line}
    end
  end

  defp fallback(decision, line, _kind, _local, _remotes), do: {decision, line}

  defp unknown?({_seat, {:ok, report}}, kind), do: not is_map(report["durations"][kind])
  defp unknown?(_silent, _kind), do: true

  defp over?(%{"load" => load, "ceiling" => ceiling}) when is_number(load) and is_number(ceiling),
    do: load >= ceiling

  defp over?(_report), do: false

  defp under?(%{"load" => load, "ceiling" => ceiling})
       when is_number(load) and is_number(ceiling),
       do: load < ceiling

  defp under?(_report), do: false

  defp free(%{"cpus" => cpus, "load" => load}) when is_number(cpus) and is_number(load),
    do: cpus - load

  defp free(_report), do: 0
end
