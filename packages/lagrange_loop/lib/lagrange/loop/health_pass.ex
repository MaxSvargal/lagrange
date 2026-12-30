defmodule Lagrange.Loop.HealthPass do
  @moduledoc """
  The loop host's health pass (`coding-loop/FR-1616`): the steward's last
  results, the failed system units and the loop accounts' failed user units,
  each watch's last tick, its slow ticks (`coding-loop/FR-2156`), the runs that wait on an ask,
  the decided answers no delivery took (`coding-loop/FR-2155`), the timers that
  missed their periods, the pool accounts with no sign-in or a spent usage
  limit (`coding-loop/FR-1658`), the paths under their disk floor
  (`coding-loop/FR-1659`), the lane-gate seats over their size or garbage bound
  (`coding-loop/FR-2242`), the CPU time the provider takes
  (`coding-loop/FR-12422`), the launches deferred by an account window
  (`coding-loop/FR-1878`) and the agent-waste findings
  (`coding-loop/FR-1668`), the token alerts and the daily token row
  (`coding-loop/FR-2110`, `coding-loop/FR-2111`), the hourly canary (`coding-loop/FR-1913`), the
  host SLOs (`coding-loop/FR-1914`), the deployed Lagrange commits that
  lag green (`coding-loop/FR-1915`), a green that stays behind main or two
  red nightly proofs in a row (`coding-loop/FR-1648`), a red record of
  `main` (`coding-loop/FR-1968`), a red main whose repair is late or failed twice
  (`coding-loop/FR-2232`), gate runs that keep failing for one reason
  (`coding-loop/FR-12242`) and the agent session share of each
  workload (`coding-loop/FR-1955`), a direction open past a vitals window with no answer (`coding-loop/FR-2053`),
  the debts that end within their notice days, each with a direction to pay it (`coding-loop/FR-2240`), a reverted
  tuning (`coding-loop/FR-2192`) and a missed daily or weekly review (`coding-loop/FR-1906`, `coding-loop/FR-1907`). Each finding is one `alert` item for the orchestrator
  kept under the repository's name, sent through `on_wait` once and closed with
  a `resolved` event when its check passes again (`coding-loop/FR-1617`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{
    AccountState,
    AgentShare,
    AskStream,
    Causes,
    Config,
    GateWait,
    Inbox,
    Invariants,
    LaunchWindow,
    Sessions,
    Tokens,
    Unpushed,
    Waste,
    Weights
  }

  alias Lagrange.Loop.HealthPass.{
    BareCheckout,
    Canary,
    Delivery,
    Endings,
    GateEnv,
    Green,
    Idle,
    LandedDraft,
    LoopCheckout,
    MainRed,
    MainRepair,
    RepeatedRed,
    SeatDisk,
    Reviews,
    Slo,
    Steal,
    Trainq,
    Units
  }

  alias Lagrange.Loop.Stand.Tuning
  alias Lagrange.Loop.Steward.{Audit, Repository}
  alias Lagrange.Loop.Store.{Event, Hold, Item, Loop, Setting, TaskRun}

  @limits [
    steward_failures: 5,
    steward_success_hours: 24,
    tick_periods: 3,
    ask_minutes: 30,
    undelivered_minutes: 15,
    slow_ticks: 3,
    tick_budget_seconds: 30,
    timer_periods: 2,
    units_age_s: 600,
    restarts_15min: 3,
    idle_agents: 3,
    idle_minutes: 15,
    trainq_idle_minutes: 30,
    trainq_red_minutes: 60,
    trainq_red_hours: 24,
    disk_free_percent: 10,
    seat_max_gb: 20,
    seat_garbage_mb: 1024,
    steal_percent: 15,
    steal_minutes: 60,
    delivery_lag_hours: 2,
    stamp_lag_hours: 1,
    killall_units: 10,
    gate_env_day: 3,
    green_age_hours: 24,
    green_reds: 2,
    checkhost_refusals: 3,
    same_reds: 3
  ]
  @tick "watch_tick:"
  @prefix "alert:"
  @source "/etc/lagrange/lagrange-source"

  @type tick :: {non_neg_integer(), [{String.t(), non_neg_integer()}]}
  @type finding :: %{
          required(:key) => String.t(),
          required(:cause) => String.t(),
          required(:evidence) => String.t(),
          required(:act) => String.t(),
          optional(:check) => atom()
        }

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
    config = Keyword.get_lazy(opts, :config, fn -> Config.load(root) end)
    opts = Keyword.put_new_lazy(opts, :gate_env, fn -> Gatehouse.EnvClass.path(root) end)
    repo = repository(root)

    findings =
      findings(Keyword.put(opts, :config, config)) ++
        check(
          :invariants,
          fn ->
            invariants =
              Keyword.merge(Keyword.put_new(opts, :checks, checks(opts)), probes(root, opts))

            Invariants.findings(repo, invariants)
          end,
          opts[:fault]
        ) ++ check(:unpushed, fn -> unpushed(root, opts[:now]) end, opts[:fault])

    open =
      for i <- Inbox.rows(repo),
          i.kind == "alert",
          String.starts_with?(i.key || "", @prefix),
          into: %{},
          do: {i.key, i}

    opened = for f <- findings, key = @prefix <> f.key, kept(repo, open, key, f), do: key
    Inbox.seen_all(for f <- findings, item = open[@prefix <> f.key], do: item.id)
    Enum.each(opened, &notify(root, config, &1, findings))
    new = Enum.filter(findings, &((@prefix <> &1.key) in opened))
    channel = opts[:channel] || Invariants.channel(opts[:units])
    Invariants.route(repo, new, opts[:now] || DateTime.utc_now(), channel)
    Endings.tasks(root, findings)
    keep = MapSet.new(findings, &(@prefix <> &1.key))
    raised = for %{key: "health-check:" <> check} <- findings, do: check

    resolved =
      for {key, item} <- open,
          not MapSet.member?(keep, key),
          answered?(item, raised),
          do: resolve(repo, item)

    Tokens.daily(repo, opts[:now] || DateTime.utc_now())
    Inbox.expire(opts[:now] || DateTime.utc_now())
    Inbox.clear(root)
    %{findings: findings, opened: opened, resolved: Enum.sort(resolved)}
  end

  # `coding-loop/FR-1507`: the item of each repository whose landings stay local.
  defp unpushed(root, now) do
    for root <- Enum.uniq([root | watched()]), File.dir?(root) do
      base = root |> Gatehouse.Base.ref() |> String.replace_prefix("origin/", "")
      Unpushed.sync(root, Config.load(root), base, now || DateTime.utc_now())
    end

    []
  end

  @doc """
  The open alerts of `root`'s repository as the block `status` opens with
  (`coding-loop/FR-1617`), one line each with its evidence, or `""`.
  """
  @spec alerts(Path.t()) :: String.t()
  def alerts(root) do
    case for(i <- Inbox.items(root), i.kind == "alert", do: i) do
      [] ->
        ""

      open ->
        lines = for i <- open, do: "- #{i.data["key"] || i.key}: #{i.reason} (#{i.evidence})\n"
        "Alerts (#{length(open)} open):\n" <> Enum.join(lines) <> "\n"
    end
  end

  # Revises the open item of `key` when its reason differs, or opens it: true when it is new.
  defp kept(repo, open, key, f) do
    reason = reason(f)

    case open[key] do
      %{reason: ^reason} ->
        false

      %{} = item ->
        Ash.update!(item, %{reason: reason}, action: :revise)
        false

      nil ->
        Inbox.open(repo, %{
          kind: "alert",
          addressee: "orchestrator",
          reason: reason,
          evidence: f.evidence,
          key: key,
          data: %{"key" => f.key, "act" => f.act, "check" => to_string(f.check)}
        })

        true
    end
  end

  # `coding-loop/FR-10325`: a check that raised says nothing of what it found before,
  # so its items stay open, as do those that name no check while any check raised.
  defp answered?(_item, []), do: true
  defp answered?(%{key: @prefix <> "health-check:" <> _}, _raised), do: true

  defp answered?(%{data: data}, raised),
    do: is_binary(data["check"]) and data["check"] not in raised

  defp reason(f), do: "#{f.cause}; act: #{f.act}"

  defp notify(root, config, key, findings) do
    f = Enum.find(findings, &(@prefix <> &1.key == key))

    Inbox.notify(root, config, %{
      "kind" => "alert",
      "key" => f.key,
      "reason" => reason(f),
      "evidence" => f.evidence
    })
  end

  defp resolve(repo, item) do
    Ash.update!(item, %{}, action: :close)

    Ash.create!(
      Event,
      %{
        repo_root: repo,
        kind: "resolved",
        data: %{"key" => item.key, "opened" => DateTime.to_iso8601(item.inserted_at)}
      },
      action: :record
    )

    item.key
  end

  @doc """
  The findings of every check. Options: `:log` (the steward's decision log,
  default its host path), `:units` (the directory the units collector writes,
  `nil` for none), `:disk` (the paths whose free space the disk floor
  checks, `coding-loop/FR-1659`), `:df` (the reader of a path's free and
  total bytes), `:canary` (`{checkout, mirror}` of the canary repository,
  `nil` for none), `:slo` (true to check the host SLOs), `:heartbeat` (`{path, host}` of
  a collector heartbeat to check, `coding-loop/FR-1956`), `:delivery` (the
  Lagrange checkout whose green the deployed commits are held to, `nil` for
  no delivery check), `:stamps` (the gate stamps held to the pin of
  `health: [host_repo:]`, `Delivery.stamps/5`, `nil` for none), `:main` (the checkout whose land queue's record of
  `main` is checked, `coding-loop/FR-1968`, and whose drafts are checked for
  landed tests, `coding-loop/FR-2052`; `nil` for none), `:source` (the
  host's source record), `:agent_share` (the options of
  `Lagrange.Loop.AgentShare.share/1`, over `loop: [agent_share:]`; `nil` for
  no share check), `:gate_env` (the gates' environment class stream, `nil`
  for none, `testing/FR-1615`), `:mirrors` (the bare mirrors whose green
  `coding-loop/FR-1648` holds to main), `:verdicts` (the host verdict
  stream, default `AskStream.path/0`, `nil` for none), `:endings` (the options of
  `Gatehouse.Endings.near/3` for the `:main` checkout), `:reviews` (the reviews directory whose newest reports
  `coding-loop/FR-1906` and `coding-loop/FR-1907` hold to their age, `nil` for none), `:now` and `:limits`.
  """
  @spec findings(keyword()) :: [finding()]
  def findings(opts) do
    now = opts[:now] || DateTime.utc_now()
    limits = Keyword.merge(@limits, opts[:limits] || [])
    log = Keyword.get(opts, :log) || Audit.path([])
    config = opts[:config] || []
    units = opts[:units]
    main = opts[:main]

    [
      sessions: fn -> Sessions.health(now, config, opts[:sessions] || []) end,
      steward: fn -> steward(log, now, limits) end,
      units: fn -> Units.findings(units, now, limits) end,
      trainq: fn -> Trainq.findings(units, now, limits) end,
      seat_disk: fn -> SeatDisk.findings(units, limits) end,
      steal: fn -> Steal.findings(units, now, limits) end,
      bare_checkout: fn -> BareCheckout.findings(units) end,
      loop_checkout: fn -> LoopCheckout.findings(units) end,
      idle: fn -> idle(units, now, limits) end,
      ticks: fn -> ticks(now, limits) end,
      slow: fn -> slow(limits) end,
      asks: fn -> asks(now, limits) end,
      undelivered: fn -> undelivered(now, limits) end,
      directions: fn -> directions(now, config) end,
      accounts: &accounts/0,
      launch_window: fn -> LaunchWindow.findings(now) end,
      disk: fn -> disk(opts[:disk] || [], opts[:df] || (&df/1), limits) end,
      waste: fn -> Waste.findings(now: now, limits: limits) end,
      tokens: fn -> Tokens.findings(now: now, limits: limits) end,
      canary: fn -> Canary.findings(opts[:canary], log, now) end,
      slo: fn -> if(opts[:slo], do: Slo.findings(log, now), else: []) end,
      gate_env: fn -> GateEnv.findings(opts[:gate_env], now, limits) end,
      delivery: fn ->
        Delivery.findings(opts[:delivery], opts[:source] || @source, watched(), now, limits)
      end,
      stamps: fn ->
        stamps = Keyword.put(opts[:stamps] || [], :repo, config[:health][:host_repo])
        Delivery.stamps(opts[:delivery], opts[:source] || @source, stamps, now, limits)
      end,
      green_behind: fn -> Green.behind(opts[:mirrors] || [], now, limits) end,
      green_proofs: fn ->
        Green.proofs(Keyword.get_lazy(opts, :verdicts, &AskStream.path/0), limits)
      end,
      main_red: fn -> MainRed.findings(main) end,
      repeated_red: fn ->
        RepeatedRed.findings(Enum.uniq(watched() ++ List.wrap(main)), now, limits)
      end,
      main_repair: fn -> MainRepair.findings(now, config) end,
      landed_draft: fn -> LandedDraft.findings(main) end,
      endings: fn -> Endings.findings(main, now, opts[:endings] || []) end,
      agent_share: fn -> agent_share(opts[:agent_share], config, now) end,
      reviews: fn -> Reviews.findings(opts[:reviews], now) end,
      heartbeat: fn -> heartbeat(opts[:heartbeat], now) end,
      tunings: &tunings/0
    ]
    |> Enum.flat_map(fn {name, check} -> check(name, check, opts[:fault]) end)
  end

  # `coding-loop/FR-10325`: a check that raises is one critical finding naming it; the rest run.
  defp check(name, check, fault) do
    if fault == name, do: raise("injected fault in health check #{name}")
    for f <- check.(), do: Map.put(f, :check, name)
  rescue
    e ->
      [
        %{
          check: name,
          key: "health-check:#{name}",
          cause: "the health check #{name} raised: #{Exception.message(e)}",
          evidence: :error |> Exception.format(e, __STACKTRACE__) |> String.slice(0, 600),
          act: "fix the record or setting the error names; the other checks ran"
        }
      ]
  end

  defp tunings do
    Tuning.check()
    Tuning.findings()
  end

  # `coding-loop/FR-1958`: the lift checks a machine hold names.
  defp checks(opts) do
    limits = Keyword.merge(@limits, opts[:limits] || [])
    %{"disk_floor" => fn -> disk(opts[:disk] || [], opts[:df] || (&df/1), limits) == [] end}
  end

  # `coding-loop/FR-1959`, `coding-loop/FR-1960` I5 and I6: the inputs the invariant
  # checks read from the mirrors of `opts[:mirrors]`, the collector's directory, the
  # watches' last ticks, the live loops and the claims of `root`'s remote (FR-1957 I3),
  # each unless `opts` gives it.
  defp probes(root, opts) do
    units = opts[:units]

    [
      mains: fn -> Invariants.mains(opts[:mirrors] || []) end,
      seats: units && fn -> seats(units) end,
      slots: fn -> max(Lagrange.Loop.Limits.limit() - live_loops(), 0) end,
      runnable: &runnable/0,
      agents_builds: units && fn -> agents_builds(units) end,
      check_hosts: units && elem(Units.check_hosts(units), 0),
      claims: fn -> Lagrange.Loop.Claims.read(root) end,
      release: fn change, holder ->
        [claimant | _] = String.split(holder, " on ", parts: 2)
        Lagrange.Loop.Claims.release(root, change, claimant, true)
      end
    ]
    |> Enum.reject(fn {key, probe} -> is_nil(probe) or Keyword.has_key?(opts, key) end)
    |> Enum.map(fn
      {:mains, probe} -> {:mains, probe.()}
      kept -> kept
    end)
  end

  defp live_loops, do: Loop |> Ash.Query.filter(is_nil(outcome)) |> Ash.count!()

  defp seats(units) do
    for file <- Path.wildcard(Path.join(units, "seats-*.txt")),
        line <- file |> File.read!() |> String.split("\n", trim: true),
        ["free", _repo, count | _] <- [String.split(line)],
        {n, ""} <- [Integer.parse(count)],
        reduce: 0,
        do: (sum -> sum + n)
  end

  # None where this machine is itself a check host: a build is expected there.
  defp agents_builds(units) do
    for {_, false} <- [Units.check_hosts(units)],
        file <- Path.wildcard(Path.join(units, "builds-*.txt")),
        line <- file |> File.read!() |> String.split("\n", trim: true),
        String.starts_with?(line, "build "),
        do: line
  end

  # The changes the watches' last ticks could start but left waiting.
  defp runnable do
    for %{key: @tick <> _, value: value} <- Ash.read!(Setting),
        {:ok, %{"changes" => changes}} <- [JSON.decode(value)],
        is_list(changes),
        change <- changes,
        uniq: true,
        do: change
  end

  # `coding-loop/FR-1956`: the collector's heartbeat of another host, `{path, host}`.
  defp heartbeat(nil, _now), do: []
  defp heartbeat({path, host}, now), do: Invariants.heartbeat(path, host, now)

  @doc """
  Records that the watch of `root`, ticking every `interval` seconds, ticked at
  `at`, with the work it left, and the tick's length and hot frames as `tick`,
  kept for the last `slow_ticks` ticks (`coding-loop/FR-2156`).
  """
  @spec ticked(Path.t(), pos_integer(), DateTime.t(), map(), tick() | nil) :: :ok
  def ticked(root, interval, at \\ DateTime.utc_now(), work \\ %{}, tick \\ nil) do
    row = %{
      "at" => DateTime.to_iso8601(at),
      "interval" => interval,
      "ticks" => lengths(root, tick)
    }

    value = JSON.encode!(Map.merge(work, row))

    Ash.create!(Setting, %{key: @tick <> root, value: value}, action: :put)
    :ok
  end

  defp lengths(root, tick) do
    new = with {ms, hot} <- tick, do: %{"ms" => ms, "hot" => Map.new(hot)}
    last = tick_rows(Ash.Query.filter(Setting, key == ^(@tick <> root)))[root]["ticks"] || []
    Enum.take(last ++ List.wrap(new), -@limits[:slow_ticks])
  end

  # The watches' last tick rows by root; one that does not parse is absent.
  defp tick_rows(query \\ Setting) do
    for %{key: @tick <> root, value: value} <- Ash.read!(query),
        {:ok, %{"at" => at, "interval" => interval} = tick} <- [JSON.decode(value)],
        {:ok, time, _} <- [DateTime.from_iso8601(at)],
        into: %{},
        do: {root, Map.merge(tick, %{"time" => time, "interval" => interval})}
  end

  defp stale?(tick, now, limits),
    do: DateTime.diff(now, tick["time"]) > limits[:tick_periods] * tick["interval"]

  # The steward: a streak of failed results at the end of its log, and no
  # success for `steward_success_hours` while it kept acting.
  defp steward(log, now, limits) do
    case File.read(log) do
      {:ok, text} ->
        steward_text(text <> "\n" <> ledger_rows(), log, now, limits)

      {:error, :enoent} ->
        steward_text(ledger_rows(), log, now, limits)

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

  defp steward_text(text, log, now, limits) do
    results = results(text)
    streak(results, log, limits) ++ drought(results, log, now, limits) ++ checkouts(text, log)
  end

  defp ledger_rows do
    for %{data: %{"actor" => "steward"} = data} = entry <-
          Lagrange.Loop.Orchestrator.list(nil, kind: "decision"),
        into: "",
        do:
          "#{DateTime.to_iso8601(entry.inserted_at)}\tsteward\t#{data["repo"]}\t#{data["what"]}\n"
  end

  defp results(text) do
    for line <- String.split(text, "\n"),
        [at, _, _, "result " <> what | _] <- [String.split(line, "\t")],
        {:ok, time, _} <- [DateTime.from_iso8601(at)],
        [_action, outcome] <- [String.split(what, ": ", parts: 2)] do
      {time, outcome}
    end
  end

  # coding-loop/FR-620: a repository of the policy whose last checkout row failed has no pass.
  defp checkouts(text, log) do
    last =
      for line <- String.split(text, "\n"),
          [_, _, repo, "result checkout: " <> outcome | _] <- [String.split(line, "\t")],
          reduce: %{},
          do: (acc -> Map.put(acc, repo, outcome))

    for {repo, "failed: " <> why} <- Enum.sort(last) do
      %{
        key: "steward:checkout:" <> repo,
        cause: why,
        evidence: log,
        act:
          "give the steward a checkout of #{repo} beside its own (the loop_host role clones each " <>
            "repository its policy names), or drop #{repo}'s entries from the policy"
      }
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

  defp watched, do: for(%{key: @tick <> root} <- Ash.read!(Setting), do: root)

  defp idle(nil, _now, _limits), do: []

  defp idle(units, now, limits),
    do: Idle.findings(units, now, limits, work(units, now), refused?(now))

  # `coding-loop/FR-1947`: the work that waits, its top cause first: live loops held
  # on a turn wait or waiting for a check seat, the changes each watch could start, open asks, queued lanes.
  defp work(units, now) do
    live = Loop |> Ash.Query.filter(is_nil(outcome)) |> Ash.count!()

    held =
      for %{target: "load:" <> _, reason: reason} <-
            Hold |> Ash.Query.for_read(:active) |> Ash.read!(),
          live > 0,
          do: %{n: live, what: "live loops wait on a turn hold", cause: reason}

    ready =
      for %{key: @tick <> root, value: value} <- Ash.read!(Setting),
          {:ok, %{"ready" => n} = tick} <- [JSON.decode(value)],
          is_integer(n) and n > 0,
          do: %{
            n: n,
            what: "changes the watch of #{root} may start",
            cause: tick["cause"] || "none named"
          }

    asks =
      for root <-
            TaskRun
            |> Ash.Query.filter(state == :waiting)
            |> Ash.read!()
            |> Enum.map(& &1.repo_root)
            |> Enum.uniq(),
          n = length(Causes.open(root)),
          n > 0,
          do: %{n: n, what: "asks open in #{root}", cause: "asks wait on an answer"}

    queued =
      case Trainq.queued(units) do
        0 -> []
        n -> [%{n: n, what: "lane entries queued", cause: "queued lanes wait on a train"}]
      end

    seats =
      case Map.values(GateWait.open(now)) do
        [] ->
          []

        [wait | _] = waits ->
          [
            %{
              n: length(waits),
              what: "live loops wait for a check seat",
              cause: GateWait.said(wait, now)
            }
          ]
      end

    Enum.take(held, 1) ++
      seats ++
      Enum.sort_by(ready, & &1.n, :desc) ++ Enum.sort_by(asks, & &1.n, :desc) ++ queued
  end

  # A usage refusal placed in the last 15 min (`limit:` hold) makes an idle host expected.
  defp refused?(now) do
    since = DateTime.add(now, -15 * 60)

    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(like(target, "limit:%") and inserted_at > ^since)
    |> Ash.exists?()
  end

  defp ticks(now, limits) do
    for {root, tick} <- tick_rows(), stale?(tick, now, limits) do
      last =
        case List.last(tick["ticks"] || []) do
          nil -> ""
          entry -> "; its last tick took #{entry["ms"]} ms" <> hottest([entry])
        end

      %{
        key: "watch:" <> root,
        cause:
          "the watch of #{root} last ticked at #{tick["at"]}, over #{limits[:tick_periods]} " <>
            "periods of #{tick["interval"]} s ago" <> last,
        evidence: "loop database settings row #{@tick}#{root}",
        act: "read the watch unit's journal and start the watch of #{root} again"
      }
    end
  end

  # `coding-loop/FR-2156`: the last `slow_ticks` ticks each ran over their budget.
  defp slow(limits) do
    budget = limits[:tick_budget_seconds]

    for {root, %{"ticks" => ticks}} <- tick_rows(),
        length(ticks) >= limits[:slow_ticks],
        Enum.all?(ticks, &(&1["ms"] > budget * 1000)) do
      %{
        key: "watch:slow:" <> root,
        cause:
          "the last #{length(ticks)} ticks of the watch of #{root} took " <>
            Enum.map_join(ticks, ", ", &"#{&1["ms"]} ms") <>
            ", over the budget of #{budget} s" <> hottest(ticks),
        evidence: "loop database settings row #{@tick}#{root}",
        act: "profile the frame it names and make it cheaper, or move it off the tick"
      }
    end
  end

  # The frame with the highest share of any of `ticks`.
  defp hottest(ticks) do
    case Enum.flat_map(ticks, &Map.to_list(&1["hot"])) do
      [] ->
        ""

      frames ->
        {frame, share} = Enum.max_by(frames, &elem(&1, 1))
        "; hottest frame #{frame}=#{share}%"
    end
  end

  # `coding-loop/FR-2155`: the decided answers no delivery took, one finding per root.
  defp undelivered(now, limits) do
    minutes = limits[:undelivered_minutes]
    late = now |> DateTime.add(-minutes * 60) |> Lagrange.Loop.Delivery.undelivered()
    rows = if late == [], do: %{}, else: tick_rows()

    for {root, [{run, item} | _] = answers} <- Enum.group_by(late, &elem(&1, 0).repo_root) do
      {watch, act} = watch_of(root, rows[root], now, limits)

      %{
        key: "answer:undelivered:" <> root,
        cause:
          "#{length(answers)} answers wait over #{minutes} min for a delivery in #{root}; oldest " <>
            "#{String.slice(run.id, 0, 8)} #{run.change} #{run.task}, decided at " <>
            "#{iso(item.decided_at)}; #{watch}",
        evidence: "mix lagrange.loop inbox (in #{root})",
        act: act
      }
    end
  end

  defp watch_of(root, nil, _now, _limits),
    do:
      {"no watch has ticked for #{root}",
       "start a watch for #{root} and set `watch: true` on its repository row"}

  defp watch_of(root, tick, now, limits) do
    if stale?(tick, now, limits),
      do:
        {"the watch of #{root} last ticked at #{tick["at"]}",
         "read the watch unit's journal and start the watch of #{root} again"},
      else:
        {"a watch ticks for #{root}; its waiting work's cause is #{tick["cause"] || "none named"}",
         "fix the cause it names, or read why the watch holds the delivery in its journal"}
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

  defp directions(now, config) do
    minutes = get_in(config, [:vitals, :minutes]) || 60

    for item <- Item |> Ash.Query.filter(kind == "direction" and is_nil(closed_at)) |> Ash.read!(),
        open = div(DateTime.diff(now, item.inserted_at), 60),
        open >= minutes do
      repo = Repository.name(item.repo_root)

      %{
        key: "#{item.key}:#{repo}",
        cause:
          "#{item.key} to the #{repo} #{item.addressee} is open #{open} min with no answer: " <>
            item.data["decision"],
        evidence: "mix lagrange.loop direction list --open (in #{item.repo_root})",
        act: "close it with its evidence and the records read, or refuse it with a reason"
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

  # coding-loop/FR-1658: one alert per account with no sign-in, another per
  # account whose usage limit is spent.
  defp accounts do
    unsigned =
      for a <- AccountState.unsigned() do
        %{
          key: "account:no_sign_in:" <> a["dir"],
          cause:
            "the agent CLI account #{a["name"]} (#{a["dir"]}) has no sign-in: #{a["why"]}; " <>
              "the loop schedules no turn on it",
          evidence: "loop database settings row account.state:#{a["dir"]}, at #{a["at"]}",
          act: "sign it in as the loop's user with `#{a["login"]}`, or take it out of the pool"
        }
      end

    spent =
      for {dir, reason, until} <- AccountState.spent() do
        %{
          key: "account:quota:" <> dir,
          cause:
            "the usage limit of the agent CLI account #{dir} is spent (#{reason}); it resets at " <>
              "#{iso(until)} and the loop schedules no turn on it until then",
          evidence: "loop database hold limit:#{dir}",
          act: "nothing before #{iso(until)}; add an account to the pool if the wait is too long"
        }
      end

    unsigned ++ spent
  end

  # coding-loop/FR-1955: a foreign workload over its share of the agent
  # sessions, or loops under their reserved share; the settings of
  # `loop: [agent_share:]` under the pass's options.
  defp agent_share(nil, _config, _now), do: []

  defp agent_share(opts, config, now) do
    opts =
      Keyword.merge(config[:agent_share] || [], [now: now, weights: Weights.from(config)] ++ opts)

    opts |> AgentShare.share() |> AgentShare.alerts(opts)
  rescue
    e ->
      [
        %{
          key: "agent-share:pass",
          cause: "the agent share check raised: #{Exception.message(e)}",
          evidence: "agent CLI session records under the account homes",
          act: "fix the record or the setting the error names"
        }
      ]
  end

  # coding-loop/FR-1659: a path under its free-space floor.
  defp disk(paths, df, limits) do
    floor = limits[:disk_free_percent]

    for path <- paths,
        {:ok, free, total} <- [df.(path)],
        total > 0,
        percent = free * 100 / total,
        percent < floor do
      %{
        key: "disk:" <> path,
        cause:
          "#{path} has #{Float.round(percent, 1)}% free (#{div(free, 1_048_576)} MiB), under the " <>
            "floor of #{floor}%",
        evidence: "df -Pk #{path}",
        act:
          "run the worktree sweep (lagrange-worktree-sweep.service) and remove what it reports kept"
      }
    end
  end

  @doc "The free and total bytes of the file system of `path`, or `:error`."
  @spec df(Path.t()) :: {:ok, non_neg_integer(), non_neg_integer()} | :error
  def df(path) do
    case Lagrange.Loop.Spawn.cmd("df", ["-Pk", path], stderr_to_stdout: true, deadline: 60_000) do
      {out, 0} ->
        with [_header, line | _] <- String.split(out, "\n", trim: true),
             [_fs, total, _used, free | _] <- String.split(line),
             {total, ""} <- Integer.parse(total),
             {free, ""} <- Integer.parse(free) do
          {:ok, free * 1024, total * 1024}
        else
          _ -> :error
        end

      _ ->
        :error
    end
  end

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
end
