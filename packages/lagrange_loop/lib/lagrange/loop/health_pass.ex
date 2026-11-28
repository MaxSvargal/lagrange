defmodule Lagrange.Loop.HealthPass do
  @moduledoc """
  The loop host's health pass (`coding-loop/FR-1616`): the steward's last
  results, the failed system units and the loop accounts' failed user units,
  each watch's last tick, the runs that wait on an ask, and the timers that
  missed their periods. Each finding is one `alert` item for the orchestrator
  kept under the repository's name, sent through `on_wait` once and closed with
  a `resolved` event when its check passes again (`coding-loop/FR-1617`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{Causes, Config, Inbox}
  alias Lagrange.Loop.Steward.{Audit, Repository}
  alias Lagrange.Loop.Store.{Event, Setting, TaskRun}

  @limits [
    steward_failures: 5,
    steward_success_hours: 24,
    tick_periods: 3,
    ask_minutes: 30,
    timer_periods: 2,
    units_age_s: 600
  ]
  @tick "watch_tick:"
  @prefix "alert:"

  @type finding :: %{key: String.t(), cause: String.t(), evidence: String.t(), act: String.t()}

  @doc "The thresholds of the checks, each overridable by `opts[:limits]`."
  @spec limits() :: keyword()
  def limits, do: @limits

  @doc "The name the alert items of `root` are kept under: its repository's."
  @spec repository(Path.t()) :: String.t()
  def repository(root), do: Repository.name(root)

  @doc """
  One pass: the findings of `findings/1` as alert items of `root`'s repository.
  The keys of the items it opened and of those it resolved, and the findings.
  """
  @spec run(Path.t(), keyword()) :: %{
          findings: [finding()],
          opened: [String.t()],
          resolved: [String.t()]
        }
  def run(root, opts \\ []) do
    findings = findings(opts)
    repo = repository(root)
    config = Keyword.get_lazy(opts, :config, fn -> Config.load(root) end)
    open = for i <- Inbox.rows(repo), i.kind == "alert", into: %{}, do: {i.key, i}

    opened =
      for f <- findings, key = @prefix <> f.key, reduce: [] do
        acc ->
          reason = "#{f.cause}; act: #{f.act}"

          if Map.has_key?(open, key) do
            Inbox.revise(repo, key, reason)
            acc
          else
            Inbox.open(repo, %{
              kind: "alert",
              addressee: "orchestrator",
              reason: reason,
              evidence: f.evidence,
              key: key,
              data: %{"key" => f.key, "act" => f.act}
            })

            Inbox.notify(root, config, %{
              "kind" => "alert",
              "key" => f.key,
              "reason" => reason,
              "evidence" => f.evidence
            })

            [key | acc]
          end
      end

    keep = MapSet.new(findings, &(@prefix <> &1.key))

    resolved =
      for {key, item} <- open, not MapSet.member?(keep, key) do
        Ash.update!(item, %{}, action: :close)

        Ash.create!(
          Event,
          %{
            repo_root: repo,
            kind: "resolved",
            data: %{"key" => key, "opened" => DateTime.to_iso8601(item.inserted_at)}
          },
          action: :record
        )

        key
      end

    %{findings: findings, opened: Enum.reverse(opened), resolved: Enum.sort(resolved)}
  end

  @doc """
  The findings of every check. Options: `:log` (the steward's decision log,
  default its host path), `:units` (the directory the units collector writes,
  `nil` for none), `:now` and `:limits`.
  """
  @spec findings(keyword()) :: [finding()]
  def findings(opts) do
    now = opts[:now] || DateTime.utc_now()
    limits = Keyword.merge(@limits, opts[:limits] || [])
    log = Keyword.get(opts, :log) || Audit.path([])

    steward(log, now, limits) ++
      units(opts[:units], now, limits) ++ ticks(now, limits) ++ asks(now, limits)
  end

  @doc "Records that the watch of `root`, ticking every `interval` seconds, ticked at `at`."
  @spec ticked(Path.t(), pos_integer(), DateTime.t()) :: :ok
  def ticked(root, interval, at \\ DateTime.utc_now()) do
    value = JSON.encode!(%{"at" => DateTime.to_iso8601(at), "interval" => interval})
    Ash.create!(Setting, %{key: @tick <> root, value: value}, action: :put)
    :ok
  end

  # The steward: a streak of failed results at the end of its log, and no
  # success for `steward_success_hours` while it kept acting.
  defp steward(log, now, limits) do
    case File.read(log) do
      {:ok, text} ->
        results = results(text)
        streak(results, log, limits) ++ drought(results, log, now, limits)

      {:error, :enoent} ->
        []

      {:error, reason} ->
        [
          %{
            key: "steward:unread",
            cause: "the steward's decision log cannot be read: #{:file.format_error(reason)}",
            evidence: log,
            act: "give the health pass's account read access to the log"
          }
        ]
    end
  end

  defp results(text) do
    for line <- String.split(text, "\n"),
        [at, _, _, "result " <> what | _] <- [String.split(line, "\t")],
        {:ok, time, _} <- [DateTime.from_iso8601(at)],
        [_action, outcome] <- [String.split(what, ": ", parts: 2)] do
      {time, outcome}
    end
  end

  defp streak(results, log, limits) do
    failed =
      results
      |> Enum.reverse()
      |> Enum.take_while(fn {_, outcome} -> String.starts_with?(outcome, "failed:") end)

    n = length(failed)

    if n >= limits[:steward_failures] do
      [{last_at, last} | _] = failed
      {first_at, _} = List.last(failed)

      [
        %{
          key: "steward:failing",
          cause:
            "the steward's last #{n} results failed, #{iso(first_at)} to #{iso(last_at)}; " <>
              "last: #{String.slice(last, 0, 200)}",
          evidence: log,
          act:
            "fix what the last result names on the host, or `mix lagrange.loop pause --steward` until it is fixed"
        }
      ]
    else
      []
    end
  end

  defp drought(results, log, now, limits) do
    oks = for {t, "ok:" <> _} <- results, do: t
    last_ok = List.last(oks)

    since =
      if last_ok,
        do: Enum.filter(results, fn {t, _} -> DateTime.after?(t, last_ok) end),
        else: results

    hours = limits[:steward_success_hours]

    with [{first, _} | _] <- since,
         true <- DateTime.diff(now, last_ok || first) >= hours * 3600 do
      [
        %{
          key: "steward:no_success",
          cause:
            "no steward action succeeded since #{if last_ok, do: iso(last_ok), else: "the log's first result at " <> iso(first)}; " <>
              "#{length(since)} results since, none ok",
          evidence: log,
          act: "read the steward's last results in the log and fix their cause"
        }
      ]
    else
      _ -> []
    end
  end

  # The collector's files: `failed-SCOPE.txt` (`systemctl list-units --failed
  # --plain --no-legend`) and `timers-SCOPE.txt` (`systemctl show` of the
  # timers, in UTC); SCOPE is `system` or a loop account.
  defp units(nil, _now, _limits), do: []

  defp units(dir, now, limits) do
    files = Path.wildcard(Path.join(dir, "*.txt"))
    newest = files |> Enum.map(&File.stat!(&1, time: :posix).mtime) |> Enum.max(fn -> nil end)

    stale =
      if is_nil(newest) or DateTime.to_unix(now) - newest > limits[:units_age_s] do
        [
          %{
            key: "health:units",
            cause:
              "the units collector wrote nothing in #{dir} for over #{limits[:units_age_s]} s",
            evidence: dir,
            act: "read the journal of the health service's collector step and start it again"
          }
        ]
      else
        []
      end

    failed =
      for file <- files,
          "failed-" <> scope <- [Path.basename(file, ".txt")],
          {family, names} <- failed_units(file),
          do: unit_finding(scope, family, names, file)

    timers =
      for file <- files,
          "timers-" <> scope <- [Path.basename(file, ".txt")],
          finding <- missed(file, scope, now, limits),
          do: finding

    unread =
      for file <- files, "unread-" <> scope <- [Path.basename(file, ".txt")] do
        %{
          key: "health:unread:" <> scope,
          cause: "the units of #{scope} cannot be read: #{String.trim(File.read!(file))}",
          evidence: file,
          act: "check that the user manager of #{scope} runs (loginctl enable-linger #{scope})"
        }
      end

    stale ++ unread ++ failed ++ timers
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

  # A transient unit's run suffix (`lagrange-answer-41b6b63d.service`) folds
  # into its family; every other unit is its own.
  defp family(name) do
    case Regex.run(~r/^(.+?)-[0-9a-f]{8,}[^.]*\.[a-z]+$/, name) do
      [_, family] -> family
      nil -> name
    end
  end

  defp unit_finding(scope, family, names, file) do
    {journal, reset} =
      if scope == "system",
        do: {"journalctl -u", "systemctl reset-failed"},
        else:
          {"journalctl --user -u (as #{scope})", "systemctl --user reset-failed (as #{scope})"}

    count = if length(names) == 1, do: "1 failed unit", else: "#{length(names)} failed units"

    %{
      key: "unit:#{scope}:#{family}",
      cause: "#{count} of #{scope}: #{names |> Enum.take(3) |> Enum.join(", ")}",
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
      %{
        key: "timer:#{scope}:#{id}",
        cause:
          "#{id} last ran at #{iso(last)}, over #{limits[:timer_periods]} periods of #{period} s ago",
        evidence: file,
        act: "read `systemctl list-timers` and the journal of its service, then restart #{id}"
      }
    end
  end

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

  defp ticks(now, limits) do
    for %{key: @tick <> root, value: value} <- Ash.read!(Setting),
        {:ok, %{"at" => at, "interval" => interval}} <- [JSON.decode(value)],
        {:ok, time, _} <- [DateTime.from_iso8601(at)],
        DateTime.diff(now, time) > limits[:tick_periods] * interval do
      %{
        key: "watch:" <> root,
        cause:
          "the watch of #{root} last ticked at #{at}, over #{limits[:tick_periods]} periods of #{interval} s ago",
        evidence: "loop database settings row #{@tick}#{root}",
        act: "read the watch unit's journal and start the watch of #{root} again"
      }
    end
  end

  # The runs that wait on an unanswered ask past `ask_minutes`, one finding per
  # repository root, aged from their newest `waiting` verdict.
  defp asks(now, limits) do
    roots =
      TaskRun
      |> Ash.Query.filter(state == :waiting)
      |> Ash.read!()
      |> Enum.map(& &1.repo_root)
      |> Enum.uniq()

    for root <- Enum.sort(roots),
        runs = Causes.open(root),
        runs != [],
        parked = parked(root, runs),
        old = Enum.filter(runs, &(DateTime.diff(now, parked[&1.id]) >= limits[:ask_minutes] * 60)),
        old != [] do
      oldest = Enum.min_by(old, &parked[&1.id], DateTime)

      %{
        key: "asks:" <> root,
        cause:
          "#{length(old)} runs wait on an ask over #{limits[:ask_minutes]} min in #{root}; oldest " <>
            "#{String.slice(oldest.id, 0, 8)} #{oldest.change} #{oldest.task} since #{iso(parked[oldest.id])}",
        evidence: "mix lagrange.loop inbox (in #{root})",
        act: "answer or decide the asks, or put their shape in the steward's policy"
      }
    end
  end

  defp parked(root, runs) do
    ids = Enum.map(runs, & &1.id)

    verdicts =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind == "verdict" and task_run_id in ^ids and
          fragment("?->>'verdict'", data) == "waiting"
      )
      |> Ash.read!()
      |> Map.new(&{&1.task_run_id, &1.inserted_at})

    Map.new(runs, &{&1.id, Map.get(verdicts, &1.id, &1.inserted_at)})
  end

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
