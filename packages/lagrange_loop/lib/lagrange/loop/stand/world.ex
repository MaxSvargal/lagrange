defmodule Lagrange.Loop.Stand.World do
  @moduledoc """
  The loop's world for whole-loop tests (`testing/FR-1189`): a loop clone
  of a bare mirror, a person's clone, an observer that fetches all three,
  a `systemd-run` and `systemctl` stub, and the scripted coder. `step/1`
  ticks the watch, runs the loops its units started until they finish or
  block, checks the topology's invariants and runs the night's green proof.
  A broken check raises `Lagrange.Loop.Stand.Failure`.
  """
  @moduledoc tier: :internal
  import Lagrange.Loop.Stand.Fixture

  require Ash.Query

  alias Lagrange.Loop.{Watch, Worktree}
  alias Lagrange.Loop.Store.{Event, Lease, Loop}
  alias Lagrange.Loop.Stand.{ScriptedAgent, WorldCoder}

  @terminal [:converged, :stalled, :refused, :failed]
  @watch_kinds ~w(harness base_moved wall_time heavy_run)

  # A loop clone (the fixture checkout, detached) and a person's clone of a
  # bare mirror whose `main` and `green` start at the fixture; an observer
  # repository that fetches all three to check the invariants; a
  # `systemd-run` that marks its unit active and a `systemctl` that answers
  # from the unit's state file.
  def new(dir, changes, opts \\ []) do
    push = Keyword.get(opts, :push, true)
    config = Enum.join(["push: #{push}" | List.wrap(opts[:config])], ", ")
    root = repo!(dir, changes, [config: "[#{config}]"] ++ Keyword.get(opts, :repo, []))

    mirror = Path.join(dir, "mirror.git")
    observer = Path.join(dir, "observer.git")
    person = Path.join(dir, "person")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(dir, ["init", "-b", "main", "-q", "--bare", observer])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "origin", "main", "main:green"])
    git!(root, ["fetch", "-q", "origin"])
    git!(root, ["switch", "-q", "--detach"])
    git!(dir, ["clone", "-q", mirror, person])

    for {key, value} <- [
          {"user.email", "person@example.com"},
          {"user.name", "Person"},
          {"commit.gpgsign", "false"}
        ],
        do: git!(person, ["config", key, value])

    w = %{
      root: root,
      mirror: mirror,
      observer: observer,
      person: person,
      bin: fakes(dir),
      sup: Keyword.get_lazy(opts, :sup, fn -> elem(Task.Supervisor.start_link(), 1) end),
      tick: 0,
      watch: nil,
      runs: [],
      blocked: %{},
      push: push,
      block: Keyword.get(opts, :block, []),
      gate:
        case Keyword.get(opts, :gate, :answers) do
          {:disk, n} -> {:disk, :counters.new(1, []), n}
          gate -> gate
        end,
      unit: Keyword.get(opts, :unit, &run_unit/2),
      ticker: Keyword.get(opts, :watch, :real),
      log: elem(Elixir.Agent.start_link(fn -> [] end), 1),
      script: Keyword.get(opts, :script, %{}),
      played: if(opts[:once], do: elem(Elixir.Agent.start_link(fn -> %{} end), 1)),
      review:
        if(r = opts[:review],
          do: ScriptedAgent.start(Enum.map(r, &verdict/1) ++ List.duplicate(verdict("pass"), 9))
        ),
      stall_ticks: opts[:stall_ticks],
      live: opts[:live],
      cli: opts[:cli],
      activity: %{},
      began: DateTime.utc_now(),
      bounds: %{
        bound: Keyword.get(opts, :bound, :infinity),
        parks: Keyword.get(opts, :parks, :infinity),
        input_cap: Keyword.get(opts, :input_cap, :infinity)
      },
      seed: opts[:seed],
      faults:
        if(opts[:seed],
          do: schedule(opts[:seed], Keyword.get(opts, :faults, []), opts[:ticks] || 1..10),
          else: []
        )
        |> Enum.concat(Keyword.get(opts, :at, []))
        |> Enum.sort(),
      applied: []
    }

    if n = opts[:stale], do: stale!(w, n)
    if path = opts[:replay], do: replay(w, path), else: w
  end

  @doc """
  The events of a recorded incident (design D6 of
  `simulate-the-loop-with-a-fake-agent`) as the world's script: each
  `turn` event a planner step of its change that writes the plan and
  reports the turn's figures, and the k-th `base_moved` event a
  `move_main` fault at tick k + 1.
  """
  def replay(w, path) do
    events = path |> File.read!() |> JSON.decode!()

    steps =
      for %{"kind" => "turn"} = e <- events,
          reduce: %{} do
        acc ->
          step = %{
            write: plan_files(e["change"]),
            calls: [
              %{input: e["input"], cache_creation: e["cache_creation"], output: e["output"]}
            ]
          }

          Map.update(acc, {:plan, e["change"]}, [step], &(&1 ++ [step]))
      end

    moves =
      events
      |> Enum.filter(&(&1["kind"] == "base_moved"))
      |> Enum.with_index(2)
      |> Enum.map(fn {_e, tick} -> {tick, :move_main} end)

    %{w | script: Map.merge(w.script, steps), faults: Enum.sort(w.faults ++ moves)}
  end

  @doc """
  The fault kinds a seed places (design D5 of `simulate-the-loop-with-a-fake-agent`);
  `:refuse_push`, `:allow_push` and `:db_restart` are placed by `at:` or a step.
  """
  def faults, do: [:move_main]

  @doc """
  The faults `seed` places: for each of `kinds`, one tick drawn from
  `ticks` with `:rand` seeded `{:exsss, seed}`; `[{tick, kind}]` by tick.
  """
  def schedule(seed, kinds, ticks \\ 1..10) do
    :rand.seed(:exsss, seed)
    kinds |> Enum.map(&{Enum.random(ticks), &1}) |> Enum.sort()
  end

  # `move_main`: the person pushes a commit to the mirror's main and green.
  defp fault!(w, :move_main) do
    push!(w, "lib/moved_#{w.tick}.ex", "defmodule Moved#{w.tick} do\nend\n")
    git!(w.mirror, ["update-ref", "refs/heads/green", "refs/heads/main"])
  end

  # `refuse_push`: the mirror's `pre-receive` hook refuses every push until `allow_push`.
  defp fault!(w, :refuse_push) do
    hook = Path.join([w.mirror, "hooks", "pre-receive"])
    File.mkdir_p!(Path.dirname(hook))
    File.write!(hook, "#!/bin/sh\necho 'the mirror refuses pushes' >&2\nexit 1\n")
    File.chmod!(hook, 0o755)

    unless File.exists?(hook),
      do: flunk("the mirror's pre-receive stub could not be installed at #{hook}")
  end

  defp fault!(w, :allow_push), do: File.rm(Path.join([w.mirror, "hooks", "pre-receive"]))

  # `db_restart`, inside a coder turn: the store connection drops under the runner.
  defp fault!(_w, :db_restart),
    do: raise(DBConnection.ConnectionError, "the loop database restarted")

  # Design D4 of `simulate-the-loop-with-a-fake-agent`: the mirror's main and
  # green move one commit adding `n` generated files and the loop clone
  # fetches them; its local `main` stays a commit behind (a world that
  # pushes moves it onto the mirror's on its first tick).
  defp stale!(w, n) do
    git!(w.person, ["fetch", "-q", "origin"])
    git!(w.person, ["checkout", "-q", "-B", "main", "origin/main"])
    for i <- 1..n, do: write!(w.person, "generated/g#{i}.ex", "defmodule G#{i} do\nend\n")
    git!(w.person, ["add", "-A"])
    git!(w.person, ["commit", "-q", "-m", "generate #{n} files"])
    git!(w.person, ["push", "-q", "origin", "main", "main:green"])
    git!(w.root, ["fetch", "-q", "origin"])
  end

  defp fakes(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))

    script!(bin, "systemd-run", """
    printf '%s\\n' "$*" >> #{bin}/systemd-run.calls
    while [ "$1" != "--" ]; do
      [ "$1" = --unit ] && echo active > #{bin}/units/$2
      shift
    done
    """)

    script!(bin, "systemctl", """
    case "$*" in
      *Version*) echo 255 ;;
      *ActiveState*) for u; do :; done; cat #{bin}/units/$u 2>/dev/null || echo inactive ;;
    esac
    """)

    bin
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp worktrees(w), do: Path.join(Path.dirname(w.root), "worktrees")

  # One watch tick in a watch process of its own, the loops its units
  # started run until they finish or block, then the invariants, then the
  # night's green proof.
  def step(w) do
    w = stop_watch(%{w | tick: w.tick + 1})
    now = for {tick, kind} <- w.faults, tick == w.tick, do: {tick, kind}
    Enum.each(now, fn {_tick, kind} -> fault!(w, kind) end)
    w = %{w | applied: w.applied ++ now}
    test = self()

    {:ok, pid} =
      Task.Supervisor.start_child(w.sup, fn ->
        decision =
          Watch.tick(w.root,
            base: "main",
            worktrees: worktrees(w),
            path: w.bin <> ":" <> System.get_env("PATH", "")
          )

        send(test, {:ticked, self(), decision})
        receive do: (:stop -> :ok)
      end)

    ref = Process.monitor(pid)

    decision =
      receive do
        {:ticked, ^pid, decision} -> decision
        {:DOWN, ^ref, _, _, reason} -> flunk("tick #{w.tick} crashed: #{inspect(reason)}")
      after
        60_000 -> flunk("tick #{w.tick} did not end")
      end

    if w.ticker == :every, do: start_again(w, decision)

    new = units(w) -- w.runs
    w = Enum.reduce(new, %{w | watch: {pid, ref}, runs: w.runs ++ new}, &launch(&2, &1))

    w =
      seeded!(w, fn ->
        invariants!(w, decision)
        check!(w, w.bounds)
        live!(w)
      end)

    night(w)
    w
  end

  @doc """
  The liveness check of `coding-loop/FR-2189` after a tick: every task run
  of the world is terminal, or waiting with a named reason and owner
  (`parked/1`), or changed its state or last event within `stall_ticks:`
  ticks. Fails naming the run, its state, its last event and the tick; a
  world with no `stall_ticks:` skips it. Returns the world with each run's
  last activity.
  """
  def live!(%{stall_ticks: nil} = w), do: w

  def live!(w) do
    events =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: w.root})
      |> Ash.read!()

    activity =
      for run <- task_runs(w.root), run.state not in @terminal, into: %{} do
        last = last_event(events, run)
        key = {run.state, last && last.seq}

        since =
          case w.activity[run.id] do
            {^key, tick, _} -> tick
            _ -> w.tick
          end

        if run.state != :waiting or parked(run) == nil,
          do: stalled!(w, run, last, since)

        {run.id, {key, since, last}}
      end

    %{w | activity: activity}
  end

  defp stalled!(w, run, last, since) do
    if w.tick - since >= w.stall_ticks do
      event = if last, do: "#{last.kind} #{inspect(last.data)}", else: "none"

      flunk(
        "stall after tick #{w.tick}: run #{String.slice(run.id, 0, 8)} of #{run.change} task #{run.task} " <>
          "is #{run.state}, last event #{event}, no progress since tick #{since}"
      )
    end
  end

  defp last_event(events, run) do
    events
    |> Enum.filter(
      &(&1.task_run_id == run.id or
          (&1.task_run_id == nil and &1.loop_id == run.loop_id and &1.change == run.change and
             &1.task == run.task))
    )
    |> List.last()
  end

  @doc """
  The reason a waiting task run waits and the owner of its next step,
  `{reason, owner}` with owner `"watch"`, `"person"` or `"orchestrator"`,
  or `nil` when the store names none: a park of a kind the watch retries,
  a usage-limit park, a stale approval, or an ask with an open inbox item
  for its task.
  """
  def parked(%{state: :waiting} = run) do
    ask = String.trim(run.ask || "")

    cond do
      run.kind in @watch_kinds -> {run.kind, "watch"}
      run.kind == "stale_approval" -> {run.kind, "person"}
      ask != "" and Lagrange.Loop.Settle.limited?(ask) -> {"limit_refused", "watch"}
      ask != "" -> with %{addressee: to} <- item(run), do: {ask, to}
      true -> nil
    end
  end

  def parked(_run), do: nil

  defp item(run) do
    Lagrange.Loop.Store.Item
    |> Ash.Query.for_read(:in_repo, %{repo_root: run.repo_root})
    |> Ash.Query.filter(change == ^run.change and (task == ^run.task or is_nil(task)))
    |> Ash.read!()
    |> List.first()
  end

  @doc "The task runs of `root`, oldest first."
  def task_runs(root) do
    Lagrange.Loop.Store.TaskRun
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
  end

  # The watch stub of `coding-loop/FR-307/S3`: every change a loop of an
  # earlier tick still holds gets one more loop record, keyless, and an active unit,
  # whose run is not played.
  defp start_again(w, decision) do
    for %{loop: l} <- Watch.live(w.root), short(l) in w.runs do
      loop =
        keyless!(%{
          repo_root: w.root,
          changes: l.changes,
          base: l.base,
          kind: l.kind,
          commit: decision.commit,
          locks: l.locks
        })

      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: w.root,
          change: hd(l.changes),
          kind: "watch_started",
          data: %{"commit" => decision.commit, "kind" => l.kind, "changes" => l.changes}
        },
        action: :record
      )

      File.write!(Path.join([w.bin, "units", "lagrange-loop-" <> short(loop)]), "active\n")
    end
  end

  @doc """
  Records a live loop over `params` that holds no key, as one started before
  the key of `coding-loop/FR-293`; the loops holding its changes keep their
  keys at their epochs.
  """
  def keyless!(params) do
    {:ok, loop} =
      Ash.transact(Lease, fn ->
        held =
          Lease
          |> Ash.Query.filter(repo_root == ^params.repo_root and change in ^params.changes)
          |> Ash.read!()

        Enum.each(held, &Ash.destroy!(&1, action: :give_back))
        loop = Ash.create!(Loop, params, action: :start)

        Lease
        |> Ash.Query.filter(loop_id == ^loop.id)
        |> Ash.read!()
        |> Enum.each(&Ash.destroy!(&1, action: :give_back))

        for l <- held do
          Lease
          |> Ash.create!(Map.take(l, [:repo_root, :change, :loop_id, :holder]), action: :take)
          |> Ash.update!(Map.take(l, [:holder, :epoch, :expires_at]), action: :hand_over)
        end

        loop
      end)

    loop
  end

  defp short(loop), do: String.slice(loop.id, 0, 8)

  # A failure of a seeded world starts with its seed.
  defp seeded!(%{seed: nil}, fun), do: fun.()

  defp seeded!(w, fun) do
    fun.()
  rescue
    e in Lagrange.Loop.Stand.Failure ->
      reraise %{e | message: "seed=#{w.seed} " <> e.message}, __STACKTRACE__
  end

  defp stop_watch(%{watch: nil} = w), do: w

  defp stop_watch(%{watch: {pid, ref}} = w) do
    send(pid, :stop)
    receive do: ({:DOWN, ^ref, _, _, _} -> %{w | watch: nil})
  end

  def kill_watch(%{watch: {pid, ref}} = w) do
    Process.exit(pid, :kill)
    receive do: ({:DOWN, ^ref, _, _, :killed} -> %{w | watch: nil})
  end

  defp units(w) do
    file = Path.join(w.bin, "systemd-run.calls")

    if File.exists?(file) do
      for line <- String.split(File.read!(file), "\n", trim: true),
          [_, run] <- [Regex.run(~r/--loop (\S+)/, line)],
          do: run
    else
      []
    end
  end

  defp launch(w, run) do
    test = self()
    unit = Path.join([w.bin, "units", "lagrange-loop-" <> run])
    fun = w.unit
    opts = runner_opts(w, run)

    {:ok, _} =
      Task.Supervisor.start_child(w.sup, fn ->
        result =
          try do
            fun.(w, {run, opts})
          rescue
            e -> {:crashed, Exception.message(e)}
          end

        File.write!(unit, "inactive\n")
        send(test, {:finished, run, result})
      end)

    settle(w, run)
  end

  defp run_unit(w, {run, opts}), do: Watch.run_started(w.root, run, opts)

  defp runner_opts(w, run) do
    test = self()
    [loop] = loops(w.root, run)

    steps =
      for c <- loop.changes, step <- script(w, loop.kind, c) do
        Map.put(step, :run, turn(test, w, run, c, step))
      end

    log = {w.log, loop.changes}

    reviewer =
      w.review || ScriptedAgent.start(Enum.map(loop.changes, fn _ -> verdict("pass") end))

    {agent, agent_opts} = coder(w, script: ScriptedAgent.start(steps), log: log)

    [
      agent: agent,
      agent_opts: agent_opts,
      review: if(w.cli, do: [], else: [agent_opts: [script: reviewer, log: log]]),
      check: gate(test, run, w.gate),
      prepare: false,
      preflight: [validate: fn _root, _change -> :ok end],
      env: %{},
      land: true,
      worktrees: worktrees(w),
      plan_validate: fn _dir, _change -> [] end
    ]
  end

  # The scripted coder; the real `Lagrange.Loop.Agent.Cli` running the `cli:`
  # executable for coder and reviewer (`testing/FR-12192`); or, for a live run
  # (`coding-loop/FR-2190`), its `adapter:` (the scripted coder when it names
  # none) behind the priced `Lagrange.Loop.Stand.Live`.
  defp coder(%{cli: cli}, _scripted) when is_binary(cli),
    do: {Lagrange.Loop.Agent.Cli, [executable: cli]}

  defp coder(%{live: nil}, scripted), do: {WorldCoder, scripted}

  defp coder(%{live: live}, scripted) do
    {adapter, opts} = if a = live[:adapter], do: {a, []}, else: {WorldCoder, scripted}

    {Lagrange.Loop.Stand.Live,
     [adapter: adapter] ++ Keyword.take(live, [:spend, :prices, :budget]) ++ opts}
  end

  # The coder's steps for change `c` in a loop of `kind`: the scenario's
  # `script:` under `c` (code) or `{:plan, c}` (plan), else one step that
  # writes the change's module or its plan. A world made `once: true` plays
  # each scripted step once across its loops, then the default step.
  defp script(w, "plan", c), do: played(w, c, Map.get(w.script, {:plan, c}), plan_step(c))
  defp script(w, _kind, c), do: played(w, c, Map.get(w.script, c), code_step(c))

  defp played(_w, _c, nil, default), do: [default]
  defp played(%{played: nil}, _c, steps, _default), do: steps

  defp played(w, c, steps, default) do
    n = Elixir.Agent.get(w.played, &Map.get(&1, c, 0))

    counted =
      for step <- Enum.drop(steps, n) do
        fault = step[:run]

        Map.put(step, :run, fn request ->
          Elixir.Agent.update(w.played, &Map.update(&1, c, 1, fn k -> k + 1 end))
          if fault, do: fault.(request)
        end)
      end

    counted ++ List.duplicate(default, 3)
  end

  defp plan_step(c), do: %{write: plan_files(c)}

  defp code_step(c),
    do: %{write: %{"lib/#{c}.ex" => "defmodule #{String.upcase(c)} do\nend\n"}}

  defp turn(test, w, run, change, step) do
    block? = change in w.block
    {fault, kind} = {step[:run], step[:fault]}

    fn request ->
      head = git!(request.cwd, ["rev-parse", "HEAD"])
      send(test, {:turn, run, change, head, git!(w.mirror, ["rev-parse", "green"])})

      if block? do
        send(test, {:blocked, run, self()})
        receive do: (:go -> :ok)
      end

      if fault, do: fault.(request)
      if kind, do: fault!(w, kind)
    end
  end

  defp gate(test, run, :hangs) do
    fn _dir, _gate, _base, _opts ->
      send(test, {:blocked, run, self()})
      receive do: (:never -> nil)
    end
  end

  defp gate(test, run, :answers) do
    fn dir, gate, _base, _opts ->
      check = check(dir)
      send(test, {:check, run, gate, check.tree})
      check
    end
  end

  # A disk under its floor for the first `n` gate runs of the world, as
  # `Lagrange.Loop.Gate` reports a refused readiness check.
  defp gate(test, run, {:disk, counter, n}) do
    answers = gate(test, run, :answers)

    fn dir, gate, base, opts ->
      :counters.add(counter, 1, 1)

      if :counters.get(counter, 1) <= n,
        do: %{
          passed: false,
          gaming: false,
          findings: [],
          failing: [],
          environment: :disk,
          fix: "disk: 1 MiB free under the precommit floor of 2048 MiB"
        },
        else: answers.(dir, gate, base, opts)
    end
  end

  @doc "Stops the world's watch and its supervisor with the loops it runs."
  def stop(w) do
    w = stop_watch(w)
    if Process.alive?(w.sup), do: Supervisor.stop(w.sup)
    w
  end

  defp settle(w, run) do
    receive do
      {:finished, ^run, _} -> w
      {:blocked, ^run, pid} -> %{w | blocked: Map.put(w.blocked, run, pid)}
    after
      120_000 -> flunk("loop #{run} neither finished nor blocked after tick #{w.tick}")
    end
  end

  def release(w, run) do
    send(Map.fetch!(w.blocked, run), :go)
    settle(%{w | blocked: Map.delete(w.blocked, run)}, run)
  end

  # The night proves the mirror's main whole and moves green onto it; a
  # main holding NIGHT-FAIL fails the whole proof.
  defp night(w) do
    main = git!(w.mirror, ["rev-parse", "main"])
    green = git!(w.mirror, ["rev-parse", "green"])
    red? = match?({:ok, _}, git(w.mirror, ["grep", "-q", "NIGHT-FAIL", main]))

    if main != green and not red?,
      do: git!(w.mirror, ["update-ref", "refs/heads/green", main, green])
  end

  defp invariants!(w, decision) do
    o = w.observer
    git!(o, ["fetch", "-q", "--no-tags", "--prune", w.mirror, "+refs/heads/*:refs/mirror/*"])

    for {name, clone} <- [{"loop", w.root}, {"person", w.person}] do
      git!(o, [
        "fetch",
        "-q",
        "--no-tags",
        "--prune",
        clone,
        "+refs/heads/*:refs/clone/#{name}/*",
        "+HEAD:refs/clone/#{name}-head"
      ])
    end

    main = commit(o, "refs/mirror/main")
    green = commit(o, "refs/mirror/green")

    holds!(
      w,
      ancestor?(o, green, main),
      "the mirror's green is main or an ancestor of it",
      green,
      main
    )

    live = Watch.live(w.root)

    for %{loop: loop} <- live,
        change <- loop.changes,
        branch =
          commit(
            o,
            "refs/clone/loop/" <> Worktree.branch(change, String.slice(loop.id, 0, 8))
          ),
        branch != nil do
      cut = git!(o, ["merge-base", branch, main])

      holds!(
        w,
        ancestor?(o, cut, green),
        "every live loop's branch was cut from green or an ancestor of it",
        cut,
        green
      )
    end

    # A loop that does not push lands on its clone's local `main`.
    for name <- ["loop", "person"],
        ref <- ["refs/clone/#{name}/main", "refs/clone/#{name}-head"],
        w.push or ref != "refs/clone/loop/main",
        sha = commit(o, ref),
        sha != nil do
      holds!(w, ancestor?(o, sha, main), "no clone holds a local commit on main", sha, main)
    end

    running = for %{loop: l} <- live, c <- l.changes, into: MapSet.new(), do: c
    done = for l <- loops(w.root), l.outcome != nil, c <- l.changes, into: MapSet.new(), do: c

    for r <- decision.rows,
        r.status == "approved",
        not MapSet.member?(running, r.id),
        not MapSet.member?(done, r.id) do
      holds!(
        w,
        not List.keymember?(decision.waiting, r.id, 0),
        "every approved change with no live loop has a finished loop or is startable",
        r.id,
        inspect(List.keyfind(decision.waiting, r.id, 0))
      )
    end
  end

  defp holds!(_w, true, _name, _a, _b), do: :ok

  defp holds!(w, false, name, a, b),
    do: flunk("invariant broken after tick #{w.tick}: #{name} (#{a} #{b})")

  @doc """
  The bounds of `coding-loop/FR-307` after a tick: fails, naming the change
  and the figure, when a change has two live loops, the world's coders
  (`Lagrange.Loop.Stand.WorldCoder`) reported more tokens than `bound:`, a
  change parked more often than `parks:` (its `verdict` and `harness_fault`
  events since the world began, once per task run) or a coder received a
  prompt over `input_cap:` tokens (its bytes divided by 4).
  """
  def check!(w, bounds) do
    live = Loop |> Ash.Query.for_read(:live, %{repo_root: w.root}) |> Ash.read!()

    for {change, [_, _ | _] = runs} <-
          Enum.group_by(
            for(l <- live, c <- l.changes, do: {c, short(l)}),
            &elem(&1, 0),
            &elem(&1, 1)
          ) do
      broken!(w, "change #{change} has #{length(runs)} live loops: #{Enum.join(runs, ", ")}")
    end

    turns = Elixir.Agent.get(w.log, & &1)
    spent = spent(w)

    if over?(spent, bounds[:bound]),
      do:
        broken!(
          w,
          "the coder reported #{spent} tokens since the scenario began, over its bound #{bounds[:bound]}"
        )

    parks =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: w.root})
      |> Ash.Query.filter(kind in ["verdict", "harness_fault"] and inserted_at >= ^w.began)
      |> Ash.read!()
      |> Enum.uniq_by(&(&1.task_run_id || &1.seq))

    for {change, [_ | _] = parked} <- Enum.group_by(parks, & &1.change),
        over?(length(parked), bounds[:parks]) do
      park = Enum.at(parked, bounds[:parks])

      broken!(
        w,
        "change #{change} parked #{length(parked)} times, over its park bound #{bounds[:parks]}: " <>
          "park #{bounds[:parks] + 1} is task #{park.task || park.data["task"]} (#{park.data["verdict"] || park.kind})"
      )
    end

    for turn <- turns, tokens = div(turn.prompt_bytes, 4), over?(tokens, bounds[:input_cap]) do
      broken!(
        w,
        "a prompt of #{tokens} tokens to change #{Enum.join(turn.changes, "+")} is over the input cap of #{bounds[:input_cap]} tokens"
      )
    end

    :ok
  end

  @doc "The tokens the world's coders reported since the world began."
  def spent(w), do: w.log |> Elixir.Agent.get(& &1) |> Enum.map(& &1.spent) |> Enum.sum()

  defp over?(_figure, nil), do: false
  defp over?(_figure, :infinity), do: false
  defp over?(figure, bound), do: figure > bound

  defp broken!(w, text), do: flunk("check failed after tick #{w.tick}: #{text}")

  defp ancestor?(dir, a, b),
    do: match?({:ok, _}, git(dir, ["merge-base", "--is-ancestor", a, b]))

  def loops(root, prefix \\ nil) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: prefix})
    |> Ash.read!()
  end

  def orphaned(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(kind == "orphaned")
    |> Ash.read!()
  end

  def steps(w, n), do: Enum.reduce(1..n, w, fn _, w -> step(w) end)

  # The person pushes a commit of `path` to the mirror's main.
  def push!(w, path, body) do
    git!(w.person, ["fetch", "-q", "origin"])
    git!(w.person, ["checkout", "-q", "-B", "main", "origin/main"])
    write!(w.person, path, body)
    git!(w.person, ["add", "-A"])
    git!(w.person, ["commit", "-q", "-m", "person #{path}"])
    git!(w.person, ["push", "-q", "origin", "main"])
    git!(w.mirror, ["rev-parse", "main"])
  end

  # A deploy: the loop clone fetches and detaches at the mirror's main.
  def deploy!(w) do
    git!(w.root, ["fetch", "-q", "origin"])
    git!(w.root, ["checkout", "-q", "--detach", "origin/main"])
  end

  def landed!(w, files) do
    if (orphans = orphaned(w.root)) != [], do: flunk("orphaned loops: #{inspect(orphans)}")
    loops = loops(w.root)
    if loops == [], do: flunk("no loop ran")

    for l <- loops,
        l.outcome != :converged,
        do: flunk("loop #{short(l)} ended #{inspect(l.outcome)}, not converged")

    main = git!(w.mirror, ["rev-parse", "main"])
    green = git!(w.mirror, ["rev-parse", "green"])
    if green != main, do: flunk("green #{green} is not main #{main}")

    for f <- files,
        git(w.mirror, ["cat-file", "-t", "#{main}:#{f}"]) != {:ok, "blob"},
        do: flunk("main #{main} holds no file #{f}")

    :ok
  end

  defp flunk(message), do: raise(Lagrange.Loop.Stand.Failure, message)

  def turns do
    receive do
      {:turn, _, _, _, _} = turn -> [turn | turns()]
    after
      0 -> []
    end
  end

  def checks do
    receive do
      {:check, run, _, tree} -> [{run, tree} | checks()]
    after
      0 -> []
    end
  end
end
