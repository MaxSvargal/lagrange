defmodule Gatehouse.OpenSpec.Metrics.Outcomes do
  @moduledoc """
  Lead time, first-pass attempts and rework per lane and per change
  (`verification/FR-1130`, design D2 and D7). An attempt is the runs of
  one gate on one lane up to and including a passing run.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metrics

  @doc "The `lanes`, `changes`, overall `first_pass` and lane `leads` of the window."
  @spec figures(map()) :: map()
  def figures(ctx) do
    ctx = Map.put(ctx, :repairs, Metrics.in_window(ctx.events, ctx.window, ~w(loop_repair land)))
    landings = Metrics.landings(ctx)
    runs = Metrics.in_window(ctx.events, ctx.window, "gate_run")
    attempts = attempts_of(runs, Metrics.flake_marks(ctx.events, "gate_run", &failed_steps/1))
    lanes = lanes(ctx, landings, attempts)

    %{
      lanes: lanes,
      changes: changes(ctx, landings, attempts),
      first_pass: first_pass(attempts),
      leads: for({_, %{lead_min: lead}} <- lanes, is_integer(lead), do: lead)
    }
  end

  # Each attempt as `%{lane, change, first?, adjusted?, extra}`.
  defp attempts_of(runs, marks) do
    runs
    |> Enum.group_by(&{&1["lane"], &1["data"]["gate"]})
    |> Enum.flat_map(fn {_key, group} -> cut(group) end)
    |> Enum.map(fn [first | _] = attempt ->
      failures = Enum.reject(attempt, &Metrics.passed?/1)

      %{
        lane: first["lane"],
        change: first["change"],
        first?: failures == [],
        adjusted?: Enum.all?(failures, &flaked?(&1, marks)),
        extra: if(failures == [], do: 0, else: length(attempt) - 1)
      }
    end)
  end

  defp cut(runs) do
    {done, open} =
      Enum.reduce(runs, {[], []}, fn run, {done, current} ->
        current = [run | current]
        if Metrics.passed?(run), do: {[Enum.reverse(current) | done], []}, else: {done, current}
      end)

    Enum.reverse(if open == [], do: done, else: [Enum.reverse(open) | done])
  end

  defp flaked?(run, marks) do
    steps = failed_steps(run)
    steps != [] and Enum.all?(steps, &MapSet.member?(marks, {run["id"], &1}))
  end

  defp failed_steps(run),
    do: if(Metrics.failed?(run), do: List.wrap(run["data"]["failed"]), else: [])

  defp first_pass(attempts),
    do: %{
      total: length(attempts),
      first: Enum.count(attempts, & &1.first?),
      adjusted: Enum.count(attempts, & &1.adjusted?)
    }

  defp lanes(ctx, landings, attempts) do
    by_lane = Enum.group_by(attempts, & &1.lane)
    landed = Enum.group_by(Enum.filter(landings, & &1.lane), & &1.lane)

    for lane <- Enum.uniq(Map.keys(landed) ++ Map.keys(by_lane)), into: %{} do
      mine = Map.get(landed, lane, [])
      own = Map.get(by_lane, lane, [])

      {lane,
       %{
         lead_min: lane_lead(ctx, lane, mine),
         first_pass: first_pass(own),
         rework: rework(ctx, "lane", lane, mine, own)
       }}
    end
  end

  # From the lane's `lane_started` event, else its first commit, to its
  # last landing in the window.
  defp lane_lead(_ctx, _lane, []), do: nil

  defp lane_lead(ctx, lane, landings) do
    landing = Enum.max_by(landings, & &1.at, DateTime)

    started =
      for %{"kind" => "lane_started", "lane" => ^lane} = e <- ctx.events,
          at = Metrics.at(e),
          do: at

    case Enum.min(started, DateTime, fn -> landing.first_at end) do
      nil -> nil
      start -> Metrics.minutes(start, landing.at)
    end
  end

  defp changes(ctx, landings, attempts) do
    window_commits = Enum.filter(ctx.history, &Metrics.within?(&1.at, ctx.window))
    by_change = Enum.group_by(attempts, & &1.change)

    named =
      for commit <- landings, {change, _task} <- commit.ticks, do: change

    scr = for commit <- window_commits, {change, _path} <- commit.scr, do: change

    for change <- Enum.uniq(named ++ scr), into: %{} do
      mine = Enum.filter(landings, fn c -> Enum.any?(c.ticks, &(elem(&1, 0) == change)) end)
      own = Map.get(by_change, change, [])
      rework = rework(ctx, "change", change, mine, own)

      {change,
       %{
         lead_min: change_lead(ctx, change, mine),
         first_pass: first_pass(own),
         rework: Map.put(rework, :scr, Enum.count(scr, &(&1 == change)))
       }}
    end
  end

  # From the commit that approved the change to its last landing in the window.
  defp change_lead(_ctx, _change, []), do: nil

  defp change_lead(ctx, change, landings) do
    landing = Enum.max_by(landings, & &1.at, DateTime)

    approved =
      case Enum.find(ctx.history, &(change in &1.approved)) do
        %{at: at} ->
          at

        nil ->
          landings
          |> Enum.map(&Map.get(&1, :approved_at))
          |> Enum.reject(&is_nil/1)
          |> Enum.min(DateTime, fn -> nil end)
      end

    if approved, do: Metrics.minutes(approved, landing.at)
  end

  defp rework(ctx, key, name, landings, attempts) do
    events = ctx.repairs

    %{
      reverts:
        Enum.count(ctx.history, fn c ->
          Enum.any?(landings, &Metrics.same_sha?(c.reverts, &1.sha))
        end),
      repairs: Enum.count(events, &(&1["kind"] == "loop_repair" and &1[key] == name)),
      returned:
        Enum.count(
          events,
          &(&1["kind"] == "land" and &1[key] == name and &1["data"]["state"] == "returned")
        ),
      extra_runs: Enum.sum_by(attempts, & &1.extra)
    }
  end
end
