defmodule Gatehouse.HeavyRun.Pull do
  @moduledoc """
  The pull pass (`testing/FR-1350`, design D8, D9): a seat that reaches the
  others takes, in each remote queue's order, a queued run of this
  repository with a branch and a sha that would finish sooner here, while
  this seat has a free heavy seat under its ceiling. It claims the run there
  under a lease, fetches the sha from the seat's remote, runs the command in
  a worktree of its own through this seat's queue, renews the lease every
  minute and settles the remote ticket with the exit and the log.
  `mix gatehouse.heavy pull` runs one pass; `seat --install` has `launchd`
  run one every 120 s.
  """
  @moduledoc tier: :internal

  alias Gatehouse.HeavyRun.{Queue, Remote, Route, Seat}
  alias Gatehouse.HeavyRun.Queue.Tickets

  @renew_ms 60_000
  @poll_ms 1_000
  @final ["ended", "lost", "superseded"]

  @doc "One pass for the repository at `root`: the runs it pulled, each with its exit."
  @spec pass(Path.t()) :: [{String.t(), integer()}]
  def pass(root) do
    by = Seat.name(root)

    Enum.flat_map(Remote.seats(root), fn seat ->
      case Remote.report(seat) do
        {:ok, report} ->
          case pick(Seat.report(root), report, seat) do
            nil ->
              IO.puts(
                "heavy pull: nothing to take from #{seat.name} (#{length(report["queued"] || [])} queued there)"
              )

              []

            {run, line} ->
              pulled(root, seat, by, run, line)
          end

        {:error, reason} ->
          IO.puts("heavy pull: #{seat.name} #{reason}")
          []
      end
    end)
  end

  @doc """
  The first queued run of `remote` that would finish sooner on the seat of
  `local`, with the line naming both times; nil when this seat has no free
  heavy seat under its ceiling or no run would.
  """
  @spec pick(map(), map(), Remote.seat()) :: {map(), String.t()} | nil
  def pick(local, remote, seat) do
    if free?(local) do
      queued = remote["queued"] || []

      queued
      |> Enum.with_index()
      |> Enum.find_value(fn {run, index} ->
        ahead = queued |> Enum.take(index) |> Enum.map(& &1["kind"])
        there = Route.finish(remote, run["kind"], ahead, 0)
        here = Route.finish(local, run["kind"], [], 0)

        if pullable?(run, seat) and is_integer(here) and (there == nil or here < there),
          do:
            {run,
             "pull #{run["id"]} #{run["kind"]}: #{here} s here against #{there || "unknown"} s on #{seat.name}"}
      end)
    end
  end

  defp free?(local) do
    length(local["held"]) < local["heavy_seats"] and local["queued"] == [] and
      (not is_number(local["load"]) or local["load"] < local["ceiling"])
  end

  defp pullable?(run, seat),
    do: is_binary(run["branch"]) and is_binary(run["sha"]) and run["repo"] in [nil, seat.repo]

  defp pulled(root, seat, by, run, line) do
    IO.puts("heavy pull: " <> line)

    case Remote.heavy(seat, ["claim", run["id"], "--by", by]) do
      {:ok, 0, out} ->
        case ticket(out) do
          nil ->
            IO.puts("heavy pull: #{seat.name} claimed #{run["id"]} with no ticket")
            []

          ticket ->
            [{run["id"], run_here(root, seat, by, ticket)}]
        end

      {:ok, status, out} ->
        IO.puts(
          "heavy pull: #{seat.name} refused the claim (exit #{status}): #{String.trim(out)}"
        )

        []

      {:error, reason} ->
        IO.puts("heavy pull: #{seat.name} #{reason}")
        []
    end
  end

  defp ticket(out) do
    out
    |> String.split("\n", trim: true)
    |> Enum.find_value(fn line ->
      case JSON.decode(line) do
        {:ok, %{"id" => _} = ticket} -> ticket
        _ -> nil
      end
    end)
  end

  # Fetches the sha, runs the command through this seat's queue in a
  # worktree of its own, renewing the lease, then settles there.
  defp run_here(root, seat, by, ticket) do
    worktree = Path.join(System.tmp_dir!(), "gatehouse-pull-#{ticket["id"]}")

    {code, log} =
      with :ok <- fetch(root, seat.remote, ticket["branch"], ticket["sha"]),
           :ok <- add_worktree(root, worktree, ticket["sha"]) do
        try do
          local(worktree, seat, by, ticket)
        after
          git(root, ["worktree", "remove", "--force", worktree])
        end
      else
        {:error, reason} -> {1, "heavy pull: #{reason}\n"}
      end

    case Remote.heavy(seat, ["settle", ticket["id"], "--by", by, "--exit", to_string(code)], log) do
      {:ok, 0, _} ->
        IO.puts("heavy pull: settled #{ticket["id"]} on #{seat.name} with exit #{code}")

      {:ok, status, out} ->
        IO.puts(
          "heavy pull: #{seat.name} refused the settle of #{ticket["id"]} (exit #{status}): " <>
            "#{String.trim(out)}; the run's log stays here"
        )

      {:error, reason} ->
        IO.puts("heavy pull: #{seat.name} #{reason}; the run's log stays here")
    end

    code
  end

  defp local(worktree, seat, by, ticket) do
    case Queue.enqueue(ticket["command"], root: worktree, cwd: worktree, pulled: seat.name) do
      {:ok, id} ->
        follow(Queue.dir(), id, seat, by, ticket["id"], System.monotonic_time(:millisecond))

      {:error, {:environment, text}} ->
        {75, "heavy pull: #{text}\n"}

      {:error, reason} ->
        {1, "heavy pull: #{reason}\n"}
    end
  end

  defp follow(queue, id, seat, by, remote_id, renewed) do
    local = Tickets.read(queue, id)
    now = System.monotonic_time(:millisecond)

    cond do
      local["state"] in @final ->
        log =
          case File.read(Tickets.log_path(queue, id)) do
            {:ok, text} -> text
            _ -> ""
          end

        {local["exit"] || 75, log}

      now - renewed >= @renew_ms ->
        Remote.heavy(seat, ["renew", remote_id, "--by", by])
        follow(queue, id, seat, by, remote_id, now)

      true ->
        Process.sleep(@poll_ms)
        follow(queue, id, seat, by, remote_id, renewed)
    end
  end

  defp fetch(root, remote, branch, sha) do
    git(root, ["fetch", "-q", remote, branch])

    case git(root, ["cat-file", "-e", sha <> "^{commit}"]) do
      :ok -> :ok
      _ -> {:error, "#{remote} does not hold #{sha} of #{branch}"}
    end
  end

  defp add_worktree(root, worktree, sha) do
    File.rm_rf(worktree)

    case git(root, ["worktree", "add", "-q", "--detach", worktree, sha]) do
      :ok -> :ok
      {:error, out} -> {:error, "no worktree at #{sha}: #{out}"}
    end
  end

  defp git(root, args) do
    case System.cmd("git", ["-C", root | args], stderr_to_stdout: true) do
      {_, 0} -> :ok
      {out, _} -> {:error, String.trim(out)}
    end
  end

  @agent "gatehouse-heavy-pull"

  @doc """
  Writes the `launchd` agent that runs a pull pass every 120 s in `root`,
  rewriting it only when its content differs, and loads it. Elsewhere it
  names the machine as having no `launchd`.
  """
  @spec install(Path.t()) :: :ok | {:error, String.t()}
  def install(root) do
    if :os.type() == {:unix, :darwin}, do: write_agent(root), else: {:error, "no launchd here"}
  end

  defp write_agent(root) do
    path = Path.expand("~/Library/LaunchAgents/#{@agent}.plist")
    mix = System.find_executable("mix") || "mix"
    log = Path.join(Gatehouse.HeavyRun.Records.state_dir(), "gatehouse/pull.log")

    plist = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
      <key>Label</key><string>#{@agent}</string>
      <key>ProgramArguments</key>
      <array><string>#{mix}</string><string>gatehouse.heavy</string><string>pull</string></array>
      <key>WorkingDirectory</key><string>#{root}</string>
      <key>EnvironmentVariables</key>
      <dict><key>PATH</key><string>#{System.get_env("PATH")}</string></dict>
      <key>StartInterval</key><integer>120</integer>
      <key>StandardOutPath</key><string>#{log}</string>
      <key>StandardErrorPath</key><string>#{log}</string>
    </dict>
    </plist>
    """

    if File.read(path) == {:ok, plist} do
      :ok
    else
      File.mkdir_p!(Path.dirname(path))
      File.mkdir_p!(Path.dirname(log))
      File.write!(path, plist)
      domain = "gui/#{String.trim(elem(System.cmd("id", ["-u"]), 0))}"
      System.cmd("launchctl", ["bootout", domain, path], stderr_to_stdout: true)

      case System.cmd("launchctl", ["bootstrap", domain, path], stderr_to_stdout: true) do
        {_, 0} -> :ok
        {out, _} -> {:error, "launchctl bootstrap: #{String.trim(out)}"}
      end
    end
  end
end
