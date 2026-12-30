defmodule Gatehouse.HeavyRun.Route do
  @moduledoc """
  Where a run starts (`testing/FR-1347` as `testing/FR-1616` replaces its
  rule): the gate host first. A remote seat with room, under its ceiling and,
  for a heavy kind, with a free heavy seat, takes every run, the one with the
  most free cores first; no duration estimate keeps a run here. Only when no
  remote seat has room, or none answers, does the run stay here, and the line
  says `overflow`. The line still shows each seat's estimate: its held runs'
  remaining time and the runs queued before it placed onto its heavy seats,
  plus its duration and the measured transport (`testing/FR-1438`, printed
  `(borrowed)`). A light run, `mix precommit`, waits on no heavy run
  (`testing/FR-935`), so a held heavy seat leaves it room.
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
  reason it has none; `transport` the local median of past transports.
  """
  @spec decide(String.t(), map(), [String.t()], [{map(), {:ok, map()} | {:error, String.t()}}]) ::
          {decision(), String.t()}
  def decide(kind, local, ahead, remotes) do
    transport = local["transport"]

    seats =
      [{:local, local, finish(local, kind, ahead, 0)}] ++
        for {seat, {:ok, report}} <- remotes,
            report = estimated(report, local, kind),
            do:
              {{:remote, seat}, report, finish(report, kind, all_queued(report), transport || 0)}

    # testing/FR-1616: the first seat with room, by free cores; a fallback seat only when no other has room
    # (testing/FR-9184); else overflow here.
    choice =
      case for(
             {{:remote, seat} = where, report, _} <- seats,
             room?(report, kind),
             do: {where, report, fallback?(seat)}
           ) do
        [] -> :local
        room -> room |> Enum.min_by(fn {_, report, fb} -> {fb, -free(report)} end) |> elem(0)
      end

    line = line(kind, seats, remotes, transport, choice)

    case choice do
      :local when remotes != [] -> {choice, line <> " (overflow: no seat has room)"}
      {:remote, %{fallback: true}} -> {choice, line <> " (fallback: no other seat has room)"}
      _ -> {choice, line}
    end
  end

  @doc "Whether `seat` is a fallback seat, taken only when no other seat has room."
  @spec fallback?(map()) :: boolean()
  def fallback?(seat), do: Map.get(seat, :fallback) == true

  @doc "Whether the seat of `report` is under its ceiling and has a seat free for `kind`."
  @spec room?(map(), String.t()) :: boolean()
  def room?(report, kind) do
    under?(report) and
      (kind in @light or length(report["held"] || []) < max(report["heavy_seats"] || 1, 1))
  end

  defp borrowed?(report, kind), do: match?(%{"borrowed" => true}, report["durations"][kind])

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
