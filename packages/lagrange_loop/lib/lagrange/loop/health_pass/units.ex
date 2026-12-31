defmodule Lagrange.Loop.HealthPass.Units do
  @moduledoc """
  The units part of the health pass (`coding-loop/FR-1616`): the files the
  loop host's collector writes (`deployment/FR-1616`), `failed-SCOPE.txt`
  (`systemctl list-units --failed --plain --no-legend`), `timers-SCOPE.txt`
  (`systemctl show` of the lagrange timers, in UTC), `restarts-SCOPE.txt` (the loop
  units that restarted in the last 15 min) and `unread-SCOPE.txt`;
  SCOPE is `system` or a loop account. `builds-host.txt` and
  `fallback-host.txt` name the beams that compile or test on the loop host
  and the runs `lagrange-mix` sent back to it, raised only while the first
  check host has a free seat, `seats-host.txt` the free
  seats of the check host (`coding-loop/FR-1920`), `killed-host.txt` the
  seconds in which its account's units ended by SIGKILL (`deployment/FR-1692`). `checkhost-HOST.txt` holds the last probe of a check
  host and its failure streak (`coding-loop/FR-2169`); a host with that file is
  never reported as `unread-HOST`. `slow-host.txt` names a late probe service
  or pass (`deployment/FR-2637`). `forward-host.txt` names a mirror's forward
  target past its refusal or time bound (`deployment/FR-9180`).
  """
  @moduledoc tier: :internal

  @doc """
  The check hosts the collector of `dir` probes, and whether this machine is
  one of them: a build here is then a build on a check host.
  """
  @spec check_hosts(Path.t()) :: {[String.t()], boolean()}
  def check_hosts(dir) do
    hosts =
      for file <- Path.wildcard(Path.join(dir, "checkhost-*.txt")),
          do: file |> Path.basename(".txt") |> String.replace_prefix("checkhost-", "")

    {hosts, Enum.any?(hosts, &Lagrange.Loop.Mcp.local?/1)}
  end

  @doc "The findings of the collector's directory `dir` at `now`, `nil` for none."
  @spec findings(Path.t() | nil, DateTime.t(), keyword()) :: [map()]
  def findings(nil, _now, _limits), do: []

  def findings(dir, now, limits) do
    files = Path.wildcard(Path.join(dir, "*.txt"))

    Enum.uniq_by(
      stale(dir, files, now, limits) ++
        checkhost(files, limits) ++
        forwards(files) ++
        refused(files, now) ++
        unread(files) ++
        slow(files) ++
        failed(files) ++
        timers(files, now, limits) ++
        builds(dir, files) ++
        killed(files, limits) ++
        restarts(files, limits),
      & &1.key
    )
  end

  # `killed-host.txt`: "killed EPOCH COUNT" per second of the last hour in
  # which COUNT units of the check host's account ended by SIGKILL
  # (`deployment/FR-1692`).
  defp killed(files, limits) do
    bursts =
      for {file, ["killed", epoch, count]} <- rows(files, "killed-"),
          {at, ""} <- [Integer.parse(epoch)],
          {n, ""} <- [Integer.parse(count)],
          n > limits[:killall_units],
          do: {file, at, n}

    case Enum.max_by(bursts, &elem(&1, 2), fn -> nil end) do
      nil ->
        []

      {file, at, n} ->
        [
          %{
            key: "killall:178",
            cause:
              "#{n} units of the check host's account ended by SIGKILL in the second at #{DateTime.from_unix!(at) |> DateTime.to_iso8601()}, #{length(bursts)} such seconds in the last hour: a process of the account sent kill(-1)",
            evidence: file,
            act:
              "find the run active at that second in the check host's lane-gate and heavy-run logs, and check that lagrange-killshield --check exits 0 there"
          }
        ]
    end
  end

  defp builds(dir, files) do
    rows = if elem(check_hosts(dir), 1), do: [], else: rows(files, "builds-")

    local =
      for {file, [kind, _, _, _, _] = row} <- rows, kind in ["build", "fallback"], do: {file, row}

    free = for {_, ["free", repo, count | _]} <- rows(files, "seats-"), do: "#{count} of #{repo}"

    fallen = for {file, ["fallback" | _] = row} <- rows, do: {file, row}

    build_finding(local, free) ++ fallback_finding(fallen, free)
  end

  defp rows(files, prefix) do
    for file <- files,
        String.starts_with?(Path.basename(file), prefix),
        line <- file |> File.read!() |> String.split("\n", trim: true),
        do: {file, String.split(line, " ", parts: 5)}
  end

  defp build_finding([], _free), do: []
  defp build_finding(_rows, []), do: []

  defp build_finding([{file, _} | _] = rows, free) do
    beams =
      Enum.map_join(Enum.take(rows, 5), ", ", fn {_, [_, pid, secs, user, dir]} ->
        "#{dir} (#{user}, pid #{pid}, #{secs} s)"
      end)

    [
      %{
        key: "build:130",
        cause:
          "#{length(rows)} beams compile or test on the loop host past 2 minutes while the check host has free seats (#{Enum.join(free, ", ")}): #{beams}",
        evidence: file,
        act:
          "find what starts mix there without lagrange-mix first on its PATH and route it to the check host"
      }
    ]
  end

  defp fallback_finding([], _free), do: []
  defp fallback_finding(_rows, []), do: []

  defp fallback_finding([{file, row} | _] = rows, free) do
    [
      %{
        key: "build:fallback:130",
        cause:
          "#{length(rows)} mix runs fall back to the loop host while the check host has free seats (#{Enum.join(free, ", ")}), the first: #{Enum.join(row, " ")}",
        evidence: file,
        act:
          "find why lagrange-mix routed past a free seat of the first check host: its LAGRANGE_MIX_HOST order, its key, or the seat's refusal"
      }
    ]
  end

  defp stale(dir, files, now, limits) do
    newest = files |> Enum.map(&File.stat!(&1, time: :posix).mtime) |> Enum.max(fn -> nil end)

    if is_nil(newest) or DateTime.to_unix(now) - newest > limits[:units_age_s] do
      [
        %{
          key: "health:units",
          cause: "the units collector wrote nothing in #{dir} for over #{limits[:units_age_s]} s",
          evidence: dir,
          act: "read the journal of the health service's collector step and start it again"
        }
      ]
    else
      []
    end
  end

  # `checkhost-HOST.txt` (`coding-loop/FR-2169`): "TIME EXIT CLASS FIRST COUNT LIMIT" of the collector's last probe of
  # a check host. At LIMIT consecutive failures (default `limits[:checkhost_refusals]`) the alert is raised, marked for
  # the person channel at once.
  defp checkhost(files, limits) do
    for file <- files,
        "checkhost-" <> host <- [Path.basename(file, ".txt")],
        [_time, _exit, class, first, count | rest] <- [file |> File.read!() |> String.split()],
        class != "ok",
        {n, ""} <- [Integer.parse(count)],
        n >= refusal_limit(rest, limits) do
      %{
        key: "checkhost:refused:" <> host,
        person: true,
        cause:
          "the check host #{host} refused the loop's probe #{n} times in a row (#{class}), the first at #{first}; fix: #{checkhost_fix(class, host)}",
        evidence: file,
        act: "the next probe of #{host} that succeeds resolves this alert"
      }
    end
  end

  # `forward-host.txt` (`deployment/FR-9180`): "REPO COUNT SINCE URL", a forward target the collector found past its bound.
  defp forwards(files) do
    for {file, [repo, count, since, url]} <- rows(files, "forward-"),
        {_, ""} <- [Integer.parse(count)],
        {epoch, ""} <- [Integer.parse(since)],
        {:ok, first} <- [DateTime.from_unix(epoch)] do
      %{
        key: "forward:refused:#{repo}:#{url}",
        person: true,
        cause:
          "the forward of #{repo} to #{url} was refused #{count} times in a row since " <>
            "#{DateTime.to_iso8601(first)}; the target falls behind its primary",
        evidence: "#{file}; the forward.log of the #{repo} mirror",
        act:
          "read the newest lines for #{url} in the #{repo} mirror's forward.log and fix what the target " <>
            "refuses; the next forward that lands resolves this alert"
      }
    end
  end

  # `fallback-host.txt` rows "ACCOUNT TIME DIR build:refused:HOST CLASS" of the last hour: `lagrange-mix` found HOST
  # refusing its key (`coding-loop/FR-2253`). The first row raises the alert, without waiting for three probes.
  defp refused(files, now) do
    since = DateTime.to_unix(now) - 3600

    for {file, [_account, time, _dir, "build:refused:" <> host, class]} <- refused_rows(files),
        {:ok, at, _} <- [DateTime.from_iso8601(time)],
        DateTime.to_unix(at) >= since do
      %{
        key: "checkhost:refused:" <> host,
        person: true,
        cause:
          "lagrange-mix found the check host #{host} refusing this host's key (#{class}) at #{time}; fix: #{checkhost_fix(class, host)}",
        evidence: file,
        act: "the first hour without a refusal row resolves this alert"
      }
    end
    |> Enum.uniq_by(& &1.key)
  end

  defp refused_rows(files) do
    for file <- files,
        String.starts_with?(Path.basename(file), "fallback-"),
        line <- file |> File.read!() |> String.split("\n", trim: true),
        row = String.split(line, " ", parts: 5),
        match?([_, _, _, "build:refused:" <> _, _], row),
        do: {file, row}
  end

  defp refusal_limit([limit | _], limits) do
    case Integer.parse(limit) do
      {n, ""} when n > 0 -> n
      _ -> limits[:checkhost_refusals]
    end
  end

  defp refusal_limit([], limits), do: limits[:checkhost_refusals]

  defp checkhost_fix("publickey", host),
    do:
      "authorize the loop's fleet key on #{host} (its authorized_keys) or drop #{host} from the loop row's `checks`"

  defp checkhost_fix("host-key", host),
    do: "replace the loop host's known_hosts line for #{host} after checking its new host key"

  defp checkhost_fix("timeout", host),
    do: "check that #{host} is up and that its ssh port answers from the loop host"

  defp checkhost_fix("unreachable", host),
    do: "check the route and the firewall from the loop host to #{host}, port 22"

  defp checkhost_fix(_class, host),
    do: "run `ssh -o BatchMode=yes #{host} true` as the loop account and read its error"

  # `slow-host.txt` (`deployment/FR-2637`): "KIND DETAIL", a probe service whose last run is past its bound, or
  # `pass` for a pass that ended other than success.
  defp slow(files) do
    for {file, [kind | rest]} <- rows(files, "slow-") do
      %{
        key: "health:slow:" <> kind,
        cause: "the health #{kind} is late: #{Enum.join(rest, " ")}",
        evidence: file,
        act: "read the journal of lagrange-health#{if kind != "pass", do: "-" <> kind}.service"
      }
    end
  end

  defp unread(files) do
    hosts = for f <- files, "checkhost-" <> host <- [Path.basename(f, ".txt")], do: host

    for file <- files,
        "unread-" <> scope <- [Path.basename(file, ".txt")],
        scope not in hosts do
      %{
        key: "health:unread:" <> scope,
        cause: "the units of #{scope} cannot be read: #{String.trim(File.read!(file))}",
        evidence: file,
        act: "check that the user manager of #{scope} runs (loginctl enable-linger #{scope})"
      }
    end
  end

  defp failed(files) do
    for file <- files,
        "failed-" <> scope <- [Path.basename(file, ".txt")],
        {family, names} <- failed_units(file),
        do: unit_finding(scope, family, names, file, last_lines(file))
  end

  # `lasterr-SCOPE.txt` (`coding-loop/FR-1965`): UNIT, a tab and the last line of the unit's log file.
  defp last_lines(file) do
    scope = file |> Path.basename(".txt") |> String.replace_prefix("failed-", "")

    case File.read(Path.join(Path.dirname(file), "lasterr-" <> scope <> ".txt")) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            [unit, last] <- [String.split(line, "\t", parts: 2)],
            into: %{},
            do: {unit, last}

      _ ->
        %{}
    end
  end

  defp last_line(names, last) do
    case Enum.find_value(names, fn name -> last[name] && {name, last[name]} end) do
      {name, line} -> "; last line of #{name}: #{line}"
      nil -> ""
    end
  end

  # `coding-loop/FR-1962`: a loop unit that restarted more than `restarts_15min` times in
  # the last 15 min, with its last error line (`restarts-ACCOUNT.txt`); a system lagrange or
  # serve unit likewise (`restarts-system.txt`, `deployment/FR-2629`).
  defp restarts(files, limits) do
    for file <- files,
        "restarts-" <> scope <- [Path.basename(file, ".txt")],
        line <- String.split(File.read!(file), "\n", trim: true),
        [unit, count | rest] <- [String.split(line, " ", parts: 3)],
        {n, ""} <- [Integer.parse(count)],
        n > limits[:restarts_15min] do
      error = Enum.join(rest)

      %{
        key: "restarts:#{scope}:#{unit}",
        cause: "#{unit} of #{scope} restarted #{n} times in 15 min; last error: #{error}",
        evidence: file,
        act: "read #{journal(scope, unit)}, fix the cause; the unit keeps restarting until then"
      }
    end
  end

  # `deployment/FR-2629`: a system unit's journal is read without `--user`.
  defp journal("system", unit), do: "`journalctl -u #{unit}`"
  defp journal(scope, unit), do: "`journalctl --user -u #{unit}` (as #{scope})"

  defp timers(files, now, limits) do
    for file <- files,
        "timers-" <> scope <- [Path.basename(file, ".txt")],
        finding <- missed(file, scope, now, limits),
        do: finding
  end

  defp failed_units(file) do
    file
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&(&1 |> String.split() |> List.first()))
    |> Enum.reject(&is_nil/1)
    |> Enum.group_by(&family/1)
    |> Enum.sort()
  end

  @doc "The families of the failed units `file` lists, or `nil` when it cannot be read."
  @spec failed_families(Path.t() | nil) :: [String.t()] | nil
  def failed_families(file) do
    if is_binary(file) and File.regular?(file), do: Enum.map(failed_units(file), &elem(&1, 0))
  end

  # A transient unit's run suffix (`lagrange-answer-41b6b63d.service`, the
  # `run-r0f28….scope` systemd-run names itself) and a login's `session-N.scope`
  # fold into their family; every other unit is its own.
  defp family(name) do
    case Regex.run(~r/^(session)-\d+\.scope$/, name) ||
           Regex.run(~r/^(.+?)-r?[0-9a-f]{8,}[^.]*\.[a-z]+$/, name) do
      [_, family] -> family
      nil -> name
    end
  end

  defp unit_finding(scope, family, names, file, last) do
    {journal, reset} =
      if scope == "system",
        do: {"journalctl -u", "systemctl reset-failed"},
        else:
          {"journalctl --user -u (as #{scope})", "systemctl --user reset-failed (as #{scope})"}

    count = if length(names) == 1, do: "1 failed unit", else: "#{length(names)} failed units"

    %{
      key: "unit:#{scope}:#{family}",
      cause:
        "#{count} of #{scope}: #{names |> Enum.take(3) |> Enum.join(", ")}#{last_line(names, last)}",
      evidence: file,
      act: "read `#{journal} #{hd(names)}`, fix the cause, then `#{reset} #{family}*`"
    }
  end

  defp missed(file, scope, now, limits) do
    for block <- file |> File.read!() |> String.split(~r/\n\s*\n/, trim: true),
        fields = fields(block),
        id = fields["Id"],
        is_binary(id),
        last = utc(fields["LastTriggerUSec"]),
        last != nil,
        period = period(fields, last),
        is_integer(period) and period > 0,
        DateTime.diff(now, last) > limits[:timer_periods] * period do
      late = "over #{limits[:timer_periods]} periods of #{period} s ago"
      {cause, act} = lateness(fields["SubState"], id, iso(last), late)
      %{key: "timer:#{scope}:#{id}", cause: cause, evidence: file, act: act}
    end
  end

  # A timer is `running` while the service it started runs.
  defp lateness("running", id, last, late),
    do:
      {"the pass #{id} started at #{last}, #{late}, still runs: it is slower than its period",
       "read the journal of its service for the step it stands in; the timer needs no restart"}

  defp lateness(_state, id, last, late),
    do:
      {"#{id} last ran at #{last}, #{late}",
       "read `systemctl list-timers` and the journal of its service, then restart #{id}"}

  defp fields(block) do
    for line <- String.split(block, "\n", trim: true),
        [k, v] <- [String.split(String.trim(line), "=", parts: 2)],
        reduce: %{} do
      acc -> Map.update(acc, k, v, &(&1 <> "\n" <> v))
    end
  end

  defp period(fields, last) do
    active = Regex.run(~r/OnUnitActiveUSec=([^;}]+)/, fields["TimersMonotonic"] || "")
    next = utc(fields["NextElapseUSecRealtime"])

    cond do
      active -> span(Enum.at(active, 1))
      next -> DateTime.diff(next, last)
      true -> nil
    end
  end

  @units %{
    "us" => 1.0e-6,
    "ms" => 1.0e-3,
    "s" => 1,
    "min" => 60,
    "h" => 3600,
    "d" => 86_400,
    "w" => 604_800
  }

  defp span(text) do
    parts = Regex.scan(~r/(\d+(?:\.\d+)?)\s*(us|ms|min|s|h|d|w)\b/, text)

    if parts != [] do
      parts
      |> Enum.map(fn [_, n, unit] -> elem(Float.parse(n), 0) * @units[unit] end)
      |> Enum.sum()
      |> round()
    end
  end

  defp utc(nil), do: nil

  defp utc(text) do
    with [_, day, time] <- Regex.run(~r/(\d{4}-\d\d-\d\d) (\d\d:\d\d:\d\d) UTC/, text),
         {:ok, at, _} <- DateTime.from_iso8601("#{day}T#{time}Z") do
      at
    else
      _ -> nil
    end
  end

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
