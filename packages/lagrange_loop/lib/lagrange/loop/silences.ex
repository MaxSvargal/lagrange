defmodule Lagrange.Loop.Silences do
  @moduledoc """
  The watch's items for the silences of a loop host: a change that waits
  long for a slot keeps one `slot_wait` item (`coding-loop/FR-590`), and a
  steward without passes one `steward_silent` item (`coding-loop/FR-591`), and
  a host whose converge lags its source one `host_behind` item
  (`coding-loop/FR-592`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Inbox, Reap}
  alias Lagrange.Loop.Steward.Pause
  alias Lagrange.Loop.Store.Event

  @ends ["slot_taken", "slot_timeout", "loop_ended"]

  @doc """
  Keeps one `slot_wait` item per change whose live loop waits for a slot
  and whose slot waits since its last task commit add up past
  `health: [slot_wait_minutes:]`, and closes the others. `tick` holds
  `:live` (`%{loop, changes, holds}`) and `:now`. The open items' keys.
  """
  @spec slot_wait(Path.t(), map(), keyword()) :: [String.t()]
  def slot_wait(root, tick, config) do
    minutes = config[:health][:slot_wait_minutes]
    waiting = if minutes, do: Enum.reject(tick.live, &Map.get(&1, :holds, true)), else: []
    live = MapSet.new(tick.live, & &1.loop.id)

    keys =
      for l <- waiting,
          change <- l.changes,
          {ms, last} = waited(root, change, tick.now),
          last != nil and ms >= minutes * 60_000,
          uniq: true,
          do: open_slot_wait(root, config, {change, l.loop, last, ms}, live)

    Inbox.close(root, "slot_wait:", keys)
    keys
  end

  # The milliseconds `change` waited for slots since its last converged task,
  # a wait still open counting up to `now`, and its newest `slot_waiting`.
  defp waited(root, change, now) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind in ["slot_waiting", "slot_taken", "slot_timeout"] or
          (kind == "verdict" and change == ^change)
      )
      |> Ash.read!()

    since =
      for(
        e <- events,
        e.kind == "verdict",
        e.data["verdict"] == "converged",
        do: e.inserted_at
      )
      |> Enum.max(DateTime, fn -> nil end)

    waits =
      events
      |> Enum.filter(
        &(&1.kind == "slot_waiting" and change in (&1.data["changes"] || []) and
            after?(&1.inserted_at, since))
      )
      |> Enum.sort_by(& &1.inserted_at, DateTime)

    ends = ends(root, events, waits)
    total = Enum.reduce(waits, 0, &(&2 + span(&1, ends, now)))
    {total, List.last(waits)}
  end

  defp ends(_root, _events, []), do: []

  defp ends(root, events, waits) do
    ids = Enum.map(waits, & &1.loop_id)

    ended =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "loop_ended" and loop_id in ^ids)
      |> Ash.read!()

    (Enum.filter(events, &(&1.kind in @ends and &1.loop_id in ids)) ++ ended)
    |> Enum.sort_by(& &1.inserted_at, DateTime)
  end

  # One wait: the `waited_ms` its `slot_taken` gives, else up to the loop's
  # next end, else up to `now`.
  defp span(wait, ends, now) do
    case Enum.find(
           ends,
           &(&1.loop_id == wait.loop_id and after?(&1.inserted_at, wait.inserted_at))
         ) do
      %{kind: "slot_taken", data: %{"waited_ms" => ms}} when is_integer(ms) -> ms
      %{inserted_at: at} -> max(DateTime.diff(at, wait.inserted_at, :millisecond), 0)
      nil -> max(DateTime.diff(now, wait.inserted_at, :millisecond), 0)
    end
  end

  defp after?(_at, nil), do: true
  defp after?(at, since), do: DateTime.compare(at, since) == :gt

  defp open_slot_wait(root, config, {change, loop, wait, ms}, live) do
    key = "slot_wait:" <> change

    held = wait.data["holders"] || []
    live = held |> Enum.map(& &1["loop"]) |> Reap.answering() |> MapSet.union(live)

    holders =
      for h <- held, do: %{"loop" => h["loop"], "live" => MapSet.member?(live, h["loop"])}

    named =
      Enum.map_join(holders, "; ", fn h ->
        "loop #{String.slice(h["loop"], 0, 8)} (#{if h["live"], do: "live", else: "not live"})"
      end)

    reason =
      "#{change} has waited #{div(ms, 60_000)} minutes for a slot of #{wait.data["pool"]} " <>
        "(#{wait.data["size"]} slots) in loop #{String.slice(loop.id, 0, 8)}; held by " <>
        if(named == "", do: "nobody", else: named)

    data = %{
      "change" => change,
      "loop" => loop.id,
      "size" => wait.data["size"],
      "pool" => wait.data["pool"],
      "holders" => holders,
      "waited_ms" => ms
    }

    Inbox.alert(root, config, %{
      kind: "slot_wait",
      addressee: "orchestrator",
      change: change,
      reason: reason,
      evidence: "mix lagrange.loop status",
      key: key,
      data: data
    })

    key
  end

  @steward_unit "lagrange-steward.service"

  @doc """
  Keeps one `steward_silent` item while the profile names the steward, the
  steward is not held and its newest `steward_pass` is older than
  `health: [steward_silent_minutes:]` (nil: six times the profile's
  period), and closes it otherwise. `opts`: `:profile`, `:path` (where
  `systemctl` and `journalctl` are found) and `:unit` (default
  `#{@steward_unit}`). `:silent` or `:quiet`.
  """
  @spec steward_silent(Path.t(), map(), keyword(), keyword()) :: :silent | :quiet
  def steward_silent(root, tick, config, opts \\ []) do
    key = "steward_silent:" <> root
    every = steward_every(opts[:profile])
    minutes = every && (config[:health][:steward_silent_minutes] || every * 6)
    last = minutes && last_pass()

    if minutes && Pause.held(root) == nil &&
         (last == nil or DateTime.diff(tick.now, last.inserted_at) >= minutes * 60) do
      open_steward_silent(root, config, key, last, opts)
      Inbox.close(root, "steward_silent:", [key])
      :silent
    else
      Inbox.close(root, "steward_silent:")
      :quiet
    end
  end

  defp steward_every(%{steward: steward}) when is_list(steward), do: steward[:every_minutes]
  defp steward_every(_profile), do: nil

  # Only the steward writes `steward_pass`, under its own checkout's path, into
  # the database of the account whose profile names it.
  defp last_pass do
    Event
    |> Ash.Query.filter(kind == "steward_pass")
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> List.first()
  end

  defp open_steward_silent(root, config, key, last, opts) do
    unit = opts[:unit] || @steward_unit
    path = opts[:path] || System.get_env("PATH", "")
    at = if last, do: last.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    result = unit_result(unit, path)
    tail = journal(unit, path, config[:health][:tail_lines] || 40)

    reason =
      "the steward made no pass since #{at || "never"}; its unit #{unit} last read " <>
        "#{result}; the end of its journal:\n#{tail}"

    Inbox.alert(root, config, %{
      kind: "steward_silent",
      addressee: "orchestrator",
      reason: reason,
      evidence: "journalctl -u #{unit}",
      key: key,
      data: %{"last_pass" => at || "never", "unit" => unit, "result" => result, "tail" => tail}
    })
  end

  defp unit_result(unit, path) do
    case cmd("systemctl", ["show", "-p", "Result", "-p", "ExecMainStatus", unit], path) do
      {:ok, out} ->
        out |> String.split("\n", trim: true) |> Enum.join(", ")

      {:error, text} ->
        text
    end
  end

  defp journal(unit, path, lines) do
    case cmd("journalctl", ["-u", unit, "-n", to_string(lines), "--no-pager"], path) do
      {:ok, out} -> String.trim_trailing(out)
      {:error, text} -> text
    end
  end

  defp cmd(name, args, path) do
    case :os.find_executable(String.to_charlist(name), String.to_charlist(path)) do
      false ->
        {:error, "unavailable: #{name} is not on the path"}

      found ->
        case Lagrange.Loop.Spawn.cmd(List.to_string(found), args,
               stderr_to_stdout: true,
               deadline: 60_000
             ) do
          {out, 0} -> {:ok, out}
          {out, code} -> {:error, "unavailable: #{name} exited #{code}: #{String.trim(out)}"}
        end
    end
  rescue
    e in ErlangError -> {:error, "unavailable: #{name}: #{Exception.message(e)}"}
  end

  @roles "packages/lagrange_host/priv/ansible/roles/"
  @converge "mix host.converge --follow-main"

  @doc """
  Keeps one `host_behind` item while the converged marker's commit lags the
  source ref by a commit older than `health: [converge_hours:]`, and closes
  it otherwise. `opts`: `:marker`, the marker file, and `:source` (`{repo,
  ref}` for a marker that names none). Without a marker file, or with
  a source it cannot read, opens nothing; the latter writes one `warning:`
  line per change of the error. `:behind`, `:current` or `:unknown`.
  """
  @spec host_behind(Path.t(), map(), keyword(), keyword()) :: :behind | :current | :unknown
  def host_behind(root, tick, config, opts \\ []) do
    hours = config[:health][:converge_hours]
    file = opts[:marker]

    with true <- hours != nil and file != nil,
         {:ok, marker} <- marker(file, opts[:source]),
         {:ok, lag} <- lag(marker, tick.now) do
      warned(root, nil)

      if lag && DateTime.diff(tick.now, lag.since) >= hours * 3600 do
        open_host_behind(root, config, marker, lag)
        :behind
      else
        Inbox.close(root, "host_behind:")
        :current
      end
    else
      {:error, text} ->
        warned(root, text)
        :unknown

      _off ->
        Inbox.close(root, "host_behind:")
        :unknown
    end
  end

  defp marker(file, source) do
    case File.read(file) do
      {:ok, text} ->
        lines =
          for line <- String.split(text, "\n", trim: true),
              [key, value] <- [String.split(line, ": ", parts: 2)],
              into: %{},
              do: {key, String.trim(value)}

        {repo, ref} =
          case String.split(lines["source"] || "", " ", trim: true) do
            [repo, ref] -> {repo, ref}
            _ -> source || {"/srv/git/lagrange.git", "main"}
          end

        {:ok,
         %{
           file: file,
           commit: lines["commit"],
           at: lines["at"] || (mtime(file) && DateTime.to_iso8601(mtime(file))),
           mtime: mtime(file),
           repo: repo,
           ref: ref
         }}

      {:error, :enoent} ->
        :none

      {:error, reason} ->
        {:error, "the marker #{file} does not read: #{:file.format_error(reason)}"}
    end
  end

  defp mtime(file) do
    case File.stat(file, time: :posix) do
      {:ok, stat} -> DateTime.from_unix!(stat.mtime)
      _ -> nil
    end
  end

  # nil when the marker's commit is the source commit or descends from it.
  defp lag(%{commit: nil} = marker, now) do
    with {:ok, head} <- git(marker.repo, ["rev-parse", "--verify", marker.ref <> "^{commit}"]) do
      {:ok, %{head: head, since: marker.mtime || now, count: nil, roles: []}}
    end
  end

  defp lag(marker, _now) do
    repo = marker.repo
    range = marker.commit <> ".." <> marker.ref

    with {:ok, head} <- git(repo, ["rev-parse", "--verify", marker.ref <> "^{commit}"]),
         {:ok, _} <- git(repo, ["cat-file", "-e", marker.commit <> "^{commit}"]),
         {:ok, times} <- git(repo, ["log", "--format=%ct", range]) do
      case String.split(times, "\n", trim: true) do
        [] ->
          {:ok, nil}

        stamps ->
          oldest = stamps |> List.last() |> String.to_integer() |> DateTime.from_unix!()
          {:ok, paths} = git(repo, ["diff", "--name-only", marker.commit, head, "--", @roles])
          {:ok, %{head: head, since: oldest, count: length(stamps), roles: roles(paths)}}
      end
    end
  end

  defp roles(paths) do
    paths
    |> String.split("\n", trim: true)
    |> Enum.map(&(&1 |> String.replace_prefix(@roles, "") |> String.split("/") |> hd()))
    |> Enum.uniq()
  end

  defp git(repo, args) do
    case Lagrange.Loop.Git.run(repo, args, env: [{"GIT_TERMINAL_PROMPT", "0"}]) do
      {:ok, out} ->
        {:ok, out}

      {:error, {code, out}} ->
        {:error,
         "the source #{repo} does not read: git #{hd(args)} exited #{code}: " <>
           (out |> String.split("\n", trim: true) |> List.last("no output"))}
    end
  rescue
    e in ErlangError -> {:error, "the source #{repo} does not read: #{Exception.message(e)}"}
  end

  # One `warning:` line per change of the error; nil clears it.
  defp warned(root, text) do
    key = {__MODULE__, :host_behind, root}

    if text != nil and Process.get(key) != text,
      do: IO.puts(:stderr, "warning: the host_behind check: #{text}")

    Process.put(key, text)
  end

  defp open_host_behind(root, config, marker, lag) do
    commit = marker.commit && String.slice(marker.commit, 0, 12)
    count = if lag.count, do: "#{lag.count} commits", else: "an unknown count of commits"
    roles = if lag.roles == [], do: "no role", else: "the roles " <> Enum.join(lag.roles, ", ")

    reason =
      "the host converged #{commit || "an unknown commit (a marker without a commit)"} " <>
        "at #{marker.at}; #{marker.repo} #{marker.ref} is at #{String.slice(lag.head, 0, 12)}, " <>
        "#{count} ahead since #{DateTime.to_iso8601(lag.since)}, changing #{roles}; " <>
        "converge it with #{@converge}"

    Inbox.alert(root, config, %{
      kind: "host_behind",
      addressee: "orchestrator",
      reason: reason,
      evidence: "cat #{marker.file}",
      key: "host_behind:host",
      data: %{
        "commit" => marker.commit,
        "at" => marker.at,
        "source" => lag.head,
        "count" => lag.count,
        "roles" => lag.roles,
        "command" => @converge
      }
    })
  end
end
