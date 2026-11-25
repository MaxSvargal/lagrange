defmodule LagrangeConsoleWeb.Plots do
  @moduledoc "The `data-plot` of the charts more than one page draws (`monitoring-console/FR-008`)."
  use Gettext, backend: LagrangeConsoleWeb.Gettext

  alias LagrangeConsoleWeb.Format

  @doc """
  The work timeline of `runs` (`LagrangeConsole.Work.timeline/5`) over the
  last `hours`: a band per machine and actor, a lane per slot, each run a bar,
  the expected end left dashed. `names` maps a source id to its machine.
  """
  @spec work([map()], %{String.t() => String.t()}, pos_integer(), DateTime.t()) :: map()
  def work(runs, names, hours, now) do
    actors =
      runs
      |> Enum.group_by(&{names[&1.source_id] || "?", &1.actor})
      |> Enum.sort_by(fn {{machine, {type, key}}, _} ->
        {machine, type_order(type), key || ""}
      end)
      |> Enum.map(fn {{machine, actor}, list} ->
        {items, cap} = lanes(list, now)

        %{
          label: actor_label(machine, actor),
          cap: cap,
          items: Enum.map(items, &item(&1, machine, actor, now))
        }
      end)

    %{kind: "work", views: ["work"], actors: actors, now: ms(now), hours: hours}
  end

  defp lanes(runs, now) do
    {items, ends} =
      runs
      |> Enum.sort_by(&DateTime.to_unix(&1.since))
      |> Enum.map_reduce([], fn run, ends ->
        stop = run.ended_at || run.ends_at || now
        slot = Enum.find_index(ends, &(DateTime.compare(&1, run.since) != :gt)) || length(ends)
        ends = if slot < length(ends), do: List.replace_at(ends, slot, stop), else: ends ++ [stop]
        {Map.put(run, :slot, slot), ends}
      end)

    {items, max(length(ends), 1)}
  end

  defp item(run, machine, actor, now) do
    running = is_nil(run.ended_at)
    stop = run.ended_at || run.ends_at || now

    %{
      label: run.label,
      kind: kind(run.kind),
      slot: run.slot,
      start: ms(run.since),
      end:
        ms(
          if((running and run.ends_at) && DateTime.before?(run.ends_at, now), do: now, else: stop)
        ),
      running: running,
      eta: running and run.ends_at != nil,
      failed: Map.get(run, :failed, false),
      tip: tip(run, machine, actor, running, now)
    }
  end

  defp tip(run, machine, actor, true = _running, now) do
    head = "#{actor_label(machine, actor)} · #{gettext("slot %{n}", n: run.slot + 1)}#{repo(run)}"

    body =
      if run.ends_at,
        do:
          gettext("started %{start}, ETA %{eta} (%{left} left)",
            start: clock(run.since),
            eta: clock(run.ends_at),
            left: Format.duration(max(DateTime.diff(run.ends_at, now), 0))
          ),
        else:
          gettext("started %{start}, no ETA: no green run of this kind here yet",
            start: clock(run.since)
          )

    head <> "\n" <> body
  end

  defp tip(run, machine, actor, false, _now) do
    "#{actor_label(machine, actor)} · #{gettext("slot %{n}", n: run.slot + 1)}#{repo(run)}\n" <>
      "#{clock(run.since)}–#{clock(run.ended_at)}, #{Format.duration(DateTime.diff(run.ended_at, run.since))}"
  end

  defp repo(%{repo: repo}) when is_binary(repo), do: " · " <> repo
  defp repo(_run), do: ""

  @doc "The label of an actor on a machine: `dev1 · loop lagrange`, `dev1 · orchestrator`."
  @spec actor_label(String.t(), {atom(), String.t() | nil}) :: String.t()
  def actor_label(machine, {:orchestrator, _}), do: "#{machine} · #{gettext("orchestrator")}"
  def actor_label(machine, {:loop, repo}), do: "#{machine} · #{gettext("loop")} #{repo}"
  def actor_label(machine, {:seat, _}), do: "#{machine} · #{gettext("seat")}"
  def actor_label(machine, {:deployer, _}), do: "#{machine} · #{gettext("deployer")}"

  def actor_label(machine, {type, key}),
    do: Enum.join(Enum.reject([machine, type, key], &is_nil/1), " · ")

  defp kind(:check), do: "check"
  defp kind(:sub), do: "sub"
  defp kind(:deploy), do: "deploy"
  defp kind(_task), do: "task"

  defp type_order(type),
    do: Enum.find_index([:loop, :orchestrator, :seat, :deployer], &(&1 == type)) || 9

  @doc "A metric series as chart points: `[[ms, value]]`, `value` times `scale`."
  @spec points([map()], number()) :: [[number()]]
  def points(points, scale \\ 1), do: Enum.map(points, &[ms(&1.at), &1.value * scale])

  @doc "Unix milliseconds of `at`."
  @spec ms(DateTime.t()) :: integer()
  def ms(at), do: DateTime.to_unix(at, :millisecond)

  defp clock(at), do: Calendar.strftime(at, "%H:%M")
end
