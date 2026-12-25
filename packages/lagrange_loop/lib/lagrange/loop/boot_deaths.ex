defmodule Lagrange.Loop.BootDeaths do
  @moduledoc """
  The runs of one repository that die in `boot` on one cause
  (`coding-loop/FR-12293`): two or more of the runs that failed there since the
  last one got past it, with the same last lines up to ids and numbers. They
  keep one critical `boot:` item for the orchestrator, and the watch starts one
  probe run per tick, none while a run is still in `boot`, until a run passes.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Inbox, Spend}
  alias Lagrange.Loop.Store.{Event, Loop}

  @window 50
  @lines 3
  @key "boot:runs"
  @manager ~r/^(\S+\.(service|scope): |Started |Stopped )/

  @doc """
  Opens, revises or closes the `boot:` item of `root`. The deaths the watch holds
  its starts on, with `:reason` and whether a run is in `boot` now, or `nil`.
  """
  @spec check(Path.t(), keyword() | nil) :: %{reason: String.t(), booting: boolean()} | nil
  def check(root, config) do
    {booting, dead} = since_pass(root)

    case dead |> with_lines() |> repeated() do
      nil ->
        if dead == [], do: Inbox.close(root, "boot:")
        nil

      deaths ->
        reason = reason(deaths)

        Inbox.alert(root, config, %{
          kind: "alert",
          addressee: "orchestrator",
          key: @key,
          reason: reason,
          evidence: "mix lagrange.loop log #{String.slice(hd(deaths).loop.id, 0, 8)}"
        })

        Inbox.revise(root, @key, reason)
        %{reason: "#{length(deaths)} runs died in boot on one cause", booting: booting}
    end
  end

  @doc "`decision` with at most one start, a probe, while `deaths` stand; the others wait."
  @spec probe(map(), map() | nil) :: map()
  def probe(decision, nil), do: decision

  def probe(decision, %{reason: reason, booting: booting}) do
    {start, held} = Enum.split(decision.start, if(booting, do: 0, else: 1))
    {plan, late} = Enum.split(decision.plan, if(booting or start != [], do: 0, else: 1))
    waits = for c <- List.flatten(held) ++ late, do: {c, reason <> "; it waits for a probe run"}
    %{decision | start: start, plan: plan, waiting: decision.waiting ++ waits}
  end

  # Whether a run is in boot now, and the runs that failed there after the newest that passed.
  defp since_pass(root) do
    runs =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        not is_nil(phase) and (is_nil(outcome) or outcome not in [:stopped, :abandoned])
      )
      |> Ash.Query.limit(@window)
      |> Ash.read!()
      |> Enum.take_while(&(&1.phase == :boot and &1.outcome in [nil, :running, :failed]))

    {live, dead} = Enum.split_with(runs, &(&1.outcome != :failed))
    {live != [], dead}
  end

  defp with_lines([]), do: []

  defp with_lines(dead) do
    ids = Enum.map(dead, & &1.id)

    ends =
      Event
      |> Ash.Query.filter(loop_id in ^ids and kind in ["orphaned", "crashed"])
      |> Ash.read!()
      |> Map.new(&{&1.loop_id, &1.data})

    for loop <- dead do
      data = ends[loop.id] || %{}

      lines =
        (data["tail"] || data["error"] || data["reason"] || "")
        |> String.split("\n", trim: true)
        |> Enum.reject(&(&1 =~ @manager))
        |> Enum.take(-@lines)
        |> Enum.join("\n")

      %{loop: loop, lines: lines, unit: data["unit"] || loop.owner}
    end
  end

  # The cause whose newest death is the newest, among those that ended two runs or more.
  defp repeated(deaths) do
    groups = Enum.group_by(deaths, &Spend.shape(&1.lines))
    Enum.find_value(deaths, &with([_] <- groups[Spend.shape(&1.lines)], do: nil))
  end

  defp reason([%{lines: lines, unit: unit, loop: loop} | _] = deaths) do
    "#{length(deaths)} runs died in boot with the same last lines and none has passed it since; " <>
      "the newest is #{String.slice(loop.id, 0, 8)} in #{unit || "no unit"}. The watch starts one " <>
      "probe run per tick until one passes boot. Its last lines:\n" <>
      if(lines == "", do: "(none)", else: lines)
  end
end
