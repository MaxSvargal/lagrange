defmodule Lagrange.Loop.Review.Figures do
  @moduledoc """
  The figures of the daily review (`coding-loop/FR-1906`), each read from
  where it already lives over the 24 hours before `now`, `nil` when it has
  no source; the history of earlier days from the figure files beside the
  reports.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Git, Inbox, Prepared, Verdicts}
  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.{Event, Lease, Loop}

  @day 86_400
  @times ["at", "finished_at", "time"]

  @doc "The figure names in report order."
  @spec names() :: [String.t()]
  def names,
    do: ~w(prepare_median_s warm_hit_rate slots_built_deps green_age_h red_share ungated_merges
       probe_alerts recur_alerts landed_tasks tokens_per_landed_task)

  @doc """
  The daily figures of checkout `root` at `now`. Options: `:stream`, the
  verdict stream (default `Lagrange.Loop.Verdicts.path/0`).
  """
  @spec daily(Path.t(), DateTime.t(), keyword()) :: %{String.t() => term()}
  def daily(root, now, opts \\ []) do
    since = DateTime.add(now, -@day)
    prepared = events(root, Prepared.kind(), since)
    report = Prepared.report(Enum.map(prepared, & &1.data))
    repo = Repository.name(root)
    alerts = for i <- Inbox.rows(repo), i.kind == "alert", do: i.key
    landed = length(events(root, "closed", since))

    %{
      "prepare_median_s" => report["wall_median_ms"] && report["wall_median_ms"] / 1000,
      "warm_hit_rate" => report["hit_rate"],
      "slots_built_deps" => built(prepared),
      "green_age_h" => green_age(root, now),
      "red_share" => red_share(opts[:stream] || Verdicts.path(), repo, since, now),
      "ungated_merges" => ungated(root, since),
      "probe_alerts" => Enum.count(alerts, &String.starts_with?(&1, "alert:probe:")),
      "recur_alerts" => Enum.count(alerts, &String.starts_with?(&1, "alert:recur:")),
      "landed_tasks" => landed,
      "tokens_per_landed_task" => nil
    }
  end

  @doc "The lost-time figure names in report order (design D6)."
  @spec lost_names() :: [String.t()]
  def lost_names,
    do: ~w(idle_minutes refused_not_retried refused_wait_minutes stale_leases stale_lease_minutes
       migration_lock_minutes ticked_tasks tasks_target seats_refusing seat_lock_minutes
       hung_forward_pushes hung_push_minutes)

  @doc """
  The lost-time figures of checkout `root` over the 24 hours before `now`
  (design D6) and their detail lines: `{figures, details}`. Options:
  `:config` (its `vitals: [tasks_per_day:]`), `:seats` (the lane seat
  checkouts, `nil` for no source) and `:ps` (the process table as
  `etimes args` lines, default `ps`).
  """
  @spec lost(Path.t(), DateTime.t(), keyword()) :: {map(), [String.t()]}
  def lost(root, now, opts \\ []) do
    since = DateTime.add(now, -@day)
    loops = loops(root, DateTime.add(now, -7 * @day))
    by_id = Map.new(loops, &{&1.id, &1})
    {refused, refused_minutes} = refused(root, loops, now)
    {stale, stale_lines} = stale(root, by_id, now)
    migration = migration(loops, since, now)
    target = get_in(opts[:config] || [], [:vitals, :tasks_per_day])
    ticked = length(events(root, "closed", since))
    {seats, seat_minutes, seat_lines} = seats(opts[:seats], now)
    {pushes, push_minutes, push_lines} = pushes(opts[:ps] || (&ps/0))

    figures = %{
      "idle_minutes" => idle(loops, since, now),
      "refused_not_retried" => refused,
      "refused_wait_minutes" => refused_minutes,
      "stale_leases" => length(stale),
      "stale_lease_minutes" => Enum.sum(stale),
      "migration_lock_minutes" => Enum.sum(Enum.map(migration, &elem(&1, 1))),
      "ticked_tasks" => ticked,
      "tasks_target" => if(is_number(target) and target > 0, do: target),
      "seats_refusing" => seats,
      "seat_lock_minutes" => seat_minutes,
      "hung_forward_pushes" => pushes,
      "hung_push_minutes" => push_minutes
    }

    details =
      stale_lines ++
        for(
          {loop, minutes} <- migration,
          do:
            "- migration lock: loop #{short(loop)} (#{Enum.join(loop.changes, ", ")}) #{minutes} min"
        ) ++
        ["- ticked tasks: #{ticked} of #{show(figures["tasks_target"])} a day"] ++
        seat_lines ++ push_lines

    {figures, details}
  end

  defp loops(root, since) do
    Loop
    |> Ash.Query.filter(repo_root == ^root and inserted_at >= ^since)
    |> Ash.read!()
  end

  defp short(loop), do: String.slice(loop.id, 0, 8)

  defp ended?(loop), do: loop.outcome not in [nil, :running, :waiting] or loop.finished_at != nil

  defp ended_at(loop, now) do
    cond do
      loop.finished_at -> loop.finished_at
      ended?(loop) -> loop.inserted_at
      true -> now
    end
  end

  defp running(loops, now) do
    for l <- loops, l.kind == "code", l.outcome != :refused, do: {l.inserted_at, ended_at(l, now)}
  end

  # A change waits from the end of its refused, failed or stalled loop until its next loop that ran.
  defp waits(loops, now) do
    for l <- loops,
        l.outcome in [:refused, :failed, :stalled],
        from = ended_at(l, now),
        change <- l.changes do
      next =
        loops
        |> Enum.filter(
          &(change in &1.changes and &1.outcome != :refused and
              DateTime.after?(&1.inserted_at, from))
        )
        |> Enum.map(& &1.inserted_at)
        |> Enum.min(DateTime, fn -> now end)

      {from, next}
    end
  end

  defp idle(loops, since, now) do
    runs = running(loops, now)
    waits = waits(loops, now)
    minutes = div(DateTime.diff(now, since), 60)

    Enum.count(1..minutes//1, fn k ->
      at = DateTime.add(now, -k * 60)
      inside?(waits, at) and not inside?(runs, at)
    end)
  end

  defp inside?(intervals, at),
    do:
      Enum.any?(intervals, fn {from, to} ->
        DateTime.compare(at, from) != :lt and DateTime.before?(at, to)
      end)

  defp refused(root, loops, now) do
    moved =
      case Git.run(root, ["log", "-1", "--format=%ct", "refs/heads/main"]) do
        {:ok, at} -> DateTime.from_unix!(String.to_integer(at))
        {:error, _} -> nil
      end

    never =
      for l <- loops,
          l.outcome == :refused,
          moved && DateTime.after?(moved, l.inserted_at),
          not Enum.any?(loops, fn o ->
            o.id != l.id and DateTime.after?(o.inserted_at, l.inserted_at) and
              Enum.any?(l.changes, &(&1 in o.changes))
          end),
          do: l

    {length(never), Enum.sum(for l <- never, do: div(DateTime.diff(now, l.inserted_at), 60))}
  end

  defp stale(root, by_id, now) do
    rows =
      for lease <- Lease |> Ash.Query.filter(repo_root == ^root) |> Ash.read!(),
          loop = by_id[lease.loop_id] || loop(lease.loop_id),
          why = stale_why(loop, lease.holder) do
        age = div(DateTime.diff(now, lease.renewed_at), 60)

        {age,
         "- stale lease: #{lease.change} of loop #{String.slice(lease.loop_id, 0, 8)} (#{why}), age #{age} min"}
      end

    {Enum.map(rows, &elem(&1, 0)), Enum.map(rows, &elem(&1, 1))}
  end

  defp loop(id), do: Loop |> Ash.Query.filter(id == ^id) |> Ash.read_one!()

  defp stale_why(nil, _holder), do: "its loop is gone"

  defp stale_why(loop, holder) do
    cond do
      ended?(loop) -> "its loop ended #{loop.outcome}"
      gone?(holder) -> "its holder is gone"
      true -> nil
    end
  end

  defp gone?(holder) do
    with [host, boot, pid] <- String.split(holder, "/"),
         [this_host, this_boot, _] <- String.split(Lease.holder(), "/"),
         true <- host == this_host do
      boot != this_boot or not File.exists?("/proc/#{pid}")
    else
      _ -> false
    end
  end

  defp migration(loops, since, now) do
    for l <- loops, "migration" in l.locks do
      from = Enum.max([l.inserted_at, since], DateTime)
      {l, max(div(DateTime.diff(ended_at(l, now), from), 60), 0)}
    end
  end

  defp seats(nil, _now), do: {nil, nil, []}

  defp seats(dirs, now) do
    held =
      for dir <- dirs,
          lock = Path.join([dir, ".git", "index.lock"]),
          {:ok, %{mtime: at}} <- [File.stat(lock, time: :posix)],
          age = div(DateTime.to_unix(now) - at, 60),
          age > 10,
          do: {dir, age}

    {length(held), Enum.sum(Enum.map(held, &elem(&1, 1))),
     for({dir, age} <- held, do: "- seat refusing runs: #{dir}/.git/index.lock, #{age} min old")}
  end

  defp ps do
    case Lagrange.Loop.Spawn.cmd("ps", ["-eo", "etimes=,args="],
           stderr_to_stdout: true,
           deadline: 60_000
         ) do
      {out, 0} -> out
      _ -> nil
    end
  end

  defp pushes(read) do
    case read.() do
      nil ->
        {nil, nil, []}

      out ->
        hung =
          for line <- String.split(out, "\n", trim: true),
              [secs, args] <- [String.split(String.trim(line), ~r/\s+/, parts: 2)],
              String.contains?(args, "git push") and String.contains?(args, "--porcelain"),
              {s, ""} <- [Integer.parse(secs)],
              s > 600,
              do: {div(s, 60), args}

        {length(hung), Enum.sum(Enum.map(hung, &elem(&1, 0))),
         for(
           {m, args} <- hung,
           do: "- hung forward push: #{m} min: #{String.slice(args, 0, 120)}"
         )}
    end
  end

  @doc "The events of `kind` recorded for checkout `root` since `since`, oldest first."
  @spec events(Path.t(), String.t(), DateTime.t()) :: [struct()]
  def events(root, kind, since) do
    Event
    |> Ash.Query.filter(kind == ^kind and repo_root == ^root and inserted_at >= ^since)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!()
  end

  defp built(prepared) do
    case for(%{data: %{"built_deps" => apps}} <- prepared, do: apps) do
      [] -> nil
      lists -> Enum.count(lists, &(is_list(&1) and &1 != []))
    end
  end

  defp green_age(root, now) do
    with {:ok, green} <- Git.run(root, ["rev-parse", "--verify", "-q", "refs/heads/green"]),
         {:ok, main} <- Git.run(root, ["rev-parse", "--verify", "-q", "refs/heads/main"]) do
      if green == main do
        0
      else
        {:ok, at} = Git.run(root, ["log", "-1", "--format=%ct", green])
        Float.round((DateTime.to_unix(now) - String.to_integer(at)) / 3600, 1)
      end
    else
      _ -> nil
    end
  end

  defp red_share(path, repo, since, now) do
    rows =
      for row <- Verdicts.finished(Verdicts.read(path)),
          row["repo"] in [nil, repo],
          at = time(row),
          at != nil and DateTime.compare(at, since) != :lt and DateTime.compare(at, now) != :gt,
          do: row

    case rows do
      [] ->
        nil

      rows ->
        rows
        |> Enum.reject(&Verdicts.passed?/1)
        |> Enum.flat_map(&(&1["failed"] || []))
        |> Enum.frequencies()
        |> Map.new(fn {step, n} -> {step, round(n * 100 / length(rows))} end)
    end
  end

  defp time(row) do
    Enum.find_value(@times, fn key ->
      with at when is_binary(at) <- row[key], {:ok, t, _} <- DateTime.from_iso8601(at), do: t
    end)
  end

  defp ungated(root, since) do
    case Git.run(root, [
           "log",
           "--since=#{DateTime.to_iso8601(since)}",
           "--grep=without the gate",
           "--format=%H",
           "refs/heads/main"
         ]) do
      {:ok, out} -> out |> String.split("\n", trim: true) |> length()
      {:error, _} -> nil
    end
  end

  @doc "Writes `figures` of `date` to the figure file under `dir`; its path."
  @spec write!(Path.t(), String.t(), map()) :: Path.t()
  def write!(dir, date, figures) do
    path = Path.join(dir, date <> ".json")
    File.write!(path, JSON.encode!(figures))
    path
  end

  @doc """
  The figure files under `dir` before `date`, as `{date, figures}`, newest
  first, at most `days` of them.
  """
  @spec history(Path.t(), String.t(), pos_integer()) :: [{String.t(), map()}]
  def history(dir, date, days \\ 7) do
    for path <- Path.wildcard(Path.join(dir, "*.json")),
        day = Path.basename(path, ".json"),
        day < date,
        {:ok, figures} <- [JSON.decode(File.read!(path))] do
      {day, figures}
    end
    |> Enum.sort_by(&elem(&1, 0), :desc)
    |> Enum.take(days)
  end

  @doc """
  One line per figure: its value, the value of the day before `date` and
  the median of the earlier days, each `no source` when it has none.
  """
  @spec lines(map(), [{String.t(), map()}], String.t()) :: [String.t()]
  def lines(figures, history, date) do
    before = Date.to_iso8601(Date.add(Date.from_iso8601!(date), -1))
    previous = Enum.find_value(history, %{}, fn {day, f} -> if day == before, do: f end)

    for name <- Enum.uniq(names() ++ lost_names() ++ Enum.sort(Map.keys(figures))),
        Map.has_key?(figures, name) do
      median = median(for {_day, f} <- history, do: f[name])

      "- #{name}: #{show(figures[name])} (day before #{show(previous[name])}, " <>
        "7-day median #{show(median)})"
    end
  end

  defp median(values) do
    case values |> Enum.filter(&is_number/1) |> Enum.sort() do
      [] -> nil
      sorted -> Enum.at(sorted, div(length(sorted) - 1, 2))
    end
  end

  @doc "A figure value as the report shows it."
  @spec show(term()) :: String.t()
  def show(nil), do: "no source"
  def show(value) when is_map(value) and map_size(value) == 0, do: "none"
  def show(value) when is_map(value), do: Enum.map_join(value, ", ", fn {k, v} -> "#{k} #{v}" end)
  def show(value), do: to_string(value)
end
