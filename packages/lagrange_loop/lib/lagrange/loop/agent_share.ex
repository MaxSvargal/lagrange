defmodule Lagrange.Loop.AgentShare do
  @moduledoc """
  Who spends the host's agent sessions (`coding-loop/FR-1955`): the agent CLI
  session records of every account home, each model call weighed once
  (`Lagrange.Loop.Weights`), grouped by the record's `cwd` into workloads, a
  loop's, a lane's, or a foreign one named by its directory and, when a
  running `claude` process's systemd unit works there, by that unit. The
  health pass turns a foreign workload over its share, or loops under their
  reserved share, into an alert. It only reports: it never stops, edits or
  throttles a workload.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Agent.Stream
  alias Lagrange.Loop.Weights

  @defaults [window_s: 7200, foreign_share: 0.25, loops_reserved: 0.10]
  @patterns [
    [".claude", "projects", "*", "*.jsonl"],
    [".claude", "projects", "*", "*", "subagents", "*.jsonl"],
    [".config", "lagrange", "claude", "*", "projects", "*", "*.jsonl"],
    [".config", "lagrange", "claude", "*", "projects", "*", "*", "subagents", "*.jsonl"]
  ]

  @type workload :: %{
          workload: String.t(),
          kind: :loop | :lane | :foreign,
          dir: String.t(),
          unit: String.t() | nil,
          weighted: non_neg_integer(),
          share: float(),
          sessions: non_neg_integer()
        }

  @doc "The settings `loop: [agent_share:]` defaults to."
  @spec defaults() :: keyword()
  def defaults, do: @defaults

  @doc """
  The weighted agent usage of the window, by workload. Options: `:homes` (the
  account homes read, default every directory under `/home`), `:window_s`,
  `:now`, `:weights`, `:loop_roots` (default each home's `loops`),
  `:lane_roots` (default each home's `orch`, `work` and `lanes`), `:proc`
  (default `/proc`) and `:systemctl` (a reader of a unit's working directory,
  called with the unit and the uid of its user manager, `nil` for the system).
  """
  @spec share(keyword()) :: %{
          window_s: pos_integer(),
          total: non_neg_integer(),
          workloads: [workload()],
          loops_share: float()
        }
  def share(opts \\ []) do
    window = opts[:window_s] || @defaults[:window_s]
    now = opts[:now] || DateTime.utc_now()
    since = DateTime.add(now, -window)
    homes = opts[:homes] || homes()
    weights = opts[:weights] || Weights.defaults()
    loops = opts[:loop_roots] || for h <- homes, do: Path.join(h, "loops")
    lanes = opts[:lane_roots] || for h <- homes, d <- ~w(orch work lanes), do: Path.join(h, d)
    units = units(opts[:proc] || "/proc", opts[:systemctl] || (&working_directory/2))

    calls = calls(homes, since, now)
    total = calls |> Enum.map(&Weights.weigh(&1.usage, weights)) |> Enum.sum()

    workloads =
      calls
      |> Enum.group_by(&kind(&1.cwd, homes, loops, lanes))
      |> Enum.map(fn {{kind, dir}, group} ->
        weighted = group |> Enum.map(&Weights.weigh(&1.usage, weights)) |> Enum.sum()

        %{
          workload: name(dir, homes),
          kind: kind,
          dir: dir,
          unit: if(kind == :foreign, do: unit(dir, units)),
          weighted: weighted,
          share: if(total > 0, do: weighted / total, else: 0.0),
          sessions: group |> Enum.map(& &1.session) |> Enum.uniq() |> length()
        }
      end)
      |> Enum.sort_by(&{-&1.weighted, &1.workload})

    loops_share = for(%{kind: :loop, share: s} <- workloads, do: s) |> Enum.sum()
    %{window_s: window, total: total, workloads: workloads, loops_share: loops_share / 1}
  end

  @doc """
  The health findings of `share`: `agent-share:<workload>` for each foreign
  workload at or over `:foreign_share`, and `agent-share:loops` when the
  loops' share is under `:loops_reserved` while another workload spent.
  """
  @spec alerts(map(), keyword()) :: [map()]
  def alerts(share, opts \\ []) do
    limits = Keyword.merge(@defaults, Keyword.take(opts, Keyword.keys(@defaults)))
    loops = pct(share.loops_share)
    minutes = div(share.window_s, 60)

    foreign =
      for w <- share.workloads, w.kind == :foreign, w.share >= limits[:foreign_share] do
        %{
          key: "agent-share:" <> w.workload,
          cause:
            "the foreign workload #{describe(w)} took #{pct(w.share)} of the agent session usage " <>
              "of the last #{minutes} min, at or over #{pct(limits[:foreign_share])}; the loops took #{loops}",
          evidence: "agent CLI session records with cwd under #{w.dir}",
          act:
            "report only, nothing was stopped: ask the owner of #{w.unit || w.dir} to run it on " <>
              "the platform or to cap it"
        }
      end

    others = Enum.reject(share.workloads, &(&1.kind == :loop))

    starved =
      if share.total > 0 and others != [] and share.loops_share < limits[:loops_reserved] do
        [top | _] = others

        [
          %{
            key: "agent-share:loops",
            cause:
              "the loops took #{loops} of the agent session usage of the last #{minutes} min, under " <>
                "their reserved #{pct(limits[:loops_reserved])}; the largest other workload is " <>
                "#{describe(top)} with #{pct(top.share)}",
            evidence: "agent CLI session records of #{length(share.workloads)} workloads",
            act:
              "report only, nothing was stopped: ask the owners of the other workloads to yield, " <>
                "or add accounts to the loops' pool"
          }
        ]
      else
        []
      end

    foreign ++ starved
  end

  defp describe(w),
    do:
      "#{w.workload} (#{w.kind}, #{if w.unit, do: "unit " <> w.unit, else: "no unit"}, #{w.sessions} sessions)"

  defp pct(share), do: "#{round(share * 100)}%"

  defp homes do
    case File.ls("/home") do
      {:ok, names} -> for n <- Enum.sort(names), p = Path.join("/home", n), File.dir?(p), do: p
      _ -> []
    end
  end

  # One entry per model call of the window, read once across every file.
  defp calls(homes, since, now) do
    floor = DateTime.to_unix(since)

    calls =
      for home <- homes,
          pattern <- @patterns,
          path <- Path.wildcard(Path.join([home | pattern])),
          {:ok, %{mtime: mtime}} <- [File.stat(path, time: :posix)],
          mtime >= floor,
          {:ok, text} <- [File.read(path)],
          line <- String.split(text, "\n"),
          String.contains?(line, "\"usage\""),
          {:ok, %{"type" => "assistant"} = event} <- [JSON.decode(line)],
          {key, usage} <- [Stream.call(event)],
          {:ok, at, _} <- [DateTime.from_iso8601(event["timestamp"] || "")],
          not DateTime.before?(at, since) and not DateTime.after?(at, now),
          reduce: %{} do
        acc ->
          Map.put_new(acc, key, %{
            cwd: event["cwd"] || "/",
            session: event["sessionId"],
            usage: usage
          })
      end

    Map.values(calls)
  end

  defp kind(cwd, homes, loops, lanes) do
    cond do
      root = Enum.find(loops, &under?(cwd, &1)) -> {:loop, root}
      root = Enum.find(lanes, &under?(cwd, &1)) -> {:lane, root}
      true -> {:foreign, collapse(cwd, homes)}
    end
  end

  defp under?(path, root), do: path == root or String.starts_with?(path, root <> "/")

  # The cwd cut to the first segment under its home that is not a dot dir, and one more.
  defp collapse(cwd, homes) do
    home = home(cwd, homes)
    rest = if cwd == home, do: [], else: Path.split(Path.relative_to(cwd, home))
    {dots, named} = Enum.split_while(rest, &String.starts_with?(&1, "."))
    Path.join([home | dots ++ Enum.take(named, 2)])
  end

  # The listed home holding `path`, else its first two segments (`/home/NAME`).
  defp home(path, homes) do
    homes
    |> Enum.filter(&under?(path, &1))
    |> Enum.max_by(&String.length/1, fn -> path |> Path.split() |> Enum.take(3) |> Path.join() end)
  end

  # `dir` from its home's parent on, `NAME/a/b` for `/home/NAME/a/b`, with no spaces.
  defp name(dir, homes) do
    case Path.relative_to(dir, Path.dirname(home(dir, homes))) do
      r when r in ["/", "."] -> "root"
      name -> name |> String.trim_leading("/") |> String.replace(~r/\s+/, "_")
    end
  end

  # The unit whose working directory holds, equals or lies under `dir`, the deepest first.
  defp unit(dir, units) do
    units
    |> Enum.filter(fn {_unit, wd} -> under?(dir, wd) or under?(wd, dir) end)
    |> Enum.max_by(fn {_unit, wd} -> String.length(wd) end, fn -> {nil, nil} end)
    |> elem(0)
  end

  # `{unit, working directory}` of each systemd service a running `claude` process runs in.
  defp units(proc, show) do
    pids =
      case File.ls(proc) do
        {:ok, names} -> Enum.filter(names, &(&1 =~ ~r/^\d+$/))
        _ -> []
      end

    services =
      for pid <- pids,
          {:ok, "claude\n"} <- [File.read(Path.join([proc, pid, "comm"]))],
          {:ok, cgroup} <- [File.read(Path.join([proc, pid, "cgroup"]))],
          service <- services(cgroup),
          uniq: true,
          do: service

    for {unit, uid} <- services, wd = show.(unit, uid), wd not in [nil, "", "/"], do: {unit, wd}
  end

  # The innermost service of each cgroup line, with the uid of its user manager.
  defp services(cgroup) do
    for line <- String.split(cgroup, "\n", trim: true),
        path = line |> String.split(":", parts: 3) |> List.last(),
        parts = String.split(path, "/", trim: true),
        unit = parts |> Enum.filter(&String.ends_with?(&1, ".service")) |> List.last(),
        unit != nil and not String.starts_with?(unit, "user@") do
      {unit, Enum.find_value(parts, &uid/1)}
    end
  end

  defp uid(part) do
    case Regex.run(~r/^user@(\d+)\.service$/, part) do
      [_, id] -> id
      _ -> nil
    end
  end

  # A user unit is read only by its own user, without `-M USER@`, which opens a
  # logind session per call: another user's unit names none.
  defp working_directory(unit, uid) do
    with {:ok, scope} <- manager(uid) do
      show(scope ++ ["show", unit, "-p", "WorkingDirectory", "--value"])
    end
  end

  defp manager(nil), do: {:ok, []}

  defp manager(uid) do
    case File.stat("/proc/self") do
      {:ok, %{uid: own}} -> if uid == Integer.to_string(own), do: {:ok, ["--user"]}, else: nil
      _ -> nil
    end
  end

  defp show(args) do
    with exe when is_binary(exe) <- System.find_executable("systemctl"),
         {out, 0} <- Lagrange.Loop.Spawn.cmd(exe, args, stderr_to_stdout: true, deadline: 60_000) do
      String.trim(out)
    else
      _ -> nil
    end
  end
end
