defmodule Lagrange.Loop.HealthPass.Canary do
  @moduledoc """
  The hourly end-to-end canary of the health pass (`coding-loop/FR-1913`):
  the time each stage of one fixed change in the canary repository reached,
  read from the records the stages already write, and the one finding
  `canary:STAGE` naming the first stage over its bound.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Git
  alias Lagrange.Loop.Store.{Event, TaskRun}

  @start "canary: start"

  @bounds [
    started: 7200,
    picked: 900,
    coded: 2700,
    gated: 2700,
    landed: 3600,
    seen: 3600
  ]

  @evidence %{
    started: "the mirror's newest `#{@start}` commit",
    picked: "loop database task_runs of the canary checkout",
    coded: "loop database `turn` events of the canary checkout",
    gated: "loop database green `gate_run` events routed `remote`",
    landed: "loop database `train_landed` events of the canary checkout",
    seen: "the steward's decision log rows of the canary repository"
  }

  @acts %{
    started: "read the journal of lagrange-loop-canary.service and start its timer again",
    picked: "read `mix lagrange.loop status` in the canary checkout: its watch or the claim",
    coded: "read the run's turn log: no account had room, or the turn failed",
    gated: "read the run's gate log: the check host refused, or the route fell back to this host",
    landed: "read `mix gatehouse.openspec.land --status` in the canary checkout",
    seen: "read the steward's last results for the canary repository"
  }

  @doc "Each stage and its bound in seconds from the stage before it; `started` from the newest start."
  @spec bounds() :: keyword(pos_integer())
  def bounds, do: @bounds

  @doc """
  The finding of the canary of `{root, mirror}` at `now`, `[]` when every
  stage is in its bound or when `canary` is `nil`. `log` is the steward's
  decision log.
  """
  @spec findings({Path.t(), Path.t()} | nil, Path.t(), DateTime.t()) :: [map()]
  def findings(nil, _log, _now), do: []
  def findings({root, mirror}, log, now), do: root |> times(mirror, log) |> late(now)

  @doc """
  The first stage over its bound among `times` (each stage of `bounds/0`
  with its time or `nil`), as `[finding]`, or `[]`. A stage counts from the
  stage before it; a round whose stages all came is late only when its
  start is older than the start bound.
  """
  @spec late(keyword(DateTime.t() | nil), DateTime.t()) :: [map()]
  def late(times, now) do
    case times[:started] do
      nil -> [finding(:started, "no canary round started", now, nil)]
      started -> next(tl(@bounds), times, started, now)
    end
  end

  defp next([], times, _prev, now) do
    started = times[:started]

    if DateTime.diff(now, started) > @bounds[:started],
      do: [finding(:started, "the newest round started at #{iso(started)}", now, started)],
      else: []
  end

  defp next([{stage, bound} | rest], times, prev, now) do
    case times[stage] do
      %DateTime{} = at ->
        next(rest, times, at, now)

      nil ->
        if DateTime.diff(now, prev) > bound,
          do: [finding(stage, "the stage before it came at #{iso(prev)}", now, prev)],
          else: []
    end
  end

  defp finding(stage, why, now, from) do
    over =
      if from,
        do: ", #{DateTime.diff(now, from)} s, over its bound of #{@bounds[stage]} s",
        else: ""

    %{
      key: "canary:#{stage}",
      cause: "the hourly canary did not reach #{stage}: #{why}#{over}",
      evidence: @evidence[stage],
      act: @acts[stage]
    }
  end

  @doc "The time of each stage of the newest round in the canary checkout `root`."
  @spec times(Path.t(), Path.t(), Path.t()) :: keyword(DateTime.t() | nil)
  def times(root, mirror, log) do
    started = started(mirror)
    runs = if started, do: runs(root, started), else: []
    events = if started, do: events(root, started), else: []
    text = if started, do: read(log), else: ""
    stage_times(started, runs, events, text, Path.basename(mirror, ".git"))
  end

  @doc """
  The time of each stage of the round `started`, from the task run times
  `runs`, the loop events `events` (`kind`, `data`, `inserted_at`) and the
  steward decision log `text` of `repo`. Each stage is the first record at
  or after the stage before it.
  """
  @spec stage_times(DateTime.t() | nil, [DateTime.t()], [map()], String.t(), String.t()) ::
          keyword(DateTime.t() | nil)
  def stage_times(started, runs, events, text, repo) do
    events = Enum.sort_by(events, & &1.inserted_at, DateTime)
    runs = Enum.reject(runs, &(started && DateTime.before?(&1, started)))
    picked = started && Enum.min(runs, DateTime, fn -> nil end)
    coded = picked && first_event(events, picked, &(&1.kind == "turn"))
    gated = coded && first_event(events, coded, &remote_green?/1)
    landed = gated && first_event(events, gated, &(&1.kind == "train_landed"))
    seen = landed && seen_in(text, repo, landed)
    [started: started, picked: picked, coded: coded, gated: gated, landed: landed, seen: seen]
  end

  defp started(mirror) do
    case Git.run(mirror, ["log", "-1", "--format=%cI", "--grep=^" <> @start, "refs/heads/main"]) do
      {:ok, ""} -> nil
      {:ok, at} -> parse(at)
      {:error, _} -> nil
    end
  end

  defp runs(root, since) do
    TaskRun
    |> Ash.Query.filter(repo_root == ^root and inserted_at >= ^since)
    |> Ash.read!()
    |> Enum.map(& &1.inserted_at)
  end

  defp events(root, since) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(inserted_at >= ^since)
    |> Ash.read!()
  end

  defp first_event(events, since, keep) do
    Enum.find_value(events, fn event ->
      if !DateTime.before?(event.inserted_at, since) and keep.(event), do: event.inserted_at
    end)
  end

  defp remote_green?(%{kind: "gate_run", data: %{"outcome" => "green"} = d}),
    do: get_in(d, ["route", "place"]) == "remote"

  defp remote_green?(_event), do: false

  @doc "The first decision-log row of `repo` in `text` at or after `since`, or `nil`."
  @spec seen_in(String.t(), String.t(), DateTime.t()) :: DateTime.t() | nil
  def seen_in(text, repo, since) do
    Enum.find_value(String.split(text, "\n"), fn line ->
      with [at, _, ^repo | _] <- String.split(line, "\t"),
           %DateTime{} = t <- parse(at),
           false <- DateTime.before?(t, since),
           do: t,
           else: (_ -> nil)
    end)
  end

  defp read(log) do
    case File.read(log) do
      {:ok, text} -> text
      {:error, _} -> ""
    end
  end

  defp parse(text) do
    case DateTime.from_iso8601(String.trim(text)) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
