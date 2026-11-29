defmodule Gatehouse.HeavyRun.Route do
  @moduledoc """
  Where a heavy run starts (`testing/FR-1347`, design D3): on the seat with
  the lowest expected finish time, its held runs' remaining time (at least
  60 s) and the runs queued before it placed in order onto its heavy seats,
  earliest free first, plus the run's own duration there, plus the measured
  transport for a remote seat. A seat that did not answer, is over its
  ceiling while another is under its own is passed over; one with no
  duration for the kind takes the local seat's (`testing/FR-1438`), printed
  `(borrowed)`; with no known duration anywhere the local seat wins; a tie goes
  to a remote seat (`testing/FR-1516`), and between remote seats to the most
  free cores (`testing/FR-1445`); a tie against a borrowed figure, weighed
  without transport, goes to the lowest load per core (`coding-loop/FR-772`).
  A light run, `mix precommit`, waits on no heavy run (`testing/FR-935`): its
  finish time on a seat counts only the light runs held there or ahead of it,
  never the heavy runs the seat holds and queues (`coding-loop/FR-723`).
  Pure: the reports come in, the decision and its line go out.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Seat

  @least_remaining 60
  @light ["mix precommit"]

  @type decision :: :local | {:remote, map()}

  @doc """
  The decision for a run of `kind` with `ahead` (the kinds queued before it
  locally), the local `report`, and each remote seat with its report or the
  reason it has none; `transport` the local median of past transports. With
  `gate_host: true` (`Gatehouse.HeavyRun.GateHost`) a remote seat is chosen
  whenever one is named, never `:local`.
  """
  @spec decide(
          String.t(),
          map(),
          [String.t()],
          [{map(), {:ok, map()} | {:error, String.t()}}],
          keyword()
        ) ::
          {decision(), String.t()}
  def decide(kind, local, ahead, remotes, opts \\ []) do
    transport = local["transport"]

    seats =
      [{:local, local, finish(local, kind, ahead, 0)}] ++
        for {seat, {:ok, report}} <- remotes,
            report = estimated(report, local, kind),
            do:
              {{:remote, seat}, report, finish(report, kind, all_queued(report), transport || 0)}

    under = Enum.filter(seats, fn {_, report, _} -> under?(report) end)
    eligible = if under == [], do: seats, else: under

    choice =
      case for(
             {where, report, finish} <- eligible,
             is_integer(finish),
             do: {compared(where, report, kind, finish, transport), where, report}
           ) do
        [] ->
          :local

        known ->
          pick(known, kind)
      end

    if opts[:gate_host] == true and remotes != [],
      do: gate_host(kind, seats, remotes, transport, choice),
      else: {choice, line(kind, seats, remotes, transport, choice)}
  end

  # testing/FR-1616: an agents-only host never keeps a run while a seat exists:
  # the remote seat that finishes first, else the answered one with the most
  # free cores, else the first one named.
  defp gate_host(kind, seats, remotes, transport, choice) do
    remote =
      case choice do
        {:remote, _seat} ->
          choice

        :local ->
          known =
            for {{:remote, _} = where, report, finish} <- seats,
                is_integer(finish),
                do: {finish, where, report}

          answered = for {{:remote, _} = where, report, _finish} <- seats, do: {where, report}

          cond do
            known != [] ->
              known
              |> Enum.min_by(fn {finish, _where, report} -> {finish, -free(report)} end)
              |> elem(1)

            answered != [] ->
              answered |> Enum.max_by(fn {_where, report} -> free(report) end) |> elem(0)

            true ->
              {:remote, remotes |> hd() |> elem(0)}
          end
      end

    line = line(kind, seats, remotes, transport, remote)
    line = if choice == :local, do: line <> " (checks: :gate_host, never local)", else: line
    {remote, line}
  end

  defp pick(known, kind) do
    first = known |> Enum.map(&elem(&1, 0)) |> Enum.min()
    tied = Enum.filter(known, &(elem(&1, 0) == first))
    borrowed = Enum.any?(tied, fn {_finish, _where, report} -> borrowed?(report, kind) end)

    tied
    |> Enum.min_by(fn {_finish, where, report} -> tie(where, report, borrowed) end)
    |> elem(1)
  end

  defp tie(where, report, true), do: {per_core(report), where == :local, -free(report)}
  defp tie(where, report, false), do: {where == :local, -free(report)}

  # A borrowed figure is the local seat's own, so it is weighed without the
  # transport that would always make it lose a tie it cannot measure
  # (`coding-loop/FR-772`).
  defp compared({:remote, _}, report, kind, finish, transport) do
    if borrowed?(report, kind), do: finish - round(transport || 0), else: finish
  end

  defp compared(:local, _report, _kind, finish, _transport), do: finish

  defp borrowed?(report, kind), do: match?(%{"borrowed" => true}, report["durations"][kind])

  defp per_core(%{"cpus" => cpus, "load" => load})
       when is_number(cpus) and cpus > 0 and is_number(load),
       do: load / cpus

  defp per_core(_report), do: :infinity

  @doc """
  The seconds until a run of `kind` would end on the seat of `report`, after
  `ahead` started there, plus `transport`; nil when the seat has no duration
  for `kind`. A light kind waits only on light runs.
  """
  @spec finish(map(), String.t(), [String.t()], number()) :: integer() | nil
  def finish(report, kind, ahead, transport) when kind in @light do
    light =
      Map.update(report, "held", [], fn held ->
        Enum.filter(held || [], &(&1["kind"] in @light))
      end)

    placed(light, kind, Enum.filter(ahead, &(&1 in @light)), transport)
  end

  def finish(report, kind, ahead, transport), do: placed(report, kind, ahead, transport)

  defp placed(report, kind, ahead, transport) do
    with own when is_integer(own) <- seconds(report, kind) do
      slots = max(report["heavy_seats"] || 1, 1)

      held =
        for run <- report["held"] || [] do
          max((seconds(report, run["kind"]) || 0) - (run["elapsed"] || 0), @least_remaining)
        end

      free = List.duplicate(0, max(slots - length(held), 0))
      frees = Enum.take(Enum.sort(held ++ free), slots)

      frees =
        Enum.reduce(ahead, frees, fn ahead_kind, [first | rest] ->
          Enum.sort([first + (seconds(report, ahead_kind) || own) | rest])
        end)

      hd(frees) + own + round(transport)
    end
  end

  defp estimated(report, local, kind) do
    case {seconds(report, kind), get_in(local, ["durations", kind])} do
      {nil, %{} = own} ->
        borrowed = Map.put(own, "borrowed", true)
        Map.put(report, "durations", Map.put(report["durations"] || %{}, kind, borrowed))

      _ ->
        report
    end
  end

  defp all_queued(report), do: for(run <- report["queued"] || [], do: run["kind"])

  defp seconds(report, kind) do
    case report["durations"][kind] do
      %{"seconds" => seconds} when is_number(seconds) -> round(seconds)
      _ -> nil
    end
  end

  defp free(%{"cpus" => cpus, "load" => load}) when is_number(cpus) and is_number(load),
    do: cpus - load

  defp free(_report), do: 0

  defp under?(%{"load" => load, "ceiling" => ceiling})
       when is_number(load) and is_number(ceiling),
       do: load < ceiling

  defp under?(_report), do: true

  defp line(kind, seats, remotes, transport, choice) do
    answered =
      for {where, report, finish} <- seats do
        name = if where == :local, do: "local #{report["seat"]}", else: elem(where, 1).name
        "#{name} #{finish_text(where, finish, transport)} (#{inputs(report, kind)})"
      end

    silent = for {seat, {:error, reason}} <- remotes, do: "#{seat.name} not answering (#{reason})"
    to = if choice == :local, do: "local", else: elem(choice, 1).name
    "route #{kind}: " <> Enum.join(answered ++ silent, "; ") <> " -> #{to}"
  end

  defp finish_text(:local, nil, _transport), do: "unknown"
  defp finish_text(:local, seconds, _transport), do: "#{seconds} s"

  defp finish_text(_remote, nil, transport),
    do: "unknown + transport #{transport_text(transport)}"

  defp finish_text(_remote, seconds, nil), do: "#{seconds} s + transport unmeasured"

  defp finish_text(_remote, seconds, transport),
    do: "#{seconds - round(transport)} s + transport #{transport_text(transport)} = #{seconds} s"

  defp transport_text(nil), do: "unmeasured"
  defp transport_text(seconds), do: "#{round(seconds)} s"

  defp inputs(report, kind) do
    figure = report["durations"][kind]

    duration =
      case figure do
        %{"seconds" => s, "samples" => n, "source" => source} -> "#{s} s median of #{n} #{source}"
        %{"seconds" => s} -> "#{s} s"
        _ -> "no duration"
      end

    duration = if borrowed?(report, kind), do: duration <> " (borrowed)", else: duration

    load = if is_number(report["load"]), do: Seat.number(report["load"]), else: "unknown"

    "#{length(report["held"] || [])} held, #{length(report["queued"] || [])} queued, " <>
      "#{report["heavy_seats"]} heavy seats, #{duration}, load #{load}/#{Seat.number(report["ceiling"])}"
  end
end
