defmodule Lagrange.Loop.Watch do
  @moduledoc """
  The watch (`coding-loop/FR-015`, `coding-loop/FR-016`,
  `coding-loop/FR-017`, `coding-loop/FR-038`): each tick fetches the
  base, reads the change metadata at its commit through the product's
  dialect, and starts a loop for each approved, planned change whose
  dependencies are met (`verification/FR-1293`) and that no one else
  claims (`coding-loop/FR-241`), again from its branch when its loops were
  only orphaned (`coding-loop/FR-015`), again once per base commit when every
  task is ticked (`coding-loop/FR-269`), and a plan run for each change that needs
  a plan. Each tick also returns a task run left `running` with no process
  behind it (`Lagrange.Loop.Reap`, `coding-loop/FR-381`). Last, it hands the base head to the staging deploy
  (`Lagrange.Loop.Staging`, `coding-loop/FR-045`), and starts the dependency
  refresh for each new audit finding on the base (`Lagrange.Loop.DepsRefresh`,
  `coding-loop/FR-577`), and raises the pins the estate marks for raising
  (`Lagrange.Loop.PinWatch`, `coding-loop/FR-625`). A landing of the loop's
  own code moves the loop's checkout and unit onto it between turns
  (`Lagrange.Loop.CodeFollow`, `coding-loop/FR-966`). A base diverged from its
  upstream only by the runner's commits is healed in the tick
  (`coding-loop/FR-881`); any other is one person item (`coding-loop/FR-883`).
  With `systemd-run` on the
  path and the user manager answering, each loop runs in its own transient
  user unit and counts as live while the unit is active (`coding-loop/FR-262`).
  `decide/2` is the start rule, a pure
  function of the base's changes, the live loops and the holds; blast
  radius is in it only for a finished `critical` change, which waits on a person.
  It starts first, after priority, the changes the most open changes wait
  on, and a change takes the lowest priority of what waits on it
  (`rank/1`, `coding-loop/FR-492`). It starts up to the seat's target of running loops,
  which narrows under load and never stops a running loop (`coding-loop/FR-561`).
  """
  @moduledoc tier: :internal

  @answer_unit "lagrange-answer-"
  @staging_unit "lagrange-staging-"
  @after_landing_unit "lagrange-after-landing-"

  require Ash.Query
  require Logger

  alias Gatehouse.OpenSpec.{Escalation, Metadata, Roadmap, Tree}
  alias Gatehouse.OpenSpec.Land, as: Queue

  alias Lagrange.Loop.{
    Batch,
    BootDeaths,
    Claims,
    Config,
    Crashes,
    Delivery,
    Failures,
    Gc,
    Git,
    Handback
  }

  alias Lagrange.Loop.{GateWait, HarnessVerdict, Inbox, Locks, Sessions}
  alias Lagrange.Loop.{Pin, PriorityHold, Reap, Refusals, Slot, Spend, Stalls, StreamCost, Tasks}
  alias Lagrange.Loop.{MachineParks, PushedClaims}
  alias Lagrange.Loop.Store.{Event, Hold, Item, Lease, Loop, LoopMove, TaskRun}
  alias Lagrange.Loop.{ServiceUnit, Units}
  alias Gatehouse.SourceCache
  alias Lagrange.Loop.Watch.Beside

  @type row :: %{
          id: String.t(),
          status: String.t() | nil,
          planned: boolean(),
          plan_ready: boolean(),
          open: [String.t()],
          starts_without: %{String.t() => String.t()},
          reasons: %{String.t() => String.t()},
          dangling: [String.t()],
          priority: integer() | nil,
          stream: String.t() | nil,
          lane_kind: String.t() | nil,
          level: String.t() | nil,
          locks: [String.t()],
          apps: [String.t()],
          tasks: non_neg_integer(),
          ticked: boolean(),
          tasks_file: boolean(),
          specs: boolean(),
          state: atom(),
          person: [String.t()],
          radius: String.t() | nil,
          finished: boolean(),
          hold: String.t() | nil,
          hold_by: String.t() | nil,
          metadata: String.t() | nil
        }

  @doc """
  One read of the base: fetches it (a loop that pushes moves its local
  `main` onto `origin`'s first, as the landing does, `testing/FR-1189`),
  reads its changes, starts what the start rule allows and records what
  waits. Options: `:base`, `:start`
  (`fn kind, changes, opts -> any end`, run for each loop the tick
  creates, with kind `"deliver"` and the run in `:run` for each
  recorded answer the tick delivers, `coding-loop/FR-462`, and with kind
  `"land"` for the lander `Lagrange.Loop.Train` starts, `coding-loop/FR-598`;
  the default runs it in its own unit, else in a task), `:path`
  (where `systemd-run`, `systemctl` and `mix` are found, default `PATH`),
  `:worktrees`, `:now` (the clock of the health items, default the
  time), `:load` and `:cores` (the host's 5-minute load, `nil` for an unread one,
  and its cores, `coding-loop/FR-431`; default the host's), `:unit` (the watch's own unit, whose journal is read for an OOM
  kill, `coding-loop/FR-322`; default the unit in `/proc/self/cgroup`), `:load_reader`
  (the host's reading the seat's target narrows on, `coding-loop/FR-561`; default
  `Lagrange.Loop.HostProfile.reading/0`), `:verdicts` (the stream a seat below its
  target writes its `seat_below_target` rows to, `coding-loop/FR-563`; default
  `Lagrange.Loop.AskStream.path/0`),
  `:staging` (the options of `Lagrange.Loop.Staging.tick/4`), `:pin` and
  `:deps_get` (the options of `Lagrange.Loop.Pin.advance/4`), `:code_follow`
  (the options of `Lagrange.Loop.CodeFollow.tick/4`), `:deps_refresh` (the
  options of `Lagrange.Loop.DepsRefresh.tick/3`), `:main_repair` (the options of
  `Lagrange.Loop.MainRepair.tick/3`, `coding-loop/FR-2230`), `:main_static` (`[check: fn root, tip -> :ok | {:error, log} end]`,
  `coding-loop/FR-10188`; default the host check under `start: :unit`), `:train_review` (the
  options of `Lagrange.Loop.TrainReview.tick/3`, `coding-loop/FR-12247`), `:tick_clock` (`fn -> ms end`,
  the clock of the phase times, `coding-loop/FR-418`; default the monotonic
  clock), and the runner
  options passed through. Returns the decision with the commit read. A base
  that pins other Lagrange code, or settings the running code rejects, hold
  the tick before it reads them (`coding-loop/FR-319`).
  """
  @spec tick(Path.t(), keyword()) :: map()
  def tick(root, opts \\ []) do
    # coding-loop/FR-1645: the watch's own commits (PinBump and others) carry `Loop-Run: watch`.
    Git.with_run("watch", fn -> watch_tick(root, opts) end)
  end

  @steps :lagrange_watch_steps
  @step "tick-step:"

  defp watch_tick(root, opts) do
    clock = opts[:tick_clock] || fn -> System.monotonic_time(:millisecond) end
    from = clock.()
    sampler = Lagrange.Loop.TickSampler.start(self())
    root = Path.expand(root)

    %{value: decision, ran: ran, failed: failed} =
      collect(opts, fn ->
        step(root, "tick", nil, fn ->
          case base(root, opts, clock, from) do
            {:ok, at} -> ticked(root, Keyword.merge(at.opts, opts), at)
            {:held, decision} -> decision
          end
        end)
      end)

    lanes = if opts[:beside], do: Beside.report(opts[:beside]), else: []
    ran = Enum.flat_map(lanes, &lane_steps(&1, :ran)) ++ ran
    failed = Enum.flat_map(lanes, &(lane_fault(&1) ++ lane_steps(&1, :failed))) ++ failed
    decision = decision || Map.put(Pin.held(root, {"tick", "the tick raised"}), :held, true)
    complete = failed == [] and decision[:held] != true

    if decision[:held] != true and not Enum.any?(failed, &(&1.key == @step <> "tick")),
      do: Inbox.sync(root, @step, failed)

    decision
    |> Map.merge(%{
      steps: Enum.reverse(ran),
      failed: Enum.map(failed, & &1.key),
      complete: complete
    })
    |> Map.put(
      :times,
      [{:tick, clock.() - from} | Map.get(decision, :times, [])] ++
        for(%{lane: lane, ms: ms} <- lanes, do: {"beside:" <> lane, ms})
    )
    |> Map.put(:hot, Lagrange.Loop.TickSampler.stop(sampler))
  end

  # Runs `fun` in the lane `lane` of `opts[:beside]`, or here without lanes.
  defp beside(opts, lane, fun) do
    if pid = opts[:beside],
      do: Beside.run(pid, lane, fn -> collect([lane: true, fault: opts[:fault]], fun) end),
      else: fun.()
  end

  # The steps `fun` ran in this process, with its value.
  defp collect(opts, fun) do
    Process.put(@steps, %{ran: [], failed: [], fault: opts[:fault], lane: opts[:lane]})
    value = Git.with_run("watch", fun)
    @steps |> Process.delete() |> Map.take([:ran, :failed]) |> Map.put(:value, value)
  end

  defp lane_steps(%{value: %{} = value}, key), do: value[key]
  defp lane_steps(_lane, _key), do: []

  defp lane_fault(%{fault: nil}), do: []
  defp lane_fault(%{lane: lane, fault: fault}), do: [step_item("beside:" <> lane, fault, fault)]

  # `coding-loop/FR-10324`: one tick step; a raise opens the critical item naming it,
  # marks the tick incomplete and gives `fallback`, so the next step still runs.
  defp step(root, name, fallback \\ :ok, fun) do
    state = Process.get(@steps, %{ran: [], failed: [], fault: nil})
    Process.put(@steps, %{state | ran: [name | state.ran]})
    fault(state.fault, name)
    fun.()
  catch
    :exit, {:shutdown, _} = reason ->
      exit(reason)

    kind, reason ->
      step_failed(root, name, Exception.format(kind, reason, __STACKTRACE__))
      fallback
  end

  # `:fault` of a test: the step that raises, or the steps that run a function first.
  defp fault(name, name), do: raise("injected fault in tick step #{name}")
  defp fault({names, fun}, name), do: if(name in names, do: fun.())
  defp fault(_fault, _name), do: :ok

  defp step_failed(root, name, text) do
    item = step_item(name, "raised", text)
    Logger.error("watch tick step #{name} raised: #{text}")
    state = Process.get(@steps, %{ran: [], failed: [], fault: nil})
    Process.put(@steps, %{state | failed: [item | state.failed]})
    # A lane's item is opened by the tick that reads its report.
    if !state[:lane], do: Inbox.open(root, item)
  rescue
    e -> Logger.error("watch tick step #{name}: its item failed: #{Exception.message(e)}")
  end

  defp step_item(name, what, text) do
    %{
      kind: "alert",
      addressee: "orchestrator",
      key: @step <> name,
      reason:
        "the watch tick step #{name} #{what}; the other steps ran and the tick is not stamped",
      evidence: text |> String.split("\n") |> Enum.take(6) |> Enum.join("\n")
    }
  end

  @base_wait_ms 20_000

  # The last reading of the base: with lanes the read runs beside the tick, which
  # waits for it a moment and goes on from the reading before.
  defp base(root, opts, clock, from) do
    if pid = opts[:beside] do
      before = with %{value: {:ok, at}} <- Beside.last(pid, "base"), do: at

      beside(opts, "base", fn ->
        held =
          {:held, Map.put(Pin.held(root, {"base", "the read of the base raised"}), :held, true)}

        step(root, "base", held, fn -> read_base(root, opts, clock, clock.(), before) end)
      end)

      Beside.await(pid, "base", opts[:base_wait] || @base_wait_ms)

      case Beside.last(pid, "base") do
        %{value: read} -> read
        nil -> {:held, Map.put(Pin.held(root, {"base", "the first read goes on"}), :held, true)}
      end
    else
      read_base(root, opts, clock, from, nil)
    end
  end

  defp timed(clock, fun) do
    from = clock.()
    result = fun.()
    {result, clock.() - from}
  end

  defp read_base(root, opts, clock, from, before) do
    first = opts[:base] || "main"

    with {:ok, base} <-
           Pin.settings(root, first, fn -> opts[:base] || Gatehouse.Base.ref(root) end),
         :ok <- Lagrange.Loop.Runtime.tick(root, base, opts),
         {:ok, fetched} <- Pin.advance(root, base, Git.pending(root, base), opts),
         {:ok, config} <- Pin.settings(root, base, fn -> Config.load(root) end) do
      times = [base: clock.() - from]
      step(root, "diverged", fn -> diverged(root, config, base, fetched, opts) end)
      step(root, "public_ahead", fn -> public_ahead(root, config, base) end)
      opts = Keyword.put_new_lazy(opts, :start, fn -> start_mode(opts) end)
      beside(opts, "train", fn -> step(root, "train", fn -> train(root, config, opts) end) end)
      push = config[:push] == true and base == "main"

      # A base that waits for its next build is not moved before it (`coding-loop/FR-741`).
      if fetched != :waits,
        do: step(root, "land_follow", fn -> land_follow(root, base, push) end)

      commit = Git.run!(root, ["rev-parse", base <> "^{commit}"])

      beside(opts, "after_landing", fn ->
        step(root, "after_landing", fn ->
          detach = after_landing_detach(root, base, opts)
          Lagrange.Loop.AfterLanding.start(root, config, commit, detach)
        end)
      end)

      beside(opts, "handbacks", fn ->
        reports = opts[:profile] && opts[:profile].lane_reports
        step(root, "handbacks", fn -> Lagrange.Loop.Handbacks.tick(root, config, reports) end)
      end)

      effect = effect_opts(opts)

      beside(opts, "effect_check", fn ->
        step(root, "effect_check", fn -> Lagrange.Loop.EffectCheck.tick(root, config, effect) end)
      end)

      follow = Keyword.merge([path: path(opts)], opts[:code_follow] || [])

      if fetched != :waits,
        do:
          step(root, "code_follow", fn ->
            Lagrange.Loop.CodeFollow.tick(root, config, base, follow)
          end)

      step(root, "checkout_lag", fn -> checkout_lag(root, config, base, opts) end)
      {seen, view_ms} = timed(clock, fn -> seen(root, {base, commit}, opts, before) end)
      times = times ++ [view: view_ms]

      case seen do
        {:ok, seen} ->
          Pin.settled(root)

          {_, withdraw_ms} =
            timed(clock, fn ->
              step(root, "withdraw", fn ->
                Inbox.withdraw(root, seen.view, defined: seen.defined, roadmap: seen.roadmap)
              end)
            end)

          step(root, "chains", fn ->
            Lagrange.Loop.Health.chains(root, seen.view, seen.settings, config, seen.roadmap)
          end)

          {:ok,
           Map.merge(seen, %{
             opts: opts,
             base: base,
             config: config,
             clock: clock,
             times: times ++ [withdraw: withdraw_ms]
           })}

        {:held, waiting} ->
          {:held, root |> Pin.held(waiting) |> Map.merge(%{times: times, held: true})}
      end
    else
      {:held, waiting} -> {:held, root |> Pin.held(waiting) |> Map.put(:held, true)}
    end
  end

  # What the start rule reads of `commit`'s files, the reading before when it is of the
  # same commit: the start step itself reads no file of the view.
  @seen [:commit, :view, :settings, :roadmap, :rows, :defined, :picks]

  defp seen(root, {base, commit}, opts, before) do
    if is_map_key(before || %{}, :view) and before.commit == commit and
         File.exists?(Path.join(before.view, ".git")),
       do: {:ok, Map.take(before, @seen)},
       else: see(root, {base, commit}, opts)
  end

  defp see(root, {base, commit}, opts) do
    view = view(root, commit, opts)

    with {:ok, settings} <-
           Pin.settings(root, base, fn -> Gatehouse.OpenSpec.settings(view) end),
         do: {:ok, SourceCache.memoized(fn _run -> reading(view, commit, settings) end)}
  end

  # `coding-loop/FR-417`: one run of the cache, so the reading opens each file of the view once.
  defp reading(view, commit, settings) do
    roadmap = Roadmap.build(view, settings)
    rows = read(view, settings, roadmap)
    defined = defined(view, commit)

    pick = [
      line: Enum.map(rows, & &1.id),
      settings: settings,
      roadmap: roadmap,
      defined: defined
    ]

    picks =
      for(r <- rows, r.planned and r.status in ["approved", "in-progress"], do: r.id)
      |> SourceCache.map(&{&1, Tasks.pick(view, &1, pick)})
      |> Map.new()

    %{
      commit: commit,
      view: view,
      settings: settings,
      roadmap: roadmap,
      rows: rows,
      defined: defined,
      picks: picks
    }
  end

  # coding-loop/FR-013: the probe session the settle pass runs before it retries
  # a run a usage limit refusal parked.
  defp probe(_root, nil, opts), do: opts[:probe] || fn -> false end

  defp probe(root, config, opts) do
    opts[:probe] ||
      fn ->
        Lagrange.Loop.Probe.accepted?(root, config,
          pool: Lagrange.Loop.Accounts.pool(opts[:profile], config),
          seats: Lagrange.Loop.HostProfile.seats_dir(opts[:profile]),
          agent_opts: opts[:agent_opts] || []
        )
      end
  end

  defp effect_opts(opts),
    do: [now: opts[:now], commands: (opts[:profile] && opts[:profile].effect_commands) || []]

  defp ticked(root, opts, at) do
    %{base: base, config: config, commit: commit} = at
    {rows, stacked} = stacked(root, at.rows)
    now = opts[:now] || DateTime.utc_now()

    step(root, "file_hold", fn ->
      :ok = Lagrange.Loop.FileHold.mirror(root, rows, commit, config)
    end)

    step(root, "starts_without", fn -> Inbox.starts_without(root, rows) end)

    step(root, "settle_loops", fn -> LoopMove.settle(root) end)
    step(root, "give_back_ended", fn -> LoopMove.give_back_ended(root) end)
    step(root, "crashes", fn -> Crashes.settle(root) end)
    step(root, "adopt", fn -> LoopMove.adopt(root) end)
    step(root, "duplicates", fn -> duplicates(root, path(opts)) end)
    step(root, "orphans", fn -> orphans(root, path(opts), config) end)

    if opts[:start] == :unit,
      do:
        step(root, "ended_units", fn ->
          ended_units(root, path(opts), config, opts[:cgroups] || "/sys/fs/cgroup")
        end)

    # `coding-loop/FR-10018`: a run this tick's reap parks is answered in the same tick.
    step(root, "reap", fn -> Reap.reap(root) end)
    asks = step(root, "orphan_asks", [], fn -> Reap.orphan_asks(root, commit) end)

    beside(opts, "hold_lift", fn ->
      step(root, "hold_lift", fn -> Lagrange.Loop.HoldLift.lift(root, base, now: opts[:now]) end)
    end)

    step(root, "spend_lapse", fn -> Spend.lapse(root, now) end)
    step(root, "hold_expiry", fn -> Lagrange.Loop.HoldExpiry.tick(root, now) end)
    step(root, "slots", fn -> return_slots(root, commit, opts) end)
    beside(opts, "warm", fn -> step(root, "warm", fn -> warm(root, commit, opts) end) end)

    beside(opts, "settle", fn ->
      step(root, "settle", fn ->
        Lagrange.Loop.Settle.tick(root, commit, config,
          now: opts[:settle_now],
          probe: probe(root, config, opts)
        )
      end)

      step(root, "withdraw_done", fn -> Inbox.withdraw_done(root, commit) end)
    end)

    step(root, "abandon_gone", fn -> Inbox.abandon_gone(root, now) end)
    step(root, "close_ended", fn -> Inbox.close_ended() end)
    step(root, "clear", fn -> Inbox.clear(root, now) end)
    step(root, "same_ask", fn -> Spend.same_ask(root, config) end)
    step(root, "lift_same_ask", fn -> Spend.lift_same_ask(root) end)
    host = if opts[:start] == :unit, do: path(opts)
    unit = if host, do: Keyword.get_lazy(opts, :unit, &ServiceUnit.own/0)
    if host, do: step(root, "own_kills", fn -> own_kills(root, config, host, unit) end)
    # After `orphans/3`, which reads the units it orphans.
    if host, do: step(root, "units", fn -> Units.collect(root, host) end)
    step(root, "orphan_answers", fn -> Enum.each(asks, &answer_orphan(root, &1, config)) end)
    step(root, "orphan_alerts", fn -> Reap.close_alerts(root, asks) end)

    beside(opts, "answers", fn ->
      if config[:base_changed_answer] != false,
        do: step(root, "base_changed", fn -> Lagrange.Loop.BaseChanged.answer(root, base) end)

      # `coding-loop/FR-1511`: a run parked on the heavy seat runs its gate again.
      step(root, "seat_wait", fn -> Lagrange.Loop.SeatWait.answer(root) end)
      step(root, "main_static_answer", fn -> Lagrange.Loop.MainStatic.answer(root, base) end)
      step(root, "harness_verdicts", fn -> HarnessVerdict.sweep(root) end)
    end)

    if opts[:beside] do
      beside(opts, "claims", fn ->
        step(root, "pushed_claims", fn ->
          PushedClaims.read(root, pushed(config, opts) ++ [fetch: false])
        end)

        step(root, "lifts", fn -> Lagrange.Loop.Blocked.read(root, commit) end)
      end)
    end

    core =
      step(root, "start", nil, fn -> start_pass(root, opts, at, {rows, stacked}) end)

    after_start(root, opts, at, rows, core)
  end

  defp pushed(config, opts),
    do: [lapse_hours: config[:claim_lapse_hours], base: opts[:base]]

  # The changes of `ids` whose files moved on `base` since the commit the tick read.
  defp moved_on(_root, _base, _commit, []), do: []

  defp moved_on(root, base, commit, ids) do
    paths = Enum.map(ids, &"openspec/changes/#{&1}")

    case Git.run(root, ["diff", "--name-only", commit, base, "--" | paths]) do
      {:ok, out} -> for id <- ids, String.contains?(out, "openspec/changes/#{id}/"), do: id
      {:error, _} -> ids
    end
  end

  defp hold_moved(decision, []), do: decision

  defp hold_moved(decision, moved) do
    {held, start} = Enum.split_with(decision.start, &Enum.any?(&1, fn c -> c in moved end))
    {held_plans, plan} = Enum.split_with(decision.plan, &(&1 in moved))
    why = "it moved on the base; the next reading decides"
    waiting = for c <- List.flatten(held) ++ held_plans, do: {c, why}
    %{decision | start: start, plan: plan, waiting: decision.waiting ++ waiting}
  end

  defp start_pass(root, opts, at, {rows, stacked}) do
    %{base: base, config: config, commit: commit, view: view, clock: clock} = at
    beside? = opts[:beside] != nil
    live = live(root, pool(opts))
    reports = opts[:profile] && opts[:profile].lane_reports
    lapse = [lapse_hours: config[:claim_lapse_hours], lane_reports: reports]
    stopped = stopped(root)
    root |> Claims.tend(lapse) |> Enum.each(&claim_lapsed(root, &1))
    claims = Claims.live(root, lapse)
    Inbox.reclaimed(root, Enum.map(claims, & &1.change))
    claimed = claimed(root, live, claims, stopped)

    claimed =
      Map.merge(
        PushedClaims.read(root, pushed(config, opts) ++ [ask: not beside?]),
        claimed
      )

    running = for l <- live, c <- l.changes, into: MapSet.new(), do: c

    step(root, "plan_items", fn ->
      Lagrange.Loop.PlanItems.tick(root, config, now: opts[:now], running: running)
    end)

    host = if opts[:start] == :unit, do: path(opts)

    limit =
      Lagrange.Loop.Limits.limit(
        path: host,
        run_memory: opts[:profile] && opts[:profile].run_memory
      )

    {kinds, waits, remote} = in_flight(live, host)
    flight = Enum.sum(Map.values(kinds))
    cost = opts[:profile] && opts[:profile].run_memory
    # `coding-loop/FR-724`: a loop in its gate or wait holds memory but no turn.
    turns = limit + waits
    slots = min(turns, Lagrange.Loop.Limits.slice_slots(host, flight, cost) || turns)

    takers =
      takers(live) ++ if(Lagrange.Loop.MainRepair.waits?(root), do: ["repair-main"], else: [])

    # `coding-loop/FR-12466`: one reading of the host's memory pays for the tick's starts, answers first.
    room = [group: host && Lagrange.Loop.Limits.run_group(opts)] ++ Keyword.take(opts, [:meminfo])
    step(root, "large_units", fn -> large_units(root, live, room) end)
    pays = if host, do: Lagrange.Loop.Limits.under_memory(turns, 0, room), else: turns
    free = {max(slots - (flight - remote), 0), pays}
    {delivered, due, answering} = deliveries(root, free, {live, takers}, opts, config)
    delivering = Enum.sum(Tuple.to_list(delivered))

    crash = %{
      commit: commit,
      now: opts[:now] || DateTime.utc_now(),
      identity: fn -> Keyword.get_lazy(opts, :identity, &Crashes.identity/0) end
    }

    step(root, "silent", fn ->
      silent(root, live, config[:silent_after], crash.now, sessions_dir(opts))
    end)

    {ran, resume, exhausted, ended, newest} =
      ran(root, config[:health][:unit_retries], crash)

    heads =
      Stalls.held(root, {base, commit}, for(r <- rows, r.status == "approved", do: r.id), %{
        now: crash.now,
        health: config[:health]
      })

    step(root, "stall_alerts", fn ->
      Stalls.close_answered(root, Map.new(rows, &{&1.id, &1.status}), heads)
      Stalls.alert(root, config, heads)
    end)

    {ran, resume, ended, stalled} = stalled(root, heads, {ran, resume, ended})

    failures =
      Failures.held(
        root,
        {base, commit},
        for(r <- rows, r.status in ["approved", "in-progress"], do: r.id),
        %{
          now: crash.now,
          health: config[:health],
          passes: Lagrange.Loop.HostCheck.passes(root),
          load_per_core: config[:load_per_core]
        }
      )

    dependants = Map.new(rows, fn row -> {row.id, for(r <- rows, row.id in r.open, do: r.id)} end)
    failures = Failures.alert(root, config, failures, dependants)

    {ran, resume, ended} = failed(root, failures, {ran, resume, ended})
    {ran, resume} = person_reds(root, commit, {ran, resume}, newest)

    machine = [
      policy: opts[:steward_policy],
      load: opts[:host_load] && opts[:host_load].(),
      retries: config[:health][:machine_retries],
      backoff: config[:health][:machine_backoff_minutes],
      host: %{
        per_core: config[:load_per_core],
        reading: opts[:load_reader] || (&Lagrange.Loop.HostProfile.reading/0)
      },
      now: crash.now
    ]

    parks = MachineParks.heads(root, commit, newest, machine)
    MachineParks.spent(root, parks, MachineParks.resume(root, parks, machine))
    {ran, resume, ended} = machine_parks(root, parks, {ran, resume, ended}, newest)
    {ran, resume} = held_lifts(root, commit, {ran, resume}, newest, beside?)
    askless = Inbox.withdraw_askless(root, config[:askless_after], crash.now)
    orphans = Inbox.withdraw_orphans(root, crash.now)
    {ran, resume} = restart(root, askless ++ orphans, {ran, resume}, newest)

    {ran, resume, ended} =
      ended_with_open_tasks(
        root,
        commit,
        {ran, resume, ended},
        newest,
        Map.new(rows, &{&1.id, &1.tasks})
      )

    {ran, ended} = ceiling(root, config, rows, {ran, ended}, crash.now)
    step(root, "exhausted", fn -> exhausted(root, exhausted, rows, config) end)
    {in_progress, ended} = in_progress(root, rows, {live, claimed}, {ran, ended, newest})
    step(root, "critical", fn -> critical(root, rows) end)
    refusals = Refusals.held(root, commit, opts[:now] || DateTime.utc_now())
    step(root, "refusal_alerts", fn -> Refusals.alert(root, config, refusals) end)
    deaths = step(root, "boot_deaths", nil, fn -> BootDeaths.check(root, config) end)
    others = Lagrange.Loop.Limits.holders(root)
    seat = Lagrange.Loop.Seat.settings(opts[:profile], config, limit)

    target =
      Lagrange.Loop.Seat.target(
        root,
        seat,
        crash.now,
        opts[:load_reader] || (&Lagrange.Loop.HostProfile.reading/0)
      )

    ctx = %{
      target: Lagrange.Loop.Seat.cap(seat, target),
      lanes: seat.lanes,
      paused: paused(root),
      unprioritized: PriorityHold.reason(root),
      streams: StreamCost.check(root, rows, config),
      changes: Spend.held(root, Enum.map(rows, & &1.id), config),
      limit: limit,
      phase_room:
        phase_room(
          host,
          config,
          opts[:profile],
          limit,
          flight + delivering + due,
          {waits, remote},
          pays - elem(delivered, 1)
        ),
      kinds:
        if(host,
          do:
            Map.merge(kinds, %{"other" => delivering, "answer due" => due}, fn _, a, b ->
              a + b
            end),
          else: %{}
        ),
      in_flight:
        flight + delivering + due +
          if(host, do: 0, else: Enum.sum(for {_, h} <- others, do: h.running)),
      others: others,
      order:
        Lagrange.Loop.Limits.order(root, others, (opts[:profile] && opts[:profile].order) || []),
      plan_approval: config[:plan_approval],
      line_tasks: config[:line_tasks],
      line_affinity: config[:line_affinity],
      followups: Lagrange.Loop.Followup.open(root, rows),
      followups_max: config[:followups_max],
      ran: ran,
      returned: Lagrange.Loop.Train.returned(root),
      ended: ended,
      in_progress: in_progress,
      tried: tried(root, commit),
      person_items: person_items(root),
      planning: planning(root),
      parked: unlanded(root, commit),
      refused: for({key, h} <- refusals, h.held, into: %{}, do: {key, h.reason}),
      claimed: claimed,
      slots: slots(pool(opts), takers ++ answering),
      leased: leased(root),
      untakeable:
        untakeable(
          root,
          view,
          Enum.filter(rows, &(startable?(&1, %{in_progress: in_progress}) and &1.planned)),
          line: Enum.map(rows, & &1.id),
          settings: at.settings,
          roadmap: at.roadmap,
          defined: at.defined,
          picks: at.picks
        )
    }

    decision = rows |> decide(Map.put(ctx, :live, live)) |> BootDeaths.probe(deaths)

    decision =
      if beside?,
        do:
          hold_moved(
            decision,
            moved_on(root, base, commit, List.flatten(decision.start) ++ decision.plan)
          ),
        else: decision

    {lines, lost} = Enum.split_with(decision.start, &Enum.all?(&1, fn c -> claim(root, c) end))

    {plans, lost_plans} =
      Enum.split_with(decision.plan, &claim(root, &1))

    decision = %{
      decision
      | start: lines,
        plan: plans,
        waiting:
          decision.waiting ++
            for(c <- List.flatten(lost) ++ lost_plans, do: {c, "claimed elsewhere"})
    }

    {{started, planned}, start_ms} =
      timed(clock, fn ->
        started =
          Enum.map(
            decision.start,
            &launch(
              root,
              "code",
              &1,
              rows,
              commit,
              base,
              Keyword.merge(opts, resume: Map.merge(stacked, resume), stalled: stalled)
            )
          )
          |> Enum.reject(&is_nil/1)

        planned =
          decision.plan
          |> Enum.map(&launch(root, "plan", [&1], rows, commit, base, opts))
          |> Enum.reject(&is_nil/1)

        {started, planned}
      end)

    step(root, "waits", fn -> Inbox.waits(root, decision.waiting) end)
    step(root, "host_faults", fn -> Lagrange.Loop.HostFaults.watch(root) end)
    running = holding(live) + length(started) + length(planned)

    vitals = %{
      now: crash.now,
      limit: limit,
      running: running,
      decision: decision,
      seams: opts[:vitals] || []
    }

    step(root, "vitals", fn -> Lagrange.Loop.Vitals.watch(root, config, vitals) end)

    if seat.lanes,
      do:
        step(root, "seat", fn ->
          seat_pass(root, config, rows, {seat, target, crash.now}, {running, ctx, decision, opts})
        end)

    decision =
      Map.merge(decision, %{
        target: target["target"],
        commit: commit,
        loops: started ++ planned,
        rows: rows,
        view: view,
        slot_waiting: slot_waiting(live)
      })

    if decision.start == [] and decision.plan == [] and live == [],
      do: step(root, "digest", fn -> Inbox.digest(root, commit, rows, config) end)

    %{decision: decision, live: live, flight: flight, limit: limit, ctx: ctx, start_ms: start_ms}
  end

  defp seat_pass(root, config, rows, {seat, target, now}, {running, ctx, decision, opts}) do
    Lagrange.Loop.Seat.record(
      root,
      Lagrange.Loop.Seat.tick(seat, target, now, %{
        running: running,
        parked: length((ctx.slots || %{parked: []}).parked),
        waiting: Enum.map(decision.waiting, &elem(&1, 1))
      })
    )

    Lagrange.Loop.Seat.refill(
      root,
      now,
      config,
      Keyword.get_lazy(opts, :verdicts, &Lagrange.Loop.AskStream.path/0)
    )

    Lagrange.Loop.Seat.item(root, now, config, rows, decision.waiting)
    Lagrange.Loop.Seat.busy_item(root, now, config, decision.waiting)
  end

  # After a raised start pass the checks that read its decision skip; the rest run.
  defp after_start(root, opts, at, rows, core) do
    %{base: base, config: config, commit: commit, view: view} = at
    host = if opts[:start] == :unit, do: path(opts)
    now = opts[:now] || DateTime.utc_now()

    decision =
      if core,
        do: core.decision,
        else: %{
          start: [],
          plan: [],
          waiting: [],
          commit: commit,
          loops: [],
          rows: rows,
          view: view
        }

    health = fn ->
      tick = Map.merge(decision, %{live: core.live, now: now})
      red = step(root, "health_red", nil, fn -> Lagrange.Loop.Health.red(root, tick, config) end)

      step(root, "health_stall", fn ->
        Lagrange.Loop.Health.stall(root, Map.put(tick, :red, red), config)
      end)

      step(root, "slot_wait", fn -> Lagrange.Loop.Silences.slot_wait(root, tick, config) end)

      step(root, "steward_silent", fn ->
        Lagrange.Loop.Silences.steward_silent(root, tick, config,
          profile: opts[:profile],
          path: path(opts)
        )
      end)

      # The marker of `deployment/FR-442` stands only on a host with a profile.
      step(root, "host_behind", fn ->
        Lagrange.Loop.Silences.host_behind(root, tick, config,
          marker: opts[:marker] || (opts[:profile] && "/etc/lagrange/host-converged")
        )
      end)

      idle = Keyword.take(opts, [:load, :cores])
      busy = Map.merge(tick, %{flight: core.flight, limit: core.limit})
      step(root, "host_idle", fn -> Lagrange.Loop.Health.host_idle(root, busy, config, idle) end)

      step(root, "runway", fn ->
        Lagrange.Loop.Runway.tick(root, rows, config, %{
          lanes: core.limit,
          held: core.ctx.changes,
          person_items: core.ctx.person_items,
          now: now
        })
      end)
    end

    checks = fn ->
      step(root, "no_output", fn -> Lagrange.Loop.NoOutput.check(root, config, now) end)
      step(root, "land_ratio", fn -> Lagrange.Loop.LandRatio.check(root, config, now) end)
      step(root, "prompt_adherence", fn -> prompt_adherence(root, now) end)
      step(root, "gate_spend", fn -> gate_spend(root, now) end)
      step(root, "retention", fn -> Lagrange.Loop.Retention.prune(root, now) end)
    end

    scope = if host, do: [scope: find("systemd-run", host)], else: []

    staging_opts =
      Keyword.merge(
        [
          base: base,
          worktrees: opts[:worktrees],
          warm: pool(opts)[:warm],
          profile: opts[:profile],
          detach: staging_detach(root, base, opts)
        ] ++ scope,
        opts[:staging] || []
      )

    bump = Keyword.merge([worktrees: opts[:worktrees]], opts[:pin_bump] || [])

    repair =
      Keyword.merge(
        [now: now, start: repair_start(opts), room: fn -> repair_full(root, pool(opts)) end],
        opts[:main_repair] || []
      )

    train_review =
      Keyword.merge(
        [start: train_review_start(base, opts), now: now] ++ Keyword.take(opts, [:load_reader]),
        opts[:train_review] || []
      )

    passes = fn ->
      if core, do: health.()
      checks.()

      %{
        staging:
          step(root, "staging", nil, fn ->
            Lagrange.Loop.Staging.tick(root, commit, config, staging_opts)
          end),
        pin_bump:
          step(root, "pin_bump", nil, fn ->
            Lagrange.Loop.PinBump.tick(root, base, config, bump)
          end),
        pin_raise:
          step(root, "pin_raise", nil, fn ->
            Lagrange.Loop.PinWatch.tick(root, base, config, pin_watch(root, opts))
          end),
        deps_refresh:
          step(root, "deps_refresh", nil, fn ->
            Lagrange.Loop.DepsRefresh.tick(root, commit, opts[:deps_refresh] || [])
          end),
        main_static:
          step(root, "main_static", nil, fn ->
            Lagrange.Loop.MainStatic.tick(root, base, main_static(root, opts))
          end)
      }
    end

    none = %{staging: nil, pin_bump: nil, pin_raise: nil, deps_refresh: nil, main_static: nil}

    after_passes =
      case beside(opts, "after", passes) do
        %{} = made ->
          made

        _ ->
          with %{value: %{} = made} <- Beside.last(opts[:beside], "after"), do: made
      end

    decision
    |> Map.put(:times, at.times ++ [start: (core && core.start_ms) || 0])
    |> Map.merge(after_passes || none)
    |> Map.put(
      :main_repair,
      step(root, "main_repair", nil, fn -> Lagrange.Loop.MainRepair.watch(root, base, repair) end)
    )
    |> Map.put(
      :train_review,
      step(root, "train_review", nil, fn ->
        Lagrange.Loop.TrainReview.tick(root, commit, train_review)
      end)
    )
  end

  # `coding-loop/FR-12247`: the review runs in a unit of its own, which a restart of the watch
  # leaves alone.
  defp train_review_start(base, opts) do
    if opts[:start] == :unit do
      fn root ->
        name = "lagrange-train-review-" <> unit_key(root)

        if why = paused(root),
          do: {:error, why},
          else: own_unit(root, name, ["lagrange.loop", "review", "--train", "--base", base], opts)
      end
    end
  end

  # `coding-loop/FR-10188`: the host watch of a Mix project with its deps judges each tip.
  defp main_static(root, opts) do
    opts[:main_static][:check] ||
      (opts[:start] == :unit and File.dir?(Path.join(root, "deps")) and
         (&Lagrange.Loop.MainStatic.check/2))
  end

  # `coding-loop/FR-2231`: a repair session starts in its unit as a loop does.
  defp repair_start(opts) do
    case opts[:start] do
      :unit ->
        &Lagrange.Loop.MainRepair.start/2

      fun when is_function(fun, 3) ->
        fn root, request ->
          fun.("repair", [request.change], root: root, sha: request.sha, log: request.log)
          {:ok, request.change}
        end

      _ ->
        fn _root, _request -> {:error, "this watch starts no loop unit"} end
    end
  end

  defp repair_full(root, pool), do: pool |> slots(takers(live(root, pool))) |> slot_full(0)

  # The stable staging deploy runs as `deploy --staging` in its own unit, one per
  # checkout, which records its outcome; the tick does not wait on it.
  defp staging_detach(root, base, opts) do
    if opts[:start] == :unit do
      fn _green ->
        command = ["deploy", "--staging", "--base", base, "--by", "rule:watch"]

        case detached(root, @staging_unit, command, opts) do
          {:running, name} -> {:waiting, "the staging deploy runs in #{name}"}
          {:error, why} -> {:waiting, why}
          started -> started
        end
      end
    end
  end

  # `coding-loop/FR-684`: a slow after-landing command holds no tick and outlives the watch.
  defp after_landing_detach(root, base, opts) do
    if opts[:start] == :unit do
      fn ->
        case detached(root, @after_landing_unit, ["after_landing", "--base", base], opts) do
          {:error, why} -> raise "the after-landing commands did not start: #{why}"
          {state, _name} -> state
        end
      end
    end
  end

  # `mix lagrange.loop COMMAND` in the unit of `prefix` and this checkout, one at a time.
  defp detached(root, prefix, command, opts) do
    name = prefix <> Integer.to_string(:erlang.phash2(root), 36)

    if active?(name, path(opts)) do
      {:running, name}
    else
      case systemd_run(root, {name, nil}, [], command, opts) do
        {_, 0} -> {:started, name}
        {out, code} -> {:error, "systemd-run exited #{code}: #{String.trim(out)}"}
      end
    end
  end

  @doc """
  The daily gate spend pass (`coding-loop/FR-527`, design D7): once per UTC
  day of `now`, records one `gate_spend` event for the day before holding
  `Lagrange.Loop.Status.gate_spend/1` over that day's `gate_run` and `turn`
  events. The event is its own marker. Returns `:recorded` or `:done`.
  """
  @spec gate_spend(Path.t(), DateTime.t()) :: :recorded | :done
  def gate_spend(root, now) do
    today = DateTime.to_date(now)
    stamp = today |> Date.add(-1) |> Date.to_iso8601()
    from = DateTime.new!(Date.add(today, -1), ~T[00:00:00])
    to = DateTime.new!(today, ~T[00:00:00])

    passed =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "gate_spend" and data[:day] == ^stamp)
      |> Ash.exists?()

    if passed do
      :done
    else
      figures =
        Event
        |> Ash.Query.for_read(:in_repo, %{repo_root: root})
        |> Ash.Query.filter(
          kind in ["gate_run", "turn"] and inserted_at >= ^from and inserted_at < ^to
        )
        |> Ash.read!()
        |> Lagrange.Loop.Status.gate_spend()

      Ash.create!(
        Event,
        %{repo_root: root, kind: "gate_spend", data: Map.put(figures, "day", stamp)},
        action: :record
      )

      :recorded
    end
  end

  @adherence_key "prompt-adherence:tools-per-message"
  @adherence_days 7

  @doc """
  The daily adherence pass (`coding-loop/FR-484`): once per UTC day of
  `now`, reads the `turn` events of the 7 whole UTC days before it and,
  when each day holds turns and its tools per message
  (`Lagrange.Loop.Status.adherence/1`) is under the target, opens one
  question for the orchestrator keyed `#{@adherence_key}` whose reason
  gives the 7 figures and asks for a revision of the coder's prompt. The
  key keeps it to one open item; the person is never its addressee.
  Returns `:asked`, `:met` or `:done` (the day's pass already ran).
  """
  @spec prompt_adherence(Path.t(), DateTime.t()) :: :asked | :met | :done
  def prompt_adherence(root, now) do
    today = DateTime.to_date(now)
    stamp = Date.to_iso8601(today)

    from = DateTime.new!(Date.add(today, -@adherence_days), ~T[00:00:00])
    to = DateTime.new!(today, ~T[00:00:00])

    passed =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "prompt_adherence" and data[:day] == ^stamp)
      |> Ash.exists?()

    if passed do
      :done
    else
      Ash.create!(Event, %{repo_root: root, kind: "prompt_adherence", data: %{"day" => stamp}},
        action: :record
      )

      events =
        Event
        |> Ash.Query.for_read(:in_repo, %{repo_root: root})
        |> Ash.Query.filter(kind == "turn" and inserted_at >= ^from and inserted_at < ^to)
        |> Ash.read!()

      target = Lagrange.Loop.Status.targets().tools_per_message

      figures =
        for back <- @adherence_days..1//-1 do
          day = Date.add(today, -back)
          on = Enum.filter(events, &(DateTime.to_date(&1.inserted_at) == day))
          {Date.to_iso8601(day), Lagrange.Loop.Status.adherence(on)["tools_per_message"]}
        end

      if Enum.all?(figures, fn {_day, tools} -> is_number(tools) and tools < target end) do
        Inbox.open(root, %{
          kind: "question",
          addressee: "orchestrator",
          key: @adherence_key,
          reason:
            "coder turns made under #{target} tool calls per tool message on each of the last " <>
              "#{@adherence_days} UTC days (" <>
              Enum.map_join(figures, ", ", fn {day, tools} -> "#{day} #{tools}" end) <>
              "): revise the coder's system prompt blocks (<use_parallel_tool_calls>, " <>
              "<long_jobs>, <finish_the_turn>)",
          data: %{"figures" => Map.new(figures), "target" => target}
        })

        :asked
      else
        :met
      end
    end
  end

  @doc """
  The start rule over the base's `rows` and `ctx` (`:live` loops as
  `%{changes, locks, kind}`, `:paused`, `:limit`, `:plan_approval`,
  `:line_tasks`, `:line_affinity`, `:followups`, `:followups_max`, `:ran`, `:planning`, and
  optionally `:claimed`, the holders of changes others claim, `:parked`, the reason by change
  that a plan run of it waits on an answer (`coding-loop/FR-280`) or ended without landing on
  the same change text (`coding-loop/FR-281`), `:unprioritized`, the reason `coding-loop/FR-233` holds changes
  without a priority, `:streams`, the reason by stream name that
  `coding-loop/FR-031` holds it, `:changes`, the reason by change that `coding-loop/FR-282`
  holds it, `:refused`, the reason by `{change, kind}` that the backoff of
  `coding-loop/FR-312` holds it, `:tried`, the changes a code loop started
  at this base commit, `:person_items`, the reason of an open person
  item by change, `:untakeable`, the first reason by change of which no run can take a task now (`coding-loop/FR-10400`), and `:slots`, the pool's room as `slots/1` gives it, under
  which no code loop starts (`coding-loop/FR-588`), and `:target` with `:lanes`, the seat's
  target of running loops, `Lagrange.Loop.Seat`, `coding-loop/FR-561`). Toward `:limit` count
  only the live loops that hold a worktree (`holds`).
  Returns `%{start: [line], plan: [change], waiting: [{change, reason}]}`,
  each line a list of changes in run order.
  """
  @spec decide([row()], map()) :: map()
  def decide(rows, ctx) do
    rows = rank(rows)
    by_id = Map.new(rows, &{&1.id, &1})

    drafts =
      Enum.count(rows, &(MapSet.member?(ctx.followups, &1.id) and &1.status in [nil, "draft"]))

    backlog = drafts > ctx.followups_max
    room = room(ctx)
    share = share(ctx)

    ended = ctx[:ended] || %{}
    # `coding-loop/FR-10157`: a returned landing takes a slot before new work.
    returned = ctx[:returned] || MapSet.new()

    {ran, approved} =
      rows
      |> Enum.filter(&(startable?(&1, ctx) and &1.planned))
      |> Enum.sort_by(&{not MapSet.member?(returned, &1.id), order(&1)})
      |> Enum.split_with(&(MapSet.member?(ctx.ran, &1.id) and not Map.get(&1, :finished, false)))

    {held_finished, approved} = Enum.split_with(approved, &finished_wait(&1, ctx))

    {ready, blocked} =
      Enum.split_with(
        approved,
        &((&1.open == [] or &1[:free] not in [nil, []]) and &1.dangling == [])
      )

    untakeable = ctx[:untakeable] || %{}
    {unready, ready} = Enum.split_with(ready, &Map.has_key?(untakeable, &1.id))

    waiting =
      Enum.flat_map(ran, &ran_reason(&1.id, ended[&1.id])) ++
        for(r <- held_finished, do: {r.id, finished_wait(r, ctx)}) ++
        for(r <- blocked, do: {r.id, dependency_reason(r, by_id, ended)}) ++
        for(r <- unready, do: {r.id, untakeable[r.id]})

    {starts, waiting} =
      Enum.reduce(ready, {[], waiting}, fn r, {starts, waiting} ->
        cond do
          ctx.paused ->
            {starts, [{r.id, ctx.paused} | waiting]}

          loop = ctx[:leased][r.id] ->
            {starts, [{r.id, "held by loop #{loop}; it starts once that loop ends"} | waiting]}

          holder = ctx[:claimed][r.id] ->
            {starts, [{r.id, "waiting on the claim held by #{holder}"} | waiting]}

          reason = refused(ctx, r.id, "code") ->
            {starts, [{r.id, reason} | waiting]}

          reason = unprioritized(r, ctx) ->
            {starts, [{r.id, reason} | waiting]}

          reason = StreamCost.held(r, ctx) ->
            {starts, [{r.id, reason} | waiting]}

          backlog and not MapSet.member?(ctx.followups, r.id) ->
            {starts,
             [
               {r.id,
                "the follow-up backlog of #{drafts} drafts is over followups_max #{ctx.followups_max}"}
               | waiting
             ]}

          ctx[:order][:ahead] not in [nil, []] ->
            {starts, [{r.id, Lagrange.Loop.Limits.behind_wait(ctx.order.ahead)} | waiting]}

          reason = slot_full(ctx[:slots], 0) ->
            {starts, [{r.id, reason} | waiting]}

          reason = target_full(ctx, length(starts)) ->
            {starts, [{r.id, reason} | waiting]}

          length(starts) >= room ->
            {starts, [{r.id, limit_wait(share, length(starts), ctx)} | waiting]}

          reason = over_share(share, length(starts), ctx) ->
            {starts, [{r.id, reason} | waiting]}

          true ->
            {starts ++ [r], waiting}
        end
      end)

    {lines, waiting} = lines(starts, waiting, by_id, ctx)
    {lines, waiting} = fit_slots(lines, waiting, ctx[:slots])

    parked = ctx[:parked] || %{}

    {plan_parked, plan_rows} =
      if ctx.paused,
        do: {[], []},
        else: rows |> Enum.filter(&plan?(&1, ctx)) |> Enum.split_with(&parked[&1.id])

    {plan_refused, plan_rows} = Enum.split_with(plan_rows, &refused(ctx, &1.id, "plan"))
    {plan_rows, plan_claimed} = Enum.split_with(plan_rows, &is_nil(ctx[:claimed][&1.id]))

    waiting =
      for r <- plan_refused, !List.keymember?(waiting, r.id, 0), reduce: waiting do
        acc -> [{r.id, refused(ctx, r.id, "plan")} | acc]
      end

    waiting =
      for r <- plan_parked, !List.keymember?(waiting, r.id, 0), reduce: waiting do
        acc -> [{r.id, parked[r.id]} | acc]
      end

    waiting =
      for r <- plan_claimed, !List.keymember?(waiting, r.id, 0), reduce: waiting do
        acc -> [{r.id, "waiting on the claim held by #{ctx.claimed[r.id]}"} | acc]
      end

    plans =
      plan_rows
      |> Enum.reject(&(unprioritized(&1, ctx) || StreamCost.held(&1, ctx)))
      |> Enum.filter(&(not backlog or MapSet.member?(ctx.followups, &1.id)))
      |> Enum.sort_by(&order/1)
      |> Enum.map(& &1.id)
      |> then(fn ids ->
        ids
        |> then(&if(room == :infinity, do: &1, else: Enum.take(&1, max(room - length(lines), 0))))
        |> then(&if(over_share(share, length(lines), ctx), do: [], else: &1))
        |> then(&if(ctx[:order][:ahead] in [nil, []], do: &1, else: []))
      end)

    %{start: lines, plan: plans, waiting: Enum.reverse(waiting), ready: Enum.map(ready, & &1.id)}
  end

  @doc """
  The changes of `decision` whose blockers are gone that it did not start, as
  `"ready"` and by id as `"changes"` (`coding-loop/FR-1960` I5), and the reason
  most of them wait, as `"cause"` (`coding-loop/FR-1947`).
  """
  @spec startable(map()) :: map()
  def startable(%{ready: ready, start: start, waiting: waiting}) do
    started = List.flatten(start)
    left = for {id, reason} <- waiting, id in ready, id not in started, do: {id, reason}
    reasons = Enum.map(left, &elem(&1, 1))

    cause =
      reasons |> Enum.frequencies() |> Enum.max_by(&elem(&1, 1), fn -> {nil, 0} end) |> elem(0)

    %{"ready" => length(reasons), "cause" => cause, "changes" => Enum.map(left, &elem(&1, 0))}
  end

  def startable(_decision), do: %{}

  defp refused(ctx, change, kind), do: (ctx[:refused] || %{})[{change, kind}]

  defp unprioritized(r, %{unprioritized: reason}) when is_binary(reason),
    do: if(effective(r) == nil, do: reason)

  defp unprioritized(_row, _ctx), do: nil

  # The share of the limit (`coding-loop/FR-522`) when other repositories of the loop
  # database hold or want slots (`:others`, as `Lagrange.Loop.Limits.holders/1` reads them).
  defp share(%{limit: n, others: others}) when is_integer(n) and map_size(others) > 0,
    do: Lagrange.Loop.Limits.share(n, others)

  defp share(_ctx), do: nil

  defp limit_wait(_, started, %{phase_room: %{waits: waits} = p} = ctx) when waits > 0 do
    count = ctx.in_flight - p.remote + started
    memory = if count >= p.memory, do: ", memory bound of #{p.memory}", else: ""
    remote = if p.remote > 0, do: ", #{p.remote} gating on a remote seat", else: ""

    "the machine's limit of #{ctx.limit} turns: #{count - waits} in boot or turn, #{waits} of #{p.bound} in gate or wait#{memory}#{remote}"
  end

  defp limit_wait(share, started, ctx) do
    if share && holding(ctx.live) + started < share,
      do: Lagrange.Loop.Limits.share_wait(share, ctx.limit, ctx.others),
      else: Lagrange.Loop.Limits.limit_wait(ctx.limit, started_kinds(ctx[:kinds], started))
  end

  defp started_kinds(kinds, started) when map_size(kinds) > 0 and started > 0,
    do: Map.update(kinds, "loop", started, &(&1 + started))

  defp started_kinds(kinds, _started), do: kinds || %{}

  # At or over its share, a repository leaves a free slot to another that waits under its share.
  defp over_share(nil, _started, _ctx), do: nil

  defp over_share(share, started, ctx) do
    behind = ctx[:order][:behind] || []

    starved =
      for {repo, h} = holder <- ctx.others,
          h.waiting and h.running < share and repo not in behind,
          do: holder

    if starved != [] and holding(ctx.live) + started >= share,
      do: Lagrange.Loop.Limits.over_share_wait(share, ctx.limit, starved)
  end

  defp room(ctx), do: ctx |> limit_room() |> under_target(ctx)

  defp phase_room(nil, _, _, _, _, _, _), do: nil

  # coding-loop/FR-10185: a loop whose gate runs on a remote seat holds neither a turn nor memory here.
  defp phase_room(path, config, profile, limit, flight, {waits, remote}, pays) do
    bound = Lagrange.Loop.Limits.gate_waits({config, limit})
    cost = profile && profile.run_memory
    memory = Lagrange.Loop.Limits.memory_slots(path, cost) || limit
    memory = min(memory, Lagrange.Loop.Limits.slice_slots(path, flight, cost) || memory)
    local = flight - remote

    %{
      bound: bound,
      waits: waits,
      remote: remote,
      memory: min(memory, local + pays)
    }
  end

  defp limit_room(%{phase_room: %{} = p, limit: limit, in_flight: flight}) do
    local = flight - p.remote
    if p.waits >= p.bound, do: 0, else: max(min(limit - (local - p.waits), p.memory - local), 0)
  end

  defp limit_room(%{limit: nil}), do: :infinity

  defp limit_room(%{limit: n, live: live} = ctx),
    do: max(n - Map.get(ctx, :in_flight, holding(live)), 0)

  # The seat's target (`coding-loop/FR-561`) caps the loops it holds; a running one never stops.
  defp under_target(room, %{target: t, live: live}) when is_integer(t),
    do: min(room, max(t - holding(live), 0))

  defp under_target(room, _ctx), do: room

  defp target_full(%{target: t, live: live} = ctx, started) when is_integer(t) do
    if holding(live) + started >= t, do: target_wait(t, ctx[:lanes])
  end

  defp target_full(_ctx, _started), do: nil

  defp target_wait(t, lanes) when is_integer(lanes) and lanes > t,
    do: "waiting: the seat's target of #{t} loops, narrowed from #{lanes} under load"

  defp target_wait(t, _lanes), do: "waiting: the seat's target of #{t} loops"

  # The runs in flight on the host by kind: the run units of `Limits.in_flight/1`
  # (`coding-loop/FR-552`) but the deliveries, which the delivery pass counts, and this
  # watch's live loops that run outside one. A loop that waits for a slot holds no
  # worktree and counts for none (`coding-loop/FR-588`).
  defp in_flight(live, nil), do: {%{"loop" => holding(live)}, 0, 0}

  defp in_flight(live, path) do
    waiters = for l <- live, not Map.get(l, :holds, true), do: l.loop.owner

    units =
      path
      |> Lagrange.Loop.Limits.in_flight()
      |> Map.reject(fn {name, _kind} -> String.starts_with?(name, @answer_unit) end)
      |> Map.drop(waiters)

    outside =
      Enum.count(live, &(Map.get(&1, :holds, true) and not Map.has_key?(units, &1.loop.owner)))

    kinds =
      units |> Map.values() |> Enum.frequencies() |> Map.update("loop", outside, &(&1 + outside))

    owners = Map.keys(units)
    {kinds, Lagrange.Loop.Limits.waiting_units(owners), Lagrange.Loop.Limits.remote_units(owners)}
  end

  defp run_units do
    ~w(--user list-units --plain --no-legend --state=active,activating,deactivating,reloading) ++
      ["lagrange-loop-*"]
  end

  @doc "`rows` in the start order of the rule: rank, priority, product first, most waiting, then id (`coding-loop/FR-934`)."
  @spec start_order([map()]) :: [map()]
  def start_order(rows), do: rows |> rank() |> Enum.sort_by(&order/1)

  @doc """
  `rows` with the rank of `coding-loop/FR-492`: `waiting`, the number of
  other rows that reach each row through `open` (its unmet dependencies),
  directly or transitively, and `inherited`, `{priority, change}` when the
  lowest `priority` among those rows is below the row's own (or the row has
  none), else `nil`. It reads only `open` and `priority`, so ranking twice
  gives what ranking once gives.
  """
  @spec rank([map()]) :: [map()]
  def rank(rows) do
    priorities = Map.new(rows, &{&1.id, Map.get(&1, :priority)})

    dependents =
      for r <- rows, dep <- Map.get(r, :open, []), reduce: %{} do
        acc -> Map.update(acc, dep, [r.id], &[r.id | &1])
      end

    Enum.map(rows, fn r ->
      behind = Gatehouse.OpenSpec.Chains.closure(r.id, dependents)
      own = Map.get(r, :priority)

      lowest =
        behind
        |> Enum.flat_map(&if(p = priorities[&1], do: [{p, &1}], else: []))
        |> Enum.min(fn -> nil end)

      inherited =
        case lowest do
          {p, _} when own == nil or p < own -> lowest
          _ -> nil
        end

      Map.merge(r, %{waiting: length(behind), inherited: inherited})
    end)
  end

  @doc """
  The approved changes on the tree at `view`, ranked and in the watch's
  start order, each as `"id: N waiting"` with its priority and, when
  inherited, the change it came from (`coding-loop/FR-492`).
  """
  @spec approved(Path.t()) :: [String.t()]
  def approved(view) do
    view
    |> approved_rows()
    |> Enum.map(fn r -> "#{r.id}: #{r.waiting} waiting" <> priority_from(r) end)
  end

  defp approved_rows(view) do
    view
    |> read(Gatehouse.OpenSpec.settings(view))
    |> rank()
    |> Enum.filter(&(&1.status == "approved"))
    |> Enum.sort_by(&order/1)
  end

  @doc """
  The approved lists of `coding-loop/FR-731`: `{approved, here}`, `approved`
  as `approved/1` prints them for the commit the local ref `base` names, read
  in the `status` view without a fetch, and `here` a line
  `NAME: approved here at SHA8, not on BASE` for each change the checkout's
  tree holds approved and the base does not. With no base commit it is the
  checkout's list and no `here` lines.
  """
  @spec approved_on_base(Path.t(), String.t()) :: {[String.t()], [String.t()]}
  def approved_on_base(root, base) do
    case Git.commit(root, base) do
      nil ->
        {approved(root), []}

      sha ->
        rows = approved_rows(view(root, sha, name: "status"))
        on_base = MapSet.new(rows, & &1.id)

        here =
          if Git.commit(root, "HEAD") == sha,
            do: [],
            else:
              for(
                r <- approved_rows(root),
                not MapSet.member?(on_base, r.id),
                do: "#{r.id}: approved here at #{approving(root, sha, r.id)}, not on #{base}"
              )

        {Enum.map(rows, fn r -> "#{r.id}: #{r.waiting} waiting" <> priority_from(r) end), here}
    end
  end

  defp approving(root, base, change) do
    case Git.run(root, [
           "log",
           "-1",
           "--format=%H",
           base <> "..HEAD",
           "--",
           "openspec/changes/#{change}/.openspec.yaml"
         ]) do
      {:ok, sha} when sha != "" -> String.slice(sha, 0, 8)
      _ -> root |> Git.run!(["rev-parse", "HEAD"]) |> String.slice(0, 8)
    end
  end

  defp priority_from(%{inherited: {p, from}}), do: ", priority #{p} from #{from}"
  defp priority_from(%{priority: p}) when is_integer(p), do: ", priority #{p}"
  defp priority_from(_), do: ""

  defp effective(%{inherited: {p, _}}), do: p
  defp effective(r), do: Map.get(r, :priority)

  # coding-loop/FR-10186: a product change starts before a tooling or platform one of its priority.
  defp order(r),
    do:
      {effective(r) || :infinity, Map.get(r, :level) != "product", -Map.get(r, :waiting, 0), r.id}

  defp finished_wait(%{finished: true} = r, ctx) do
    cond do
      r.radius == "critical" ->
        critical_reason(r.id)

      MapSet.member?(ctx[:tried] || MapSet.new(), r.id) ->
        "a code loop of it already started at this base commit; it starts again on the next one"

      reason = (ctx[:person_items] || %{})[r.id] ->
        "waiting on the person's item: " <> reason

      true ->
        nil
    end
  end

  defp finished_wait(_row, _ctx), do: nil

  defp critical_reason(change),
    do:
      "a critical change with every task ticked; archive it after your review with mix lagrange.loop run #{change}"

  # `coding-loop/FR-10400`: the first reason by change of which `Tasks.takeable/4`
  # gives no task; a change dependency is the roadmap's (`:line` names every change).
  defp untakeable(root, view, rows, opts) do
    ids = Enum.map(rows, & &1.id)
    {take, held} = Tasks.takeable(root, view, ids, opts)
    taken = MapSet.new(take, & &1.change)

    for {t, reason, _by} <- Enum.sort_by(held, &elem(&1, 0).line),
        not MapSet.member?(taken, t.change),
        reduce: %{} do
      acc -> Map.put_new(acc, t.change, "task #{t.id} #{reason}")
    end
  end

  # An approved change, or an in-progress one the tick may resume (`coding-loop/FR-346`),
  # that is not deferred (`coding-loop/FR-2635`).
  defp startable?(r, ctx),
    do:
      Map.get(r, :state) != :deferred and
        (r.status == "approved" or MapSet.member?(ctx[:in_progress] || MapSet.new(), r.id))

  @in_progress "an in-progress change with no live run"

  # `coding-loop/FR-346`: the in-progress changes of the base with no live loop or
  # plan run. One whose finished code loops all ended orphaned or in a platform
  # crash, fewer than the limit, is a candidate like an approved change (`ran`
  # leaves it out, or holds it with a backoff line); any other keeps one item for
  # the orchestrator naming its dependants. Each is named in its dependants' wait
  # lines through `ended`. A change another seat claims runs there, and one with a
  # parked ask waits on its answer, so neither is an orphan.
  defp in_progress(root, rows, {live, claimed}, {ran, ended, newest}) do
    running = for l <- live, c <- l.changes, into: MapSet.new(), do: c
    running = Enum.into(Map.keys(claimed), running)
    running = Enum.into(Inbox.holding(root), running, & &1.change)

    orphans =
      for r <- rows,
          r.status == "in-progress" and Map.get(r, :state) != :deferred,
          not MapSet.member?(running, r.id),
          do: r.id

    {candidates, reported} =
      Enum.split_with(orphans, fn id ->
        (newest[id] != nil and not MapSet.member?(ran, id)) or match?({:wait, _, _}, ended[id])
      end)

    keys = for id <- reported, do: report_in_progress(root, rows, id, newest[id])
    Inbox.close(root, "in-progress:", keys)

    named =
      for id <- orphans,
          not match?({:wait, _, _}, ended[id]),
          into: %{},
          do: {id, {:wait, "#{@in_progress}; the watch does not start it", @in_progress}}

    {MapSet.new(candidates), Map.merge(ended, named)}
  end

  defp report_in_progress(root, rows, id, loop) do
    key = "in-progress:#{id}"
    dependants = for r <- rows, id in r.open, do: r.id
    from = if loop, do: " --from #{String.slice(loop.id, 0, 8)}", else: ""

    held =
      if dependants == [],
        do: "no change waits on it",
        else: Enum.join(Enum.sort(dependants), ", ") <> " wait on it"

    Inbox.open(root, %{
      kind: "in_progress",
      addressee: "orchestrator",
      change: id,
      key: key,
      reason:
        "#{@in_progress} that the watch does not start; #{held}. Run it with mix lagrange.loop run #{id}#{from}",
      evidence: "mix lagrange.loop status"
    })

    key
  end

  # `coding-loop/FR-886`: one notice per live loop whose last event is older than
  # `silent_after` seconds, closed once the loop records an event again; a loop
  # whose gate waits for a seat is named as waiting (`coding-loop/FR-12303`), and
  # the loops that wait for the host to have room share one item. A turn's
  # session record is read as well (`coding-loop/FR-12434`).
  defp silent(root, live, silent_after, now, sessions) do
    waits = GateWait.open(now)

    late =
      for %{loop: loop} <- live,
          event <- List.wrap(last_event(root, loop)),
          age = DateTime.diff(now, event.inserted_at),
          age > silent_after,
          not writing?(sessions, loop, silent_after, now),
          do: {loop, event, age}

    {roomless, late} = Enum.split_with(late, &roomless?/1)
    load_wait(root, Enum.map(roomless, &elem(&1, 0)))

    keys =
      for {loop, event, age} <- late do
        wait = waits[loop.id]
        kind = if wait, do: "seat_wait", else: "silent"
        key = "#{kind}:#{loop.id}"
        holds = Enum.map_join(silent_holds(loop), ", ", &"#{&1.target} (#{&1.reason})")

        said =
          if wait,
            do: GateWait.said(wait, now),
            else:
              "recorded no event for #{div(age, 60)} min; " <>
                "last #{event.kind}; holds: #{if holds == "", do: "none", else: holds}"

        Inbox.open(root, %{
          kind: kind,
          addressee: "orchestrator",
          change: Enum.join(loop.changes, "+"),
          key: key,
          reason: "loop #{String.slice(loop.id, 0, 8)} #{said}",
          evidence: "mix lagrange.loop log #{String.slice(loop.id, 0, 8)}"
        })

        key
      end

    for prefix <- ["silent:", "seat_wait:"], do: Inbox.close(root, prefix, keys)
  end

  defp writing?(sessions, loop, silent_after, now) do
    case Sessions.wrote(sessions, loop.worktree) do
      nil -> false
      at -> DateTime.diff(now, at) <= silent_after
    end
  end

  defp roomless?({loop, %{kind: "turn_waiting", data: %{"source" => "load"}}, _age}),
    do: load_holds(loop) != []

  defp roomless?(_late), do: false

  defp load_holds(loop),
    do: Enum.filter(silent_holds(loop), &String.starts_with?(&1.target, "load:"))

  @load_wait "load_wait:host"

  defp load_wait(root, loops) do
    ids = loops |> Enum.map(&String.slice(&1.id, 0, 8)) |> Enum.sort() |> Enum.join(", ")

    items =
      for loop <- Enum.take(loops, 1) do
        figures = loop |> load_holds() |> Enum.map_join("; ", & &1.reason)

        %{
          kind: "load_wait",
          addressee: "orchestrator",
          key: @load_wait,
          reason: "#{length(loops)} runs wait for the host to have room (#{ids}): #{figures}",
          evidence: "mix lagrange.loop status"
        }
      end

    Inbox.sync(root, @load_wait, items)
  end

  defp last_event(root, loop) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(loop_id == ^loop.id)
    |> Ash.Query.sort([inserted_at: :desc, seq: :desc], prepend?: true)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
  end

  defp silent_holds(loop) do
    targets = ["all", "loop:" <> loop.id | Enum.map(loop.changes, &("change:" <> &1))]

    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.Query.filter(target in ^targets or like(target, "load:%"))
    |> Ash.read!()
  end

  # The wait line of a change the tick does not start for its finished loop:
  # a hold with its own line (`coding-loop/FR-325`), or the loop's outcome.
  defp ran_reason(id, {:wait, line, _blocker}), do: [{id, line}]

  defp ran_reason(id, {loop, outcome, at}),
    do: [
      {id,
       "its loop #{loop} ended #{outcome} at #{at}; the watch does not start it again " <>
         "until mix lagrange.loop resume --change #{id} hands it back"}
    ]

  defp ran_reason(_id, nil), do: []

  defp dependency_reason(r, by_id, ended),
    do: "waiting on " <> elem(blockers(r, by_id, ended, MapSet.new([r.id])), 0)

  # `coding-loop/FR-2234`: `seen` runs through the siblings, so a line spells
  # each change's own wait once.
  defp blockers(r, by_id, ended, seen) do
    named = Enum.map(Map.get(r, :dangling, []), &"#{&1}, which names no change")

    {parts, seen} =
      Enum.map_reduce(Map.get(r, :open, []), seen, &blocker(&1, r, by_id, ended, &2))

    {Enum.join(parts ++ named, ", "), seen}
  end

  # `dependent` waits on `id`; a reason that names what `dependent` cites
  # and has not landed is named with it (`coding-loop/FR-271`).
  defp blocker(id, dependent, by_id, ended, seen) do
    r = by_id[id]
    why = Map.get(dependent, :reasons, %{})[id]

    named =
      if is_binary(why) and String.starts_with?(why, "cites "),
        do: "#{id}, of which #{dependent.id} #{why}",
        else: id

    cond do
      r == nil or MapSet.member?(seen, id) ->
        {named, seen}

      Map.get(r, :state) == :deferred ->
        {"#{id}, which #{why || "is deferred"}", seen}

      r.status in [nil, "draft"] ->
        {"#{id}, a draft", seen}

      match?({:wait, _, _}, ended[id]) ->
        {:wait, _line, blocker} = ended[id]
        {"#{id}, #{blocker}", seen}

      ended[id] ->
        {loop, outcome, _at} = ended[id]
        {"#{id}, whose loop #{loop} ended #{outcome}", seen}

      Map.get(r, :tasks_file) == false ->
        {"#{id}, which has no tasks.md yet", seen}

      Map.get(r, :tasks) == 0 ->
        {"#{id}, which has no open task and is not archived", seen}

      Map.get(r, :open, []) != [] or Map.get(r, :dangling, []) != [] ->
        {text, seen} = blockers(r, by_id, ended, MapSet.put(seen, id))
        {"#{id}, which waits on " <> text, seen}

      true ->
        {named, seen}
    end
  end

  defp plan?(r, ctx) do
    cond do
      MapSet.member?(ctx.planning, r.id) -> false
      Map.get(r, :state) == :deferred -> false
      r.status not in [nil, "draft", "approved"] -> false
      Map.get(r, :ticked, false) -> false
      r.status == "approved" and Map.get(r, :tasks_file, false) -> false
      r.plan_ready -> true
      r.planned or not r.specs -> false
      ctx.plan_approval == :auto -> r.status == "approved"
      true -> r.status in [nil, "draft"]
    end
  end

  defp lines(starts, waiting, _by_id, %{line_tasks: n}) when n in [0, nil],
    do: {Enum.map(starts, &[&1.id]), waiting}

  defp lines(starts, waiting, by_id, ctx) do
    {lines, _taken} =
      Enum.reduce(starts, {[], MapSet.new()}, fn r, {lines, taken} ->
        if MapSet.member?(taken, r.id) or r.apps == [] do
          if MapSet.member?(taken, r.id),
            do: {lines, taken},
            else: {lines ++ [[r]], MapSet.put(taken, r.id)}
        else
          members =
            Enum.reduce(starts, [r], fn t, acc ->
              if t.id != r.id and not MapSet.member?(taken, t.id) and alike?(t, r, ctx) and
                   tasks(acc) + t.tasks <= ctx.line_tasks,
                 do: acc ++ [t],
                 else: acc
            end)

          {lines ++ [members], Enum.reduce(members, taken, &MapSet.put(&2, &1.id))}
        end
      end)

    {lines, waiting} =
      Enum.map_reduce(lines, waiting, fn line, waiting ->
        join(line, waiting, by_id, ctx)
      end)

    {Enum.map(lines, fn line -> line |> run_order() |> Enum.map(& &1.id) end), waiting}
  end

  defp join([%{apps: []} | _] = line, waiting, _by_id, _ctx), do: {line, waiting}

  defp join([first | _] = line, waiting, by_id, ctx) do
    ids = MapSet.new(line, & &1.id)

    joiners =
      for {id, "waiting on " <> _} <- waiting,
          r = by_id[id],
          r.open != [] and r.dangling == [] and Enum.all?(r.open, &MapSet.member?(ids, &1)),
          alike?(r, first, ctx),
          do: r

    Enum.reduce(joiners, {line, waiting}, fn r, {line, waiting} ->
      if tasks(line) + r.tasks <= ctx.line_tasks and
           Enum.all?(r.open, fn dep -> Enum.any?(line, &(&1.id == dep)) end),
         do: {line ++ [r], List.keydelete(waiting, r.id, 0)},
         else: {line, waiting}
    end)
  end

  # Two changes share a line when the Jaccard index of their app sets
  # reaches `line_affinity` (`coding-loop/FR-349`); 1.0 is the equal-set rule.
  defp alike?(a, b, ctx),
    do: Batch.jaccard(MapSet.new(a.apps), MapSet.new(b.apps)) >= ctx.line_affinity

  defp tasks(line), do: Enum.sum(Enum.map(line, & &1.tasks))

  defp run_order(line) do
    ids = MapSet.new(line, & &1.id)
    visit(Enum.sort_by(line, & &1.id), ids, [], MapSet.new())
  end

  defp visit([], _ids, acc, _seen), do: acc

  defp visit([r | rest], ids, acc, seen) do
    if MapSet.member?(seen, r.id) do
      visit(rest, ids, acc, seen)
    else
      deps = for d <- r.open, MapSet.member?(ids, d), not MapSet.member?(seen, d), do: d
      {before, others} = Enum.split_with(rest, &(&1.id in deps))
      acc = visit(before, ids, acc, seen)
      seen = Enum.reduce(acc, seen, &MapSet.put(&2, &1.id))
      visit(others, ids, acc ++ [r], MapSet.put(seen, r.id))
    end
  end

  @doc """
  One line per tick: the commit read, what started and what waits, the
  tick's phase times (`coding-loop/FR-418`), then a line for each waiting
  change whose reason is not the one in `before`, the previous tick's
  decision (every waiting change when `nil`), and the count of those that no
  longer wait.
  """
  @spec summary(map(), map() | nil) :: String.t()
  def summary(decision, before \\ nil) do
    was = Map.new((before && before.waiting) || [])
    now = Map.new(decision.waiting)

    shown =
      Enum.filter(decision.waiting, fn {id, reason} -> before == nil or was[id] != reason end)

    {blocked, other} = Enum.split_with(shown, &match?({_, "waiting on " <> _}, &1))

    grouped =
      other
      |> Enum.group_by(&elem(&1, 1), &elem(&1, 0))
      |> Enum.sort_by(fn {reason, ids} -> {-length(ids), reason} end)
      |> Enum.map(fn
        {reason, [id]} -> "\n  #{id}: #{reason}"
        {reason, ids} -> "\n  #{length(ids)} changes (#{named(ids)}): #{reason}"
      end)

    waiting =
      grouped ++
        Enum.map(Enum.sort(blocked), fn {id, reason} ->
          Enum.map(blocker_lines(id, reason), &("\n" <> &1))
        end)

    gone = if before, do: map_size(Map.drop(was, Map.keys(now))), else: 0
    left = if gone > 0, do: "\n  #{gone} no longer wait", else: ""

    "#{String.slice(decision.commit, 0, 12)}: started #{inspect(decision.start)}, planning #{inspect(decision.plan)}, waiting #{length(decision.waiting)}" <>
      changed(before, length(shown)) <>
      slot_waits(decision[:slot_waiting]) <>
      staging(decision[:staging]) <>
      times(decision[:times]) <> hot(decision[:hot]) <> Enum.join(waiting) <> left
  end

  # The watch's journal showed a blocker line cut near 1 KB on a loop host
  # (2026-12-06); every summary line stays under this many bytes.
  @line_limit 1000

  @doc "The byte limit every line of `summary/2` stays under (`coding-loop/FR-2064`)."
  @spec line_limit() :: pos_integer()
  def line_limit, do: @line_limit

  # `coding-loop/FR-2064`: one line per waiting change naming every blocker;
  # a line past the limit goes on as `ID (cont.) ...` lines, split only
  # between blockers, so no blocker is cut or dropped.
  defp blocker_lines(id, "waiting on " <> text) do
    head = "  #{id}: waiting on "
    cont = "  #{id} (cont.) "

    {lines, current} =
      text
      |> String.split(", ")
      |> Enum.reduce({[], nil}, fn part, {lines, current} ->
        cond do
          current == nil ->
            {lines, head <> part}

          byte_size(current) + 2 + byte_size(part) < @line_limit ->
            {lines, current <> ", " <> part}

          true ->
            {[current <> "," | lines], cont <> part}
        end
      end)

    Enum.reverse([current | lines])
  end

  defp named(ids) when length(ids) > 3, do: Enum.join(Enum.take(ids, 3), ", ") <> ", ..."
  defp named(ids), do: Enum.join(ids, ", ")

  defp changed(nil, _count), do: ""
  defp changed(_before, count), do: ", #{count} changed"

  defp times(nil), do: ""

  defp times(times),
    do: ", " <> Enum.map_join(times, " ", fn {phase, ms} -> "#{phase}=#{ms}ms" end)

  defp hot(nil), do: ""
  defp hot([]), do: ""

  defp hot(frames),
    do: ", hot " <> Enum.map_join(frames, " ", fn {frame, share} -> "#{frame}=#{share}%" end)

  defp slot_waits(nil), do: ""
  defp slot_waits([]), do: ""

  defp slot_waits(loops),
    do:
      ", waiting for a slot: " <>
        Enum.map_join(loops, "; ", fn {id, changes} ->
          "loop #{id} #{Enum.join(changes, ", ")}"
        end)

  defp staging(nil), do: ""
  defp staging(:off), do: ""
  defp staging({:waiting, reason}), do: ", staging waits: #{reason}"
  defp staging({:started, unit}), do: ", staging deploys in #{unit}"
  defp staging({:deployed, %{commit: c}}), do: ", staging deployed #{String.slice(c, 0, 12)}"
  defp staging({:failed, %{step: step}}), do: ", staging failed at #{step} and is held"

  @doc "The planned drafts under `root` that wait for an approval, as `Inbox.entries/2` reads them (`coding-loop/FR-12418`)."
  @spec drafts(Path.t(), keyword()) :: [map()]
  def drafts(root, settings) do
    for change <- Roadmap.awaiting(root, settings),
        do: %{
          id: change.id,
          state: :awaiting_approval,
          person: Escalation.reasons(root, settings, change)
        }
  end

  @doc "The changes on the base under `view`, as rows of the start rule."
  @spec read(Path.t(), keyword(), map() | nil) :: [row()]
  def read(view, settings, roadmap \\ nil) do
    roadmap = roadmap || Roadmap.build(view, settings)
    tree = Tree.load(view, settings)
    by_id = Map.new(tree.changes, &{&1.id, &1})
    dangling = Enum.group_by(roadmap.dangling, &elem(&1, 0), &elem(&1, 1))

    pairs = for row <- roadmap.changes, change = by_id[row.id], do: {row, change}

    SourceCache.map(pairs, fn {row, change} ->
      keys = Locks.contract_keys(view, change.dir, settings)
      all = Tasks.all(view, row.id)

      %{
        id: row.id,
        status: row.status,
        planned: Roadmap.planned?(view, change, settings),
        plan_ready: Metadata.text(change.metadata, "plan") == "ready",
        open: row.unmet_dependencies,
        free: row.free,
        starts_without: row.starts_without,
        reasons: row.waiting_reasons || %{},
        dangling: Map.get(dangling, row.id, []),
        priority: priority(Metadata.text(change.metadata, "priority")),
        stream: Metadata.text(change.metadata, "stream"),
        lane_kind: Metadata.text(change.metadata, "lane_kind"),
        level: Metadata.text(change.metadata, "level"),
        locks: Locks.of(keys),
        apps: with([] <- apps(keys), do: written_keys(all)),
        tasks: Enum.count(all, &Tasks.runnable?/1),
        ticked: Enum.any?(all, &(&1.box == :ticked)),
        tasks_file: File.exists?(Path.join([view, change.dir, "tasks.md"])),
        specs: File.dir?(Path.join([view, change.dir, "specs"])),
        state: row.state,
        person: Escalation.reasons(view, settings, change),
        radius: row.radius,
        origin: row.origin,
        finished: Gatehouse.OpenSpec.DependencyMet.finished?(all),
        hold: Metadata.text(change.metadata, "hold"),
        hold_by: Metadata.text(change.metadata, "hold_by"),
        metadata: metadata_finding(change, settings)
      }
    end)
  end

  # A row whose one unmet dependency is in the land queue starts on that
  # entry's head, not after it lands.
  defp stacked(root, rows) do
    heads =
      for e <- Queue.queue(root), is_binary(e["change"]), into: %{}, do: {e["change"], e["head"]}

    Enum.map_reduce(rows, %{}, fn
      %{open: [dep]} = row, acc when is_map_key(heads, dep) ->
        {%{row | open: []}, Map.put(acc, row.id, heads[dep])}

      row, acc ->
        {row, acc}
    end)
  end

  # verification/FR-1271: the first metadata finding of `change`, or `nil`.
  defp metadata_finding(change, settings) do
    case Gatehouse.OpenSpec.Status.metadata_findings(%Tree{changes: [change]}, settings) do
      [finding | _] -> finding.message
      [] -> nil
    end
  end

  defp priority(nil), do: nil

  defp priority(text) do
    case Integer.parse(text) do
      {n, ""} -> n
      _ -> nil
    end
  end

  # `coding-loop/FR-349`: the keys of the open tasks' write sets (`coding-loop/FR-347`),
  # an app by its name and a directory by its path and a trailing `/`.
  defp written_keys(tasks) do
    for task <- tasks,
        Tasks.runnable?(task),
        key <- Batch.keys(task),
        uniq: true,
        do: if(match?({:app, _}, key), do: elem(key, 1), else: elem(key, 1) <> "/")
  end

  defp apps(nil), do: []

  defp apps(keys) do
    case Gatehouse.OpenSpec.Contract.from_keys(keys) do
      {:ok, %{scenarios: scenarios}} ->
        scenarios |> Enum.map(& &1.app) |> Enum.reject(&is_nil/1) |> Enum.uniq() |> Enum.sort()

      _ ->
        []
    end
  end

  @doc """
  A detached checkout of `commit` beside the loop's worktrees, made once
  and moved on each read, where the dialect reads the base. `:name` names
  the worktree, `watch` by default.
  """
  @spec view(Path.t(), String.t(), keyword()) :: Path.t()
  def view(root, commit, opts) do
    dir =
      Path.join(
        opts[:worktrees] || worktrees_dir(root, opts[:profile]),
        opts[:name] || "watch"
      )

    if File.dir?(Path.join(dir, ".git")) or File.regular?(Path.join(dir, ".git")) do
      Git.run!(dir, ["checkout", "-q", "--detach", "--force", commit])
      Git.run!(dir, ["clean", "-q", "-fdx"])
    else
      File.mkdir_p!(Path.dirname(dir))
      Git.run!(root, ["worktree", "add", "-q", "--detach", dir, commit])
    end

    dir
  end

  # coding-loop/FR-417: one reading of the view's Mix tasks per commit.
  defp defined(view, commit) do
    key = {__MODULE__, :defined, view}

    case :persistent_term.get(key, nil) do
      {^commit, defined} ->
        defined

      _ ->
        defined = Gatehouse.OpenSpec.Ready.defined(view)
        :persistent_term.put(key, {commit, defined})
        defined
    end
  end

  defp claim(root, change), do: Claims.claim(root, change, Claims.loop(root)) in [:ok, :error]

  @doc """
  The live loops of `root`: `%{loop, changes, locks, kind, holds}`, `holds`
  false for a loop that waits for a slot of `pool` (`coding-loop/FR-588`).
  """
  @spec live(Path.t(), map() | nil) :: [map()]
  def live(root, pool \\ nil) do
    loops = Loop |> Ash.Query.for_read(:live, %{repo_root: root}) |> Ash.read!()
    waiting = Slot.waiting(loops, pool)

    Enum.map(
      loops,
      &%{
        loop: &1,
        changes: &1.changes,
        locks: &1.locks,
        kind: &1.kind,
        holds: not MapSet.member?(waiting, &1.id)
      }
    )
  end

  @doc """
  The pool's room for a code loop (`coding-loop/FR-588`): `%{dir, size, free,
  parked, running}`, `parked` the short ids of ended loops still holding a
  slot and `running` the count of the others; `nil` with no pool. A slot the next
  take returns (`Gc.reclaimable?/2`) is free; one a loop of
  `takers`, the loops about to take one, still waits for is not `free`.
  """
  @spec slots(map() | nil, [String.t()]) :: map() | nil
  def slots(pool, takers \\ [])
  def slots(nil, _takers), do: nil

  def slots(pool, takers) do
    held = Enum.reject(Slot.held(pool.dir), fn {path, owner} -> Gc.reclaimable?(path, owner) end)
    holders = Gc.holders(held)
    waiting = length(Enum.uniq(takers) -- Enum.map(holders, & &1["loop"]))
    {running, parked} = Enum.split_with(holders, &(&1["outcome"] == "running"))

    %{
      dir: pool.dir,
      size: pool.size,
      free: max(pool.size - length(holders) - waiting, 0),
      waiting: waiting,
      parked: Enum.map(parked, &String.slice(&1["loop"], 0, 8)),
      running: length(running)
    }
  end

  defp slot_full(nil, _started), do: nil

  defp slot_full(%{free: free} = s, started) when started >= free,
    do:
      "no free slot of #{s.dir}: #{length(s.parked)} held by parked loops " <>
        "(#{Enum.join(s.parked, ", ")}), #{s.running} by running loops" <>
        if(s.waiting > 0, do: ", #{s.waiting} due to a waiting start", else: "")

  defp slot_full(_slots, _started), do: nil

  # One loop takes one slot, whatever number of changes its line holds.
  defp fit_slots(lines, waiting, nil), do: {lines, waiting}

  defp fit_slots(lines, waiting, slots) do
    {fit, over} = Enum.split(lines, slots.free)
    reason = slot_full(slots, slots.free)
    {fit, Enum.reverse(for line <- over, id <- line, do: {id, reason}) ++ waiting}
  end

  # `coding-loop/FR-293`: a change a parked loop keeps is no start candidate.
  defp leased(root) do
    for {change, %{outcome: :waiting} = l} <- LoopMove.leased(root),
        into: %{},
        do: {change, "#{String.slice(l.id, 0, 8)} (waiting)"}
  end

  defp takers(live), do: for(l <- live, not Map.get(l, :holds, true), do: l.loop.id)

  # The live loops that hold a worktree; those waiting for a slot do not count.
  defp holding(live), do: Enum.count(live, &Map.get(&1, :holds, true))

  defp slot_waiting(live),
    do:
      for(l <- live, not Map.get(l, :holds, true), do: {String.slice(l.loop.id, 0, 8), l.changes})

  # The watch's own claim on a change whose newest loop was stopped stays held
  # (`coding-loop/FR-395`, `coding-loop/FR-397`): the change waits on it, as on another's.
  # `coding-loop/FR-611`: one event per lapsed claim; `coding-loop/FR-344`:
  # an idle one is also put to the orchestrator, once.
  defp claim_lapsed(root, lapsed) do
    refreshed = if lapsed.time, do: DateTime.to_iso8601(lapsed.time), else: "never"

    Ash.create!(
      Event,
      %{
        repo_root: root,
        change: lapsed.change,
        kind: "claim_lapsed",
        data: %{
          "holder" => lapsed.holder,
          "host" => lapsed.host,
          "reason" => Atom.to_string(lapsed.reason),
          "head" => lapsed.head,
          "refreshed" => refreshed
        }
      },
      action: :record
    )

    if lapsed.reason == :idle do
      key = Inbox.lapse_key(lapsed.change)
      data = %{"holder" => lapsed.holder, "host" => lapsed.host, "refreshed" => refreshed}

      reason =
        "the claim on #{lapsed.change} by #{lapsed.holder} on #{lapsed.host} lapsed: " <>
          "last refreshed #{refreshed}; the loop may start #{lapsed.change} again"

      Inbox.open(root, %{
        kind: "question",
        addressee: "orchestrator",
        change: lapsed.change,
        key: key,
        reason: reason,
        data: data
      })

      Inbox.revise(root, key, reason, data)
    end
  end

  defp claimed(root, live, claims, stopped) do
    running = for l <- live, c <- l.changes, into: MapSet.new(), do: c
    loop = Claims.loop(root)

    for %{change: change, holder: holder} <- claims, reduce: %{} do
      acc ->
        cond do
          not Claims.mine?(holder, loop) ->
            Map.put(acc, change, holder)

          MapSet.member?(running, change) ->
            acc

          run = stopped[change] ->
            Map.put(
              acc,
              change,
              "#{holder}, kept when loop #{run} was stopped; " <>
                "mix lagrange.loop release --force #{change} hands it back"
            )

          true ->
            Claims.release(root, change, loop)
            acc
        end
    end
  end

  # By change, the short id of its newest code loop when that loop was stopped.
  defp stopped(root) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "code")
    |> Ash.read!()
    |> Enum.flat_map(fn l -> Enum.map(l.changes, &{&1, l}) end)
    |> Enum.reverse()
    |> Map.new()
    |> Enum.filter(fn {_change, l} -> l.outcome == :stopped end)
    |> Map.new(fn {change, l} -> {change, String.slice(l.id, 0, 8)} end)
  end

  @oom "Failed with result 'oom-kill'"
  @unit "lagrange-loop-"
  @restart [
    "RestartForceExitStatus=75",
    "StartLimitBurst=4",
    "StartLimitIntervalSec=infinity",
    "UMask=0002"
  ]
  @no_units "no systemd-run on PATH; --unit needs the systemd user manager"
  @passed ~w(PATH HOME MIX_ENV LAGRANGE_LOOP_HOST LAGRANGE_LOOP_DATABASE_URL GATEHOUSE_ACTOR) ++
            ~w(LAGRANGE_PATH MIX_BUILD_ROOT)

  # `{ran, resume, exhausted}`: the changes a code loop ran, refused loops aside
  # (`Lagrange.Loop.Refusals` holds those), less those whose every loop was orphaned fewer than
  # `Reap.limit/0` times; `resume`, the branch of the newest such loop by change;
  # `exhausted`, the changes orphaned that often, with the newest loop; `ended`, the
  # changes in `ran` whose newest loop ended failed or stalled, as `{run, outcome, at}`.
  # `coding-loop/FR-015`, `coding-loop/FR-325`: a change is finished for the tick
  # unless every finished code loop of it (refused ones aside) was orphaned, stopped
  # or ended in a platform crash that may start again, or its newest loops back to
  # the first that was not hold a platform crash, which alone count toward the
  # limits (`coding-loop/FR-015/S5` keeps an orphan after a failure on merits
  # stopped); `crash` holds the tick's time
  # and a reader of the code identity. A loop stopped by `stop` (`coding-loop/FR-397`)
  # counts as orphaned for the start again, from its branch, and not towards
  # `Reap.limit/0`; so does one that waited out its slot wait (`coding-loop/FR-586`).
  defp ran(root, unit_retries, crash) do
    loops =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "code" and (is_nil(outcome) or outcome != :refused))
      |> Ash.read!()

    marked =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind in [
          "orphaned",
          "slot_timeout",
          "reaped",
          ^HarnessVerdict.requeued(),
          ^Handback.kind()
        ]
      )
      |> Ash.read!()

    orphaned = MapSet.new(for e <- marked, e.kind == "orphaned", do: e.loop_id)

    host =
      for e <- marked,
          (e.kind == "orphaned" and Crashes.host_orphan?(e)) or
            e.kind == HarnessVerdict.requeued(),
          into: %{},
          do: {e.loop_id, e}

    handed = MapSet.new(for e <- marked, e.kind == Handback.kind(), do: e.loop_id)
    slot_timeouts = MapSet.new(for e <- marked, e.kind == "slot_timeout", do: e.loop_id)
    parked = orphan_parked(marked)

    crashed = Crashes.events(root)

    platform =
      for l <- loops,
          l.outcome == :failed,
          Crashes.platform?(crashed[l.id]),
          into: MapSet.new(),
          do: l.id

    stopped = MapSet.new(for l <- loops, l.outcome == :stopped, do: l.id)

    resumable =
      orphaned
      |> MapSet.union(MapSet.new(Map.keys(host)))
      |> MapSet.union(platform)
      |> MapSet.union(stopped)
      |> MapSet.union(slot_timeouts)

    by_change =
      for l <- loops,
          c <- l.changes,
          reduce: %{},
          do: (acc -> Map.update(acc, c, [l], &(&1 ++ [l])))

    {ran, resume, exhausted, waits} =
      Enum.reduce(by_change, {MapSet.new(), %{}, %{}, %{}}, fn {change, [newest | _] = ls},
                                                               {ran, resume, exhausted, waits} ->
        streak = Enum.take_while(ls, &MapSet.member?(resumable, &1.id))

        n =
          Enum.count(
            streak,
            &(MapSet.member?(orphaned, &1.id) and not Map.has_key?(host, &1.id))
          )

        platform? = Enum.any?(streak, &MapSet.member?(platform, &1.id))

        held = Enum.find_value(ls, &parked[&1.id])

        cond do
          held ->
            run = String.slice(held.id, 0, 8)

            {MapSet.put(ran, change), resume, exhausted,
             Map.put(
               waits,
               change,
               {:wait,
                "its run #{run} was orphaned and waits on its ask; the watch resumes its kept tree, " <>
                  "up to #{Reap.limit()} times, then alerts the orchestrator",
                "whose run #{run} waits on its orphan ask"}
             )}

          # `coding-loop/FR-609`: the newest loop decides, outside the orphan count.
          MapSet.member?(handed, newest.id) ->
            # `coding-loop/FR-302`: a handed-back change that keeps failing backs off.
            at = Lagrange.Loop.Backoff.until(ls)

            if at && DateTime.compare(crash.now, at) == :lt,
              do:
                {MapSet.put(ran, change), resume, exhausted,
                 Map.put(waits, change, backing_off(newest, at))},
              else: {ran, resume_from(root, resume, change, [newest]), exhausted, waits}

          streak == [] or (streak != ls and not platform?) ->
            {MapSet.put(ran, change), resume, exhausted, waits}

          moved?(root, newest, crash) ->
            {ran, resume_from(root, resume, change, streak), exhausted, waits}

          wait = host_wait(ls, host, crash.now) ->
            {MapSet.put(ran, change), resume, exhausted, Map.put(waits, change, wait)}

          Map.has_key?(host, newest.id) ->
            {ran, resume_from(root, resume, change, ls), exhausted, waits}

          not platform? and n >= orphan_limit(newest, unit_retries) ->
            {MapSet.put(ran, change), resume, Map.put(exhausted, change, {n, newest}), waits}

          not platform? ->
            {ran, resume_from(root, resume, change, streak), exhausted, waits}

          true ->
            case Crashes.decide(streak, crashed, crash.identity, crash.now) do
              :start ->
                {ran, resume_from(root, resume, change, streak), exhausted, waits}

              {:wait, line, blocker} ->
                {MapSet.put(ran, change), resume, exhausted,
                 Map.put(waits, change, {:wait, line, blocker})}

              {:exhausted, n, loop} ->
                {MapSet.put(ran, change), resume, Map.put(exhausted, change, {:crashed, n, loop}),
                 waits}
            end
        end
      end)

    newest = Map.new(by_change, fn {change, [l | _]} -> {change, l} end)
    {ran, resume, exhausted, Map.merge(ended(root, ran, by_change), waits), newest}
  end

  # A change stopped on the host, an orphaning or a platform crash starts again
  # once the base moved past its newest loop's commit, past any backoff or limit
  # (`coding-loop/FR-570`'s ceiling still bounds it).
  defp moved?(root, %{commit: from}, %{commit: commit})
       when is_binary(from) and is_binary(commit) and from != commit,
       do: Git.ancestor?(root, from, commit)

  defp moved?(_root, _newest, _crash), do: false

  # `coding-loop/FR-015`, `coding-loop/FR-324`: a loop the host or its build ended
  # (an orphan of class platform) counts towards no limit; its change waits the
  # crash backoff of its run of such ends from the newest one, then starts again.
  defp host_wait([newest | _] = ls, host, now) do
    with %{inserted_at: at} <- host[newest.id],
         k = ls |> Enum.take_while(&Map.has_key?(host, &1.id)) |> length(),
         next = DateTime.add(at, Crashes.backoff(k)),
         :lt <- DateTime.compare(now, next) do
      run = String.slice(newest.id, 0, 8)
      stamp = next |> DateTime.truncate(:second) |> DateTime.to_iso8601()

      {:wait,
       "its loop #{run} ended with no verdict because the host or its build ended it; " <>
         "the watch starts it again at #{stamp}",
       "whose loop #{run} waits for the host until #{stamp}"}
    else
      _ -> nil
    end
  end

  defp backing_off(newest, at) do
    run = String.slice(newest.id, 0, 8)
    next = Lagrange.Loop.Backoff.stamp(at)

    {:wait,
     "it was handed back and its loop #{run} failed again; the watch starts it again at #{next}",
     "whose loop #{run} backs off until #{next}"}
  end

  # `coding-loop/FR-381`: the task runs `Reap` parked on an orphan ask that
  # still wait or run again on its answer, by loop id; their change stays in
  # `ran`, so the watch resumes the run rather than start a loop from the
  # branch, which would lose the kept tree.
  defp orphan_parked(marked) do
    ids = for e <- marked, e.kind == "reaped", e.data["orphaned"] == true, do: e.task_run_id

    TaskRun
    |> Ash.Query.filter(id in ^Enum.uniq(ids) and state in [:waiting, :running])
    |> Ash.read!()
    |> Map.new(&{&1.loop_id, &1})
  end

  # `coding-loop/FR-476`: a stalled change whose base moved past its stall, or
  # whose stall was answered (`coding-loop/FR-2152`), leaves `ran` and resumes from the stalled loop's branch; every other
  # stalled change keeps its head's wait line. `stalled` holds the moved
  # heads by change for the launch.
  defp stalled(root, heads, {ran, resume, ended}) do
    Enum.reduce(heads, {ran, resume, ended, %{}}, fn
      {change, %{case: kind} = head}, {ran, resume, ended, stalled}
      when kind in [:moved, :answered] ->
        {MapSet.delete(ran, change), resume_from(root, resume, change, [head.loop]),
         Map.delete(ended, change), Map.put(stalled, change, head)}

      {change, head}, {ran, resume, ended, stalled} ->
        if MapSet.member?(ran, change),
          do: {ran, resume, Map.put(ended, change, {:wait, head.line, head.blocker}), stalled},
          else: {ran, resume, ended, stalled}
    end)
  end

  # `coding-loop/FR-665`: a failed change whose retry is due leaves `ran` and
  # resumes from the failed loop's branch; every other failed change keeps
  # its head's wait line.
  defp failed(root, heads, {ran, resume, ended}) do
    Enum.reduce(heads, {ran, resume, ended}, fn {change, head}, {ran, resume, ended} ->
      cond do
        not MapSet.member?(ran, change) ->
          {ran, resume, ended}

        head.case == :due ->
          {MapSet.delete(ran, change), resume_from(root, resume, change, [head.loop]),
           Map.delete(ended, change)}

        true ->
          {ran, resume, Map.put(ended, change, {:wait, head.line, head.blocker})}
      end
    end)
  end

  defp ended(root, ran, by_change) do
    newest =
      for {change, [l | _]} <- by_change,
          MapSet.member?(ran, change),
          l.outcome in [:failed, :stalled],
          into: %{},
          do: {change, l}

    ids = newest |> Map.values() |> Enum.map(& &1.id) |> Enum.uniq()

    last =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(loop_id in ^ids)
      |> Ash.read!()
      |> Map.new(&{&1.loop_id, &1.inserted_at})

    Map.new(newest, fn {change, l} ->
      at = (last[l.id] || l.inserted_at) |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      {change, {String.slice(l.id, 0, 8), l.outcome, at}}
    end)
  end

  # `coding-loop/FR-570`: after every path chose, a change at its daily ceiling
  # stays in `ran` with the ceiling's wait line and item.
  defp ceiling(root, config, rows, {ran, ended}, now) do
    ids =
      for r <- rows,
          r.status in ["approved", "in-progress"],
          not MapSet.member?(ran, r.id),
          do: r.id

    parked = Failures.ceiling(root, ids, %{now: now, health: config[:health]})
    Failures.park(root, config, parked)

    {Enum.into(Map.keys(parked), ran),
     Enum.reduce(parked, ended, fn {c, h}, acc -> Map.put(acc, c, {:wait, h.line, h.blocker}) end)}
  end

  # `coding-loop/FR-524`: a run parked on a person-owned red holds its change
  # until it is answered or the base or the change's tree moved past the park;
  # then the run is withdrawn and the change may start again.
  defp person_reds(root, commit, {ran, resume}, newest) do
    for run <- Inbox.waiting(root),
        park = person_park(root, run),
        park != nil,
        person_moved?(root, commit, run.change, park),
        reduce: {ran, resume} do
      {ran, resume} ->
        Inbox.withdraw_run(root, run, "the base or the change moved past its person-owned red")
        loops = if l = newest[run.change], do: [l], else: []
        {MapSet.delete(ran, run.change), resume_from(root, resume, run.change, loops)}
    end
  end

  # `coding-loop/FR-795`: a change held only by machine parks whose base moved
  # past them leaves `ran` and starts from its newest loop's branch; its line
  # stays in `ended` for its dependants, as every other head's does.
  defp machine_parks(root, parks, acc, newest) do
    for {change, head} <- parks, reduce: acc do
      {ran, resume, ended} ->
        ended = Map.put(ended, change, {:wait, head.line, head.blocker})

        if head.case == :moved do
          MachineParks.retry(root, head)
          {MapSet.delete(ran, change), resume_from(root, resume, change, [newest[change]]), ended}
        else
          {ran, resume, ended}
        end
    end
  end

  # A withdrawn run's change starts again from its newest loop's branch: an
  # orphan of an ended loop at once, a run waiting with no ask past `askless_after`.
  defp restart(root, runs, {ran, resume}, newest) do
    for run <- runs, reduce: {ran, resume} do
      {ran, resume} ->
        loops = if l = newest[run.change], do: [l], else: []
        {MapSet.delete(ran, run.change), resume_from(root, resume, run.change, loops)}
    end
  end

  # `coding-loop/FR-779`: a run held on a wait ends once what it waits on is on
  # the base, and its change starts again with no answer.
  defp held_lifts(root, commit, {ran, resume}, newest, known?) do
    for run <- Lagrange.Loop.Blocked.lift(root, commit, known: known?), reduce: {ran, resume} do
      {ran, resume} ->
        loops = if l = newest[run.change], do: [l], else: []
        {MapSet.delete(ran, run.change), resume_from(root, resume, run.change, loops)}
    end
  end

  # `coding-loop/FR-1945`: a change whose newest code loop ended converged or waiting
  # and that no other rule names still has open tasks (`decide/2` reads only the
  # unfinished ones from `ran`): it waits on its runs' asks, or on the next base
  # commit while a loop of it started at this one or its loop names no other, or
  # it starts again. A loop parked only on its own runs' holds, with more open
  # tasks than those runs, ends and frees the change for them (`coding-loop/FR-10234`).
  defp ended_with_open_tasks(root, commit, {ran, resume, ended}, newest, open) do
    asking = Enum.group_by(Inbox.waiting(root), & &1.change)

    holds =
      Map.new(Lagrange.Loop.Blocked.held(root), fn {run, data} -> {run.id, data["hold"]} end)

    tried = tried(root, commit)
    handed = Map.new(ran, &{&1, Lagrange.Loop.Train.handed(root, &1)})

    for change <- ran,
        not Map.has_key?(ended, change),
        match?(%{outcome: o} when o in [:converged, :waiting], newest[change]),
        reduce: {ran, resume, ended} do
      {ran, resume, ended} ->
        runs = asking[change] || []

        cond do
          held_only?(runs, holds, newest[change], open[change]) ->
            if newest[change].outcome == :waiting,
              do: LoopMove.finish(newest[change], :converged)

            {MapSet.delete(ran, change), resume_from(root, resume, change, [newest[change]]),
             ended}

          run = Enum.find(runs, &is_binary(&1.ask)) || List.first(runs) ->
            {ran, resume, Map.put(ended, change, run_wait(run, holds))}

          match?(%{kind: "land_queued"}, handed[change]) ->
            %{"branch" => branch, "head" => head} = handed[change].data

            line =
              "its branch #{branch} waits in the land queue at #{String.slice(head, 0, 9)}"

            {ran, resume,
             Map.put(ended, change, {:wait, line, "whose branch waits in the land queue"})}

          match?(%{kind: "land_returned"}, handed[change]) ->
            {MapSet.delete(ran, change), resume_from(root, resume, change, [newest[change]]),
             ended}

          MapSet.member?(tried, change) or newest[change].commit in [nil, commit] ->
            line =
              "its loop #{String.slice(newest[change].id, 0, 8)} ended #{newest[change].outcome} " <>
                "with open tasks at this base commit; it starts again on the next one"

            {ran, resume,
             Map.put(ended, change, {:wait, line, "which starts again on the next base commit"})}

          true ->
            {MapSet.delete(ran, change), resume_from(root, resume, change, [newest[change]]),
             ended}
        end
    end
  end

  defp held_only?([_ | _] = runs, holds, loop, open) when is_integer(open),
    do:
      length(runs) < open and
        Enum.all?(runs, &(is_binary(holds[&1.id]) and &1.loop_id == loop.id))

  defp held_only?(_runs, _holds, _loop, _open), do: false

  # `coding-loop/FR-2235`: a run a blocked note holds (`coding-loop/FR-779`)
  # names its hold, not an ask.
  defp run_wait(run, holds) do
    short = String.slice(run.id, 0, 8)

    case holds[run.id] do
      hold when is_binary(hold) ->
        {:wait, "its run #{short} holds on #{hold}, which lifts by itself",
         "whose run #{short} holds on #{hold}"}

      _ ->
        asked = run |> TaskRun.asked() |> String.split("\n") |> hd() |> String.slice(0, 200)

        {:wait, "its run #{short} waits on its ask: #{asked}",
         "whose run #{short} waits on its ask"}
    end
  end

  defp person_park(root, run) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(task_run_id == ^run.id and kind == "verdict")
    |> Ash.Query.sort([inserted_at: :desc, seq: :desc], prepend?: true)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
    |> case do
      %{data: %{"person_red" => [_ | _], "base" => base} = data} when is_binary(base) -> data
      _ -> nil
    end
  end

  defp person_moved?(root, commit, change, %{"base" => base} = park) do
    (commit != base and Git.ancestor?(root, base, commit)) or
      Git.tree(root, commit, change) != park["tree"]
  end

  defp resume_from(root, resume, change, loops) do
    loops
    |> Enum.find_value(fn loop ->
      branch = Lagrange.Loop.Worktree.branch(change, String.slice(loop.id, 0, 8))
      if Git.commit(root, "refs/heads/" <> branch), do: branch, else: attic(root, branch)
    end)
    |> case do
      nil -> resume
      from -> Map.put(resume, change, from)
    end
  end

  # `coding-loop/FR-12501`: `gc` moves an ended run's unlanded branch to the attic
  # (`coding-loop/FR-510`); the change still starts from it.
  defp attic(root, branch) do
    ref = "refs/loop-attic/" <> branch
    newest = ["--count=1", "--sort=-committerdate", "--format=%(refname)", ref, ref <> "-*"]

    case Git.run!(root, ["for-each-ref" | newest]) do
      "" -> nil
      name -> name
    end
  end

  defp orphan_limit(%{owner: @unit <> _}, unit_retries), do: unit_retries + 1
  defp orphan_limit(_loop, _unit_retries), do: Reap.limit()

  defp exhausted(root, exhausted, rows, config) do
    approved = for r <- rows, r.status == "approved", into: MapSet.new(), do: r.id
    crashes = for {change, {:crashed, n, loop}} <- exhausted, into: %{}, do: {change, {n, loop}}
    Crashes.alert(root, config, crashes, approved)

    wanted =
      for {change, {n, loop}} <- exhausted, MapSet.member?(approved, change) do
        run = String.slice(loop.id, 0, 8)
        by_hand = "run it by hand with mix lagrange.loop run #{change} --from #{run}"
        item = %{kind: "orphaned", change: change, key: "orphaned:#{change}:#{loop.id}"}
        evidence = "mix lagrange.loop log #{run}"

        case loop.owner do
          @unit <> _ = unit ->
            data = unit_failure(loop)

            Map.merge(item, %{
              addressee: "orchestrator",
              reason:
                "its loop ran in unit #{unit}, which failed #{n} times in a row (result #{data["result"]}); the watch no longer restarts it: #{by_hand}. The unit's last lines:\n#{data["tail"]}",
              evidence: evidence,
              data: data
            })

          _ ->
            Map.merge(item, %{
              addressee: "person",
              reason:
                "its loops were orphaned #{n} times in a row; the watch no longer restarts it: #{by_hand}",
              evidence: evidence
            })
        end
      end

    for item <- Inbox.sync(root, "orphaned:", wanted),
        item.addressee == "orchestrator",
        do: Inbox.announce(root, config, item)

    :ok
  end

  defp critical(root, rows) do
    keys =
      for r <- rows, r.status == "approved", r.finished, r.radius == "critical" do
        key = "archive:critical:#{r.id}"

        Inbox.open(root, %{
          kind: "archive",
          addressee: "person",
          change: r.id,
          reason: critical_reason(r.id),
          evidence: "openspec/changes/#{r.id}/tasks.md",
          key: key
        })

        key
      end

    Inbox.close(root, "archive:critical:", keys)
  end

  defp tried(root, commit) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "code" and commit == ^commit)
    |> Ash.read!()
    |> Enum.flat_map(& &1.changes)
    |> MapSet.new()
  end

  defp person_items(root) do
    for i <- Inbox.items(root),
        i.addressee == "person",
        is_binary(i.change),
        is_nil(i.closed_at),
        into: %{},
        do: {i.change, i.reason}
  end

  defp planning(root) do
    root
    |> live()
    |> Enum.filter(&(&1.kind == "plan"))
    |> Enum.flat_map(& &1.changes)
    |> MapSet.new()
  end

  defp unlanded(root, commit) do
    plans =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "plan")
      |> Ash.read!()

    ids = Enum.map(plans, & &1.id)

    parked =
      TaskRun
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(loop_id in ^ids and state == :waiting)
      |> Ash.read!()
      |> Map.new(fn run ->
        id = String.slice(run.id, 0, 8)

        {run.change,
         "its plan run #{id} waits on an answer (mix lagrange.loop answer #{id} TEXT); the watch does not plan it again"}
      end)

    released =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(loop_id in ^ids and kind in ["plan_landed", "answered"])
      |> Ash.read!()
      |> MapSet.new(& &1.loop_id)

    plans
    |> Enum.filter(&(&1.outcome != nil))
    |> Enum.group_by(&hd(&1.changes))
    |> Enum.reject(fn {change, _} -> Map.has_key?(parked, change) end)
    |> Enum.map(fn {change, loops} ->
      {change, Enum.max_by(loops, & &1.inserted_at, DateTime)}
    end)
    |> Enum.reject(fn {_change, loop} -> loop.outcome == :refused end)
    |> Enum.reject(fn {change, loop} ->
      loop.id in released or changed?(root, loop.commit, commit, change)
    end)
    |> Map.new(fn {change, loop} ->
      {change,
       "its plan run #{String.slice(loop.id, 0, 8)} ended #{loop.outcome} without landing; " <>
         "the watch plans it again once openspec/changes/#{change}/ changes on the base"}
    end)
    |> Map.merge(parked)
  end

  defp changed?(_root, nil, _commit, _change), do: false

  defp changed?(root, from, commit, change) do
    path = "openspec/changes/#{change}"

    Git.run(root, ["rev-parse", "#{from}:#{path}"]) !=
      Git.run(root, ["rev-parse", "#{commit}:#{path}"])
  end

  # coding-loop/FR-881: a divergence made only of the runner's own commits is
  # rebuilt on the upstream and healed in this tick; coding-loop/FR-883: any
  # other is one item for the person (the orchestrator's under
  # `heal_diverged: false`), its age revised as it grows.
  defp diverged(root, config, branch, {:diverged, local, up, ahead, behind, _subjects}, opts) do
    key = "diverged:#{branch}"
    commits = Git.local_only(root, up, local)

    case heal(root, config, branch, {local, up, commits}, opts) do
      :healed ->
        Inbox.close(root, "heal_unpushed:")
        Inbox.close(root, "diverged:")

      :unpushed ->
        unpushed(root, config, branch, commits)

      {:kept, why} ->
        Inbox.close(root, "heal_unpushed:")
        now = opts[:now] || DateTime.utc_now()
        hours = div(max(DateTime.to_unix(now) - Git.diverged_since(root, local, up), 0), 3600)
        addressee = if config[:heal_diverged] == false, do: "orchestrator", else: "person"

        reason =
          "base #{branch} diverged from its upstream #{hours} h ago: local #{local} holds " <>
            "#{commits(ahead)} the upstream lacks, upstream #{up} holds #{commits(behind)} " <>
            "the local lacks; #{why}; local only: #{listed(commits)}; new runs start from the upstream"

        if Enum.any?(Inbox.items(root), &(&1.key == key and &1.addressee != addressee)),
          do: Inbox.close(root, key)

        Inbox.alert(root, config, %{
          kind: "diverged",
          addressee: addressee,
          reason: reason,
          evidence: "git log --format='%h %an <%ae> %s' #{up}..#{local}",
          key: key
        })

        Inbox.revise(root, key, reason)
        Inbox.close(root, "diverged:", [key])
    end
  end

  defp diverged(root, _config, _branch, _, _opts) do
    Inbox.close(root, "heal_unpushed:")
    Inbox.close(root, "diverged:")
  end

  # coding-loop/FR-12435: a base `diverged/5` already named gets no second item;
  # one it cannot judge (no upstream set) is named here until it follows again.
  defp land_follow(root, base, push) do
    followed = Lagrange.Loop.Land.follow(root, base, push)

    items =
      with {:error, :push, reason} <- followed,
           nil <- Inbox.keyed(root, "diverged:" <> base),
           nil <- Inbox.keyed(root, "heal_unpushed:" <> base) do
        [
          %{
            kind: "unpushed",
            addressee: "orchestrator",
            key: "unfollowed:" <> base,
            reason: reason,
            evidence: "git log --oneline origin/#{base}..#{base}"
          }
        ]
      else
        _ -> []
      end

    Inbox.sync(root, "unfollowed:", items)
    followed
  end

  # `deployment/FR-1936`: the public `main`, fetched read only into
  # `refs/public/main`; commits the mirror's `main` lacks keep one item and are
  # pushed once as `train/public-SHA12` for the train to merge through its gates.
  defp public_ahead(root, config, base) do
    case config[:public] do
      url when is_binary(url) -> public_check(root, config, base, url)
      _ -> :ok
    end
  end

  defp public_check(root, config, base, url) do
    repo = repo_name(root)
    key = "public-ahead:" <> repo

    case Git.run(root, ["fetch", "-q", "--no-tags", url, "+refs/heads/main:refs/public/main"]) do
      {:ok, _} ->
        public = Git.run!(root, ["rev-parse", "refs/public/main"])
        mirror = Git.run!(root, ["rev-parse", "refs/remotes/origin/#{base}"])

        if Git.ancestor?(root, public, mirror),
          do: Inbox.close(root, key),
          else: public_ahead_item(root, config, key, {repo, public, mirror})

      {:error, {_status, reason}} ->
        Ash.create!(
          Event,
          %{
            repo_root: root,
            kind: "public_check",
            data: %{"repo" => repo, "reason" => String.trim(reason)}
          },
          action: :record
        )

        :ok
    end
  end

  defp public_ahead_item(root, config, key, {repo, public, mirror}) do
    fork =
      case Git.run(root, ["merge-base", public, mirror]) do
        {:ok, sha} -> sha
        {:error, _} -> "none"
      end

    count = fn range -> String.to_integer(Git.run!(root, ["rev-list", "--count", range])) end
    public_only = count.("#{mirror}..#{public}")
    mirror_only = count.("#{public}..#{mirror}")
    branch = "train/public-" <> String.slice(public, 0, 12)

    reason =
      "the public main of #{repo} at #{public} holds #{public_only} commits the mirror's main " <>
        "#{mirror} lacks, and the mirror holds #{mirror_only} the public lacks; merge base #{fork}; " <>
        "#{branch} brings them in through the train"

    data = %{
      "public" => public,
      "mirror" => mirror,
      "base" => fork,
      "public_only" => public_only,
      "mirror_only" => mirror_only
    }

    Inbox.alert(root, config, %{
      kind: "public_ahead",
      addressee: "orchestrator",
      reason: reason,
      evidence: "git log --oneline #{mirror}..#{public}",
      key: key,
      data: data
    })

    Inbox.revise(root, key, reason, data)
    train_public(root, repo, public, branch)
  end

  defp train_public(root, repo, public, branch) do
    pushed =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "public_train" and fragment("?->>'public' = ?", data, ^public))
      |> Ash.Query.limit(1)
      |> Ash.read!()

    pushed? = pushed != []

    if not pushed? do
      Git.run!(root, ["push", "-q", "origin", "#{public}:refs/heads/#{branch}"])

      Ash.create!(
        Event,
        %{
          repo_root: root,
          kind: "public_train",
          data: %{"repo" => repo, "public" => public, "branch" => branch}
        },
        action: :record
      )
    end

    :ok
  end

  defp repo_name(root) do
    case Git.run(root, ["remote", "get-url", "origin"]) do
      {:ok, url} -> url |> String.trim_trailing("/") |> Path.basename() |> Path.rootname(".git")
      {:error, _} -> Path.basename(root)
    end
  end

  # `coding-loop/FR-967`: a `checkout_lag` event each time the lag changes, and one
  # item while commits of loop code have been missing for more than 6 hours.
  @lag_seconds 6 * 3600

  defp checkout_lag(root, config, base, opts) do
    lag = Lagrange.Loop.Status.checkout_lag(root, config, base)
    now = DateTime.to_unix(opts[:now] || DateTime.utc_now())
    key = "checkout-lag:" <> root

    data = for {k, v} <- lag, into: %{}, do: {Atom.to_string(k), v}
    figures = ["commits", "loop", "oldest", "loop_oldest"]

    last =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "checkout_lag")
      |> Ash.read!()
      |> List.last()
      |> case do
        %{data: d} -> Map.take(d, figures)
        nil -> %{"commits" => 0, "loop" => 0, "oldest" => nil, "loop_oldest" => nil}
      end

    if Map.take(data, figures) != last,
      do:
        Ash.create!(Event, %{repo_root: root, kind: "checkout_lag", data: data}, action: :record)

    cond do
      lag.loop == 0 ->
        Inbox.close(root, key)

      now - lag.loop_oldest > @lag_seconds ->
        reason =
          "the loop checkout #{root} lacks #{lag.loop} commits of loop code of #{lag.branch}, " <>
            "the oldest #{Lagrange.Loop.Status.lag_hours(lag.loop_oldest, now)} h old " <>
            "(#{lag.commits} commits behind in all)"

        Inbox.alert(root, config, %{
          kind: "checkout_lag",
          addressee: "orchestrator",
          reason: reason,
          evidence: "mix lagrange.loop status of #{root}, its checkout: line",
          key: key
        })

        Inbox.revise(root, key, reason)

      true ->
        :ok
    end
  end

  defp heal(root, config, branch, {local, up, commits}, opts) do
    email =
      case Git.run(root, ["config", "user.email"]) do
        {:ok, email} -> email
        {:error, _} -> nil
      end

    cond do
      config[:heal_diverged] == false ->
        {:kept, "heal_diverged: false keeps the local base"}

      not Enum.all?(commits, &runner_commit?(&1, email)) ->
        {:kept, "a local-only commit is not the runner's, so the local base is kept"}

      config[:push] != true ->
        :unpushed

      true ->
        rebuild(root, branch, {local, up, commits}, opts)
    end
  end

  # coding-loop/FR-1645, coding-loop/FR-12435: a non-merge commit is the
  # runner's only with its `Loop-Run:` trailer; a merge's local-only parents
  # are listed and tested on their own.
  defp runner_commit?(commit, email) do
    is_binary(email) and String.ends_with?(commit.author, "<#{email}>") and
      commit.approved -- ["runner"] == [] and
      (commit.merge or commit.run != [])
  end

  # coding-loop/FR-1644: a heal on a host whose landings do not push would
  # rebuild again on every upstream move, so the base is kept and the person
  # gets one item naming the setting and the commits.
  defp unpushed(root, config, branch, commits) do
    key = "heal_unpushed:#{branch}"
    Inbox.close(root, "diverged:")

    Inbox.alert(root, config, %{
      kind: "heal_unpushed",
      addressee: "person",
      reason:
        "base #{branch} diverged from its upstream only by the runner's commits, but the " <>
          "loop settings do not set `loop: [push: true]` and the host profile gives no " <>
          "`push: true` (coding-loop/FR-1545), so a heal " <>
          "would land on the local #{branch} alone and diverge again; set push: or rebuild " <>
          "by hand; local only: #{listed(commits)}",
      evidence: "git log --format='%h %an <%ae> %s' #{branch}@{upstream}..#{branch}",
      key: key
    })

    Inbox.close(root, "heal_unpushed:", [key])
  end

  defp rebuild(root, branch, {local, up, commits}, opts) do
    stamp = Calendar.strftime(opts[:now] || DateTime.utc_now(), "%Y%m%dT%H%M%SZ")
    land = "heal/#{branch}-#{stamp}"
    worktrees = opts[:worktrees] || worktrees_dir(root, opts[:profile])
    lane = Path.join([worktrees, "train", String.replace(land, "/", "-")])
    kept = "refs/loop/diverged/" <> stamp
    change = commits |> Enum.flat_map(& &1.change) |> List.first()

    with :ok <- Git.rebuild(root, lane, land, up, commits),
         {:ok, _} <- Git.run(root, ["update-ref", kept, local], env: Git.runner_env()),
         {:ok, _} <- Queue.enqueue(root, land, change: change, lane: lane),
         {:moved, :ok} <- {:moved, Git.move(root, branch, up)} do
      Ash.create!(
        Event,
        %{
          repo_root: root,
          kind: "base_healed",
          data: %{"old" => local, "upstream" => up, "branch" => land, "kept" => kept}
        },
        action: :record
      )

      :healed
    else
      {:conflict, sha} ->
        {:kept, "rebuilding the local-only commits on the upstream conflicts at #{short(sha)}"}

      stopped ->
        if match?({:moved, _}, stopped), do: Queue.dequeue(root, land)
        _ = Git.run(root, ["worktree", "remove", "--force", lane])
        _ = Git.run(root, ["branch", "-D", land])
        {:kept, "the heal stopped and kept the local base: #{inspect(stopped)}"}
    end
  end

  defp listed(commits) do
    shown =
      commits
      |> Enum.take(5)
      |> Enum.map_join("; ", &"#{short(&1.commit)} #{&1.subject} by #{&1.author}")

    if length(commits) > 5, do: shown <> "; and #{length(commits) - 5} more", else: shown
  end

  defp short(sha), do: String.slice(sha, 0, 9)

  defp commits(1), do: "1 commit"
  defp commits(n), do: "#{n} commits"

  # `coding-loop/FR-293`, design D5: a live loop the adoption left without a key
  # is stopped. A loop another pass ended first keeps nothing, so a kept ref is
  # never replaced by a clean worktree's.
  defp duplicates(root, path) do
    for loop <- LoopMove.keyless(root),
        [_ | _] = holding <- [LoopMove.holding(root, loop.changes || [])] do
      stop_unit(loop.owner, path)

      with {:ok, %{outcome: outcome} = loop} when outcome in [nil, :waiting] <-
             Ash.get(Loop, loop.id),
           {:ok, refs} <- keep_runs(loop) do
        reason = "it ran beside the loop that holds its change"
        record_unit(root, loop, "duplicate", %{"owner" => loop.owner, "reason" => reason})
        LoopMove.finish(loop, :failed)
        duplicate_item(root, loop, holding, refs)
      end
    end
  end

  defp keep_runs(%{worktree: worktree} = loop) when is_binary(worktree) do
    if File.dir?(worktree) do
      runs = TaskRun |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id}) |> Ash.read!()

      {:ok,
       for run <- runs, run.state == :running do
         ref = "refs/loop/#{String.slice(run.id, 0, 8)}/#{run.task}"
         {:ok, _} = Lagrange.Loop.Worktree.keep(worktree, ref)
         ref
       end}
    else
      {:ok, []}
    end
  rescue
    e ->
      Logger.warning("loop #{loop.id}: its diff was not kept: #{Exception.message(e)}")
      {:error, e}
  end

  defp keep_runs(_loop), do: {:ok, []}

  defp duplicate_item(root, loop, [{change, _, _} | _] = holding, refs) do
    run = String.slice(loop.id, 0, 8)
    kept = if refs == [], do: "", else: "; its work is kept at #{Enum.join(refs, ", ")}"

    Inbox.open(root, %{
      kind: "duplicate",
      addressee: "person",
      change: change,
      key: "duplicate:#{loop.id}",
      reason:
        "loop #{loop.id} ran beside the loop that holds its change and was stopped: " <>
          Enum.map_join(holding, "; ", &elem(&1, 2)) <> kept,
      evidence: "mix lagrange.loop log #{run}"
    })
  end

  # `coding-loop/FR-301`: a running loop is reaped when its owner is gone or
  # its key lapsed, whichever comes first; a lapsed loop's unit is stopped.
  defp orphans(root, path, config) do
    lapsed = lapsed(root)

    for %{loop: loop} <- live(root),
        lapse <- [lapsed[loop.id]],
        lapse || (loop.owner && not alive?(loop.owner, path)) do
      data =
        if loop.owner, do: unit_state(loop.owner, path, config[:health][:tail_lines]), else: %{}

      if lapse, do: stop_unit(loop.owner, path)

      # `coding-loop/FR-324`: a unit the host killed ended in a platform crash.
      data =
        case Crashes.unit_class(data["result"], data["tail"]) do
          nil -> data
          class -> Map.put(data, "class", class)
        end

      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: root,
          kind: "orphaned",
          data:
            data
            |> Map.merge(%{
              "owner" => loop.owner,
              "harness" => lapse != nil or data["class"] == "platform"
            })
            |> Map.merge(lapse || %{})
        },
        action: :record
      )

      if data["result"] == "oom-kill" or String.contains?(data["tail"] || "", @oom),
        do:
          oom_killed(
            root,
            {config, path},
            data["unit"],
            {data["unit"], System.os_time(:second)},
            loop
          )

      LoopMove.finish(loop, :failed)
      run_ended(root, config, loop, orphan_reason(loop.owner, lapse))
    end
  end

  # `coding-loop/FR-1963`: an active run unit whose loop already ended in the
  # database, or whose live loop recorded nothing for `limit_wait` seconds with no
  # process but the VM's in its unit and no load or usage wait, is stopped, and
  # such a live loop ends failed as an orphan, so its locks and slot free.
  defp ended_units(root, path, config, cgroups) do
    case systemd(path, "systemctl", run_units()) do
      {:ok, out} ->
        units =
          for line <- String.split(out, "\n"),
              [_, unit, id] <- [Regex.run(~r/^(lagrange-loop-([0-9a-f]{8}))\.service\s/, line)],
              do: {unit, id}

        loops =
          if units == [],
            do: %{},
            else:
              Loop
              |> Ash.Query.for_read(:in_repo, %{repo_root: root})
              |> Ash.read!()
              |> Map.new(&{String.slice(&1.id, 0, 8), &1})

        for {unit, id} <- units,
            loop = loops[id],
            loop != nil,
            reason = unit_end(loop, {unit, path, cgroups}, config),
            not behind_landing?(root, id) do
          stop_unit(unit, path)
          data = %{"unit" => unit, "owner" => loop.owner, "reason" => reason}
          record_unit(root, loop, "unit_stopped", data)
          data = Map.put(data, "harness", true)

          if is_nil(loop.outcome) do
            record_unit(root, loop, "orphaned", data)
            LoopMove.finish(loop, :failed)
            run_ended(root, config, loop, reason)
          end
        end

      {:error, _} ->
        []
    end
  end

  defp record_unit(root, loop, kind, data),
    do:
      Ash.create!(Event, %{loop_id: loop.id, repo_root: root, kind: kind, data: data},
        action: :record
      )

  # An ended loop's unit gets `stale_after` seconds to finish its own clean-up.
  defp unit_end(loop, {unit, path, cgroups}, config) do
    now = DateTime.utc_now()
    events = Event |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id}) |> Ash.read!()
    last = events |> Enum.map(& &1.inserted_at) |> Enum.max(DateTime, fn -> loop.inserted_at end)
    silent = DateTime.diff(now, last)
    bound = config[:limit_wait]

    cond do
      loop.outcome != nil and silent > config[:stale_after] ->
        "its loop already ended #{loop.outcome}"

      loop.outcome != nil ->
        nil

      silent > bound and is_map_key(GateWait.open(now), loop.id) ->
        nil

      silent > bound and not turn_waits?(events, now) and not landing?(loop) and
          not agent?(unit, path, cgroups) ->
        "no record for #{silent} s, over the turn bound of #{bound} s, and no agent process"

      silent > bound and silenced?(silent, Config.silent_stop_after(config), events, now) and
          not agent?(unit, path, cgroups) ->
        "no record for #{silent} s, over the silence bound of " <>
          "#{Config.silent_stop_after(config)} s under the load hold or a wait, and no agent process"

      true ->
        nil
    end
  end

  # `coding-loop/FR-10474`: a run queued behind another branch's live landing waits for it
  # however long that takes.
  defp behind_landing?(root, run) do
    case Queue.status(root) do
      %{lander: %{} = lander, queue: queue} ->
        mine = own_entry(queue, run)
        mine != nil and mine["branch"] != lander["branch"]

      _no_lander ->
        false
    end
  end

  # `coding-loop/FR-12500`: a run's own landing, waiting or running, records no event; it is
  # judged by the silence bound alone while the process that queued it lives.
  defp landing?(loop),
    do: own_entry(Queue.queue(loop.repo_root), String.slice(loop.id, 0, 8)) != nil

  defp own_entry(queue, run),
    do:
      Enum.find(
        queue,
        &(String.ends_with?(&1["branch"], "/" <> run) and Queue.Lock.live?(&1["owner"]))
      )

  # `coding-loop/FR-1993`: the load hold excuses a silent run only up to the
  # silence bound; a usage-limit wait still excuses it until its `limit_until`.
  defp silenced?(_silent, nil, _events, _now), do: false

  defp silenced?(silent, stop, events, now),
    do: silent > stop and not Enum.any?(events, &waits_until?(&1, now))

  # `coding-loop/FR-2046`: one orchestrator item per change whose run the watch ended.
  defp run_ended(root, config, loop, reason) do
    run = String.slice(loop.id, 0, 8)
    change = List.first(loop.changes || [])
    key = "run_ended:" <> (change || loop.id)

    reason =
      "run #{run}: #{reason}; the watch ended it, its work is kept under the run's ref " <>
        "and resumed once by the orphan rule"

    Inbox.alert(root, config, %{
      kind: "run_ended",
      addressee: "orchestrator",
      change: change,
      reason: reason,
      evidence: "mix lagrange.loop log #{run}",
      key: key
    })

    Inbox.revise(root, key, reason)
  end

  defp orphan_reason(_owner, %{"renewed_at" => at}), do: "its key lapsed, last renewed #{at}"
  defp orphan_reason(@unit <> _ = unit, nil), do: "its unit #{unit} is not active"
  defp orphan_reason(owner, nil), do: "its process #{owner} is gone"

  @waits ~w(task_land_queued slot_waiting slot_wait)

  # A turn that waits on the usage limit (a `turn_waiting` event whose `limit_until`
  # is ahead) or on the host's load (an active `load:` hold), and a loop whose newest
  # event is its wait for the lander or a slot, is silent by design.
  defp turn_waits?(events, now) do
    Enum.any?(events, &waits_until?(&1, now)) or
      match?(%{kind: kind} when kind in @waits, Enum.max_by(events, & &1.seq, fn -> nil end)) or
      Lagrange.Loop.Store.Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(like(target, "load:%"))
      |> Ash.exists?()
  end

  defp waits_until?(%{kind: "turn_waiting", data: %{"limit_until" => until}}, now) do
    case DateTime.from_iso8601(until) do
      {:ok, at, _} -> DateTime.after?(at, now)
      _ -> false
    end
  end

  defp waits_until?(_event, _now), do: false

  @vm ~w(beam.smp erl_child_setup inet_gethost epmd)

  defp agent?(unit, path, cgroups) do
    with {:ok, cg} <-
           systemd(path, "systemctl", ["--user", "show", "-p", "ControlGroup", "--value", unit]),
         {:ok, procs} <- File.read(Path.join(cgroups, String.trim(cg) <> "/cgroup.procs")) do
      procs
      |> String.split()
      |> Enum.any?(fn pid ->
        case comm(pid) do
          "" -> false
          comm -> comm not in @vm or gate?(pid)
        end
      end)
    else
      _ -> true
    end
  end

  # `coding-loop/FR-10149`: the runner's own mix children (format, a gate step,
  # deps, a compile) count as work too. `mix test` is left out: it stands for
  # the loop's VM in the watch's tests.
  @gates ~w(gatehouse.run precommit prepush gatehouse.step gatehouse.remote format deps.get
            deps.compile compile)

  # A VM that runs a gate or a runner's mix child: it writes no loop event for
  # as long as it runs.
  defp gate?(pid) do
    pid
    |> argv()
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.any?(fn [mix, task] -> Path.basename(mix) == "mix" and task in @gates end)
  end

  defp argv(pid) do
    case File.read("/proc/#{pid}/cmdline") do
      {:ok, line} ->
        String.split(line, <<0>>, trim: true)

      _ ->
        case Lagrange.Loop.Spawn.cmd("ps", ["-o", "args=", "-p", pid],
               stderr_to_stdout: true,
               deadline: 10_000
             ) do
          {out, 0} -> String.split(out)
          _ -> []
        end
    end
  end

  defp comm(pid) do
    case File.read("/proc/#{pid}/comm") do
      {:ok, comm} ->
        String.trim(comm)

      _ ->
        case Lagrange.Loop.Spawn.cmd("ps", ["-o", "comm=", "-p", pid],
               stderr_to_stdout: true,
               deadline: 10_000
             ) do
          {out, 0} -> out |> String.trim() |> Path.basename()
          _ -> ""
        end
    end
  end

  # The running loops of `root` whose key expired, by loop id, with what the
  # `orphaned` event names: holder, last renewal and the reason.
  defp lapsed(root) do
    now = DateTime.utc_now()

    Lease
    |> Ash.Query.filter(repo_root == ^root and not is_nil(expires_at) and expires_at < ^now)
    |> Ash.read!()
    |> Map.new(
      &{&1.loop_id,
       %{
         "holder" => &1.holder,
         "renewed_at" => DateTime.to_iso8601(&1.renewed_at),
         "reason" => "lease lapsed"
       }}
    )
  end

  defp stop_unit(@unit <> _ = unit, path),
    do: systemd(path, "systemctl", ["--user", "stop", unit])

  defp stop_unit(_owner, _path), do: :ok

  # `coding-loop/FR-446`, `coding-loop/FR-449`: with a pool of warm slots, each tick
  # returns the slots of loops that ended and builds the seed of the base's lock key
  # when it is not whole (`:warm`, the options of `Lagrange.Loop.Warm.refresh/4`).
  defp return_slots(root, commit, opts) do
    if pool = pool(opts), do: Gc.apply(root, Gc.slots(root, commit, pool.dir))
  end

  defp warm(root, commit, opts) do
    pool = pool(opts)
    if pool[:warm], do: Lagrange.Loop.Warm.refresh(root, commit, pool, opts[:warm] || [])
  end

  defp pool(opts), do: opts[:slots] || Lagrange.Loop.HostProfile.pool(opts[:profile])

  # Each kill the manager recorded in the journal of the watch's own unit, once by its
  # time (`coding-loop/FR-322`).
  defp own_kills(_root, _config, _path, nil), do: :ok

  defp own_kills(root, config, path, unit) do
    case systemd(path, "journalctl", ~w(--user -u #{unit} -o short-unix --no-pager -n 500)) do
      {:ok, out} ->
        for line <- String.split(out, "\n"),
            String.contains?(line, @oom),
            [at | _] <- [String.split(line, " ", parts: 2)],
            {second, _} <- [Integer.parse(at)],
            do: oom_killed(root, {config, path}, unit, {unit <> "@" <> at, second}, nil)

        :ok

      {:error, _} ->
        :ok
    end
  end

  defp oom_killed(root, host, unit, {key, at}, loop) do
    seen =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "oom_killed" and fragment("?->>'key'", data) == ^key)
      |> Ash.exists?()

    if not seen do
      Ash.create!(
        Event,
        %{
          loop_id: loop && loop.id,
          repo_root: root,
          change: loop && hd(loop.changes),
          kind: "oom_killed",
          data: %{"unit" => unit, "key" => key}
        },
        action: :record
      )

      oom_item(root, host, unit, at)
    end
  end

  @runs_slice "lagrange-runs.slice"
  @one_overrun_s 120

  # `coding-loop/FR-322`: the kills of one slice at most two minutes apart are one item.
  defp oom_item(root, {config, path}, unit, at) do
    slice = shown(path, unit, ["Slice"])["Slice"]
    slice = if slice in [nil, ""], do: @runs_slice, else: slice
    memory = shown(path, slice, ["MemoryPeak", "MemoryMax"])

    open =
      Item
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(
        kind == "oom_killed" and fragment("?->>'slice'", data) == ^slice and
          fragment("abs((?->>'at')::bigint - ?::bigint)", data, ^at) <= ^@one_overrun_s
      )
      |> Ash.Query.limit(1)
      |> Ash.read_one!()

    units = Enum.uniq(((open && open.data["units"]) || []) ++ [unit])
    key = if open, do: open.key, else: "oom_killed:#{slice}:#{at}"
    data = %{"slice" => slice, "at" => at, "units" => units}

    reason =
      "systemd-oomd or the kernel's OOM killer ended #{Enum.join(units, ", ")} in #{slice}, whose " <>
        "memory peaked at #{megabytes(memory["MemoryPeak"])} of a limit of " <>
        "#{megabytes(memory["MemoryMax"])}. Check the turn limit (mix lagrange.loop limits) and " <>
        "the MemoryMax of #{slice}"

    Inbox.alert(root, config, %{
      kind: "oom_killed",
      addressee: "orchestrator",
      key: key,
      reason: reason,
      evidence: "journalctl --user -u #{unit}",
      data: data
    })

    Inbox.revise(root, key, reason, data)
  end

  defp megabytes(value) do
    case Integer.parse(value || "") do
      {bytes, ""} -> "#{div(bytes, 1_048_576)} MB"
      _ -> if value == "infinity", do: "none", else: "unknown"
    end
  end

  defp shown(path, unit, names) do
    case systemd(
           path,
           "systemctl",
           ["--user", "show"] ++ Enum.flat_map(names, &["-p", &1]) ++ [unit]
         ) do
      {:ok, out} -> properties(out)
      {:error, _} -> %{}
    end
  end

  defp properties(out) do
    for l <- String.split(out, "\n"),
        [k, v] <- [String.split(l, "=", parts: 2)],
        into: %{},
        do: {k, v}
  end

  defp unit_failure(loop) do
    Event
    |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
    |> Ash.Query.filter(kind == "orphaned")
    |> Ash.read!()
    |> Enum.map(& &1.data)
    |> List.last(%{})
    |> Map.take(~w(unit result status tail))
  end

  defp unit_state(@answer_unit <> _ = unit, path, tail_lines),
    do: journal(unit, path, tail_lines)

  defp unit_state(@unit <> _ = unit, path, tail_lines), do: journal(unit, path, tail_lines)
  defp unit_state(_owner, _path, _tail_lines), do: %{}

  defp journal(unit, path, tail_lines) do
    result =
      case systemd(path, "systemctl", [
             "--user",
             "show",
             "-p",
             "Result",
             "-p",
             "ExecMainStatus",
             unit
           ]) do
        {:ok, out} ->
          props = properties(out)
          %{"result" => props["Result"], "status" => props["ExecMainStatus"]}

        {:error, text} ->
          %{"result" => text}
      end

    tail =
      case systemd(path, "journalctl", [
             "--user",
             "-u",
             unit,
             "-n",
             to_string(tail_lines),
             "-o",
             "cat",
             "--no-pager"
           ]) do
        {:ok, out} -> out
        {:error, text} -> text
      end

    Map.merge(result, %{"unit" => unit, "tail" => tail})
  end

  defp systemd(path, name, args) do
    case Lagrange.Loop.Spawn.cmd(find(name, path) || name, args,
           stderr_to_stdout: true,
           deadline: 60_000
         ) do
      {out, 0} -> {:ok, out}
      {out, code} -> {:error, "unavailable: #{name} exited #{code}: #{String.trim(out)}"}
    end
  rescue
    e in ErlangError -> {:error, "unavailable: #{name}: #{Exception.message(e)}"}
  end

  @doc """
  Whether the loop owner `owner` still runs: a run or delivery unit the
  user manager reports active (its `systemctl` found on `path`), else a
  live process id. A `systemctl` that fails or runs past its deadline says
  nothing of the unit, which then counts as running.
  """
  @spec alive?(String.t(), String.t()) :: boolean()
  def alive?(@unit <> _ = unit, path), do: active?(unit, path)
  def alive?(@answer_unit <> _ = unit, path), do: active?(unit, path)
  def alive?(@staging_unit <> _ = unit, path), do: active?(unit, path)

  def alive?(owner, _path) do
    if owner == System.pid(),
      do: true,
      else:
        match?(
          {_, 0},
          Lagrange.Loop.Spawn.cmd("kill", ["-0", owner], stderr_to_stdout: true, deadline: 10_000)
        )
  end

  defp active?(unit, path) do
    case systemd(path, "systemctl", ["--user", "show", "-p", "ActiveState", "--value", unit]) do
      {:ok, state} -> String.trim(state) in ~w(active activating reloading deactivating)
      {:error, _} -> find("systemctl", path) != nil
    end
  end

  @doc """
  Whether a watch of `root` is live on any host (`coding-loop/FR-461`): a
  connection to the loop's database carries the watch's `application_name`.
  """
  @spec watching?(Path.t()) :: boolean()
  def watching?(root) do
    name = "lagrange-loop:watch:" <> Path.basename(root)
    name = binary_part(name, 0, min(byte_size(name), 63))

    case Lagrange.Loop.Repo.query(
           "SELECT 1 FROM pg_stat_activity WHERE application_name = $1 LIMIT 1",
           [name]
         ) do
      {:ok, %{num_rows: n}} -> n > 0
      {:error, _} -> false
    end
  end

  @root_key "lagrange.watchRoot"

  @doc "Marks `root` in its git config as the repository root a watch runs in (`coding-loop/FR-2768`)."
  @spec mark_root(Path.t()) :: :ok
  def mark_root(root) do
    _ = Git.run(root, ["config", @root_key, "true"])
    :ok
  end

  @doc """
  `:ok`, or the refusal of a commit `what` in `root` when `root` is marked a
  watch's repository root or its mark cannot be read (`coding-loop/FR-2768`).
  """
  @spec commit_refusal(Path.t(), String.t()) :: :ok | {:error, String.t()}
  def commit_refusal(root, what) do
    case Git.run(root, ["config", "--type=bool", "--get", @root_key]) do
      {:ok, "false"} -> :ok
      {:error, {1, _}} -> :ok
      found -> {:error, root_refusal(root, what, found)}
    end
  end

  defp root_refusal(root, what, {:ok, _}),
    do:
      "#{root} is the repository root of a loop's watch, which stays on its base and holds no commit " <>
        "its mirror lacks; #{what} belongs in a work checkout pushed to the mirror: run it there"

  defp root_refusal(root, what, {:error, {_, out}}),
    do:
      "cannot read #{@root_key} of #{root} (#{String.trim(out)}), so it may be a watch's repository " <>
        "root; #{what} belongs in a work checkout pushed to the mirror: run it there"

  @doc "The reason starts are held in `root`, or `nil`: a pause of every loop or of this repository."
  @spec paused(Path.t()) :: String.t() | nil
  def paused(root) do
    Hold
    |> Ash.Query.for_read(:active)
    |> Ash.read!()
    |> Enum.find_value(fn h ->
      if h.target == "all" and (is_nil(h.repo_root) or h.repo_root == root),
        do: "paused by #{h.by}: #{h.reason}"
    end)
  end

  defp launch(root, kind, changes, rows, commit, base, opts) do
    {resume, opts} = Keyword.pop(opts, :resume, %{})
    {stalled, opts} = Keyword.pop(opts, :stalled, %{})
    from = Map.take(resume, changes)
    stalled = Map.take(stalled, changes)
    finding = finding(stalled, commit)
    opts = if finding == %{}, do: opts, else: Keyword.put(opts, :stalled, finding)
    opts = if from == %{}, do: opts, else: Keyword.put(opts, :from, from)

    locks =
      rows |> Enum.filter(&(&1.id in changes)) |> Enum.flat_map(& &1.locks) |> Enum.uniq()

    locks = if kind == "plan", do: [], else: locks

    depends = Map.new(rows, &{&1.id, Enum.filter(&1.open, fn d -> d in changes end)})

    params =
      root
      |> Lagrange.Loop.Inputs.at(commit)
      |> Map.merge(%{
        repo_root: root,
        changes: changes,
        base: base,
        kind: kind,
        locks: locks,
        owner: System.pid()
      })

    data =
      %{
        "commit" => commit,
        "kind" => kind,
        "changes" => changes,
        "locks" => locks,
        "resumed" => from,
        "depends" => depends
      }
      |> Map.merge(retries(stalled))
      |> Map.merge(if finding == %{}, do: %{}, else: %{"stalled" => finding})

    case LoopMove.start(params) do
      {:ok, loop} -> root |> started(kind, loop, base, depends, data, opts) |> restarted(stalled)
      {:refused, _} -> start_refused(root, changes)
      {:error, error} -> raise Ash.Error.to_error_class(error)
    end
  end

  # `coding-loop/FR-2152`: the answer that started `loop` closes with it.
  defp restarted(loop, stalled) do
    for {_change, %{item: item}} <- stalled,
        do: Inbox.close_item(item, "restarted as loop #{String.slice(loop.id, 0, 8)}")

    loop
  end

  # `coding-loop/FR-293`: a start that another loop's key refuses is recorded
  # once per held change, and the tick goes on.
  defp start_refused(root, changes) do
    for {change, loop, text} <- LoopMove.holding(root, changes) do
      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          kind: "start_refused",
          data: %{"change" => change, "holder" => loop.id, "reason" => text}
        },
        action: :record
      )
    end

    nil
  end

  defp started(root, kind, loop, base, depends, data, opts) do
    changes = loop.changes

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: hd(changes),
        kind: "watch_started",
        data: data
      },
      action: :record
    )

    case Keyword.get_lazy(opts, :start, fn -> if unit?(path(opts)), do: :unit, else: :task end) do
      :unit ->
        unit(root, loop, base, opts)

      :task ->
        runner_opts = Keyword.merge(opts, loop: loop, base: base, depends: depends)
        Task.start(fn -> guarded(root, kind, changes, loop, runner_opts) end)

      fun when is_function(fun, 3) ->
        fun.(kind, changes, Keyword.merge(opts, loop: loop, base: base, depends: depends))
    end

    loop
  end

  # `coding-loop/FR-476`: a retry's start event names the stalled loop and
  # the retry's number and the retries allowed, by change.
  defp retries(stalled) when stalled == %{}, do: %{}

  defp retries(stalled) do
    %{
      "retry_of" => Map.new(stalled, fn {c, h} -> {c, h.loop.id} end),
      "retry" => Map.new(stalled, fn {c, h} -> {c, h.retry} end),
      "retries" => Map.new(stalled, fn {c, h} -> {c, h.of} end)
    }
    |> Map.merge(
      case for {c, %{item: item}} <- stalled, into: %{}, do: {c, item.id} do
        answers when answers == %{} -> %{}
        answers -> %{"answers" => answers}
      end
    )
  end

  # `coding-loop/FR-477`: what the retry's first turn on the stalled task
  # carries, by change, as the start event records it.
  defp finding(stalled, commit) do
    Map.new(stalled, fn {c, h} ->
      {c,
       %{
         "loop" => h.loop.id,
         "task" => h.task,
         "finding" => h.finding,
         "base" => h.base,
         "head" => commit
       }
       |> then(&if(h[:answer], do: Map.put(&1, "answer", h.answer), else: &1))}
    end)
  end

  defp path(opts), do: opts[:path] || Lagrange.Env.get("PATH", "")

  defp find(name, path) do
    case :os.find_executable(String.to_charlist(name), String.to_charlist(path)) do
      false -> nil
      found -> List.to_string(found)
    end
  end

  defp unit?(path), do: Lagrange.Loop.Limits.managed?(path)

  defp start_mode(opts), do: if(unit?(path(opts)), do: :unit, else: :task)

  # `coding-loop/FR-598`: the lander runs as `start` runs a loop, without a wait.
  defp train(root, config, opts) do
    start =
      case opts[:start] do
        :unit ->
          fn -> lander_unit(root, opts) end

        :task ->
          fn ->
            Task.start(fn -> Gatehouse.OpenSpec.Land.run(root) end)
            :ok
          end

        fun when is_function(fun, 3) ->
          fn ->
            fun.("land", [], root: root)
            :ok
          end
      end

    worktrees = opts[:worktrees] || worktrees_dir(root, opts[:profile])

    Lagrange.Loop.Train.intake(root, config, worktrees,
      prepare: Keyword.get(opts, :prepare, true),
      warm: pool(opts)[:warm]
    )

    Lagrange.Loop.Train.handed_off(root, config)

    Lagrange.Loop.Train.lander(root, config, start)
  end

  # The gates the lander runs reach a check seat through the host's `lagrange-mix`, which sends a
  # run with no class as `lane`: a seat kept for landings then refuses the landing itself.
  defp lander_unit(root, opts) do
    opts = Keyword.put(opts, :setenv, ["--setenv", "LAGRANGE_MIX_CLASS=land"])
    own_unit(root, "lagrange-land-" <> unit_key(root), ["gatehouse.land", "run"], opts)
  end

  defp unit_key(root),
    do: :crypto.hash(:sha256, root) |> Base.encode16(case: :lower) |> binary_part(0, 8)

  # `coding-loop/FR-625`: a raise runs as the lander does, in a unit of its own, without a wait.
  defp pin_watch(root, opts) do
    unit = fn dep -> "lagrange-pin-raise-#{unit_key(root)}-#{dep}" end

    starter =
      case opts[:start] do
        :unit ->
          systemctl = find("systemctl", path(opts))

          [
            start: &own_unit(root, unit.(&1), ["lagrange.loop", "raise", &1, "--to", &2], opts),
            live:
              &match?(
                {_, 0},
                Lagrange.Loop.Spawn.cmd(systemctl, ["--user", "is-active", unit.(&1)],
                  deadline: 10_000
                )
              )
          ]

        :task ->
          [
            start: fn dep, target ->
              Task.start(fn -> Lagrange.Loop.PinRaise.run(root, dep, to: target) end)
            end
          ]

        fun when is_function(fun, 3) ->
          [start: &fun.("raise", [&1], root: root, to: &2)]
      end

    [now: opts[:now]] ++ starter
  end

  defp own_unit(root, name, command, opts) do
    with {:ok, mix} <- toolchain_mix(opts) do
      args =
        ["--user", "--unit", name | Lagrange.Loop.Limits.unit_args()] ++
          ["--collect", "--working-directory", root] ++
          Enum.flat_map(env_files(), &["-p", &1]) ++
          Gatehouse.Child.setenv(@passed, &Lagrange.Env.get/1) ++
          Keyword.get(opts, :setenv, []) ++
          ["--", mix | command]

      case Lagrange.Loop.Spawn.cmd(find("systemd-run", path(opts)), args,
             stderr_to_stdout: true,
             inherit: @passed,
             deadline: 60_000
           ) do
        {_, 0} -> :ok
        {out, code} -> {:error, "systemd-run exited #{code}: #{out}"}
      end
    end
  end

  # `coding-loop/FR-10173`: a unit the watch starts reads the loop's env file, then the row's
  # the watch unit names in `LAGRANGE_LOOP_ROW_ENV`.
  defp env_files do
    loop = Path.join([System.user_home!(), ".config", "lagrange", "loop.env"])

    for file <- [loop, Lagrange.Env.get("LAGRANGE_LOOP_ROW_ENV")],
        file not in [nil, ""],
        do: "EnvironmentFile=-" <> file
  end

  # `coding-loop/FR-2236`: a unit the watch starts runs the watch's own mix;
  # `:elixir_lib` names another Elixir's `lib/elixir`.
  defp toolchain_mix(opts) do
    case opts[:elixir_lib] do
      nil -> ServiceUnit.mix()
      lib -> ServiceUnit.mix(lib)
    end
  end

  defp unit(root, loop, base, opts) do
    run = String.slice(loop.id, 0, 8)
    name = @unit <> run
    model = if m = opts[:model], do: ["--model", m], else: []
    command = ["run" | loop.changes] ++ ["--loop", run, "--base", base] ++ model ++ cli(opts)

    case systemd_run(root, {name, run}, @restart, command, opts) do
      {_, 0} ->
        Ash.update!(loop, %{owner: name}, action: :place)
        {:ok, name}

      {out, code} ->
        crashed(root, loop, "systemd-run exited #{code}: #{out}")
        {:error, "systemd-run exited #{code}: #{String.trim(out)}"}
    end
  end

  @doc """
  `coding-loop/FR-662`: the loop of `mix lagrange.loop run CHANGE... --unit`,
  started the watch's way in its transient unit. Options: `:base`, `:from`,
  `:model`, `:agent_opts` and `:path` (where `systemd-run` is found). Returns
  the unit's name.
  """
  @spec run_unit(Path.t(), [String.t()], keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def run_unit(root, changes, opts) do
    root = Path.expand(root)
    base = opts[:base] || Gatehouse.Base.ref(root)

    with :ok <- if(find("systemd-run", path(opts)), do: :ok, else: {:error, @no_units}),
         {:ok, commit} <- Git.run(root, ["rev-parse", base <> "^{commit}"]) do
      resume = Lagrange.Loop.Runner.from(root, opts[:from], changes)
      held = [start: fn _kind, _changes, _opts -> :ok end, resume: resume]

      case launch(root, "code", changes, [], String.trim(commit), base, held) do
        nil -> {:error, "another live loop holds #{Enum.join(changes, ", ")}"}
        loop -> unit(root, loop, base, opts)
      end
    end
  end

  defp cli(opts),
    do: if(exe = opts[:agent_opts][:executable], do: ["--agent-cli", exe], else: [])

  # `systemd-run` of `mix lagrange.loop COMMAND` in the transient unit
  # `name` for the loop `run`: the loop's slice, environment and
  # `ExecStopPost` reap, with `props` before them; a unit of no loop (`run`
  # nil) has no reap.
  defp systemd_run(root, {name, run}, props, command, opts) do
    case toolchain_mix(opts) do
      {:ok, mix} -> systemd_run(root, {name, run}, props, command, opts, mix)
      {:error, why} -> {why, 127}
    end
  end

  defp systemd_run(root, {name, run}, props, command, opts, mix) do
    path = path(opts)

    # `coding-loop/FR-741`: beside another lock or commit a command runs on the build there is.
    unchecked =
      if Lagrange.Loop.NextBuild.behind?(root),
        do: ~w(do deps.loadpaths --no-deps-check +),
        else: []

    {reap, env} =
      if run,
        do:
          {[
             "ExecStopPost=-" <>
               Enum.join([mix | unchecked] ++ ["lagrange.loop", "reap", "--loop", run], " ")
           ], ["--setenv", "LAGRANGE_LOOP_RUN=" <> run]},
        else: {[], []}

    args =
      ["--user", "--unit", name | Lagrange.Loop.Limits.unit_args()] ++
        ["--collect", "--working-directory", root] ++
        Enum.flat_map(
          [Units.success_property() | props] ++ env_files() ++ reap,
          &["-p", &1]
        ) ++
        Gatehouse.Child.setenv(@passed, &Lagrange.Env.get/1) ++
        env ++
        ["--", mix | unchecked] ++ ["lagrange.loop" | command]

    Lagrange.Loop.Spawn.cmd(find("systemd-run", path), args,
      inherit: @passed,
      stderr_to_stdout: true,
      deadline: 60_000
    )
  end

  # `coding-loop/FR-381`: the answer `resume` to a run's orphan ask, by
  # `rule:orphaned`, recorded for the tick's delivery pass; past the limit the
  # orchestrator is alerted and no person is asked (`coding-loop/FR-10018`).
  defp answer_orphan(root, {run, :resume}, _config) do
    Lagrange.Loop.Decide.decide(root, {:run, run.id}, "resume",
      by: :orchestrator,
      person: Reap.rule(),
      surface: "watch"
    )
  end

  defp answer_orphan(root, {run, :alert}, config) do
    Inbox.alert(root, config, %{
      kind: "alert",
      addressee: "orchestrator",
      change: run.change,
      task: run.task,
      key: Reap.alert_key(run),
      reason:
        "the process of run #{String.slice(run.id, 0, 8)} (#{run.change} #{run.task}) ended " <>
          "#{Reap.limit()} times after the watch resumed it; its work is kept at #{run.ref}",
      data: %{"cause" => "orphaned"}
    })
  end

  # `coding-loop/FR-462`: the recorded answers start their deliveries, oldest
  # decision first, while `room` less the live deliveries lasts. A started
  # delivery whose process is gone counts as a failed one, and the item of a
  # run that left its ask closes. A live loop takes its own runs' answers, and none
  # starts without a free slot (`coding-loop/FR-10473`) or past the starts the host's memory
  # `pays` for (`coding-loop/FR-12466`). The deliveries live before the pass and those it
  # started, the answers still due (`coding-loop/FR-2150`), and the loops of both: no new loop
  # takes their room.
  defp deliveries(root, {room, pays}, {live_loops, takers}, opts, config) do
    opts = Keyword.put(opts, :delivery_bounds, delivery_bounds(config, opts))

    {live, busy, ready} =
      root
      |> Delivery.recorded()
      |> Enum.reduce({[], [], []}, fn {run, _} = rec, {live, busy, ready} ->
        case delivery(root, rec, opts, config) do
          {:live, owner} ->
            {[owner | live], [run.loop_id | busy], ready}

          :busy ->
            {live, [run.loop_id | busy], ready}

          :ready ->
            {live, busy, [rec | ready]}

          :none ->
            {live, busy, ready}
        end
      end)

    live = live_deliveries(root, live, path(opts))
    own = MapSet.new(live_loops, & &1.loop.id)
    pool = slots(pool(opts), takers ++ Enum.reject(busy, &(&1 in own)))
    # `coding-loop/FR-733`: no more at once than the profile's `answers`.
    share = max(Lagrange.Loop.HostProfile.answers(opts[:profile]) - live, 0)
    room = min(max(room - live, 0), pays)
    room = if pool, do: min(room, pool.free), else: room

    # A run that parked again within a delivery's turn waits while that delivery's
    # unit, which holds the next one's name, is still ending.
    ending = if opts[:start] == :unit and ready != [], do: answer_units(path(opts)), else: []

    # `coding-loop/FR-293`: one delivery of a loop at a time.
    ready =
      ready
      |> Enum.reverse()
      |> Enum.reject(fn {run, _} ->
        run.loop_id in busy or run.loop_id in own or
          (@answer_unit <> String.slice(run.id, 0, 8)) in ending
      end)

    started =
      ready
      |> Enum.filter(&Delivery.due?(root, &1, opts[:delivery_bounds].now))
      |> Enum.uniq_by(fn {run, _} -> run.loop_id end)
      |> Enum.take(if(paused(root), do: 0, else: min(share, room)))

    Enum.each(started, &start_delivery(root, &1, opts))
    started = for {run, _} <- started, do: run.loop_id

    due =
      for(
        {run, _} = rec <- ready,
        run.loop_id not in started and not Delivery.held?(root, rec),
        uniq: true,
        do: run.loop_id
      )

    {{live, length(started)}, length(due), Enum.reject(busy, &(&1 in own)) ++ started ++ due}
  end

  defp delivery(root, {run, item} = rec, opts, config) do
    bounds = opts[:delivery_bounds]

    case standing(root, rec, path(opts)) do
      :left ->
        Inbox.close_held(item, run)
        :none

      {:ended, owner} ->
        # An ended unit is past a bound only by the wall its `RuntimeMaxSec` holds.
        case past_bound(root, rec, owner, %{bounds | begin: bounds.wall}) do
          nil ->
            unit = unit_state(owner, path(opts), config[:health][:tail_lines] || 20)
            waits = Crashes.unit_class(unit["result"], unit["tail"]) == "platform"
            reason = "its delivery #{owner} ended without a result" <> last_lines(unit["tail"])

            if Delivery.failed(root, rec, reason, waits: waits) == :retry,
              do: :ready,
              else: :none

          reason ->
            bounded(root, rec, {owner, reason, false}, opts, config)
        end

      {:live, owner} = live ->
        case past_bound(root, rec, owner, bounds) do
          nil -> live
          reason -> bounded(root, rec, {owner, reason, true}, opts, config)
        end

      :running ->
        :busy

      :asked_again ->
        Delivery.ask_again(root, rec)
        :none

      {:orphaned, owner} ->
        orphaned(root, rec, owner)

      standing ->
        standing
    end
  end

  defp last_lines(tail) when is_binary(tail) do
    case tail |> String.split("\n", trim: true) |> Enum.take(-3) do
      [] -> ""
      lines -> "; its last lines: " <> Enum.join(lines, " | ")
    end
  end

  defp last_lines(_tail), do: ""

  # A delivery ends at this many wall bounds whatever it waited for; systemd cannot tell a wait from work.
  @with_waits 2

  # `coding-loop/FR-1976`: the bounds of a delivery, in seconds, and the
  # tick's clock.
  defp delivery_bounds(config, opts) do
    %{
      begin: (config[:delivery_begin_minutes] || 15) * 60,
      wall: (config[:delivery_wall_minutes] || 180) * 60,
      now: opts[:now] || DateTime.utc_now()
    }
  end

  # Why the newest delivery of `rec` under `owner` is past a bound, or nil:
  # its command did not begin within the begin bound of its start, or it
  # worked longer than the wall bound, its gates' waits for a seat not counted
  # (`coding-loop/FR-12304`).
  defp past_bound(root, {run, _item} = rec, owner, bounds) do
    from = Delivery.last(root, rec).inserted_at
    age = DateTime.diff(bounds.now, from)

    cond do
      age >= bounds.wall * @with_waits ->
        "its delivery #{owner} ran past #{div(bounds.wall * @with_waits, 60)} minutes, its waits " <>
          "for a check seat included"

      age >= bounds.wall and age - GateWait.seconds(run.loop_id, from, bounds.now) >= bounds.wall ->
        "its delivery #{owner} ran past the wall bound of #{div(bounds.wall, 60)} minutes"

      age >= bounds.begin and not Delivery.began?(root, rec) ->
        "its delivery #{owner} did not begin its turn within #{div(bounds.begin, 60)} minutes " <>
          "of its start"

      true ->
        nil
    end
  end

  # A delivery past a bound ends: its unit is stopped, the failure is
  # recorded (the answer is due again, or its ask reopens at the third),
  # and the orchestrator is alerted once per unit.
  defp bounded(root, {run, _item} = rec, {owner, reason, live?}, opts, config) do
    if live?, do: stop_answer_unit(owner, path(opts))

    Inbox.alert(root, config, %{
      kind: "delivery_bound",
      addressee: "orchestrator",
      change: run.change,
      task: run.task,
      reason: "run #{String.slice(run.id, 0, 8)}: #{reason}; the watch ended it",
      evidence: "journalctl --user -u #{owner}",
      key: "delivery_bound:" <> owner
    })

    if Delivery.failed(root, rec, reason) == :retry, do: :ready, else: :none
  end

  defp stop_answer_unit(@answer_unit <> _ = unit, path),
    do: systemd(path, "systemctl", ["--user", "stop", unit])

  defp stop_answer_unit(_owner, _path), do: :ok

  # `coding-loop/FR-736`: a run its dead delivery left `running` fails that delivery;
  # after the last try the run ends `failed` and its item closes.
  defp orphaned(root, {run, item} = rec, owner) do
    reason = "its run was left running by delivery #{owner}"

    if Delivery.failed(root, rec, reason) == :reopened do
      run = Ash.update!(Ash.get!(TaskRun, run.id), %{ask: reason}, action: :fault)
      LoopMove.settle_loop(run.loop_id)
      Inbox.close_held(Ash.get!(Item, item.id), run)
    end

    :none
  end

  # Where the recorded answer of `run` stands: `:left` its ask, `{:live, owner}`,
  # `{:orphaned, owner}` running with neither its delivery nor its loop alive,
  # `:running` with no live delivery, `:asked_again` parked on a newer ask,
  # `{:ended, owner}` with no result, or `:ready`.
  defp standing(root, {run, _item} = rec, path) do
    last = Delivery.last(root, rec)
    started = match?(%{kind: "delivery_started"}, last)

    cond do
      run.state not in [:waiting, :running] -> :left
      started and alive?(last.data["owner"], path) -> {:live, last.data["owner"]}
      run.state == :running -> running(root, rec, path)
      Delivery.asked_again?(root, rec) -> :asked_again
      started -> {:ended, last.data["owner"]}
      true -> :ready
    end
  end

  defp running(root, {run, _item} = rec, path) do
    owner = Delivery.owner(root, rec)
    loop = Ash.get!(Loop, run.loop_id)

    if owner && not alive?(owner, path) &&
         not (is_binary(loop.owner) and alive?(loop.owner, path)),
       do: {:orphaned, owner},
       else: :running
  end

  # `coding-loop/FR-12465`: no admission holds a run that grows after its start, so its unit is told.
  defp large_units(root, live, room) do
    large = Map.new(Lagrange.Loop.Limits.large_units(room))
    own = for(%{loop: loop} <- live, do: loop.owner) ++ Delivery.owned(root, Map.keys(large))

    keys =
      for unit <- own, mb = large[unit] do
        key = "unit_memory:#{unit}"

        Inbox.open(root, %{
          kind: "unit_memory",
          addressee: "orchestrator",
          key: key,
          reason:
            "unit #{unit} holds #{mb} MB of memory, more than the host keeps free for all runs; " <>
              "look for a command that starts itself again, then stop the run or wait",
          evidence: "systemctl --user status #{unit}",
          data: %{"mb" => mb}
        })

        key
      end

    Inbox.close(root, "unit_memory:", keys)
  end

  # `coding-loop/FR-733`: the live deliveries of `root`: those of the open asks under
  # `owners`, and each delivery unit of this repository the user manager still lists,
  # whatever its run's state (an answered run closes before its delivery ends).
  defp live_deliveries(root, owners, path),
    do: length(owners) + length(Delivery.owned(root, answer_units(path)) -- owners)

  defp answer_units(path) do
    args =
      ~w(--user list-units --plain --no-legend --state=active,activating,deactivating,reloading)

    case systemd(path, "systemctl", args ++ [@answer_unit <> "*"]) do
      {:ok, out} ->
        for line <- String.split(out, "\n"),
            [_, unit] <- [Regex.run(~r/^(lagrange-answer-[0-9a-f]{8})\.service\s/, line)],
            do: unit

      {:error, _} ->
        []
    end
  end

  @doc """
  The recorded answers of `root` that wait for a delivery slot
  (`coding-loop/FR-733`): the due ones past the free part of the `answers`
  of `profile`, read through the `systemctl` on `path`.
  """
  @spec answers_waiting(Path.t(), Lagrange.Loop.HostProfile.t() | nil, String.t()) ::
          non_neg_integer()
  def answers_waiting(root, profile, path) do
    case Enum.map(Delivery.recorded(root), &standing(root, &1, path)) do
      [] ->
        0

      all ->
        live = live_deliveries(root, for({:live, owner} <- all, do: owner), path)
        due = Enum.count(all, &(&1 == :ready or match?({:ended, _}, &1)))
        max(due - max(Lagrange.Loop.HostProfile.answers(profile) - live, 0), 0)
    end
  end

  # The delivery runs `mix lagrange.loop deliver RUN` in the transient unit
  # `lagrange-answer-<run8>` where loops run in units, else in this node; the
  # unit's `RuntimeMaxSec` holds the wall bound with its waits (`coding-loop/FR-1976`).
  defp start_delivery(root, {run, _item} = rec, opts) do
    short = String.slice(run.id, 0, 8)

    case opts[:start] do
      :unit ->
        name = @answer_unit <> short
        Delivery.started(root, rec, name)
        command = ["deliver", short] ++ cli(opts)
        wall = ["RuntimeMaxSec=#{opts[:delivery_bounds].wall * @with_waits}"]

        case systemd_run(root, {name, String.slice(run.loop_id, 0, 8)}, wall, command, opts) do
          {_, 0} -> :ok
          {out, code} -> Delivery.failed(root, rec, "systemd-run exited #{code}: #{out}")
        end

      :task ->
        Delivery.started(root, rec, System.pid())
        Task.start(fn -> Delivery.deliver(root, run.id, opts) end)

      fun when is_function(fun, 3) ->
        Delivery.started(root, rec, System.pid())
        fun.("deliver", [run.change], Keyword.put(opts, :run, run.id))
    end
  end

  @doc """
  Runs the loop the watch started under `prefix` from its unit
  (`coding-loop/FR-262`), with the options its `watch_started` event
  recorded and `opts`, or `opts` alone for a loop a plain `run` started; a
  start again continues in the loop's worktree.
  """
  @spec run_started(Path.t(), String.t(), keyword()) :: term()
  def run_started(root, prefix, opts) do
    root = Path.expand(root)

    [loop | _] =
      Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: prefix}) |> Ash.read!()

    started =
      Event
      |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
      |> Ash.Query.filter(kind == "watch_started")
      |> Ash.read!()
      |> List.first(%{data: %{}})

    from = started.data["resumed"] || %{}
    from = if from == %{}, do: [], else: [from: from]
    depends = [depends: started.data["depends"] || %{}]
    stalled = if s = started.data["stalled"], do: [stalled: s], else: []

    guarded(
      root,
      loop.kind,
      loop.changes,
      loop,
      opts ++ from ++ depends ++ stalled ++ [loop: loop],
      true
    )
  end

  # `coding-loop/FR-324`: the crash records its class and the code identity the
  # run held; `:runner` and `:identity` are seams for tests. In a unit, a wait
  # that ran out (`coding-loop/FR-012`) ends the unit with 75 for its
  # `RestartForceExitStatus=75` to start it again, and is no crash
  # (`coding-loop/FR-670`).
  defp guarded(root, kind, changes, loop, opts, unit? \\ false) do
    {runner, opts} = Keyword.pop(opts, :runner, &run/4)
    {identity, opts} = Keyword.pop_lazy(opts, :identity, &Crashes.identity/0)

    try do
      runner.(root, kind, changes, opts)
    catch
      :exit, {:shutdown, 75} = wait when unit? ->
        exit(wait)

      how, reason when how in [:error, :exit] ->
        error = Exception.format(how, reason, __STACKTRACE__)

        reason =
          if how == :error, do: Exception.normalize(:error, reason, __STACKTRACE__), else: reason

        class = Crashes.class(how, reason, __STACKTRACE__)
        crashed(root, loop, error, %{"class" => class, "identity" => identity})
    end
  end

  defp crashed(root, loop, error, data \\ %{"class" => "change"}) do
    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: hd(loop.changes),
        kind: "crashed",
        data: Map.put(data, "error", error)
      },
      action: :record
    )

    LoopMove.finish(Ash.get!(Loop, loop.id), :failed)
  end

  @doc "Runs a loop the watch started: a coding loop, a plan run, or the delivery of an answer."
  @spec run(Path.t(), String.t(), [String.t()], keyword()) :: term()
  def run(root, "code", changes, opts), do: Lagrange.Loop.Runner.run(root, changes, opts)
  def run(root, "plan", [change], opts), do: Lagrange.Loop.PlanRun.run(root, change, opts)
  def run(root, "deliver", _changes, opts), do: Delivery.deliver(root, opts[:run], opts)

  defp sessions_dir(opts),
    do: opts[:sessions] || (opts[:profile] && Path.join(opts[:profile].root, "sessions"))

  # The profile's worktrees directory (`coding-loop/FR-140`), else beside the checkout.
  defp worktrees_dir(root, nil), do: Path.join(Path.dirname(root), Path.basename(root) <> ".loop")
  defp worktrees_dir(_root, profile), do: Lagrange.Loop.HostProfile.worktrees_dir(profile)
end

defmodule Lagrange.Loop.Watch.Stop do
  @moduledoc """
  Turns the watch's SIGTERM into a `:stop` message, so a stop starts no
  new loop and the watch exits once its tick ends (`coding-loop/FR-262`).
  """
  @moduledoc tier: :internal
  @behaviour :gen_event

  @doc "Sends `pid` `:stop` on SIGTERM in place of the VM's default stop."
  @spec on_sigterm(pid()) :: :ok
  def on_sigterm(pid) do
    :ok = :os.set_signal(:sigterm, :handle)

    :ok =
      :gen_event.swap_sup_handler(
        :erl_signal_server,
        {:erl_signal_handler, []},
        {__MODULE__, pid}
      )
  end

  @impl true
  def init({pid, _}), do: {:ok, pid}
  def init(pid), do: {:ok, pid}

  @impl true
  def handle_event(:sigterm, pid) do
    send(pid, :stop)
    {:ok, pid}
  end

  def handle_event(_signal, pid), do: {:ok, pid}

  @impl true
  def handle_call(_request, pid), do: {:ok, :ok, pid}
end
