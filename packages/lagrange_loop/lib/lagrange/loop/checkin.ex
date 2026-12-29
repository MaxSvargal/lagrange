defmodule Lagrange.Loop.Checkin do
  @moduledoc """
  What `mix lagrange.loop checkin` answers (`coding-loop/FR-2037`): the host's
  load per CPU, the loops that ended since the last check-in, the holders of
  slots and heavy seats with whether each pid lives, `main` against `green`
  of each mirror, the live runs with no event for 30 minutes, and what a tick acts
  on (`coding-loop/FR-12412`): the open orchestrator items and the sections of
  `Lagrange.Loop.CheckinSources`, the seat queue among them. It reads
  and starts, stops, frees and moves nothing; only the cursor is written.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.HeavyRun.Records
  alias Lagrange.Loop.{CheckinSources, Git, Runner, Slot}
  alias Lagrange.Loop.Store.{Event, Item, Loop}

  @stall_s 30 * 60
  @first_s 24 * 3600
  @rows 20

  @doc """
  The check-in at `:now` (default the clock) as a map of string keys. Options:
  `:since` (a `DateTime`, else the stored cursor), `:state_dir`, `:pools`
  (slot pool directories), `:seat_files`, the options of `CheckinSources.read/1`,
  `:load` (`fn -> float | nil end`), `:cpus` and `:store` (default true):
  with it, `:now` is stored as the cursor.
  """
  @spec run(keyword()) :: map()
  def run(opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    state = opts[:state_dir] || Records.state_dir()
    cursor = Path.join([state, "lagrange", "checkin-cursor"])
    since = opts[:since] || read_cursor(cursor) || DateTime.add(now, -@first_s)

    report =
      Map.merge(CheckinSources.read(opts), %{
        "at" => DateTime.to_iso8601(now),
        "since" => DateTime.to_iso8601(since),
        "load" => load(opts),
        "ended" => ended(since),
        "holders" => slots(opts[:pools] || []) ++ seats(opts[:seat_files] || seat_files(state)),
        "green" => green(opts[:mirrors] || [], now),
        "stalled" => stalled(now),
        "items" => items()
      })

    if Keyword.get(opts, :store, true) do
      File.mkdir_p!(Path.dirname(cursor))
      File.write!(cursor, DateTime.to_iso8601(now))
    end

    report
  end

  @doc "The report as lines."
  @spec format(map()) :: String.t()
  def format(r) do
    load = r["load"]

    lines =
      [
        "check-in at #{r["at"]}, since #{r["since"]}",
        "load: #{load["one_minute"] || "unread"} on #{load["cpus"]} cpus, #{load["per_cpu"] || "unread"} per cpu"
      ] ++
        section(
          "ended",
          r["ended"],
          &"  #{&1["loop"]} #{Enum.join(&1["changes"], ",")} exit #{&1["exit"]} (#{&1["outcome"]}) at #{&1["finished_at"]}"
        ) ++
        holders(r["holders"]) ++
        section(
          "green",
          r["green"],
          &"  #{&1["mirror"]} main #{&1["main"]} green #{&1["green"]} #{&1["behind"]} behind, green #{&1["age_hours"]} h old"
        ) ++
        section(
          "stalled",
          r["stalled"],
          &"  #{&1["loop"]} #{Enum.join(&1["changes"], ",")} last event #{&1["last_event"]}"
        ) ++
        section("hand-backs", r["hand_backs"], &"  #{&1["lane"]} #{&1["commit"]}") ++
        section("lane queue", r["lane_queue"], &"  #{&1}") ++
        Enum.flat_map(r["seats"], &seat_queue/1) ++
        section("hosts", r["hosts"], &host/1) ++
        section(
          "full check",
          r["full_checks"],
          &"  #{&1["repo"]} #{&1["commit"]} #{&1["status"]} at #{&1["ended_at"]}#{failed(&1["failed"])}"
        ) ++
        section(
          "orchestrator items (#{length(r["items"])})",
          r["items"],
          &"  #{String.slice(&1["id"], 0, 8)} #{&1["repo"]} #{&1["key"] || &1["kind"]}: #{&1["reason"]}"
        ) ++
        for(u <- r["unread"], do: "unread: #{u["source"]} #{u["path"]} (#{u["reason"]})")

    Enum.join(lines, "\n") <> "\n"
  end

  defp section(name, [], _line), do: ["#{name}: none"]

  defp section(name, rows, line) do
    left = length(rows) - @rows

    ["#{name}:" | rows |> Enum.take(@rows) |> Enum.map(line)] ++
      if(left > 0, do: ["  #{left} more"], else: [])
  end

  defp holders(rows) do
    {alive, dead} = Enum.split_with(rows, & &1["alive"])

    section("holders", alive, &"  #{&1["kind"]} #{&1["name"]} pid #{&1["pid"]} alive") ++
      if(dead == [], do: [], else: ["dead holders: #{length(dead)}"])
  end

  defp seat_queue(r) do
    section(
      "seats of #{r["repo"]} (#{r["free"]} of #{r["seats"]} free, #{length(r["waiting"])} waiting)",
      Enum.map(r["holders"], &Map.put(&1, "at", "seat #{&1["seat"]}")) ++
        Enum.map(r["waiting"], &Map.put(&1, "at", "wait #{&1["place"]}")),
      &"  #{&1["at"]} #{&1["gate"]} #{&1["class"] || "-"} #{&1["tree"] || "-"} #{minutes(&1["seconds"])}#{refused(&1)}"
    )
  end

  defp minutes(nil), do: "unknown"
  defp minutes(seconds), do: "#{div(seconds, 60)} min"

  defp refused(%{"reason" => why, "resource" => resource}) when is_binary(why),
    do: ", #{resource}: #{why}"

  defp refused(_row), do: ""

  defp host(%{"commit" => nil, "last" => last} = h),
    do:
      "  #{h["host"]} #{h["repo"]} no version recorded, last #{last["status"]} #{last["commit"]}"

  defp host(h) do
    last = h["last"]

    "  #{h["host"]} #{h["repo"]} #{h["commit"]} #{h["behind"] || "unknown"} behind main" <>
      if(last["commit"] == h["commit"],
        do: "",
        else: ", last #{last["status"]} #{last["commit"]}"
      )
  end

  defp failed([_ | _] = steps), do: ": " <> Enum.join(steps, ",")
  defp failed(_steps), do: ""

  defp read_cursor(path) do
    with {:ok, text} <- File.read(path),
         {:ok, at, _} <- DateTime.from_iso8601(String.trim(text)) do
      at
    else
      _ -> nil
    end
  end

  defp load(opts) do
    cpus = opts[:cpus] || Gatehouse.HeavyRun.Seat.load_cpus()
    one = if reader = opts[:load], do: reader.(), else: one_minute()

    %{
      "one_minute" => one,
      "cpus" => cpus,
      "per_cpu" => one && Float.round(one / cpus, 2)
    }
  end

  defp one_minute do
    with {:ok, text} <- File.read("/proc/loadavg"),
         [one | _] <- String.split(text),
         {load, ""} <- Float.parse(one) do
      load
    else
      _ -> sysctl_load()
    end
  end

  defp sysctl_load do
    with exe when is_list(exe) <- :os.find_executable(~c"sysctl"),
         {out, 0} <-
           Lagrange.Loop.Spawn.cmd(List.to_string(exe), ["-n", "vm.loadavg"],
             stderr_to_stdout: true,
             deadline: 10_000
           ),
         [one | _] <- out |> String.replace(["{", "}"], "") |> String.split(),
         {load, ""} <- Float.parse(one) do
      load
    else
      _ -> nil
    end
  end

  defp ended(since) do
    ended =
      Loop
      |> Ash.Query.filter(not is_nil(outcome) and finished_at > ^since)
      |> Ash.Query.select([:id, :changes, :outcome, :finished_at])
      |> Ash.Query.sort(finished_at: :desc)
      |> Ash.read!()

    for l <- ended do
      %{
        "loop" => l.id,
        "changes" => l.changes,
        "outcome" => to_string(l.outcome),
        "exit" => Runner.exit_code(l.outcome),
        "finished_at" => DateTime.to_iso8601(l.finished_at)
      }
    end
  end

  defp slots(pools) do
    for dir <- pools,
        {path, _owner} <- Slot.held(dir),
        {:ok, text} <- [File.read(path <> ".hold")],
        [pid | _] <- [String.split(text)] do
      holder("slot", Path.basename(path), pid)
    end
  end

  defp seat_files(state) do
    mine = Path.wildcard(Path.join([state, "gatehouse", "heavy-*"]))
    host = for port <- Records.host_seats(), do: Records.path(port)
    Enum.filter(mine ++ host, &(Path.basename(&1) =~ ~r/heavy-\d+$/))
  end

  defp seats(files) do
    for file <- files,
        {:ok, text} <- [File.read(file)],
        {:ok, %{"pid" => pid}} <- [JSON.decode(text)] do
      holder("seat", Path.basename(file), pid)
    end
  end

  defp holder(kind, name, pid) do
    %{"kind" => kind, "name" => name, "pid" => to_string(pid), "alive" => Records.alive?(pid)}
  end

  defp green(mirrors, now) do
    for mirror <- mirrors,
        {:ok, main} <- [bare(mirror, ["rev-parse", "--verify", "-q", "refs/heads/main"])],
        {:ok, green} <- [bare(mirror, ["rev-parse", "--verify", "-q", "refs/heads/green"])],
        {:ok, count} <- [
          bare(mirror, ["rev-list", "--count", "refs/heads/green..refs/heads/main"])
        ],
        {behind, ""} <- [Integer.parse(count)],
        {:ok, seconds} <- [bare(mirror, ["log", "-1", "--format=%ct", green])],
        {epoch, ""} <- [Integer.parse(seconds)] do
      %{
        "mirror" => mirror,
        "main" => main,
        "green" => green,
        "behind" => behind,
        "green_committed_at" => epoch |> DateTime.from_unix!() |> DateTime.to_iso8601(),
        "age_hours" => Float.round((DateTime.to_unix(now) - epoch) / 3600, 1)
      }
    end
  end

  defp bare(mirror, args), do: Git.run(mirror, ["--git-dir=." | args])

  defp stalled(now) do
    live =
      Loop
      |> Ash.Query.filter(is_nil(outcome))
      |> Ash.Query.select([:id, :changes, :inserted_at])
      |> Ash.read!()

    last = last_events(Enum.map(live, & &1.id))

    for l <- live,
        last = last[l.id] || l.inserted_at,
        DateTime.diff(now, last) >= @stall_s do
      %{
        "loop" => l.id,
        "changes" => l.changes,
        "last_event" => DateTime.to_iso8601(last),
        "idle_minutes" => div(DateTime.diff(now, last), 60)
      }
    end
  end

  defp last_events(ids) do
    Event
    |> Ash.Query.filter(loop_id in ^ids)
    |> Ash.Query.distinct(:loop_id)
    |> Ash.Query.sort(loop_id: :asc, seq: :desc)
    |> Ash.Query.select([:loop_id, :inserted_at])
    |> Ash.read!()
    |> Map.new(&{&1.loop_id, &1.inserted_at})
  end

  defp items do
    open =
      Item
      |> Ash.Query.filter(addressee == "orchestrator" and is_nil(closed_at) and is_nil(target))
      |> Ash.Query.select([:id, :repo_root, :kind, :key, :reason, :inserted_at])
      |> Ash.Query.sort(inserted_at: :desc)
      |> Ash.read!()

    for i <- open do
      %{
        "id" => i.id,
        "repo" => Path.basename(i.repo_root),
        "kind" => i.kind,
        "key" => i.key,
        "reason" => i.reason |> String.split("\n") |> hd() |> String.slice(0, 200),
        "opened_at" => DateTime.to_iso8601(i.inserted_at)
      }
    end
  end
end
