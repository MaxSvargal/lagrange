defmodule Lagrange.Loop.Checkin do
  @moduledoc """
  What `mix lagrange.loop checkin` answers (`coding-loop/FR-2037`): the host's
  load per CPU, the loops that ended since the last check-in, the holders of
  slots and heavy seats with whether each pid lives, `main` against `green`
  of each mirror, and the live runs with no event for 30 minutes. It reads
  and starts, stops, frees and moves nothing; only the cursor is written.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.Records
  alias Lagrange.Loop.{Git, Runner, Slot}
  alias Lagrange.Loop.Store.{Event, Loop}

  @stall_s 30 * 60
  @first_s 24 * 3600

  @doc """
  The check-in at `:now` (default the clock) as a map of string keys. Options:
  `:since` (a `DateTime`, else the stored cursor), `:state_dir`, `:pools`
  (slot pool directories), `:seat_files`, `:mirrors` (bare repositories),
  `:load` (`fn -> float | nil end`), `:cpus` and `:store` (default true):
  with it, `:now` is stored as the cursor.
  """
  @spec run(keyword()) :: map()
  def run(opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    state = opts[:state_dir] || Records.state_dir()
    cursor = Path.join([state, "lagrange", "checkin-cursor"])
    since = opts[:since] || read_cursor(cursor) || DateTime.add(now, -@first_s)
    loops = Ash.read!(Loop)

    report = %{
      "at" => DateTime.to_iso8601(now),
      "since" => DateTime.to_iso8601(since),
      "load" => load(opts),
      "ended" => ended(loops, since),
      "holders" => slots(opts[:pools] || []) ++ seats(opts[:seat_files] || seat_files(state)),
      "green" => green(opts[:mirrors] || [], now),
      "stalled" => stalled(loops, now)
    }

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
        section(
          "holders",
          r["holders"],
          &"  #{&1["kind"]} #{&1["name"]} pid #{&1["pid"]} #{if &1["alive"], do: "alive", else: "dead"}"
        ) ++
        section(
          "green",
          r["green"],
          &"  #{&1["mirror"]} main #{&1["main"]} green #{&1["green"]} #{&1["behind"]} behind, green #{&1["age_hours"]} h old"
        ) ++
        section(
          "stalled",
          r["stalled"],
          &"  #{&1["loop"]} #{Enum.join(&1["changes"], ",")} last event #{&1["last_event"]}"
        )

    Enum.join(lines, "\n") <> "\n"
  end

  defp section(name, [], _line), do: ["#{name}: none"]
  defp section(name, rows, line), do: ["#{name}:" | Enum.map(rows, line)]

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

  defp ended(loops, since) do
    for l <- loops,
        l.outcome != nil,
        l.finished_at != nil,
        DateTime.compare(l.finished_at, since) == :gt do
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

  defp stalled(loops, now) do
    for l <- loops,
        is_nil(l.outcome),
        last = last_event(l),
        DateTime.diff(now, last) >= @stall_s do
      %{
        "loop" => l.id,
        "changes" => l.changes,
        "last_event" => DateTime.to_iso8601(last),
        "idle_minutes" => div(DateTime.diff(now, last), 60)
      }
    end
  end

  defp last_event(loop) do
    Event
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.read!()
    |> Enum.map(& &1.inserted_at)
    |> Enum.max(DateTime, fn -> loop.inserted_at end)
  end
end
