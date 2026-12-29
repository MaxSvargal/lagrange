defmodule Lagrange.Loop.Runner do
  @moduledoc """
  Runs a line of changes through the coding loop: a worktree and a branch
  per change (`coding-loop/FR-001`), a run per open task
  (`coding-loop/FR-002`), batches in one coder session
  (`coding-loop/FR-051`) rotated by budget (`coding-loop/FR-052`), the
  check after every turn (`coding-loop/FR-003`), repairs, one restart and
  a park (`coding-loop/FR-004`), change requests (`coding-loop/FR-005`),
  overflows (`coding-loop/FR-053`), a named outcome
  (`coding-loop/FR-006`) and the archive of a change that arrives finished
  (`coding-loop/FR-269`). A commit the repository's hook refuses parks the
  run with the hook's reason and the checked tree kept, which an answer
  `subject: TEXT` commits (`coding-loop/FR-606`, `answer/4`).

  Options: `:base`, `:from` (a loop id or its prefix, or the branch to resume
  by change), `:model`, `:agent`
  (an `Lagrange.Loop.Agent`, default `Lagrange.Loop.Agent.Cli`),
  `:agent_opts`, `:check` (`fn dir, gate, base, opts -> check end`, opts
  holding `env:`, default `Lagrange.Loop.Gate.check/4`), `:worktrees`,
  `:prepare` (default true), `:refetch` (`fn dir -> :ok | {:error, reason}
  end`, refetching a rule merge's dependencies, default
  `Lagrange.Loop.Worktree.prepare/1` when preparing), `:heal` (`fn worktree,
  root -> mended end`, default `Lagrange.Loop.HarnessVerdict.heal/2`),
  `:preflight` (options of `Lagrange.Loop.Preflight.run/2`, or `false`), `:env` (the
  environment the coder inherits, for the preflight) and `:profile`
  (the host profile, default `Lagrange.Loop.HostProfile.load/1` of the
  checkout, `coding-loop/FR-140`); `:waits` (`:clock` and `:sleep`
  for the turn slot wait, `Lagrange.Loop.Accounts.turn/3`; `:load`, `:budget`, `:limit` and `:sleep`
  for the wait before a `load-red` gate runs again, `testing/FR-1479`); `:slot_waits`
  (`:clock` and `:sleep` for the warm slot wait, `Lagrange.Loop.Slot.wait/3`,
  whose deadline is `loop: [slot_wait_minutes:]`, `coding-loop/FR-586`); `:land_steps` (the
  step runner the land queue grades entries queued before the change with,
  `Gatehouse.OpenSpec.Land.run/2`). `:preformat` (options of
  `Lagrange.Loop.Preformat.run/2`, the pre-gate format of `coding-loop/FR-452`). A `:loop` whose worktree exists
  continues in it, as its unit's start again does (`coding-loop/FR-262`).
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.{
    Accounts,
    ArchiveGate,
    Agent,
    AskStream,
    BaseRule,
    Batch,
    Blocked,
    Claims,
    Config,
    DesignChecklist,
    FileHold,
    Finish,
    Followup,
    Gate,
    GateClass,
    GateTask,
    Gc,
    Git,
    Handoff,
    HarnessVerdict,
    Health,
    HostProfile,
    Inbox,
    InheritedRed,
    Pack,
    Land,
    PlanCheck,
    LaunchWindow,
    LimitHold,
    MachineCheck,
    MainRepair,
    MainStatic,
    PlanRun,
    Pin,
    Preflight,
    Preformat,
    Progress,
    Prompt,
    Reap,
    Reviewer,
    Schedule,
    Settle,
    Skills,
    Slot,
    SlotDeps,
    Spend,
    StoppedRules,
    TaskGate,
    Tasks,
    Train,
    TrainReview,
    Turn,
    Unpushed,
    Verdict,
    Weights,
    Worktree
  }

  alias Gatehouse.OpenSpec.TaskLedger
  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.Agent.{Cli, Stream}
  alias Lagrange.Loop.Stand.Tuning
  alias Lagrange.Loop.Turn.Ladder
  alias Lagrange.Loop.Store.{Event, Lease, Loop, TaskRun}

  @codes %{converged: 0, waiting: 10, stalled: 12, stopped: 14, refused: 16, failed: 20}
  @rank [:failed, :stopped, :refused, :stalled, :waiting, :converged]
  @keeper :lagrange_loop_keeper

  @doc "The exit code of a loop's outcome."
  @spec exit_code(atom()) :: non_neg_integer()
  def exit_code(outcome), do: Map.fetch!(@codes, outcome)

  @doc """
  Runs `changes` (one line, in order) of the repository at `root`.
  `{:ok, outcome, loop}`, or `{:refused, reasons}` when the loop refused to
  start and spent no coder turn.
  """
  @spec run(Path.t(), [String.t()], keyword()) ::
          {:ok, atom(), struct()} | {:refused, [String.t()]}
  def run(root, changes, opts \\ []) do
    root = Path.expand(root)

    opts =
      if opts[:from], do: Keyword.put(opts, :from, from(root, opts[:from], changes)), else: opts

    with {:ok, profile} <- profile(root, opts),
         {:ok, config} <- config(root, profile),
         {:ok, coder} <- override(config, opts[:model]),
         base = opts[:base] || Gatehouse.Base.ref(root),
         :ok <- moved(root, base, opts) do
      opts =
        Keyword.merge(opts,
          profile: profile,
          start_at: Git.start_point(root, base),
          diverged: Git.diverged(root, base)
        )

      check =
        opts |> Keyword.get_lazy(:check, fn -> yielding(config) end) |> Gate.on_host(profile)

      if opts[:start_at] != base, do: IO.puts("the loop starts from #{opts[:start_at]}")
      unless opts[:loop], do: skipped_backoff(root, changes)

      {reasons, sign_ins, opts} =
        case Keyword.get(opts, :preflight, []) do
          false ->
            {[], nil, opts}

          preflight ->
            {carry, opts} = carry(root, changes, opts)

            sign_ins =
              Preflight.sign_ins(
                Keyword.get(opts, :agent, Lagrange.Loop.Agent.Cli),
                Keyword.get(opts, :agent_opts, []),
                Accounts.pool(profile, config)
              )

            pre = %{
              root: root,
              changes: changes,
              base: opts[:start_at],
              from: opts[:from],
              config: config,
              env: opts[:env] || System.get_env(),
              sign_ins: sign_ins,
              carry: carry,
              profile: profile
            }

            Enum.each(Preflight.warnings(pre), &preflight_warning(root, &1))
            reasons = Preflight.run(pre, preflight)
            evidence = if reasons != [], do: Preflight.evidence(pre, reasons)
            {reasons, sign_ins, Keyword.put(opts, :evidence, evidence)}
        end

      if reasons == [] do
        start(root, changes, base, config, coder, check, Keyword.put(opts, :sign_ins, sign_ins))
      else
        egress = for %{status: {:error, r}} <- sign_ins || [], Cli.no_egress?(r), do: r
        if egress != [], do: no_egress_alert(root, nil, hd(egress))

        refuse(root, changes, base, reasons, opts)
      end
    else
      {:refused, reasons} -> refuse(root, changes, opts[:base], reasons, opts)
      restarted -> restarted
    end
  end

  # `coding-loop/FR-10158`, `coding-loop/FR-10159`: what carries a change is no refusal
  # but a note of the run's prompt, and a conflicting hand-back is where the change
  # starts from, unless `--from` names its branch already.
  defp carry(root, changes, opts) do
    carry = Gatehouse.OpenSpec.Carried.loop_start(root, changes)
    from = Map.merge(carry.from, opts[:from] || %{})

    opts =
      opts
      |> Keyword.put(:from, if(from == %{}, do: opts[:from], else: from))
      |> Keyword.put(:notes, List.wrap(opts[:notes]) ++ carry.notes)

    {carry, opts}
  end

  # `coding-loop/FR-1504`: the base moves to its upstream before the start point; a new
  # `mix.lock` gets its dependencies and the run restarts on them.
  defp moved(root, base, opts) do
    pending = Git.pending(root, base)

    with {:behind, _upstream, up} <- pending,
         true <- lock(root, up) != lock(root, "refs/heads/" <> base) do
      old = Git.commit(root, "refs/heads/" <> base)
      Git.advance(root, base, pending)
      at = "#{base} moved to #{String.slice(up, 0, 12)}, which changes mix.lock"

      case Keyword.get(opts, :deps_get, &Pin.deps_get/1).(root) do
        :ok ->
          IO.puts(at <> ": mix deps.get ran and the run restarts on the new dependencies")
          Keyword.get(opts, :restart, fn -> exit({:shutdown, 75}) end).()

        {:error, out} ->
          Git.rewind(root, base, old)

          {:refused,
           [
             at <>
               "; mix deps.get failed and #{base} stays at #{String.slice(old, 0, 12)}:\n" <>
               Pin.tail(out)
           ]}
      end
    else
      _ ->
        _ = Git.advance(root, base, pending)
        :ok
    end
  end

  defp lock(root, ref) do
    case Git.run(root, ["show", ref <> ":mix.lock"]) do
      {:ok, text} -> text
      _ -> nil
    end
  end

  # `coding-loop/FR-302`: a person's run does not wait; it names the backoff it skips.
  defp skipped_backoff(root, changes) do
    for {change, at} <- Lagrange.Loop.Backoff.deadlines(root, DateTime.utc_now()),
        change in changes,
        do:
          IO.puts(
            "#{change} was backing off until #{Lagrange.Loop.Backoff.stamp(at)}; this run skips it"
          )
  end

  defp profile(root, opts) do
    case opts[:profile] do
      nil ->
        case HostProfile.load(root) do
          {:ok, profile} -> {:ok, exported(profile)}
          {:error, reason} -> {:refused, [reason]}
        end

      profile ->
        {:ok, exported(profile)}
    end
  end

  # `DOCKER_HOST` is the profile's before any process starts, so the coder, the gates and
  # git all reach the account's own engine (`coding-loop/FR-140`).
  defp exported(profile) do
    :ok = HostProfile.export(profile)
    profile
  end

  defp config(root, profile) do
    config = HostProfile.on_host(profile, Config.load(root))

    if config[:tier] == :delegated_cli,
      do: {:ok, config},
      else:
        {:refused,
         [
           "loop: [tier: #{inspect(config[:tier])}] names a tier the loop does not run on; it runs the coder only through :delegated_cli"
         ]}
  rescue
    e in ArgumentError -> {:refused, [Exception.message(e)]}
  end

  # The loop's own check: a light gate run here waits while a heavy run is
  # on the machine and the load is over the turns' bound (`coding-loop/FR-673`).
  defp yielding(config), do: Gate.yielding(&Gate.check/4, config[:load_per_core])

  defp override(_config, nil), do: {:ok, nil}

  defp override(config, model) do
    if Config.named_model?(config, model),
      do: {:ok, model},
      else:
        {:refused,
         [
           "--model #{model} names a model loop: [models:] does not; name it in the settings first"
         ]}
  end

  # coding-loop/FR-882: a run started on a diverged base names both commits.
  defp diverged_started(%{local: local, upstream: up}), do: %{"local" => local, "upstream" => up}
  defp diverged_started(nil), do: %{}

  # `coding-loop/FR-471`: an account the start found signed out is held from the start when
  # it has slots, so no turn tries it, and the start event names each account not signed in.
  defp sign_in(_st, nil), do: %{}

  # coding-loop/FR-1892, FR-1894: the start drops what a former row left and holds an account
  # only on a sign-in answer.
  defp sign_in(st, sign_ins) do
    pool = Accounts.pool(st.profile, st.config)
    Accounts.forget_unnamed(pool)
    until = DateTime.add(DateTime.utc_now(), st.config[:limit_wait], :second)

    for %{status: status, account: name} <- sign_ins,
        %{slots: slots} = account <- pool,
        account.name == name and slots != nil and Accounts.signed_out_answer?(account, status),
        do: LimitHold.place(account.dir, until, LimitHold.signed_out(account.dir), "loop")

    %{
      "sign_in" =>
        for s <- sign_ins, s.status != :ok do
          status =
            case s.status do
              :unknown -> "unknown"
              {:no_sign_in, _} -> "no sign-in"
              {:quota, _, until} -> "quota spent until " <> DateTime.to_iso8601(until)
              _ -> "signed out"
            end

          %{"account" => s.account, "dir" => s.dir, "status" => status}
        end
    }
  end

  # `coding-loop/FR-293`: a refusal records its row already `refused`, holding no key.
  defp refuse(root, changes, base, reasons, opts) do
    loop =
      opts[:loop] ||
        Ash.create!(Loop, %{repo_root: root, changes: changes, base: base}, action: :refused)

    record(
      %{loop: loop, root: root},
      nil,
      nil,
      "refused_start",
      Map.merge(
        %{"reasons" => reasons, "base" => Git.commit(root, base || "HEAD")},
        opts[:evidence] || %{}
      )
    )

    if opts[:loop], do: Lagrange.Loop.Store.LoopMove.finish(loop, :refused)
    withdraw_gone(root, Enum.filter(changes, &(Git.tree(root, base || "HEAD", &1) == nil)))
    {:refused, reasons}
  end

  # `coding-loop/FR-10176`: a change gone from the base ends its waiting runs and its open items.
  defp withdraw_gone(_root, []), do: :ok

  defp withdraw_gone(root, gone) do
    why = "its change no longer exists"

    TaskRun
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(state == :waiting and change in ^gone)
    |> Ash.read!()
    |> Enum.each(&Inbox.withdraw_run(root, &1, why))

    Lagrange.Loop.Store.Item
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(change in ^gone)
    |> Ash.read!()
    |> Enum.each(&Inbox.close_item(&1, why))
  end

  # `coding-loop/FR-10183`: a start warning is one open notice per change, never a refusal.
  defp preflight_warning(root, {change, text}) do
    Inbox.open(root, %{
      kind: "notice",
      addressee: "orchestrator",
      change: change,
      reason: text,
      key: "preflight:mutate:" <> change
    })
  end

  # coding-loop/FR-2135, coding-loop/FR-2136: one open notice per host while it reaches no API.
  defp no_egress_alert(root, change, text) do
    {:ok, host} = :inet.gethostname()

    Inbox.open(root, %{
      kind: "notice",
      addressee: "orchestrator",
      change: change,
      reason: "host #{host} reaches no agent API, so it starts no coder turn: " <> text,
      key: "egress:#{host}"
    })
  end

  defp start(root, changes, base, config, coder, check, opts) do
    mode = Keyword.get(opts, :mode, :code)
    unless opts[:loop], do: Blocked.lift(root, base)
    unless opts[:loop], do: Lagrange.Loop.Crashes.settle(root)

    {out, changes} =
      if opts[:loop],
        do: {[], changes},
        else: Lagrange.Loop.Store.LoopMove.held_out(root, changes)

    opts = Keyword.put(opts, :held_out, out)

    started =
      if loop = opts[:loop],
        do: {:ok, loop},
        else:
          Lagrange.Loop.Store.LoopMove.start(
            root
            |> Lagrange.Loop.Inputs.at(Git.commit(root, base))
            |> Map.merge(%{
              repo_root: root,
              changes: changes,
              base: base,
              kind: Atom.to_string(mode),
              owner: System.pid()
            })
          )

    case started do
      {:ok, loop} -> started(root, changes, base, {config, coder, check}, opts, loop)
      {:refused, text} -> refuse(root, changes, base, [text], opts)
      {:error, error} -> raise error
    end
  end

  defp started(root, changes, base, {config, _, _} = with, opts, loop) do
    keeper(loop, config)

    try do
      placed(root, changes, base, with, opts, loop)
    after
      stop_keeper()
    end
  end

  defp placed(root, changes, base, {config, coder, check}, opts, loop) do
    mode = Keyword.get(opts, :mode, :code)
    run = String.slice(loop.id, 0, 8)
    branches = Map.new(changes, &{&1, branch(mode, &1, run)})

    case place(root, loop, changes, branches, config, opts) do
      {:slot_timeout, pool} ->
        slot_timeout(root, loop, pool, config[:slot_wait_minutes])

      {:not_placed, reason} ->
        not_placed(root, loop, reason)

      {loop, worktree} ->
        go(root, {changes, base, branches}, {config, coder, check}, opts, {loop, worktree})
    end
  end

  # `coding-loop/FR-301`: a loop that holds keys renews them while it runs,
  # and its writes are fenced by the epoch it took.
  defp keeper(loop, config) do
    case Lease |> Ash.Query.filter(loop_id == ^loop.id) |> Ash.read!() do
      [] ->
        :ok

      [lease | _] ->
        stale = config[:stale_after] || Lease.stale_after()
        Lagrange.Loop.Store.Fence.hold(loop.id, lease.epoch)
        Process.put(@keeper, Lagrange.Loop.Lease.Keeper.start_link(loop.id, lease.epoch, stale))
        :ok
    end
  end

  # Before the runner moves its own loop to its end: no renewal finds the
  # keys it gives back, and its writes after the end are not fenced.
  defp stop_keeper do
    Lagrange.Loop.Store.Fence.release()

    case Process.delete(@keeper) do
      nil ->
        :ok

      pid ->
        Process.unlink(pid)
        Process.exit(pid, :kill)
        :ok
    end
  end

  defp place(root, loop, changes, branches, config, opts) do
    [first | rest] = changes

    if loop.worktree && File.dir?(loop.worktree) && own_slot?(loop) do
      {loop, loop.worktree}
    else
      worktree =
        Path.join(
          opts[:worktrees] || HostProfile.worktrees_dir(opts[:profile]),
          String.slice(loop.id, 0, 8)
        )

      from = from(root, opts[:from], changes)
      placing = placing(root, loop, config, opts)

      # `coding-loop/FR-447`: a warm slot of the host's pool when it has one.
      case Worktree.create(
             root,
             worktree,
             branches[first],
             from[first] || opts[:start_at],
             placing
           ) do
        {:error, :slot_timeout} ->
          {:slot_timeout, placing[:slots]}

        created when created == :ok or (is_tuple(created) and elem(created, 0) == :ok) ->
          worktree = if created == :ok, do: worktree, else: elem(created, 1)

          case add_branches(root, rest, branches, from, opts) do
            :ok -> {Ash.update!(loop, %{worktree: worktree}, action: :place), worktree}
            {:error, reason} -> {:not_placed, reason}
          end

        {:error, reason} ->
          {:not_placed, reason}

        other ->
          {:not_placed, other}
      end
    end
  end

  defp placing(root, loop, config, opts) do
    pool = opts[:slots] || HostProfile.pool(opts[:profile])
    waits = Keyword.put(opts, :pool_profile, opts[:slots] == nil && opts[:profile])

    [
      prepare: Keyword.get(opts, :prepare, true),
      steps: config[:prepare],
      slots: pool,
      owner: loop.id,
      share: share_slot?(opts[:profile], config),
      slot_waits: slot_waits(root, loop, pool, config, waits)
    ]
  end

  # `coding-loop/FR-12301`: the loop goes on in a new tree on the branch of its change.
  defp replaced(st) do
    lost = st.worktree
    branch = st.branches[st.change]
    if Slot.slot?(lost), do: Gc.return_slot(st.root, lost, st.base, st.loop.id)
    _ = Git.run(st.root, ["worktree", "prune"])

    case Worktree.checkout(st.root, lost, branch, st.placing) do
      {:error, reason} ->
        {:error,
         "the working tree #{lost} is gone and #{branch} got no new one: #{placed_reason(reason)}"}

      placed ->
        worktree = with :ok <- placed, do: lost, else: ({:ok, slot} -> slot)
        loop = Ash.update!(st.loop, %{worktree: worktree}, action: :place)

        record(st, nil, st.change, "worktree_replaced", %{
          "lost" => lost,
          "worktree" => worktree,
          "branch" => branch,
          "environment" => "the working tree was gone"
        })

        {:ok, %{st | loop: loop, worktree: worktree, session: nil, last_check: nil}}
    end
  end

  defp add_branches(root, rest, branches, from, opts) do
    Enum.reduce_while(rest, :ok, fn change, :ok ->
      case Worktree.add_branch(root, branches[change], from[change] || opts[:start_at]) do
        :ok -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
        other -> {:halt, {:error, other}}
      end
    end)
  end

  # `coding-loop/FR-667`: a worktree that could not be made or prepared (a
  # `_build` file another account owns, a `--from` branch that is gone) ends
  # the loop as a recorded failure naming why, never as a worktree value,
  # and of the environment, which `Lagrange.Loop.Failures` retries (`coding-loop/FR-1599`).
  defp not_placed(root, loop, reason) do
    st = %{loop: loop, root: root}

    record(st, nil, nil, "worktree_failed", %{
      "reason" => placed_reason(reason),
      "environment" => "placement"
    })

    stop_keeper()
    loop = Ash.update!(loop, %{outcome: :failed}, action: :finish)
    record(st, nil, nil, "loop_ended", %{"outcome" => :failed, "exit" => exit_code(:failed)})
    {:ok, :failed, loop}
  end

  # A recorded slot counts as the loop's only while its owner file names the loop.
  defp own_slot?(loop),
    do: not Slot.slot?(loop.worktree) or Slot.owner(loop.worktree) == loop.id

  # `deployment/FR-525`: the account a turn takes is picked per turn, so a slot is shared
  # whenever an account of the pool runs its turns as a pool user.
  defp share_slot?(nil, _config), do: false
  defp share_slot?(profile, config), do: Enum.any?(Accounts.pool(profile, config), & &1.user)

  # `coding-loop/FR-586`: the wait for a slot names its holders each time they
  # change, and ends at `slot_wait_minutes`. `coding-loop/FR-589`: each try
  # reads the pool from the profile again; `coding-loop/FR-590`: the wait's
  # start and end are recorded for the watch's `slot_wait` item. A run the watch cannot start again,
  # a repair whose change is only on its own branch, waits with no deadline.
  defp slot_waits(root, loop, pool, config, opts) do
    m = config[:slot_wait_minutes]
    again? = Enum.all?(loop.changes, &(opts[:from][&1] == nil or Git.tree(root, loop.base, &1)))
    deadline = if m && again?, do: [deadline_ms: m * 60_000], else: []

    st = %{loop: loop, root: root}
    live = &Gc.holders(Enum.reject(&1, fn {path, holder} -> Gc.reclaimable?(path, holder) end))

    waiting = fn held ->
      holders = live.(held)
      data = %{"pool" => pool.dir, "size" => pool.size, "holders" => holders}
      record(st, nil, nil, "slot_wait", data)
      IO.puts(slot_line(pool, holders))
    end

    started = fn held ->
      phase(loop, :wait)

      record(st, nil, nil, "slot_waiting", %{
        "pool" => pool.dir,
        "size" => pool.size,
        "holders" => live.(held),
        "changes" => loop.changes
      })
    end

    taken = fn ms ->
      phase(loop, :boot)
      record(st, nil, nil, "slot_taken", %{"waited_ms" => ms, "changes" => loop.changes})
    end

    pool_now =
      case opts[:pool_profile] do
        %HostProfile{} = profile -> [pool_now: fn -> HostProfile.current_pool(profile) end]
        _ -> []
      end

    reclaim = fn path, holder ->
      if Gc.reclaimable?(path, holder) do
        [returned] = Gc.holders([{path, holder}])
        Gc.return_slot(root, path, loop.base, holder, locked: true)
        record(st, nil, nil, "slot_reclaimed", returned)
        true
      end
    end

    [waiting: waiting, started: started, taken: taken, reclaim: reclaim] ++
      deadline ++ pool_now ++ (opts[:slot_waits] || [])
  end

  defp slot_line(pool, holders) do
    "waiting for a slot of #{pool.dir} (#{pool.size} slots), held by " <>
      Enum.map_join(holders, "; ", fn h ->
        parked = if h["run"], do: ", run #{h["run"]}: #{h["ask"]}", else: ""

        "loop #{String.slice(h["loop"], 0, 8)} #{Enum.join(h["changes"], ", ")} #{h["outcome"]}" <>
          parked
      end)
  end

  # The stall's cause is the pool, not the task (`"own" => false`), so the watch
  # starts the change again once a slot is free.
  defp slot_timeout(root, loop, pool, minutes) do
    st = %{loop: loop, root: root}

    record(st, nil, nil, "slot_timeout", %{
      "pool" => pool.dir,
      "minutes" => minutes,
      "holders" => Gc.holders(Slot.held(pool.dir)),
      "own" => false
    })

    stop_keeper()
    loop = Lagrange.Loop.Store.LoopMove.finish(loop, :stalled)
    record(st, nil, nil, "loop_ended", %{"outcome" => :stalled, "exit" => exit_code(:stalled)})
    {:ok, :stalled, loop}
  end

  defp placed_reason({:prepare, step, out}), do: "prepare #{step}: #{one_line(out)}"
  defp placed_reason(reason), do: one_line(reason)

  defp go(root, {changes, base, branches}, {config, coder, check}, opts, {loop, worktree}) do
    mode = Keyword.get(opts, :mode, :code)
    run = String.slice(loop.id, 0, 8)
    :ok = Git.put_run(run)
    out = opts[:held_out] || []
    [first | _] = changes

    depends =
      Map.new(changes, fn c ->
        {c,
         Enum.filter(
           Map.get(opts[:depends] || %{}, c, []),
           &(&1 in changes or List.keymember?(out, &1, 0))
         )}
      end)

    st = %{
      loop: loop,
      root: root,
      run: run,
      mode: mode,
      worktree: worktree,
      placing: placing(root, loop, config, opts),
      base: base,
      brings: opts[:start_at],
      config: config,
      coder: coder,
      profile: opts[:profile],
      check: if(mode == :plan, do: PlanRun.check(check, config, first, opts), else: check),
      guard: Keyword.get(opts, :guard, &TaskGate.guards/2),
      verify: Keyword.get(opts, :verify, &Lagrange.Loop.TaskVerify.run/3),
      focus: Keyword.get(opts, :focus, &Lagrange.Loop.FocusedTests.run/2),
      gate_command: Keyword.get(opts, :gate_command, &GateTask.here/2),
      fingerprint: Keyword.get(opts, :fingerprint, &Gatehouse.Environment.fingerprint/1),
      agent: Keyword.get(opts, :agent, Lagrange.Loop.Agent.Cli),
      agent_opts: Keyword.get(opts, :agent_opts, []),
      branches: branches,
      waits: Keyword.get(opts, :waits, []),
      heal: opts[:heal],
      answers: Keyword.take(opts, [:agent, :agent_opts, :check, :profile, :waits, :slots]),
      depends: depends,
      held: MapSet.new(),
      passed_holds: Keyword.get(opts, :passed_holds, []),
      change: first,
      radius: Map.new(changes, &{&1, Tasks.radius(holder(root, worktree, &1), &1)}),
      streams: Map.new(changes, &{&1, Tasks.stream(root, &1)}),
      levels: Map.new(changes, &{&1, Tasks.level(root, &1)}),
      session: nil,
      last_check: nil,
      last_note: nil,
      notes: List.wrap(Keyword.get(opts, :notes, [])),
      stalled: Keyword.get(opts, :stalled, %{}),
      prior: if(mode == :plan, do: PlanRun.prior(root, first)),
      soft: Path.join(System.tmp_dir!(), "loop-soft-#{run}"),
      land: Keyword.get(opts, :land, true),
      land_steps: opts[:land_steps],
      finish_steps: opts[:finish_steps],
      base_pass: opts[:base_pass],
      worktrees: opts[:worktrees] || HostProfile.worktrees_dir(opts[:profile]),
      preformat: Keyword.get(opts, :preformat, []),
      refetch:
        opts[:refetch] ||
          if(Keyword.get(opts, :prepare, true),
            do: &Worktree.prepare(&1, steps: config[:prepare])
          ),
      review: Keyword.get(opts, :review, []),
      progress: opts[:progress],
      load_reader: opts[:load_reader],
      stale: Keyword.get(opts, :stale, &Lagrange.Loop.Crashes.stale/0)
    }

    record(
      st,
      nil,
      nil,
      "loop_started",
      Map.merge(
        %{
          "worktree" => worktree,
          "base" => base,
          "branches" => branches,
          "mode" => Atom.to_string(mode)
        },
        Map.merge(sign_in(st, opts[:sign_ins]), diverged_started(opts[:diverged]))
      )
    )

    if mode != :plan, do: deliver_recorded(st, changes)

    if mode != :plan, do: Inbox.withdraw_superseded(root)

    {tasks, held} =
      if mode == :plan,
        do: {[PlanRun.task(worktree, first)], []},
        else: Tasks.takeable(root, worktree, changes, base: opts[:start_at] || base)

    {st, done} = hold(st, held)
    {st, done} = hold_out(st, out, done)
    {st, done} = run_tasks(st, tasks, done)
    {st, done} = if mode == :plan, do: {st, done}, else: finish(st, changes, done)
    clean(st)
    outcomes = Enum.map(done, &elem(&1, 1))
    outcome = Enum.find(@rank, :converged, &(&1 in outcomes))
    outcome = if outcomes == [] and tasks == [], do: :converged, else: outcome
    stop_keeper()
    stop_task_gate(st)
    loop = ended(loop, outcome)
    release_slot(st)
    ended = %{"outcome" => outcome, "exit" => exit_code(outcome)}
    record(st, nil, nil, "loop_ended", Map.merge(ended, Map.get(st, :stop, %{})))
    {:ok, outcome, loop}
  end

  defp ended(loop, :waiting), do: elem(Lagrange.Loop.Store.LoopMove.park(loop), 1)
  defp ended(loop, outcome), do: Lagrange.Loop.Store.LoopMove.finish(loop, outcome)

  defp clean(%{landed: [_ | _] = landed} = st) do
    if Enum.all?(Map.keys(st.branches), &(&1 in landed)) and not Slot.slot?(st.worktree),
      do: _ = Lagrange.Loop.PoolFiles.remove(st.root, st.worktree, profile: st.profile)

    removed =
      for c <- landed,
          match?({:ok, _}, Git.run(st.root, ["branch", "-D", st.branches[c]])),
          do: st.branches[c]

    record(st, nil, nil, "cleaned", %{"branches" => removed})
  end

  defp clean(_st), do: :ok

  # `coding-loop/FR-449`: the loop's slot goes back to the pool when it ends; a
  # parked run's changes stay under its kept ref and an answer takes a slot
  # of its own (`coding-loop/FR-587`); only while the slot is still its own
  # (`coding-loop/FR-835`).
  defp release_slot(st) do
    if Slot.slot?(st.worktree),
      do: Gc.return_slot(st.root, st.worktree, st.base, st.loop.id)
  end

  defp branch(:plan, change, run), do: "plan/#{change}/#{run}"
  defp branch(_mode, change, run), do: Worktree.branch(change, run)

  @doc "The branch per change that `--from` continues: of the loop whose id starts with the prefix, or as given."
  @spec from(Path.t(), String.t() | map() | nil, [String.t()]) :: %{String.t() => String.t()}
  def from(_root, nil, _changes), do: %{}
  def from(_root, %{} = branches, _changes), do: branches

  def from(root, prefix, changes) do
    loop =
      case Loop
           |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: prefix})
           |> Ash.read!() do
        [loop | _] -> loop
        [] -> raise ArgumentError, "--from #{prefix} names no loop of #{root}"
      end

    run = String.slice(loop.id, 0, 8)
    branches = Map.new(changes, &{&1, Worktree.branch(&1, run)})
    missing = for c <- changes, !Git.commit(root, "refs/heads/" <> branches[c]), do: branches[c]

    if missing != [] do
      raise ArgumentError,
            "--from #{prefix}: loop #{run} has no branch #{Enum.join(missing, ", ")}; " <>
              "start without it: mix lagrange.loop run #{Enum.join(changes, " ")}"
    end

    branches
  end

  defp skip(st, skipped) do
    for {task, reason} <- skipped,
        do: record(st, nil, task.change, "skipped", %{"task" => task.id, "reason" => reason})

    changes = skipped |> Enum.map(fn {task, _} -> task.change end) |> Enum.uniq()
    {%{st | held: Enum.into(changes, st.held)}, Enum.map(changes, &{&1, :waiting})}
  end

  # `coding-loop/FR-1509`: a recorded answer of a waiting run of these changes is delivered
  # here, as a watch tick does, so `hold/2` holds only on runs with no answer.
  # `coding-loop/FR-1511`: a run parked on the heavy seat is answered first.
  defp deliver_recorded(st, changes) do
    Lagrange.Loop.SeatWait.answer(st.root, changes)
    deliver_each(st, &(&1.change in changes))
    :ok
  end

  defp deliver_each(st, own?) do
    for {run, _item} = rec <- Lagrange.Loop.Delivery.recorded(st.root),
        run.state == :waiting and own?.(run) and
          Lagrange.Loop.Delivery.due?(st.root, rec, DateTime.utc_now()) do
      Lagrange.Loop.Delivery.started(st.root, rec, System.pid())
      {run, Lagrange.Loop.Delivery.deliver(st.root, run.id, st.answers)}
    end
  end

  # `coding-loop/FR-10473`: between tasks the loop takes the recorded answers of its own
  # parked runs in the slot it holds; the watch gives them no second one.
  defp deliver_own(%{mode: :plan} = st, done), do: {st, done}

  defp deliver_own(st, done) do
    for {run, {:ok, outcome}} <- deliver_each(st, &(&1.loop_id == st.loop.id)),
        outcome != :waiting,
        reduce: {st, done} do
      {st, done} ->
        done = List.delete(done, {run.change, :waiting})
        done = if outcome == :withdrawn, do: done, else: [{run.change, outcome} | done]
        waits? = {run.change, :waiting} in done
        {if(waits?, do: st, else: %{st | held: MapSet.delete(st.held, run.change)}), done}
    end
  end

  # `coding-loop/FR-10400`: the tasks `Tasks.takeable/4` holds are recorded at
  # the start; a run's hold records `held` with its run, a later task behind a
  # wait `held`, any other `skipped`, and the waits hold later tasks as a turn's do.
  defp hold(st, held) do
    {st, done} =
      skip(
        st,
        for({t, reason, by} <- held, by == :skip or match?({:wait, _}, by), do: {t, reason})
      )

    runs = for {_, _, {kind, run}} <- held, kind in [:park, :run], uniq: true, do: run

    for run <- runs,
        do:
          record(st, nil, run.change, "held", %{
            "task" => run.task,
            "run" => run.id,
            "reason" => "waits on #{String.slice(run.id, 0, 8)}"
          })

    for {t, reason, :behind} <- held,
        do: record(st, nil, t.change, "held", %{"task" => t.id, "reason" => reason})

    parked = for {t, _, {:park, _}} <- held, uniq: true, do: t.change
    behind = for {t, _, :behind} <- held, do: {t.change, :waiting}

    waits =
      for {t, _, {:wait, on}} <- held, reduce: %{} do
        acc -> Map.update(acc, t.change, [{t.id, on}], &[{t.id, on} | &1])
      end

    st = Map.put(%{st | held: Enum.into(parked, st.held)}, :wait_holds, waits)
    {st, behind ++ Enum.map(parked, &{&1, :waiting}) ++ done}
  end

  # `coding-loop/FR-293`, `coding-loop/FR-363`: a change a waiting loop holds was left
  # out of this loop at its start; it is recorded held on that loop's open run.
  defp hold_out(st, out, done) do
    for {change, run} <- out,
        do:
          record(st, nil, change, "held", %{
            "task" => run && run.task,
            "run" => run && run.id,
            "reason" => "waits on #{(run && String.slice(run.id, 0, 8)) || "a waiting loop"}"
          })

    held = Enum.map(out, &elem(&1, 0))
    {%{st | held: Enum.into(held, st.held)}, Enum.map(held, &{&1, :waiting}) ++ done}
  end

  defp run_tasks(st, tasks, done) do
    {st, done} = deliver_own(st, done)
    run_next(st, tasks, done)
  end

  defp run_next(st, [], done), do: {st, Enum.reverse(done)}

  defp run_next(st, tasks, done) do
    {task, rest, ahead} = next_task(st, tasks)
    st = Map.put(st, :ahead, if(ahead != [], do: ahead))
    waits = Map.get(st, :wait_holds, %{})

    case Enum.find(st.depends[task.change] || [], &MapSet.member?(st.held, &1)) do
      nil ->
        cond do
          Tasks.behind?(task, waits[task.change]) -> waits_held(st, task, rest, done)
          held = family_held(st, task) -> family_skip(st, task, rest, done, held)
          holder = lane_claim(st, task.change) -> claim_skip(st, task, rest, done, holder)
          true -> run_one(st, task, rest, done)
        end

      parked ->
        unless MapSet.member?(st.held, task.change),
          do:
            record(st, nil, task.change, "held", %{
              "task" => task.id,
              "reason" => "waits on #{parked}, whose task parked"
            })

        st = %{st | held: MapSet.put(st.held, task.change)}
        run_tasks(st, rest, [{task.change, :waiting} | done])
    end
  end

  # `coding-loop/FR-2168`: a task whose model family every account holds is
  # skipped with the later tasks of its change; the other changes go on.
  defp family_held(st, task) do
    model =
      case coder_entry(st, task) do
        entry when is_list(entry) or is_map(entry) -> entry[:model]
        _ -> nil
      end

    holds =
      if is_binary(model),
        do:
          for(
            a <- Accounts.pool(st.profile, st.config),
            do: {a.dir, LimitHold.family_hold(a.dir, model)}
          ),
        else: []

    if holds != [] and Enum.all?(holds, &elem(&1, 1)), do: hd(holds)
  end

  # `coding-loop/FR-241`: a change a lane claimed while the loop ran it starts no further
  # task here; the lane does them.
  defp lane_claim(st, change) do
    Enum.find_value(Claims.live(st.root), fn c ->
      c.change == change and not String.starts_with?(c.branch, "loop:") and c.holder
    end)
  end

  defp claim_skip(st, task, rest, done, holder) do
    reason = "claimed by #{holder}; the lane does it"
    {st, rest, done} = skip_change(st, task.change, [task], rest, done, reason)
    run_tasks(st, rest, done)
  end

  defp family_skip(st, task, rest, done, held) do
    {st, rest, done} = skip_change(st, task.change, [task], rest, done, held)
    run_tasks(st, rest, done)
  end

  defp skip_change(st, change, first, rest, done, {dir, {family, until}}),
    do:
      skip_change(
        st,
        change,
        first,
        rest,
        done,
        "held by limit:#{dir}@#{family} until #{DateTime.to_iso8601(until)}"
      )

  defp skip_change(st, change, first, rest, done, reason) do
    {mine, rest} = Enum.split_with(rest, &(&1.change == change))
    {st, skipped} = skip(st, Enum.map(first ++ mine, &{&1, reason}))
    {st, rest, skipped ++ done}
  end

  # `coding-loop/FR-779`: a later task of a change whose task holds on a wait
  # does not start in this loop; it waits with the held run.
  defp waits_held(st, task, rest, done) do
    record(st, nil, task.change, "held", %{
      "task" => task.id,
      "reason" => "an earlier task of #{task.change} holds on a wait"
    })

    run_tasks(st, rest, [{task.change, :waiting} | done])
  end

  defp run_one(st, task, rest, done) do
    {st, outcome} = run_task(st, task)
    st = if outcome == :converged, do: land_task(st, task), else: st
    done = [{task.change, outcome} | done]

    st =
      if outcome in [:waiting, :stalled],
        do: %{st | held: MapSet.put(st.held, task.change)},
        else: st

    cond do
      outcome in [:refused, :failed, :stopped] ->
        {st, Enum.reverse(done)}

      outcome == :waiting and Map.has_key?(st, :machine_park) ->
        machine_held(st, rest, done)

      true ->
        {st, rest, done} =
          with :waiting <- outcome, {_, _} = held <- family_held(st, task) do
            skip_change(st, task.change, [], rest, done, held)
          else
            _ -> {st, rest, done}
          end

        run_tasks(code_moved(st, task, rest), rest, done)
    end
  end

  # `coding-loop/FR-10309`: each converged task lands on its precommit at once through the
  # land queue, whatever task of its change follows; the change's last task lands through the
  # finish, a whole one (`coding-loop/FR-10311`) waits for it, and a failed landing waits for
  # the next one.
  defp land_task(st, task) do
    with true <- st.land and st.mode == :code and is_binary(st.branches[task.change]),
         false <- finished?(st.worktree, task.change),
         base = Land.branch_of(st.root, st.base),
         false <- whole?(st.worktree, task, base),
         {%{} = st, _} <- switch(st, task.change) do
      branch = st.branches[task.change]
      mode = push_mode(st.config, base)
      record(st, nil, task.change, "task_land_queued", %{"task" => task.id, "branch" => branch})

      result =
        try do
          Land.queued(st.root, st.worktree, branch, base,
            subject: task.change,
            body: "Lands its converged task #{task.id}.",
            grade: &land_graded(st, &1, task.change),
            merged: &Finish.merged(&1, st.config[:finish][:merged]),
            push: mode,
            steps: st.land_steps
          )
        catch
          {:seat_wait, gate} -> {:error, :seat, gate}
        end

      case result do
        {:ok, m} ->
          pushed = mode != nil or push(st, base)
          data = %{"task" => task.id, "merge" => m, "pushed" => pushed}
          record(st, nil, task.change, "task_landed", data)
          if base == "main", do: task_landed(st, task.change, m)
          batch_review(st, task, m)

        {:error, kind, detail} ->
          record(st, nil, task.change, "task_land_failed", %{
            "task" => task.id,
            "step" => Atom.to_string(kind),
            "detail" => inspect(detail, limit: 20)
          })

          st
      end
    else
      _not_landed_here -> st
    end
  end

  # `coding-loop/FR-10309`: a rebased head whose tree holds a recorded pass of the finish gate
  # lands on it, with no second run and no seat wait.
  defp land_graded(st, wt, change) do
    if Gatehouse.Gates.passed?(st.config[:finish_gate], "HEAD", wt),
      do: %{passed: true, findings: []},
      else: graded(st, wt, change)
  end

  @land_with ~r/\{land: with ([\d.]+)\}/

  # `coding-loop/FR-10311`: a `land: whole` or `migration: tests` change, an unlanded diff
  # touching the change's contract, or an open task of the task's `{land: with ID}` group.
  defp whole?(wt, task, base) do
    dir = Path.join(["openspec", "changes", task.change])

    meta =
      with {:ok, text} <- File.read(Path.join([wt, dir, ".openspec.yaml"])),
           {:ok, meta} <- Gatehouse.OpenSpec.Metadata.parse(text),
           do:
             {Gatehouse.OpenSpec.Metadata.text(meta, "land"),
              Gatehouse.OpenSpec.Metadata.text(meta, "migration")}

    contract = [Path.join([dir, "proposed", "contract.yaml"]), Path.join(dir, "contract.yaml")]
    group = fn t -> for [_, id] <- Regex.scan(@land_with, t.text || ""), do: id end

    match?({"whole", _}, meta) or match?({_, "tests"}, meta) or
      Git.run(wt, ["diff", "--name-only", base <> "...HEAD", "--" | contract]) != {:ok, ""} or
      Enum.any?(Tasks.all(wt, task.change), fn t ->
        t.id != task.id and t.box != :ticked and (t.id in group.(task) or task.id in group.(t))
      end)
  end

  # `coding-loop/FR-10456`: a landed batch of converged tasks gets one review over the batch's
  # diff, the change's finish review being the last batch's; each blocking finding becomes a
  # repair run of the change, landing with its next batch.
  defp batch_review(st, task, m) do
    base = Git.run!(st.worktree, ["rev-parse", m <> "^1"])
    library = Finish.library_files(st.worktree, base)

    v =
      Reviewer.review(
        st.worktree,
        Finish.prompt(st.worktree, task.change, base, st.config[:coder_rules]),
        review_ctx(st, task.change, library)
      )

    Enum.each(v.turns, &record(st, nil, task.change, "turn", &1))
    blocking = Enum.filter(v.findings, & &1.blocking)

    record(st, nil, task.change, "batch_reviewed", %{
      "task" => task.id,
      "merge" => m,
      "verdict" => if(v[:empty], do: "empty", else: Atom.to_string(v.verdict)),
      "findings" => Enum.map(v.findings, &Finish.place/1),
      "blocking" => length(blocking),
      "session" => v.session,
      "model" => v.model,
      "error" => v[:error]
    })

    if blocking == [] do
      st
    else
      repair = Finish.repair_task(task.change, :review, blocking, "batch-" <> task.id)
      {st, outcome} = run_task(%{st | session: nil}, repair)

      record(st, nil, task.change, "batch_repair", %{
        "task" => repair.id,
        "text" => repair.text,
        "outcome" => Atom.to_string(outcome)
      })

      st
    end
  end

  defp machine_held(st, rest, done) do
    {parked, kind} = st.machine_park
    firsts = rest |> Enum.reject(&(&1.change == parked.change)) |> Enum.uniq_by(& &1.change)

    for task <- firsts,
        do:
          record(st, nil, task.change, "held", %{
            "task" => task.id,
            "reason" => "the machine failed the gate (#{kind}) on #{parked.change} #{parked.id}"
          })

    held = for task <- firsts, do: {task.change, :waiting}
    {st, Enum.reverse(done, held)}
  end

  # `coding-loop/FR-1916`: a run whose loaded code is older than the installed
  # build ends between tasks with 75; its unit starts it again on the new build
  # and `--loop` resumes it.
  defp code_moved(st, _task, []), do: st

  defp code_moved(st, task, _rest) do
    case st.stale.() do
      [] ->
        st

      modules ->
        record(st, nil, task.change, "code_moved", %{
          "task" => task.id,
          "modules" => Enum.map(Enum.take(modules, 5), &inspect/1),
          "count" => length(modules)
        })

        exit({:shutdown, 75})
    end
  end

  defp finish(st, changes, done) do
    Enum.reduce(changes, {st, done}, fn change, {st, done} ->
      mine = for {^change, outcome} <- done, do: outcome

      with true <- mine != [] and Enum.all?(mine, &(&1 == :converged)),
           {%{} = st, _} <- switch(st, change) do
        finish_change(st, change, done)
      else
        {:error, reason} ->
          record(st, nil, change, "harness_fault", %{"reason" => reason})
          {st, done ++ [{change, :waiting}]}

        false ->
          code? = st.land and st.mode == :code
          idle? = mine == [] and code?

          cond do
            idle? and finished?(st.worktree, change) ->
              arrived(st, change, done)

            idle? and archived_unlanded?(st, change) ->
              relanded(st, change, done)

            code? and Enum.all?(mine, &(&1 == :waiting)) ->
              rest_elsewhere(st, change, Blocked.change_holds(st.root, change), done)

            true ->
              {st, done}
          end
      end
    end)
  end

  defp finish_change(st, change, done, next \\ &review/3, repairs \\ 0) do
    check =
      if handoff?(st) do
        %{passed: true, findings: [], failing: []}
      else
        check = graded(st, st.worktree, change)
        record(st, nil, change, "finish_gate", check_data(check))
        st |> healed(change, check) |> inherited(st, change)
      end

    shape = shape(st, change)

    cond do
      Verdict.harness?(check) ->
        {st, outcome} = requeue(st, change, check)
        {st, done ++ [{change, outcome}]}

      not (check.passed and shape) ->
        {st, outcome} = finish_red(st, change, {check, shape}, {next, repairs})
        if outcome == :converged, do: {st, done}, else: {st, done ++ [{change, outcome}]}

      st.land and st.mode == :code ->
        {st, outcome} = next.(st, change, %{repairs: 0, rounds: 0})
        if outcome == :converged, do: {st, done}, else: {st, done ++ [{change, outcome}]}

      true ->
        {st, done}
    end
  catch
    {:seat_wait, gate} ->
      {st, outcome} = park_to(st, change, seat_ask(gate), "heavy_run", "orchestrator")
      {st, done ++ [{change, outcome}]}
  end

  # `coding-loop/FR-10177`: a harness verdict is healed and graded once more; one that
  # stays the harness's requeues the change with one `harness:` item, never a park.
  defp healed(st, change, check) do
    if Verdict.harness?(check) do
      mended = heal(st)
      record(st, nil, change, "harness_heal", %{"log" => check[:log], "mended" => length(mended)})
      again = graded(st, st.worktree, change)
      record(st, nil, change, "finish_gate", check_data(again))
      again
    else
      check
    end
  end

  defp heal(st), do: (st[:heal] || (&HarnessVerdict.heal/2)).(st.worktree, st.root)

  defp requeue(st, change, check) do
    log = check[:log]
    data = %{"log" => log, "exit" => check[:exit]}
    record(st, nil, change, HarnessVerdict.requeued(), Map.merge(data, check[:data] || %{}))

    said =
      check[:said] ||
        "the finish gate of #{change} failed outside the diff after a heal; log: #{log}"

    Inbox.alert(st.root, st.config, %{
      kind: "alert",
      addressee: "orchestrator",
      change: change,
      key: "harness:finish:#{change}",
      reason: "harness: #{said}; the watch runs it again after its backoff",
      data: %{"log" => log}
    })

    {st, :waiting}
  end

  defp requeue_review(st, change, v) do
    record(st, nil, change, HarnessVerdict.requeued(), %{"review" => "empty", "model" => v.model})

    Inbox.alert(st.root, st.config, %{
      kind: "alert",
      addressee: "orchestrator",
      change: change,
      key: "harness:review:#{change}",
      reason:
        "harness: the review turns of #{change} wrote nothing, on the reviewer's and the " <>
          "fallback model; the watch runs the finish again after its backoff",
      data: %{"model" => v.model}
    })

    {st, :waiting}
  end

  # `coding-loop/FR-641`: agent-owned failing steps get a repair turn, up to
  # `repairs` per change; otherwise the run parks with an ask.
  defp finish_red(st, change, {check, shape}, {next, repairs}, empty \\ 0) do
    owned =
      check.findings != [] and Enum.all?(check.findings, &(Map.get(&1, :owner, :agent) == :agent))

    if shape and owned and st.mode == :code and repairs < st.config[:repairs] do
      task = %{
        Finish.repair_task(change, :finish_gate, check.findings, repairs + 1)
        | id: "finish-gate-#{repairs + 1}"
      }

      record(st, nil, change, "finish_repair", %{
        "kind" => "finish_gate",
        "task" => task.id,
        "text" => task.text
      })

      record(st, nil, change, "repair", %{
        "task" => task.id,
        "round" => repairs + 1,
        "steps" => check.failing
      })

      before = Git.run!(st.worktree, ["rev-parse", "HEAD^{tree}"])

      case run_task(%{st | session: nil}, task) do
        {st, :converged} ->
          if Git.run!(st.worktree, ["rev-parse", "HEAD^{tree}"]) == before do
            record(st, nil, change, "repair_empty", %{"task" => task.id, "round" => repairs + 1})
            finish_empty(st, change, {check, shape}, {next, repairs}, empty)
          else
            case finish_change(st, change, [], next, repairs + 1) do
              {st, []} -> {st, :converged}
              {st, [{_, outcome}]} -> {st, outcome}
            end
          end

        other ->
          other
      end
    else
      steps = if shape, do: check.failing, else: ["shape" | check.failing]
      log = if check[:log], do: "; log: #{check.log}", else: ""
      spent = if owned and repairs > 0, do: " after #{repairs} repair(s)", else: ""

      park_to(
        st,
        change,
        "the finish gate failed#{spent}: #{Enum.join(steps, ", ")}#{log}",
        "finish_gate",
        "orchestrator"
      )
    end
  end

  # `coding-loop/FR-1506`: an empty repair keeps the round count; two in a row park.
  defp finish_empty(st, change, red, {next, repairs}, 0),
    do: finish_red(st, change, red, {next, repairs}, 1)

  defp finish_empty(st, change, _red, _next, _empty),
    do:
      park_to(
        st,
        change,
        "the finish gate stayed red: two repairs in a row committed no change (repair_empty)",
        "repair_empty",
        "orchestrator"
      )

  # `coding-loop/FR-1541`: a branch that archived its change and never landed, as a
  # parked finish leaves it, lands on a rerun instead of ending `converged`.
  defp archived_unlanded?(st, change) do
    branch = st.branches[change]

    Path.wildcard(Path.join(st.worktree, "openspec/changes/archive/*-#{change}")) != [] and
      branch != nil and ahead(st.root, st.base, branch) > 0
  end

  defp ahead(root, base, branch) do
    with {:ok, out} <- Git.run(root, ["rev-list", "--count", "#{base}..#{branch}"]),
         {count, _} <- Integer.parse(String.trim(out)) do
      count
    else
      _unknown -> 0
    end
  end

  defp relanded(st, change, done) do
    case switch(st, change) do
      {%{} = st, _} ->
        record(st, nil, change, "finish_rerun", %{"reason" => "archived, not landed"})
        finish_change(st, change, done, &land/3)

      {:error, reason} ->
        record(st, nil, change, "harness_fault", %{"reason" => reason})
        {st, done ++ [{change, :waiting}]}
    end
  end

  # `coding-loop/FR-2635`: a deferred task does not hold the finish.
  defp finished?(worktree, change),
    do: Gatehouse.OpenSpec.DependencyMet.finished?(Tasks.all(worktree, change))

  # `coding-loop/FR-10298`: tasks held on other changes move to a follow-up draft, then the
  # change finishes through the normal archive path.
  defp rest_elsewhere(st, _change, holds, done) when holds == %{}, do: {st, done}

  defp rest_elsewhere(st, change, holds, done) do
    with {%{} = st, _} <- switch(st, change),
         [_ | _] = moved <- Followup.rest(Tasks.all(st.worktree, change), Map.keys(holds)) do
      holders = moved |> Enum.map(&elem(holds[&1.id], 0)) |> Enum.uniq()

      changes =
        Gatehouse.OpenSpec.Tree.changes_dir(Gatehouse.OpenSpec.settings(st.worktree)[:root])

      id = Followup.write(st.worktree, changes, change, moved, holders)
      message = "#{change}: move the tasks held elsewhere to #{id}"

      with {:ok, _} <- Git.run(st.worktree, ["add", "-A"]),
           {:ok, _} <-
             Git.run(st.worktree, ["commit", "-q", "-m", message], env: Git.runner_env()) do
        Enum.each(moved, &Inbox.withdraw_run(st.root, elem(holds[&1.id], 1), "moved to #{id}"))

        record(st, nil, change, "followup", %{
          "draft" => id,
          "tasks" => Enum.map(moved, & &1.id),
          "holders" => holders
        })

        arrived(st, change, Enum.reject(done, &(&1 == {change, :waiting})))
      else
        {:error, {_status, out}} ->
          _ = Git.run(st.worktree, ["reset", "-q", "--hard"])
          _ = Git.run(st.worktree, ["clean", "-fdq", "--", changes])
          record(st, nil, change, "rest_refused", %{"followup" => id, "tail" => out})
          {st, done}
      end
    else
      {:error, reason} ->
        record(st, nil, change, "harness_fault", %{"reason" => reason})
        {st, done}

      [] ->
        {st, done}
    end
  end

  # `coding-loop/FR-640`: graded by the finish gate before its archive.
  defp arrived(st, change, done) do
    case switch(st, change) do
      {%{} = st, _} ->
        {st, outcome} = archivable(st, change, %{repairs: 0, rounds: 0})
        if outcome == :converged, do: {st, done}, else: {st, done ++ [{change, outcome}]}

      {:error, reason} ->
        record(st, nil, change, "harness_fault", %{"reason" => reason})
        {st, done ++ [{change, :waiting}]}
    end
  end

  # `coding-loop/FR-269`: a scenario or obligation the archived tree would miss is the
  # agent's to repair; any other reason parks the change with it.
  defp archivable(st, change, k) do
    case Gatehouse.OpenSpec.ArchiveReady.reasons(st.worktree, change) do
      [] ->
        run =
          if base_pass?(st),
            do: archive_run(st, change, []),
            else: finish_change(st, change, [], &archive/3)

        case run do
          {st, []} -> {st, :converged}
          {st, [{_, outcome} | _]} -> {st, outcome}
        end

      reasons ->
        if st.mode == :code and Enum.all?(reasons, &String.starts_with?(&1, "after archive: ")) do
          findings =
            for r <- reasons,
                do: %{step: "archive_ready", file: nil, line: nil, message: r, fix: nil}

          fix(st, change, :archive_ready, findings, k, &archivable/3)
        else
          park(
            st,
            change,
            "every task is ticked, but the change cannot be archived: " <>
              Enum.join(reasons, "; "),
            "archive_ready"
          )
        end
    end
  end

  # `coding-loop/FR-10172`: the finish commands run after the landing, as fix-forward work.
  defp extras(st, change) do
    case Finish.commands(st.worktree, st.config, st.radius[change]) do
      [] ->
        :ok

      findings ->
        record(st, nil, change, "finish_commands", %{
          "findings" => Enum.map(findings, & &1.message)
        })
    end
  end

  # `coding-loop/FR-2157`: a change whose tasks last ran at most at `standard` is reviewed on
  # `standard_reviewer:`; one `deep` or untiered task takes the reviewer entry. A change whose
  # tasks all last ran at `gate` or `mechanical`, not `critical`, is reviewed on
  # `light_reviewer:` when the loop has one (`coding-loop/FR-2165`) and its diff changes no
  # library code (`coding-loop/FR-10143`).
  defp review_role(st, change, library) do
    tiers =
      for task <- Tasks.all(st.worktree, change),
          do: tier_of(st, Map.put(task, :change, change))

    radius = st.radius[change]

    cond do
      tiers == [] -> :reviewer
      library == [] and light_review?(st.config, tiers, radius) -> :light_reviewer
      Enum.all?(tiers, &(&1 in ["gate", "mechanical", "standard"])) -> :standard_reviewer
      true -> :reviewer
    end
  end

  # A generated repair change is on its own branch alone, which only the run's worktree holds.
  defp holder(root, worktree, change) do
    held = Path.join([root, "openspec", "changes", change, ".openspec.yaml"])
    if File.exists?(held), do: root, else: worktree
  end

  defp light_review?(config, tiers, radius),
    do:
      radius != :critical and Config.model(config, :light_reviewer, radius) != nil and
        Enum.all?(tiers, &(&1 in ["gate", "mechanical"]))

  defp review_ctx(st, change, library),
    do:
      Map.merge(
        %{
          config: st.config,
          radius: st.radius[change],
          agent: st.agent,
          agent_opts: st.agent_opts,
          limit_notify: limit_notify(st, change),
          pool: Accounts.pool(st.profile, st.config),
          machine: {HostProfile.turns_dir(st.profile), st.config[:lanes]},
          seats: HostProfile.seats_dir(st.profile),
          role: review_role(st, change, library),
          library_files: length(library)
        },
        Map.new(st.review)
      )

  defp review(st, change, k) do
    base = review_base(st, change)
    library = Finish.library_files(st.worktree, base)

    v =
      Reviewer.review(
        st.worktree,
        Finish.prompt(st.worktree, change, base, st.config[:coder_rules]),
        review_ctx(st, change, library)
      )

    v = checklist(st, change, v)
    Enum.each(v[:denials] || [], &record(st, nil, change, "tool_denied", &1))
    Enum.each(v.turns, &record(st, nil, change, "turn", &1))
    blocking = Enum.filter(v.findings, & &1.blocking)

    record(st, nil, change, "reviewed", %{
      "verdict" => if(v[:empty], do: "empty", else: Atom.to_string(v.verdict)),
      "findings" => Enum.map(v.findings, &Finish.place/1),
      "blocking" => length(blocking),
      "checklist" => v[:checklist] || [],
      "session" => v.session,
      "model" => v.model,
      "round" => k.rounds + 1,
      "error" => v[:error]
    })

    cond do
      v.verdict == :pass ->
        archive(st, change, k)

      v[:empty] ->
        requeue_review(st, change, v)

      # coding-loop/FR-013: a refused review is no person's question; it ends
      # the run at once, its slot freed, and the change finishes on a later run.
      v.verdict == :unknown and is_binary(v[:error]) and Settle.limited?(v.error) ->
        record(st, nil, change, "finish_parked", %{"reason" => v.error})
        {st, :waiting}

      v.verdict == :unknown and is_binary(v[:error]) ->
        park(st, change, "the reviewer's turn failed: #{v.error}", "review:unknown")

      v.verdict == :unknown ->
        park(st, change, "the reviewer answered unknown twice, in two sessions", "review:unknown")

      k.rounds + 1 >= st.config[:review_rounds] ->
        park(
          st,
          change,
          "the reviewer still blocks after #{k.rounds + 1} rounds: " <>
            Enum.map_join(blocking, "; ", &Finish.place/1),
          "review:#{k.rounds + 1}"
        )

      true ->
        fix(st, change, :review, blocking, k, &review/3)
    end
  end

  defp checklist(st, change, %{verdict: verdict} = v) when verdict in [:pass, :block] do
    subjects = DesignChecklist.subjects(st.worktree, change, review_base(st, change))

    case DesignChecklist.findings(st.worktree, change, subjects, v[:checklist] || []) do
      [] -> v
      found -> %{v | verdict: :block, findings: v.findings ++ found}
    end
  end

  defp checklist(_st, _change, v), do: v

  defp archive(st, change, k) do
    case Finish.archive(st.worktree, change, st.config[:archive]) do
      {:ok, sha} ->
        record(st, nil, change, "archived", %{"commit" => sha})
        land(st, change, k)

      {:error, findings} ->
        fix(st, change, :archive, findings, k, &archive/3)

      {:refused, tail} ->
        record(st, nil, change, "archive_refused", %{"tail" => tail})

        park(
          st,
          change,
          "the archive commit was refused and undone; its output is in " <>
            "mix lagrange.loop log #{st.run}",
          "archive_refused"
        )
    end
  end

  # `coding-loop/FR-155`: under `land: [handoff: true]` the lander grades and
  # lands the change from a lane of its own, and the run ends.
  defp handoff?(st),
    do: st.land and st.mode == :code and st.config[:land][:handoff] == true

  defp land(st, change, k) do
    if handoff?(st), do: hand_off(st, change, k), else: land_here(st, change, k)
  end

  # `coding-loop/FR-641`: a returned landing is repaired in this run first.
  defp hand_off(st, change, k) do
    case Train.handed(st.root, change) do
      %{kind: "land_returned", data: data} -> land_returned(st, change, data, k)
      _ -> enqueue(st, change)
    end
  end

  defp land_returned(st, change, data, k) do
    finding = %{
      step: data["step"] || "land",
      file: nil,
      line: nil,
      message: data["finding"] || "the landing of #{data["head"]} was returned",
      fix: nil
    }

    record(st, nil, change, "land_red", %{
      "findings" => [Finish.place(finding)],
      "head" => data["head"]
    })

    repair = fn -> fix(st, change, :gate, [finding], k, &land/3) end

    if data["step"] == "rebase",
      do: conflicted(st, change, k, fn _old -> repair.() end),
      else: repair.()
  end

  @redone %{regenerated: "generated_regenerated", rearchived: "archive_redone"}

  # `none` answers a base whose merge conflicts nowhere.
  defp conflicted(st, change, k, none) do
    old = Git.run!(st.root, ["rev-parse", "refs/heads/" <> Land.branch_of(st.root, st.base)])

    case Finish.conflict(st.worktree, old, change, st.config[:archive] || []) do
      redone when is_atom(redone) ->
        record(st, nil, change, @redone[redone], %{"base" => old})
        land(st, change, k)

      [] ->
        _ = Git.run(st.worktree, ["merge", "--abort"])
        record(st, nil, change, "land_conflict", %{"files" => []})
        none.(old)

      findings ->
        record(st, nil, change, "land_conflict", %{"files" => Enum.map(findings, & &1.file)})
        fix(st, change, :conflict, findings, k, &land/3)
    end
  end

  defp enqueue(st, change) do
    branch = st.branches[change]
    head = Git.run!(st.worktree, ["rev-parse", "HEAD"])
    lane = Train.lane(st.worktrees, branch)

    with {:ok, _} <- Git.run(st.worktree, ["switch", "-q", "--detach"]),
         :ok <- lane(st, lane, branch),
         {:ok, _} <- Queue.enqueue(st.root, branch, change: change, lane: lane) do
      record(
        st,
        nil,
        change,
        "land_queued",
        Map.merge(
          %{
            "branch" => branch,
            "head" => head,
            "lane" => lane,
            "base" => Land.branch_of(st.root, st.base)
          },
          task_gates(st, change)
        )
      )

      extras(st, change)
      {st, :converged}
    else
      error ->
        _ = Git.run(st.worktree, ["switch", "-q", branch])

        park_to(
          st,
          change,
          "the hand-off to the land queue failed: #{inspect(error, limit: 20)}",
          "queue:#{change}",
          "orchestrator"
        )
    end
  end

  defp lane(st, lane, branch) do
    if File.exists?(lane), do: _ = Git.run(st.root, ["worktree", "remove", "--force", lane])
    _ = Git.run(st.root, ["worktree", "prune"])

    with :ok <- Worktree.checkout(st.root, lane, branch, prepare: false),
         do: Gatehouse.OpenSpec.LaneNew.clone_in(st.worktree, lane)
  end

  defp land_here(st, change, k) do
    branch = st.branches[change]
    base = Land.branch_of(st.root, st.base)

    grade = fn wt -> st |> graded(wt, change) |> inherited(st, change) end
    mode = push_mode(st.config, base)

    case Land.queued(st.root, st.worktree, branch, base,
           subject: change,
           grade: grade,
           merged: &Finish.merged(&1, st.config[:finish][:merged]),
           push: mode,
           steps: st.land_steps
         ) do
      {:ok, m} ->
        tree = Git.run!(st.worktree, ["rev-parse", m <> "^{tree}"])
        pushed = mode != nil or push(st, base)
        record(st, nil, change, "landed", %{"merge" => m, "tree" => tree, "pushed" => pushed})
        if not pushed, do: unpushed(st, change, m, base)
        if base == "main", do: task_landed(st, change, m)
        extras(st, change)
        {Map.update(st, :landed, [change], &[change | &1]), :converged}

      {:error, :conflict, detail} ->
        conflicted(st, change, k, &land_refused(st, change, detail, &1))

      {:error, :gate, findings} ->
        record(st, nil, change, "land_red", %{"findings" => Enum.map(findings, &Finish.place/1)})
        fix(st, change, :gate, findings, k, &land/3)

      {:error, :harness, check} ->
        said = "the landing gate of #{change} failed outside the diff; log: #{check[:log]}"
        requeue(st, change, Map.put(check, :said, said))

      {:error, :checkout, detail} ->
        park(
          st,
          change,
          "the base's checkout #{detail.checkout} has uncommitted files that block the landing: " <>
            Enum.join(detail.files, ", "),
          "checkout:#{change}"
        )

      {:error, :push, detail} ->
        park(st, change, "the landing pushed nothing: " <> detail, "push:#{change}")

      {:error, :queue, detail} ->
        park(
          st,
          change,
          "the land queue stopped before #{change}: #{inspect(detail, limit: 20)}",
          "queue:#{change}"
        )

      {:error, :tree, detail} ->
        park(
          st,
          change,
          "the merge's tree #{detail.merge} is not the graded tree #{detail.graded}; nothing was pushed",
          "tree:#{change}"
        )
    end
  end

  # `coding-loop/FR-10308`: a push the trunk hook refused only for a missing recorded pass,
  # or one killed at its time limit, is the harness's, requeued; any other refusal parks.
  @unpushed [
    {"no_pass", ~r/^.*has no recorded pass.*$/m},
    {"push_timeout", ~r/^git push .* timed out after .*$/m}
  ]

  defp land_refused(st, change, detail, old) do
    said = if is_map(detail), do: detail[:output] || "", else: ""

    case Enum.find_value(@unpushed, fn {why, at} ->
           (line = Regex.run(at, said)) && {why, line}
         end) do
      {why, [line]} ->
        requeue(st, change, %{
          said: "the landing push of #{change} was refused: #{String.trim(line)}",
          data: %{"landing" => why}
        })

      nil ->
        park(st, change, "the landing failed: #{inspect(detail, limit: 20)}", "land:#{old}")
    end
  end

  # `deployment/FR-9340`: only the host's check moves `green`.
  defp push_mode(config, "main"), do: if(config[:push] == true, do: :main)

  defp push_mode(_config, _base), do: nil

  # coding-loop/FR-1972: the grade starts no real agent turn; a rehearsal is a
  # person's `mix lagrange.loop rehearse`, outside the finish.
  defp graded(%{archiving: change} = st, wt, change) do
    findings = ArchiveGate.commands(wt, st.config[:archive_gate])

    split =
      ArchiveGate.split(
        finish_steps(st, wt),
        st.root,
        Git.run!(st.root, ["rev-parse", "#{st.base}^{tree}"]),
        Worktree.snapshot_tree(wt)
      )

    record(st, nil, change, "archive_gate", %{
      "run" => split.run,
      "reused" => split.reused,
      "failing" => Enum.map(findings, & &1.step)
    })

    cond do
      findings != [] ->
        %{
          passed: false,
          gaming: false,
          findings: findings,
          failing: ["archive_gate"],
          tree: Worktree.snapshot_tree(wt)
        }

      split.run != [] ->
        graded(Map.delete(st, :archiving), wt, change)

      true ->
        %{
          passed: true,
          gaming: false,
          findings: [],
          failing: [],
          tree: Worktree.snapshot_tree(wt)
        }
    end
  end

  defp graded(st, wt, change) do
    gate = st.config[:finish_gate]
    # coding-loop/FR-729: a finish gate a product sets to the full proof is routed.
    pin_forward(st, wt, change)

    check = finish_gated(st, wt, change)
    %{data: data} = trace(st, change, nil, gate, check)
    check = ran_out(Map.put(check, :tests, data["tests"] || []), st, change, gate)
    if Map.get(check, :environment) == :heavy_run, do: throw({:seat_wait, gate})
    check
  end

  defp finish_gated(st, wt, change) do
    ahead = Unpushed.env(st.root, Land.branch_of(st.root, st.base))
    opts = st |> gate_opts(change, nil) |> Keyword.update!(:env, &(&1 ++ ahead))
    gated(st, wt, st.config[:finish_gate], opts ++ [route: true, prepush_by: "loop-verdict"])
  end

  # `coding-loop/FR-10312`: a red whose every failure the base has lands, with one
  # `inherited_red` event and the base's red item kept open; any other red stays the change's.
  defp inherited(%{passed: false} = check, st, change) do
    mine = InheritedRed.failures(Map.get(check, :failing, []), Map.get(check, :tests, []))
    base = Git.run!(st.root, ["rev-parse", st.base])

    with nil <- Map.get(check, :environment),
         [_ | _] <- mine,
         [_ | _] = shared <- InheritedRed.shared(mine, base_failures(st, change, base)) do
      record(st, nil, change, "inherited_red", %{"base" => base, "inherited_red" => shared})

      Inbox.open(st.root, %{
        kind: "red_base",
        addressee: "orchestrator",
        key: "red:" <> base,
        reason: "the base is red at #{base}: #{Enum.join(shared, ", ")}; fix it forward",
        evidence: "the inherited_red event of #{change}",
        data: %{"sha" => base, "failures" => shared}
      })

      %{check | passed: true, failing: [], findings: []}
    else
      _ -> check
    end
  end

  defp inherited(check, _st, _change), do: check

  defp base_failures(st, change, base) do
    tree = Git.run!(st.root, ["rev-parse", base <> "^{tree}"])

    InheritedRed.recorded(st.root, tree, st.config[:finish_gate], change) ||
      base_run(st, change, base, tree)
  end

  # A base with no recorded verdict is graded once in a throwaway worktree; its
  # `gate_run` is the cache `InheritedRed.recorded/4` reads next.
  defp base_run(st, change, base, tree) do
    dir = Gatehouse.TempPath.path("loop-base")
    Git.run!(st.root, ["worktree", "add", "-q", "--detach", dir, base])

    try do
      check = Map.put(finish_gated(st, dir, change), :tree, tree)
      %{data: d} = trace(st, change, "base", st.config[:finish_gate], check)
      InheritedRed.failures(d["failing"] || [], d["tests"] || [])
    after
      _ = Git.run(st.root, ["worktree", "remove", "--force", dir])
    end
  end

  defp archive_run(st, change, done) do
    {st, outcome} = archive(Map.put(st, :archiving, change), change, %{repairs: 0, rounds: 0})
    st = Map.delete(st, :archiving)
    if outcome == :converged, do: {st, done}, else: {st, done ++ [{change, outcome}]}
  end

  defp base_pass?(st) do
    commit = Git.run!(st.root, ["rev-parse", st.base])

    case st do
      %{base_pass: fun} when is_function(fun, 1) ->
        fun.(commit)

      _ ->
        rows = Lagrange.Loop.Verdicts.read(Lagrange.Loop.Verdicts.path())

        case Lagrange.Loop.Verdicts.latest(rows, commit, st.config[:finish_gate]) do
          nil -> false
          row -> Lagrange.Loop.Verdicts.passed?(row)
        end
    end
  end

  defp finish_steps(%{finish_steps: fun}, wt) when is_function(fun, 1), do: fun.(wt)

  defp finish_steps(st, wt),
    do:
      Gatehouse.Gates.steps(
        String.to_existing_atom(st.config[:finish_gate]),
        Gatehouse.Config.read(wt)
      )

  # `coding-loop/FR-1507`: the orchestrator pushes what a landing left local.
  defp unpushed(st, change, m, base) do
    remote =
      case Git.run(st.root, ["remote", "get-url", "origin"]) do
        {:ok, url} -> "origin (#{String.trim(url)})"
        _ -> "origin, which #{st.root} does not have yet"
      end

    reason =
      "#{change} landed on the local #{base} at #{m}, and the push did not happen: " <>
        "push #{base} to #{remote}"

    key = "unpushed:#{base}"

    Inbox.open(st.root, %{
      kind: "unpushed",
      addressee: "orchestrator",
      change: change,
      reason: reason,
      evidence: "the landed event of #{change}",
      key: key
    })

    Inbox.revise(st.root, key, reason)
  end

  defp push(st, base) do
    if st.config[:push] == true and Land.mirror(st.root) == :ok do
      match?({:ok, _}, Git.run(st.root, ["push", "origin", base], env: Git.runner_env()))
    else
      false
    end
  end

  defp fix(st, change, kind, findings, k, next) do
    limit = st.config[:finish_repairs]
    findings = empty_repair(k) ++ findings

    if kind != :review and k.repairs >= limit do
      _ = Git.run(st.worktree, ["merge", "--abort"])

      park(
        st,
        change,
        "the finish could not repair #{kind} in #{limit} run(s): " <>
          Enum.map_join(findings, "; ", &Finish.place/1) <> by_hand(st, change),
        "finish:#{kind}"
      )
    else
      n = k.repairs + k.rounds + 1
      task = Finish.repair_task(change, kind, findings, n)

      record(st, nil, change, "finish_repair", %{
        "kind" => Atom.to_string(kind),
        "task" => task.id,
        "text" => task.text
      })

      before = tree(st)
      {st, outcome} = run_task(%{st | session: nil}, task)
      k = if kind == :review, do: %{k | rounds: k.rounds + 1}, else: %{k | repairs: k.repairs + 1}
      k = emptied(st, change, task, k, outcome == :converged and tree(st) == before)

      cond do
        outcome == :converged ->
          next.(st, change, k)

        kind != :review and outcome in [:failed, :stalled, :refused] ->
          handed_back(st, change, kind, outcome)

        true ->
          {st, outcome}
      end
    end
  end

  # `coding-loop/FR-020`: past its review a change is finished work; a repair that did not
  # converge leaves the branch to the orchestrator, never to a failed run.
  defp handed_back(st, change, kind, outcome) do
    park_to(
      st,
      change,
      "#{change} is finished and reviewed, and the #{kind} repair of its landing #{outcome}" <>
        by_hand(st, change),
      "finish:#{kind}",
      "orchestrator"
    )
  end

  # The run's tree lets go of the branch, so the lane the command adds can take it.
  defp by_hand(st, change) do
    branch = st.branches[change]

    if archived_unlanded?(st, change) do
      _ = Git.run(st.worktree, ["switch", "-q", "--detach"])
      lane = Train.lane(st.worktrees, branch)

      ". " <>
        Train.land_command(
          st.root,
          branch,
          change,
          lane,
          "git worktree add #{lane} #{branch} && "
        )
    else
      ""
    end
  end

  # `coding-loop/FR-1544`: a repair whose commit changed no file counted as a round;
  # the next round's ask names that commit first.
  defp emptied(st, change, task, k, true) do
    sha = Git.run!(st.worktree, ["rev-parse", "HEAD"])
    record(st, nil, change, "repair_empty", %{"task" => task.id, "commit" => sha})
    Map.put(k, :empty, sha)
  end

  defp emptied(_st, _change, _task, k, false), do: Map.delete(k, :empty)

  defp empty_repair(%{empty: sha}),
    do: [
      %{
        step: "finish",
        file: nil,
        line: nil,
        message: "the last repair's commit #{sha} changed no file",
        fix: nil
      }
    ]

  defp empty_repair(_k), do: []

  defp tree(st), do: Git.run!(st.worktree, ["rev-parse", "HEAD^{tree}"])

  defp park(st, change, reason, key), do: park_to(st, change, reason, key, "person")

  defp park_to(st, change, reason, key, addressee) do
    record(st, nil, change, "finish_parked", %{"reason" => reason})

    Inbox.open(st.root, %{
      kind: "question",
      addressee: addressee,
      change: change,
      reason: reason,
      evidence: "openspec/changes/#{change}",
      key: "finish:#{change}:#{key}"
    })

    {st, :waiting}
  end

  defp shape(st, change) do
    commands = st.config[:finish][:shape] || []

    if commands != [] and Enum.any?(st.loop.locks || [], &String.starts_with?(&1, "shape:")) do
      Enum.all?(commands, fn cmd ->
        {out, status} =
          Lagrange.Loop.Spawn.cmd("sh", ["-c", cmd],
            cd: st.worktree,
            stderr_to_stdout: true,
            deadline: 3_600_000
          )

        record(st, nil, change, "finish_shape", %{
          "command" => cmd,
          "status" => status,
          "output" => String.slice(out, -2000, 2000)
        })

        status == 0
      end)
    else
      true
    end
  end

  defp run_task(st, task) do
    cond do
      hold = file_hold(st, task.change) ->
        record(st, nil, task.change, "held", %{"task" => task.id, "reason" => hold.reason})
        {stop(st, hold), :stopped}

      reason = Spend.check(st.root, task.change, st.config, passed(st)) ->
        record(st, nil, task.change, "held", %{"task" => task.id, "reason" => reason})
        {st, :waiting}

      true ->
        run_unheld(st, task)
    end
  end

  # `coding-loop/FR-427`: a file hold the run did not pass over (`run` by a
  # person) ends the loop `stopped` before the next turn; the branch, the
  # worktree and the claim stay.
  defp file_hold(st, change) do
    hold = FileHold.active(st.root)[change]
    if hold && hold.id not in passed(st), do: hold
  end

  defp passed(st), do: Map.get(st, :passed_holds, [])

  defp stop(st, hold), do: Map.put(st, :stop, %{"by" => hold.by, "reason" => hold.reason})

  defp run_unheld(st, task) do
    case switch(st, task.change) do
      {:error, ask} -> park_on_base(st, task, ask <> "; fix the worktree, then answer")
      {st, switched} -> run_switched(st, task, switched)
    end
  end

  defp run_switched(st, task, switched) do
    conflicts = Map.get(st, :base_conflicts, MapSet.new())

    if MapSet.member?(conflicts, task.change) do
      start_task(st, task, switched)
    else
      case bring_base(st, task.change, nil) do
        :ok ->
          start_task(st, task, switched)

        {:unresolved, ask} ->
          park_on_base(st, task, ask)

        {:conflict, ask, paths} ->
          case by_rule(st, task, paths) do
            {:answered, answer} ->
              rule_answered(st, task, switched, answer)

            {:left, note} ->
              case standing_merge(st, task, paths) do
                {:merged, run} ->
                  start_task(st, task, switched, run)

                left ->
                  st = Map.put(st, :base_conflicts, MapSet.put(conflicts, task.change))
                  ask = ask <> "; " <> note

                  case left do
                    {:failed, run, finding} ->
                      ask = ask <> merge_failed(finding)

                      record(st, run, task.change, "verdict", %{
                        "task" => task.id,
                        "verdict" => "waiting",
                        "ask" => ask
                      })

                      Ash.update!(run, %{ask: ask}, action: :park)
                      {%{st | session: nil, last_check: nil}, :waiting}

                    {:left, finding} ->
                      park_on_base(st, task, ask <> merge_failed(finding))

                    nil ->
                      park_on_base(st, task, ask)
                  end
              end
          end
      end
    end
  end

  # `coding-loop/FR-364`: the platform's answer to a base conflict a tool
  # resolves, gated by the product's commit gate on the merged tree.
  defp by_rule(st, task, paths) do
    gate = st.config[:gate]

    BaseRule.attempt(st.worktree, base_ref(st), paths,
      refetch: Map.get(st, :refetch),
      gate: fn dir ->
        pin_forward(st, dir, task.change)
        check = st.check.(dir, gate, st.base, gate_opts(st, task.change, task.id))
        trace(st, task.change, task.id, gate, check)
        check
      end
    )
  end

  # `coding-loop/FR-1941`: the run starts answered, with no ask row: its
  # answer and its audit row name the rule; the task then runs on the merged
  # branch.
  defp rule_answered(st, task, switched, %{rule: rule, rules: rules, merge: merge}) do
    paths = rules |> Map.keys() |> Enum.sort()
    run = started(st, task)

    text =
      "rule:#{rule} merged #{base_ref(st)} into the branch at #{merge}; Answered-By: rule:#{rule}"

    record(st, run, task.change, "answered", %{
      "task" => task.id,
      "answer" => text,
      "answered_by" => "rule:" <> rule
    })

    record(st, run, task.change, "rule_answered", %{
      "task" => task.id,
      "rule" => rule,
      "rules" => rules,
      "paths" => paths,
      "merge" => merge
    })

    AskStream.rule_answered(run, rule, %{"paths" => paths, "merge" => merge})
    start_task(st, task, switched, run)
  end

  defp merge_failed(finding), do: "; merge by standing setting failed: " <> finding

  # `coding-loop/FR-470`: under `standing: [base_moved: :merge]` one coder turn
  # resolves the conflict a rule left, once per change and base commit; a path
  # reserved to a person or a reserved radius keeps the ask with no turn.
  defp standing_merge(st, task, paths) do
    standing = st.config[:standing] || []
    commit = Git.commit(st.worktree, base_ref(st))

    cond do
      standing[:base_moved] != :merge or Map.get(st, :mode) == :plan or
        st.radius[task.change] in standing[:reserve] or
          Enum.any?(paths, &reserved?(st.root, &1)) ->
        nil

      earlier = earlier_merge(st, task, commit) ->
        {:left, earlier}

      true ->
        merge_turn(st, task, paths, commit)
    end
  end

  defp reserved?(root, path) do
    String.starts_with?(path, "openspec/specs/") or Path.basename(path) == "contract.yaml" or
      Regex.match?(~r{^openspec/changes/[^/]+/person/}, path) or
      Enum.any?(
        List.wrap(Gatehouse.Config.get(:readonly, [], root)),
        &Gatehouse.Glob.match?(&1, path)
      )
  end

  defp earlier_merge(st, task, commit) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: st.root})
    |> Ash.Query.filter(
      change == ^task.change and kind == "standing_merge" and data[:commit] == ^commit
    )
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> case do
      [event] -> event.data["finding"] || "an earlier attempt on #{commit}"
      [] -> nil
    end
  end

  defp merge_turn(st, task, paths, commit) do
    wt = st.worktree
    head = Git.run!(wt, ["rev-parse", "HEAD"])
    _ = Git.run(wt, ["merge", "-q", "--no-edit", base_ref(st)], env: Git.runner_env())
    entry = coder_entry(st, task)

    session = %{
      id: nil,
      model: entry,
      batch: Batch.new(task, entry[:model], :line),
      peak: 0,
      sizes: [],
      ended: "the merge turn ran"
    }

    run = started(st, task)

    fields = Prompt.fields(wt, task, st.config, entry, 0)
    args = %{fields: fields, base: base_ref(st), worktree: wt, paths: paths}
    a = %{prompt: Turn.Merge.prompt(task, args), resume: nil, role: :coder, kind: Turn.Merge}

    finding =
      case turn(%{st | session: session}, a, task) do
        {:ok, turn} ->
          figures =
            Stream.figures(
              turn.events,
              Weights.from(st.config),
              Lagrange.Loop.Prices.from(st.config)
            )

          record_turn(
            %{st | session: session},
            run,
            task,
            a,
            turn,
            figures
          )

          merge_finding(st, task, paths)

        {:error, reason} ->
          "the merge turn failed: #{one_line(reason)}"
      end

    to = Git.run!(wt, ["rev-parse", "HEAD"])

    record(st, run, task.change, "standing_merge", %{
      "task" => task.id,
      "base" => base_ref(st),
      "commit" => commit,
      "paths" => paths,
      "finding" => finding
    })

    if finding do
      Git.run!(wt, ["reset", "-q", "--hard", head])
      Git.run!(wt, ["clean", "-q", "-fd"])
      {:failed, run, finding}
    else
      record(st, run, task.change, "base_merged", %{
        "base" => base_ref(st),
        "commit" => commit,
        "from" => head,
        "to" => to,
        "resolved_by" => "agent"
      })

      AskStream.standing_decided(run, "base_moved", "merge", %{"paths" => paths, "merge" => to})
      {:merged, run}
    end
  end

  # `coding-loop/FR-382`'s failure checks, then the commit gate on the merged tree.
  defp merge_finding(st, task, paths) do
    wt = st.worktree
    base = Git.commit(wt, base_ref(st))

    cond do
      Git.commit(wt, "MERGE_HEAD") != nil ->
        "the turn left the merge in progress"

      not match?({:ok, _}, Git.run(wt, ["merge-base", "--is-ancestor", base, "HEAD"])) ->
        "the branch does not hold #{base_ref(st)}"

      path = Enum.find(paths, &marked?(wt, &1)) ->
        "a conflict marker is left in #{path}"

      Git.changed(wt) != [] ->
        "the turn left uncommitted changes in " <> Enum.join(Git.changed(wt), ", ")

      true ->
        gate = st.config[:gate]
        check = st.check.(wt, gate, st.base, gate_opts(st, task.change, task.id))
        trace(st, task.change, task.id, gate, check)

        case check do
          %{passed: true} ->
            nil

          %{findings: [f | _]} ->
            "the commit gate failed on the merged tree: #{f.file}: #{f.message}"

          _ ->
            "the commit gate failed on the merged tree"
        end
    end
  end

  defp park_on_base(st, task, ask) do
    _run = parked_on_base(st, task, ask)
    {%{st | session: nil, last_check: nil}, :waiting}
  end

  defp started(st, task),
    do:
      Ash.create!(
        TaskRun,
        %{
          loop_id: st.loop.id,
          repo_root: st.root,
          change: task.change,
          task: task.id,
          branch: st.branches[task.change],
          model: coder_entry(st, task)[:model],
          radius: st.radius[task.change]
        },
        action: :start
      )

  defp parked_on_base(st, task, ask) do
    run = started(st, task)

    record(st, run, task.change, "verdict", %{
      "task" => task.id,
      "verdict" => "waiting",
      "ask" => ask,
      "base" => Git.commit(st.worktree, base_ref(st))
    })

    Ash.update!(run, %{ask: ask, kind: "base_moved"}, action: :park)
  end

  # `coding-loop/FR-253`: on a clean tree only; the diff kept under `kept` goes back on top.
  # On an answer (`on: :answer`) a conflict goes to the answer's turn (`coding-loop/FR-382`).
  defp bring_base(st, change, kept, on \\ :task),
    do: bring_base(st, change, kept, on, base_state(st))

  defp bring_base(st, change, kept, on, state) do
    wt = st.worktree
    head = Git.run!(wt, ["rev-parse", "HEAD"])

    case state do
      {:unresolved, tried} ->
        name = st.brings || st.base
        record(st, nil, change, "base_unresolved", %{"base" => name, "tried" => tried})
        {:unresolved, "the base #{name} cannot be resolved (tried #{Enum.join(tried, ", ")})"}

      {:skipped, _reason} ->
        restore_kept(st, change, kept, head)

      {:current, _base} ->
        restore_kept(st, change, kept, head)

      {:merge, base} ->
        ref = base_ref(st)

        merged = Git.run(wt, ["merge", "-q", "--no-edit", ref], env: Git.runner_env())

        case unignored(merged, wt) do
          {:ok, _} ->
            record(
              st,
              nil,
              change,
              "base_merged",
              Map.merge(
                %{
                  "base" => ref,
                  "commit" => base,
                  "from" => head,
                  "to" => Git.run!(wt, ["rev-parse", "HEAD"])
                },
                pin_moved(st, wt)
              )
            )

            pin_lock(st, wt, change)
            restore_kept(st, change, kept, head)

          {:error, reason} ->
            case {on, unmerged(wt)} do
              {{:answer, run, task}, [_ | _] = paths} ->
                answer_merge(st, {change, run, task, kept}, paths, head)

              _ ->
                base_conflict(st, change, head, reason)
            end
        end
    end
  end

  # A merge that conflicts only on paths the tree ignores, such as build output, drops them. The commit
  # that ends it runs no pre-commit hook, as the merge itself runs none: the staged tree is the base's.
  defp unignored({:ok, _} = merged, _wt), do: merged

  defp unignored(failed, wt) do
    with [_ | _] = paths <- unmerged(wt),
         {:ok, out} <- Git.run(wt, ["check-ignore", "--no-index", "--" | paths]),
         [] <- paths -- String.split(out, "\n", trim: true),
         {:ok, _} <- Git.run(wt, ["rm", "-q", "--cached", "--" | paths]) do
      Git.run(wt, ["commit", "-q", "--no-edit", "--no-verify"], env: Git.runner_env())
    else
      _ -> failed
    end
  end

  # `coding-loop/FR-364`: a conflict a rule resolves merges with no turn; any other
  # goes to the answer's turn (`coding-loop/FR-382`).
  defp answer_merge(st, {change, run, task, kept}, paths, head) do
    wt = st.worktree
    Git.run!(wt, ["reset", "-q", "--hard", head])

    case by_rule(st, task, paths) do
      {:answered, %{rule: rule, rules: rules, merge: merge}} ->
        record(st, run, change, "rule_answered", %{
          "task" => task.id,
          "rule" => rule,
          "rules" => rules,
          "paths" => Enum.sort(paths),
          "merge" => merge
        })

        AskStream.rule_answered(run, rule, %{"paths" => Enum.sort(paths), "merge" => merge})
        restore_kept(st, change, kept, head)

      {:left, _note} ->
        _ = Git.run(wt, ["merge", "-q", "--no-edit", base_ref(st)], env: Git.runner_env())
        in_turn(st, change, "merge", paths, head)
    end
  end

  # `coding-loop/FR-805`: the mirror ref the base is brought by; the base name when none resolves.
  defp base_ref(st, opts \\ [fetch: false]) do
    name = st.brings || st.base

    case Git.base_ref(st.worktree, name, opts) do
      {:ok, ref} -> ref
      {:error, _tried} -> name
    end
  end

  # `coding-loop/FR-798`: what bringing the base does to the worktree: `{:merge, base}`,
  # `{:current, base}` (already in the branch), `{:skipped, reason}` or `{:unresolved, tried}` (`coding-loop/FR-806`).
  defp base_state(st) do
    wt = st.worktree

    case Git.base_ref(wt, st.brings || st.base) do
      {:ok, ref} -> base_state(st, Git.commit(wt, ref))
      {:error, tried} -> {:unresolved, tried}
    end
  end

  defp base_state(st, base) do
    wt = st.worktree

    cond do
      Git.commit(wt, "MERGE_HEAD") != nil ->
        {:skipped, "a merge in progress"}

      Git.changed(wt) != [] ->
        {:skipped, "uncommitted changes in " <> Enum.join(Git.changed(wt), ", ")}

      match?({:ok, _}, Git.run(wt, ["merge-base", "--is-ancestor", base, "HEAD"])) ->
        {:current, base}

      true ->
        {:merge, base}
    end
  end

  # `coding-loop/FR-798`: records `base_current` or `base_skipped` for an answer's
  # delivery (`base_merged` is the merge's own) and returns the turn's base line.
  defp base_noted(st, run, state, head) do
    short = &String.slice(&1 || "", 0, 8)

    case state do
      {:merge, base} ->
        "Base: #{base_ref(st)} at #{short.(base)} was merged into the branch from #{short.(head)}."

      {:current, base} ->
        record(st, run, run.change, "base_current", %{
          "task" => run.task,
          "base" => base_ref(st),
          "commit" => base
        })

        "Base: #{base_ref(st)} at #{short.(base)} is already in the branch."

      {:unresolved, _tried} ->
        "Base: #{st.brings || st.base} cannot be resolved."

      {:skipped, reason} ->
        record(st, run, run.change, "base_skipped", %{
          "task" => run.task,
          "base" => base_ref(st),
          "commit" => Git.commit(st.worktree, base_ref(st)),
          "reason" => reason
        })

        "Base: #{st.brings} was not brought: #{reason}."
    end
  end

  # `coding-loop/FR-298`: before a check, the pin moves forward to the newest
  # base commit the branch holds, recorded as `base_merged` with both commits;
  # a worktree lock other than the pinned one is fetched and pinned, recorded
  # as `lock_moved` with both hashes.
  defp pin_forward(st, wt, change) do
    case pin_moved(st, wt) do
      moved when moved == %{} ->
        :ok

      moved ->
        data = %{"base" => st.base, "commit" => moved["pinned"]}
        record(st, nil, change, "base_merged", Map.merge(data, moved))
    end

    pin_lock(st, wt, change)
  end

  defp pin_lock(%{loop: %{id: _} = loop} = st, wt, change) do
    case Lagrange.Loop.Inputs.relock(loop, wt, Map.get(st, :refetch) || fn _ -> :ok end) do
      {old, new, fetched} ->
        fetch = if fetched == :ok, do: "ok", else: inspect(fetched, limit: 20)
        record(st, nil, change, "lock_moved", %{"from" => old, "to" => new, "fetch" => fetch})

      nil ->
        :ok
    end
  end

  defp pin_lock(_st, _wt, _change), do: :ok

  defp pin_moved(%{loop: %{id: _} = loop, base: base}, wt) do
    case Lagrange.Loop.Inputs.forward(loop, wt, base) do
      {{old, new}, {same, same}} ->
        %{"pinned_from" => old, "pinned" => new}

      {{old, new}, {old_config, config}} ->
        %{"pinned_from" => old, "pinned" => new, "config_from" => old_config, "config" => config}

      nil ->
        %{}
    end
  end

  defp pin_moved(_st, _wt), do: %{}

  defp restore_kept(_st, _change, nil, _head), do: :ok

  defp restore_kept(st, change, kept, head) do
    wt = st.worktree

    with {:error, reason} <- Worktree.restore(wt, kept) do
      case unmerged(wt) do
        [] ->
          dirty =
            case Git.changed(wt) do
              [] -> ""
              paths -> "; uncommitted changes in " <> Enum.join(paths, ", ")
            end

          {:error, "restore #{kept}: #{one_line(reason)}#{dirty}"}

        paths ->
          _ = Git.run(wt, ["cherry-pick", "--quit"])
          Git.run!(wt, ["reset", "-q"])
          in_turn(st, change, "kept", paths, head)
      end
    end
  end

  defp unmerged(wt),
    do:
      wt |> Git.run!(["diff", "--name-only", "--diff-filter=U"]) |> String.split("\n", trim: true)

  defp in_turn(st, change, kind, paths, head) do
    record(st, nil, change, "base_conflict", %{
      "base" => base_ref(st),
      "paths" => paths,
      "kind" => kind
    })

    {:conflict_in_turn, %{kind: kind, paths: paths, head: head}}
  end

  defp one_line({_status, out}) when is_binary(out), do: one_line(out)

  defp one_line(out) when is_binary(out),
    do: out |> String.split("\n", trim: true) |> Enum.map_join("; ", &String.trim/1)

  defp one_line(reason), do: inspect(reason, limit: 5)

  defp base_conflict(st, change, head, reason) do
    wt = st.worktree
    paths = unmerged(wt)

    said =
      if paths == [], do: reason |> one_line() |> String.replace(";", ",") |> String.slice(0, 400)

    Git.run!(wt, ["reset", "-q", "--hard", head])
    Git.run!(wt, ["clean", "-q", "-fd"])
    data = %{"base" => base_ref(st), "paths" => paths}
    record(st, nil, change, "base_conflict", if(said, do: Map.put(data, "git", said), else: data))

    {:conflict, conflict_ask(st, change, if(said, do: "no path, git said: #{said}", else: paths)),
     paths}
  end

  defp conflict_ask(st, change, paths) do
    "the base #{st.brings} moved and conflicts with branch #{st.branches[change]} in: " <>
      Enum.join(List.wrap(paths), ", ") <>
      "; merge #{st.brings} into the branch resolving these paths, then answer"
  end

  # `given` is a run a rule answered (`coding-loop/FR-364`): the task goes on in it.
  defp start_task(st, task, switched, given \\ nil) do
    with nil <- done_on_base(st, task),
         :ok <- sync_deps(st, given, task.change) do
      if gate_run?(st, task),
        do: gate_task(st, task, switched, given),
        else: start_model(st, task, switched, given)
    else
      {:error, reason} ->
        deps_park(st, task, given, reason)

      evidence ->
        record(st, given, task.change, "skipped", %{
          "task" => task.id,
          "reason" => "done on the base",
          "evidence" => evidence
        })

        if given, do: Ash.update!(given, %{session_id: nil}, action: :converge)
        {st, :converged}
    end
  end

  # A task the merged base already ticks, with the commit that did it when one carries its trailer.
  defp done_on_base(st, task) do
    ticked? =
      Map.get(st, :mode) != :plan and is_nil(task[:repair]) and
        Enum.any?(Tasks.all(st.worktree, task.change), &(&1.id == task.id and &1.box == :ticked))

    if ticked? do
      case Blocked.task_commit(st.worktree, "HEAD", task.change, task.id) do
        nil -> "tasks.md of #{task.change} at HEAD ticks task #{task.id}"
        sha -> "commit #{String.slice(sha, 0, 10)} on the branch closes task #{task.id}"
      end
    end
  end

  # `coding-loop/FR-2158`: a `gate` task on `:runner` runs its commands with no model turn.
  defp gate_run?(st, task) do
    Map.get(st, :mode) != :plan and is_nil(task[:repair]) and
      ((tier_of(st, task) == "gate" and
          Config.tier(st.config, :gate, st.radius[task.change]) == :runner) or met?(st, task))
  end

  # `coding-loop/FR-10401`: a task whose record is written and every scenario it
  # names is cited by a tracked test runs its own check first; green ticks it.
  defp met?(st, task) do
    ids =
      for [_, id] <- Regex.scan(~r/`([a-z0-9-]+\/FR-\d+\/S\d+)`/, task.text), uniq: true, do: id

    ids != [] and
      (Gatehouse.OpenSpec.Tier.no_behavior(task.text) != nil or
         (task.text =~ "Fault-injection:" and task.text =~ "Caught-by:")) and
      cited?(st.worktree, ids)
  end

  defp cited?(dir, ids) do
    case Git.run(
           dir,
           ["grep", "-h", "-o", "-F" | Enum.flat_map(ids, &["-e", &1])] ++ ["--", "*_test.exs"]
         ) do
      {:ok, out} ->
        MapSet.subset?(MapSet.new(ids), MapSet.new(String.split(out, "\n", trim: true)))

      {:error, _} ->
        false
    end
  end

  defp gate_task(st, task, switched, given) do
    case GateTask.plan(task.text, Gatehouse.OpenSpec.Ready.defined(st.worktree)) do
      {:refused, refused} ->
        record(st, nil, task.change, "gate_text", %{"task" => task.id, "refused" => refused})
        start_model(st, task, switched, given)

      {:run, argvs} ->
        case GateTask.run(argvs, st.worktree, st.gate_command) do
          {:green, results} ->
            gate_close(st, task, results)

          {:red, command, out, status, _done} ->
            record(st, nil, task.change, "check_failed", %{
              "task" => task.id,
              "tier" => "gate",
              "command" => command,
              "exit" => status
            })

            red = %{
              "task" => task.id,
              "command" => command,
              "exit" => status,
              "output" => GateTask.tail(out, 40)
            }

            start_model(Map.put(st, :gate_red, red), task, switched, given)
        end
    end
  end

  defp gate_close(st, task, results) do
    run = started(st, task)

    note = %{
      "done" => "ran " <> Enum.map_join(results, ", ", &"`#{elem(&1, 0)}`"),
      "fragile" => "",
      "next" => "",
      "output" => Enum.map_join(results, "\n", fn {c, o} -> c <> ":\n" <> GateTask.tail(o) end)
    }

    untick = tick(st, task)

    commit = fn ->
      close_commit(st.worktree, "task", task,
        env: if(guarded?(st), do: [{"GATEHOUSE_IN_HOOK", "1"}], else: [])
      )
    end

    case commit_or_park(st, run, task, {"task", commit, %{"note" => note}}, %{untick: untick}) do
      {:ok, sha, dropped} ->
        zero =
          Map.new(
            ~w(input cache_creation cache_read output weighted tokens size peak cost_usd wall_ms repairs),
            &{&1, 0}
          )

        record(
          st,
          run,
          task.change,
          "turn",
          Map.merge(zero, %{
            "task" => task.id,
            "role" => "runner",
            "tier" => "gate",
            "start_tier" => "gate",
            "radius" => Atom.to_string(st.radius[task.change])
          })
        )

        record(
          st,
          run,
          task.change,
          "closed",
          Map.merge(zero, %{
            "task" => task.id,
            "note" => note,
            "commit" => sha,
            "role" => "runner",
            "radius" => Atom.to_string(st.radius[task.change]),
            "first_pass" => true,
            "dropped" => dropped
          })
        )

        Ash.update!(run, %{session_id: nil}, action: :converge)
        if async_gate?(st), do: submit_gate(st, task, sha)
        {st, :converged}

      {:parked, parked} ->
        parked
    end
  end

  defp start_model(st, task, switched, given) do
    case presize(st, task, given) do
      {:split, split} -> run_presplit(st, task, switched, split)
      nil -> start_sized(st, brief(st, task, given), switched, given)
    end
  end

  @brief_attempts 2

  # `coding-loop/FR-2164`: a thin task declared `deep`, in a change that is not `critical` and
  # names no guarded path, gets one brief turn on the planner entry before its first coder
  # turn. The task returned is the one the coder starts on, re-read after a kept edit.
  defp brief(st, task, given) do
    case brief_missing(st, task, given) do
      [] -> task
      missing -> run_brief(st, task, missing)
    end
  end

  defp brief_missing(st, task, given) do
    with true <- st.config[:brief] != false,
         true <- is_nil(given) and Map.get(st, :mode) != :plan and is_nil(task[:repair]),
         true <- get_in(task, [:markers, "tier"]) == "deep" and tier_of(st, task) == "deep",
         false <- Map.has_key?(task.markers, "briefed"),
         [_ | _] = missing <- Gatehouse.OpenSpec.Ready.thin(task),
         true <- st.radius[task.change] != :critical,
         false <- guarded_change?(st, task.change),
         true <- brief_attempts(st, task) < @brief_attempts,
         true <- is_nil(running(st, task)),
         "" <- Git.run!(st.worktree, ["status", "--porcelain"]) do
      missing
    else
      _ -> []
    end
  end

  defp guarded_change?(st, change) do
    st.worktree
    |> Tasks.all(change)
    |> Enum.any?(&Gatehouse.OpenSpec.Tier.names_guarded?(st.worktree, &1.text))
  end

  # Attempts from the event store, so a restart keeps the count: each `brief` and
  # `brief_rejected` event of the task.
  defp brief_attempts(st, task) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: st.root})
    |> Ash.Query.filter(
      change == ^task.change and task == ^task.id and kind in ["brief", "brief_rejected"]
    )
    |> Ash.read!()
    |> length()
  end

  defp run_brief(st, task, missing) do
    wt = st.worktree
    head = Git.run!(wt, ["rev-parse", "HEAD"])
    entry = Turn.entry(Turn.Brief, seat(st, task), task)
    fields = Prompt.fields(wt, Map.put(task, :plan, true), st.config, entry, 0)
    prompt = Turn.Brief.prompt(task, %{fields: fields, missing: missing})
    before = File.read!(Tasks.file(wt, task.change))

    session = %{
      id: nil,
      model: entry,
      batch: Batch.new(task, entry[:model], :line),
      peak: 0,
      sizes: [],
      ended: "the brief turn ended",
      tier: "brief"
    }

    a = %{prompt: prompt, resume: nil, role: :brief, kind: Turn.Brief}

    outcome =
      case turn(%{st | session: session}, a, task) do
        {:ok, turn} ->
          figures =
            Stream.figures(
              turn.events,
              Weights.from(st.config),
              Lagrange.Loop.Prices.from(st.config)
            )

          record_turn(%{st | session: session}, nil, task, a, turn, figures)

          if turn.halted,
            do: {:failed, "the brief turn halted at the context budget"},
            else: brief_check(wt, task, head, before)

        {:error, {:limited, text}} ->
          {:refused, "the brief turn was refused: #{one_line(text)}"}

        {:error, reason} ->
          {:failed, "the brief turn failed: #{one_line(reason)}"}
      end

    brief_outcome(st, task, head, outcome)
  end

  defp brief_outcome(st, task, _head, {:kept, briefed}) do
    record(st, nil, task.change, "brief", %{
      "task" => task.id,
      "outcome" => "kept",
      "tier" => briefed.markers["tier"]
    })

    briefed
  end

  defp brief_outcome(st, task, head, {:rejected, reason}) do
    brief_reset(st.worktree, head)
    record(st, nil, task.change, "brief_rejected", %{"task" => task.id, "reason" => reason})
    task
  end

  defp brief_outcome(st, task, head, {outcome, reason}) do
    brief_reset(st.worktree, head)

    record(st, nil, task.change, "brief", %{
      "task" => task.id,
      "outcome" => Atom.to_string(outcome),
      "reason" => reason
    })

    task
  end

  defp brief_reset(wt, head) do
    Git.run!(wt, ["reset", "-q", "--hard", head])
    Git.run!(wt, ["clean", "-q", "-fd"])
  end

  # The runner's check of a brief edit: no commit, only `tasks.md`, only the task's line and
  # its indented lines, every word kept (the tier marker aside), a tier of `standard` or
  # `deep`, and `deep` only with `{briefed:}`.
  defp brief_check(wt, task, head, before) do
    progress = Path.relative_to(Tasks.file(wt, task.change), wt)

    changed =
      [["diff", "--name-only", "HEAD"], ["ls-files", "--others", "--exclude-standard"]]
      |> Enum.flat_map(&String.split(Git.run!(wt, &1), "\n", trim: true))
      |> Enum.uniq()

    after_ = File.read!(Tasks.file(wt, task.change))

    cond do
      Git.run!(wt, ["rev-parse", "HEAD"]) != head ->
        {:rejected, "the brief turn committed; a brief stays in the worktree"}

      (stray = changed -- [progress]) != [] ->
        {:rejected,
         "the brief turn changed #{Enum.join(stray, ", ")}; a brief changes only #{progress}"}

      true ->
        brief_text(wt, task, before, after_)
    end
  end

  defp brief_text(wt, task, before, after_) do
    old = String.split(before, "\n")
    new = String.split(after_, "\n")

    with {:ok, {prefix, old_block, suffix}} <- task_block(old, task.id),
         {:ok, new_block} <- same_frame(new, prefix, suffix, task),
         :ok <- words_kept(old_block, new_block, task),
         {:ok, briefed} <- briefed_task(wt, task) do
      {:kept, briefed}
    else
      {:error, reason} -> {:rejected, reason}
    end
  end

  # The lines before the task, its line with the indented lines under it, and the rest.
  defp task_block(lines, id) do
    case Enum.find_index(lines, &match?(%{id: ^id}, Gatehouse.OpenSpec.Tasks.line(&1))) do
      nil ->
        {:error, "task #{id} is not in tasks.md"}

      at ->
        {prefix, [line | rest]} = Enum.split(lines, at)
        {under, suffix} = Enum.split_while(rest, &Regex.match?(~r/^\s+\S/, &1))
        {:ok, {prefix, [line | under], suffix}}
    end
  end

  defp same_frame(new, prefix, suffix, task) do
    {head, tail} = Enum.split(new, length(prefix))
    block_len = length(new) - length(prefix) - length(suffix)

    cond do
      head != prefix or block_len < 1 or Enum.take(new, -length(suffix)) != suffix ->
        {:error,
         "the brief turn changed lines outside task #{task.id}: " <>
           other_tasks(new, prefix ++ suffix, task)}

      true ->
        block = Enum.take(tail, block_len)

        id = task.id

        case block do
          [line | under] ->
            if match?(%{id: ^id, box: :open}, Gatehouse.OpenSpec.Tasks.line(line)) and
                 Enum.all?(under, &Regex.match?(~r/^\s+\S/, &1)),
               do: {:ok, block},
               else: {:error, "the brief turn changed lines outside task #{task.id}"}
        end
    end
  end

  defp other_tasks(new, kept, task) do
    old_ids = ids(kept)
    new_ids = ids(new) -- [task.id]

    touched =
      for id <- Enum.uniq(old_ids ++ new_ids),
          id != task.id,
          line_of(kept, id) != line_of(new, id),
          do: id

    if touched == [], do: "lines between tasks", else: "task " <> Enum.join(touched, ", ")
  end

  defp ids(lines),
    do:
      for(l <- lines, %{id: id} when is_binary(id) <- [Gatehouse.OpenSpec.Tasks.line(l)], do: id)

  defp line_of(lines, id),
    do: Enum.find(lines, &match?(%{id: ^id}, Gatehouse.OpenSpec.Tasks.line(&1)))

  defp words_kept(old_block, new_block, task) do
    old = words(old_block)
    new = words(new_block)

    case Enum.find(old, fn {w, n} -> Map.get(new, w, 0) < n end) do
      nil -> :ok
      {w, _} -> {:error, "the brief turn dropped the word `#{w}` of task #{task.id}"}
    end
  end

  defp words(lines) do
    lines
    |> Enum.join(" ")
    |> String.replace(~r/\{tier:[^}]*\}/, " ")
    |> String.split(~r/\s+/, trim: true)
    |> Enum.frequencies()
  end

  defp briefed_task(wt, task) do
    briefed = Enum.find(Tasks.all(wt, task.change), &(&1.id == task.id))
    tier = briefed && briefed.markers["tier"]

    cond do
      is_nil(briefed) ->
        {:error, "task #{task.id} is not in tasks.md after the brief"}

      tier == "standard" ->
        {:ok, Map.merge(task, Map.take(briefed, [:text, :markers, :line]))}

      tier == "deep" and Map.has_key?(briefed.markers, "briefed") ->
        {:ok, Map.merge(task, Map.take(briefed, [:text, :markers, :line]))}

      tier == "deep" ->
        {:error, "the brief kept tier deep without {briefed: REASON} on task #{task.id}"}

      true ->
        {:error,
         "the brief set tier #{inspect(tier)} on task #{task.id}; a brief sets standard or deep"}
    end
  end

  # `coding-loop/FR-2241`: a slot's git deps meet its `mix.lock` before any turn.
  defp sync_deps(%{worktree: wt} = st, run, change) do
    # `coding-loop/FR-2062`
    if match?(%{kind: "slot_owner"}, run), do: Slot.own(wt)
    warm = with %{warm: warm} <- HostProfile.pool(st[:profile]), do: warm

    sources = SlotDeps.sources(wt, st.root, warm)

    case SlotDeps.sync(wt, sources: sources, fetch: st[:refetch]) do
      {:ok, []} ->
        :ok

      {:ok, synced} ->
        record(st, run, change, "slot_deps_synced", %{"dir" => wt, "deps" => synced})
        :ok

      {:error, _} = error ->
        error
    end
  end

  # `coding-loop/FR-10018`: deps the refetch left off the lock hold the run with no
  # ask; the hold lifts on the next pass, which refetches, and the orchestrator is
  # alerted once the task met `Blocked.env_limit/0` holds.
  defp deps_park(st, task, given, reason) do
    run = given || started(st, task)
    held = Blocked.env_holds(st.root, task.change, task.id) + 1

    record(st, run, task.change, "verdict", %{
      "task" => task.id,
      "verdict" => "held",
      "hold" => "env:slot-deps",
      "blocked_kind" => "environment",
      "evidence" => "harness:slot-deps: " <> reason,
      "cause" => "slot-deps"
    })

    if held >= Blocked.env_limit(),
      do:
        Inbox.alert(st.root, st.config, %{
          kind: "alert",
          addressee: "orchestrator",
          change: task.change,
          task: task.id,
          key: "harness:#{task.change}:#{task.id}:slot-deps",
          reason:
            "harness:slot-deps: #{reason}; held #{held} times, each pass refetches; bring " <>
              "the slot's deps/ to its mix.lock on the host",
          data: %{"cause" => "slot-deps", "held" => held}
        })

    Ash.update!(run, %{}, action: :hold)
    {%{st | session: nil, last_check: nil}, :waiting}
  end

  # `coding-loop/FR-1652`: a task whose estimate does not fit the session's soft share is
  # split by a planner turn before its first coder turn; a split the plan check refuses is
  # recorded and the task starts whole.
  defp presize(st, task, given) do
    soft = round(st.config[:session_tokens] * st.config[:soft_share])
    reserve = (st.config[:standing] || [])[:reserve] || []

    if is_integer(task[:estimate]) and task.estimate > soft and is_nil(given) and
         Map.get(st, :mode) != :plan and is_nil(task[:repair]) and
         st.radius[task.change] not in reserve and is_nil(running(st, task)) and
         Git.run!(st.worktree, ["status", "--porcelain"]) == "" do
      presplit(st, task, soft)
    end
  end

  defp presplit(st, task, soft) do
    result =
      by_planner(st, nil, task, nil, %{presplit: soft})

    data = %{"task" => task.id, "estimate" => task.estimate, "soft" => soft}

    case result do
      {:ok, split} ->
        record(
          st,
          nil,
          task.change,
          "presplit",
          Map.merge(data, %{
            "outcome" => "split",
            "subtasks" => split.ids,
            "rest_tokens" => split.estimate,
            "split" => split.commit
          })
        )

        {:split, split}

      {:error, reason} ->
        record(
          st,
          nil,
          task.change,
          "presplit",
          Map.merge(data, %{"outcome" => "whole", "reason" => reason})
        )

        nil
    end
  end

  defp run_presplit(st, task, switched, split) do
    [first | rest] = Enum.filter(Tasks.all(st.worktree, task.change), &(&1.id in split.ids))

    Enum.reduce_while(rest, start_task(st, first, switched), fn
      sub, {st, :converged} -> {:cont, run_task(st, sub)}
      _sub, done -> {:halt, done}
    end)
  end

  defp start_sized(st, task, switched, given) do
    {st, start_check} = start_check(st, task)
    entry = coder_entry(st, task)
    running = running(st, task)

    {st, mode} =
      cond do
        running ->
          session = %{
            id: running.session_id,
            model: entry,
            batch: Batch.new(task, entry[:model], :line),
            peak: 0,
            sizes: [],
            ended: nil
          }

          {%{st | session: session}, :same}

        Map.get(st, :mode) == :plan ->
          plan_session(st, task, entry)

        true ->
          session_for(st, task, entry)
      end

    radius = st.radius[task.change]

    run =
      running ||
        (given && Ash.update!(given, %{session_id: st.session.id}, action: :note_session)) ||
        Ash.create!(
          TaskRun,
          %{
            loop_id: st.loop.id,
            repo_root: st.root,
            change: task.change,
            task: task.id,
            branch: st.branches[task.change],
            model: entry[:model],
            radius: radius,
            session_id: st.session.id
          },
          action: :start
        )

    skill = skill(st, run, task)

    record(st, run, task.change, "task_started", %{
      "task" => task.id,
      "title" => Progress.cut(task.text, 120),
      "estimate" => task.estimate,
      "session" => if(mode == :same, do: st.session.id),
      "peak" => st.session.peak,
      "skills" => if(mode != :same, do: session_skills(st, task))
    })

    first_attempt(st, run, task, start_check, {skill, switched, mode})
  end

  defp first_attempt(st, run, task, start_check, {skill, switched, mode}) do
    {st, stall} = stall_for(st, task)
    ctx = Map.put(context(st, task, start_check, skill, switched), :stall, stall)
    ctx = Map.put(ctx, :pack, pack(st, task, stall))
    ctx = Map.put(ctx, :gate_red, gate_red(st, task))
    kind = if mode == :same, do: Turn.Next, else: Turn.First

    attempt(st, run, task, %{
      prompt: kind.prompt(task, %{ctx: ctx}),
      resume: if(mode == :same, do: st.session.id),
      role: :coder,
      kind: kind,
      repairs: 0,
      restarted: false,
      continues: 0,
      from_tree: start_check.tree,
      failures: %{},
      start_peak: st.session.peak,
      first_pass: nil,
      turns: [],
      scrs: scrs(st.worktree, task.change),
      ctx: ctx,
      fresh:
        if(mode == :same, do: Turn.First.prompt(task, %{ctx: fresh(st, task, ctx, start_check)}))
    })
  end

  defp gate_red(st, task) do
    case Map.get(st, :gate_red) do
      %{"task" => id} = red when id == task.id -> red
      _ -> nil
    end
  end

  # `coding-loop/FR-477`: the stall a retry carries goes to the first turn on
  # its task and to no later one.
  defp stall_for(st, task) do
    case Map.get(st, :stalled, %{})[task.change] do
      %{"task" => id} = stall when id == task.id ->
        {%{st | stalled: Map.delete(st.stalled, task.change)}, stall}

      _ ->
        {st, nil}
    end
  end

  defp fresh(st, task, ctx, check) do
    note = (st[:prior] && st.prior.note) || st.last_note
    wt = st.worktree
    findings = agent_findings(check.findings)
    %{ctx | handoff: Handoff.build(wt, task.change, since(st, wt), findings, note)}
  end

  # `coding-loop/FR-524`: the blocking findings of a red check when a person
  # owns every one of them, else `nil`.
  defp person_red(%{passed: false, findings: [_ | _] = findings} = check) do
    if Map.get(check, :environment) == nil and Enum.all?(findings, &(&1[:owner] == :person)),
      do: findings
  end

  defp person_red(_check), do: nil

  defp agent_findings(findings), do: Enum.reject(findings, &(&1[:owner] == :person))

  # `refused`: the ref and the event of a refused commit, where one brought the findings.
  defp person_park(st, run, task, findings, refused \\ nil) do
    steps = findings |> Enum.map(& &1.step) |> Enum.uniq()

    for step <- steps do
      mine = Enum.filter(findings, &(&1.step == step))

      Inbox.open(st.root, %{
        kind: "person_red",
        addressee: "person",
        change: task.change,
        task: task.id,
        reason: person_reason(step, mine),
        evidence: "openspec/changes/#{task.change}",
        key: "person-red:#{task.change}:#{step}"
      })
    end

    fork = Git.fork_point(st.worktree, st.base)
    base = Git.commit(st.worktree, fork) || fork

    ask =
      Enum.map_join(steps, "; ", fn step ->
        person_reason(step, Enum.filter(findings, &(&1.step == step)))
      end) <> "; then answer with mix lagrange.loop answer"

    data = %{
      "person_red" => steps,
      "base" => base,
      "tree" => Git.tree(st.worktree, base, task.change)
    }

    case refused do
      nil -> park(st, run, task, ask, data)
      {ref, event} -> park_kept(st, run, task, ask, ref, Map.merge(event, data))
    end
  end

  defp person_reason(step, findings) do
    messages = findings |> Enum.map(& &1.message) |> Enum.uniq() |> Enum.join("; ")
    fix = findings |> Enum.map(& &1[:fix]) |> Enum.find(&is_binary/1)

    "step #{step} is red and only a person can clear it: #{messages}" <>
      if(fix, do: "; #{fix}", else: "")
  end

  # The open person items of `change` whose step the check no longer holds red.
  defp settle_person_reds(st, change, check) do
    if Map.get(check, :environment) == nil do
      keep =
        for f <- check.findings, f[:owner] == :person, do: "person-red:#{change}:#{f.step}"

      Inbox.close(st.root, "person-red:#{change}:", keep)
    end
  end

  defp switch(st, change) do
    with true <- Map.has_key?(st, :placing) and Git.gone?(st.worktree),
         {:ok, st} <- replaced(st) do
      switch_to(st, change)
    else
      false -> switch_to(st, change)
      {:error, _} = error -> error
    end
  end

  defp switch_to(%{change: change} = st, change), do: {st, nil}

  defp switch_to(st, change) do
    from = st.branches[st.change]
    to = st.branches[change]
    cut_from_dependency(st, change, to)

    case Worktree.switch(st.worktree, to) do
      :ok ->
        files = Worktree.differing(st.worktree, from, to)
        {%{st | change: change, last_check: nil}, %{change: change, branch: to, files: files}}

      {:error, reason} ->
        {:error,
         "the runner could not switch the worktree to #{to}: #{inspect(reason, limit: 5)}"}
    end
  end

  defp cut_from_dependency(st, change, to) do
    with [_ | _] = deps <- st.depends[change] || [],
         dep = st.branches[List.last(deps)],
         {:ok, _} <- Git.run(st.worktree, ["merge-base", "--is-ancestor", to, dep]),
         false <- Git.commit(st.worktree, to) == Git.commit(st.worktree, dep) do
      Git.run!(st.worktree, ["branch", "-f", to, dep])
      record(st, nil, change, "branch_cut", %{"branch" => to, "from" => dep})
    end
  end

  defp start_check(st, _task) do
    tree = Worktree.snapshot_tree(st.worktree)

    check =
      case st.last_check do
        %{tree: ^tree} = check -> check
        _ -> unchecked(tree)
      end

    {%{st | last_check: check}, check}
  end

  defp unchecked(tree),
    do: %{
      passed: true,
      unchecked: true,
      gaming: false,
      failing: [],
      findings: [],
      environment: nil,
      tree: tree
    }

  defp reused!(st, task, check, data) do
    record(
      st,
      nil,
      task.change,
      "check_reused",
      Map.merge(data, %{
        "task" => task.id,
        "tree" => check.tree,
        "seq" => check[:event],
        "log" => check[:log]
      })
    )
  end

  # `coding-loop/FR-526`, design D5: the newest `gate_run` of the change and
  # gate on `tree`, this base commit and this machine, as the check it
  # recorded when it is a red that did not exit 75; never on a verify host. One
  # stopped at its wall time is the same stop (`coding-loop/FR-803`) until an
  # answer to the change lets the gate run once more.
  defp reused(st, task, tree) do
    unless is_binary(Map.get(Map.get(st, :profile) || %{}, :verify_host)) do
      gate = to_string(st.config[:gate])
      base = Git.commit(st.worktree, st.base) || st.base
      env = fingerprint(st, task.change, task.id)

      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: st.root})
      |> Ash.Query.filter(change == ^task.change and kind in ["gate_run", "answered"])
      |> Ash.read!()
      |> Enum.reverse()
      |> Enum.reduce_while(nil, fn
        %{kind: "answered"}, _answered ->
          {:cont, :answered}

        %{data: d} = e, answered ->
          if d["tree"] == tree and d["base"] == base and d["env"] == env and
               to_string(d["gate"]) == gate,
             do: {:halt, {e, answered}},
             else: {:cont, answered}
      end)
      |> case do
        {%{data: %{"stop" => %{}}}, :answered} -> nil
        {e, _answered} -> recorded_red(e)
        _none -> nil
      end
    end
  end

  # `coding-loop/FR-1926`: a harness red runs again on the same tree.
  defp recorded_red(%{data: %{"class" => "harness"} = d}) when not is_map_key(d, "stop"),
    do: nil

  defp recorded_red(%{data: %{"exit" => exit, "outcome" => outcome, "findings" => [_ | _]}} = e)
       when outcome in ["red_agent", "red_person"] and exit not in [0, 75] do
    findings = Enum.map(e.data["findings"], &recorded_finding/1)

    %{
      passed: false,
      gaming: e.data["gaming"] == true,
      failing: e.data["failing"] || findings |> Enum.map(& &1.step) |> Enum.uniq(),
      findings: findings,
      environment: nil,
      tree: e.data["tree"],
      log: e.data["log"],
      exit: exit,
      duration_ms: e.data["duration_ms"],
      event: e.seq,
      reused: e.seq
    }
    |> stopped_again(e.data["stop"])
  end

  defp recorded_red(_event), do: nil

  defp stopped_again(check, %{} = stop) do
    stop = %{wall: stop["wall"], tests: stop["tests"], route: stop["route"]}
    Map.merge(check, %{environment: :wall_time, stop: stop})
  end

  defp stopped_again(check, _stop), do: check

  defp recorded_finding(f) do
    owner =
      case f["owner"] do
        o when o in ["person", :person] -> :person
        o when o in ["agent", :agent] -> :agent
        _ -> nil
      end

    %{
      step: f["step"],
      file: f["file"],
      line: f["line"],
      message: f["message"],
      fix: f["fix"],
      owner: owner
    }
  end

  defp since(st, wt), do: Git.fork_point(wt, st.brings || st.base)

  # `coding-loop/FR-10455`: a repair-main change is reviewed against the red main commit.
  # `coding-loop/FR-10310`: a change with a landed task is reviewed from the base its first
  # `task_landed` merge left.
  defp review_base(st, change) do
    case MainRepair.red_base(st.worktree, change) do
      nil -> first_landed(st, change) || since(st, st.worktree)
      red -> Git.fork_point(st.worktree, red)
    end
  end

  defp first_landed(st, change) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: st.root})
    |> Ash.Query.filter(change == ^change and kind == "task_landed")
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.Query.limit(1)
    |> Ash.read!()
    |> case do
      [%{data: %{"merge" => m}}] ->
        case Git.run(st.worktree, ["rev-parse", "--verify", "-q", m <> "^1"]) do
          {:ok, base} -> base
          _ -> nil
        end

      _ ->
        nil
    end
  end

  # `coding-loop/FR-452`: formats what the turn changed before its gate;
  # whatever the formatter's exit, the gate runs and reports.
  defp preformat(st, run, task) do
    opts = Keyword.put_new(Map.get(st, :preformat, []), :env, env(st, task.change, task.id))

    with %{} = done <- Preformat.run(st.worktree, opts) do
      record(st, run, task.change, "preformat", %{
        "files" => done.files,
        "rewritten" => done.rewritten,
        "exit" => done.exit
      })
    end
  end

  defp run_check(st, task) do
    gate = st.config[:gate]
    opts = gate_opts(st, task.change, task.id)

    pin_forward(st, st.worktree, task.change)
    before = Worktree.snapshot_tree(st.worktree)

    check =
      case gated(st, st.worktree, gate, opts) do
        %{environment: :seat_output} = seat ->
          trace(st, task.change, task.id, gate, seat)

          case gated(st, st.worktree, gate, opts ++ [route: false]) do
            %{environment: :seat_output} = again -> Gate.named(again)
            again -> again
          end

        check ->
          check
      end
      |> Map.put(:tree, before)

    check =
      check
      |> add_finding(gate_changed(st.worktree, before, Worktree.snapshot_tree(st.worktree)))
      |> add_finding(Finish.build_output(Finish.added(st.worktree, check.tree)))
      |> add_finding(
        if last_open?(st.worktree, task), do: Finish.unkeyed(st.worktree, task.change)
      )

    event = trace(st, task.change, task.id, gate, check)

    check
    |> Map.merge(%{event: event.seq, class: event.data["class"], cause: event.data["cause"]})
    |> ran_out(st, task.change, gate)
  end

  # coding-loop/FR-1646: a gate whose steps rewrote a tracked file judged a tree
  # the task commit would not record.
  defp gate_changed(_worktree, tree, tree), do: nil

  defp gate_changed(worktree, before, after_) do
    paths =
      case Git.run(worktree, ["diff", "--name-only", "--no-renames", before, after_]) do
        {:ok, out} -> String.split(out, "\n", trim: true)
        {:error, _} -> []
      end

    {shown, rest} = Enum.split(paths, 10)
    more = if rest == [], do: "", else: " and #{length(rest)} more"

    %{
      step: "gate_tree",
      file: List.first(paths),
      line: nil,
      message: "gate changed tracked files: " <> Enum.join(shown, ", ") <> more,
      fix: "run the step that rewrote them yourself and keep its output in the turn",
      owner: :agent
    }
  end

  defp last_open?(worktree, task) do
    tasks = Tasks.all(worktree, task.change)

    Enum.any?(tasks, &(&1.id == task.id)) and
      Enum.all?(tasks, &(&1.box == :ticked or &1.id == task.id))
  end

  defp add_finding(check, nil), do: check

  defp add_finding(check, finding) do
    %{
      check
      | findings: check.findings ++ [finding],
        passed: false,
        failing: Enum.uniq(Map.get(check, :failing, []) ++ [finding.step])
    }
  end

  # `testing/FR-1479`: a gate that ended `load-red` runs once more after the
  # host's load is under its budget; a second one is the task's park.
  defp gated(st, dir, gate, opts) do
    case st.check.(dir, gate, st.base, opts) do
      %{environment: :load_red} = first ->
        case under_budget(st, Map.get(st, :waits, [])) do
          :ok -> st.check.(dir, gate, st.base, opts)
          {:over, waited} -> Map.put(first, :load_over_s, div(waited, 1000))
        end

      check ->
        check
    end
  end

  @load_poll 5_000

  @load_limit :timer.minutes(60)

  defp under_budget(st, waits, waited \\ 0) do
    load = Keyword.get(waits, :load, &Gatehouse.HeavyRun.Seat.load/0).()
    sleep = Keyword.get(waits, :sleep, &Process.sleep/1)
    budget = Keyword.get_lazy(waits, :budget, &load_budget/0)

    limit =
      Keyword.get_lazy(waits, :limit, fn -> Gatehouse.HeavyRun.wait_limit() || @load_limit end)

    cond do
      load < budget ->
        :ok

      waited >= limit ->
        {:over, waited}

      true ->
        if waited == 0 do
          reason =
            "waiting: load #{load} over the budget of #{budget} for a gate that ended load-red"

          record(st, nil, nil, "turn_waiting", %{"source" => "load", "reason" => reason})
        end

        sleep.(@load_poll)
        under_budget(st, waits, waited + @load_poll)
    end
  end

  defp load_budget do
    case Integer.parse(Gatehouse.Config.env("GATEHOUSE_BUDGET_CORES") || "") do
      {cores, ""} when cores > 0 -> cores
      _ -> Gatehouse.HeavyRun.Seat.load_cpus()
    end
  end

  # `coding-loop/FR-1511`: a seat wait that ran out parks the loop on the seat; it no
  # longer ends it with exit 75.
  defp ran_out(%{environment: :heavy_run} = check, st, change, gate) do
    record(st, nil, change, "wait_ran_out", %{"on" => "heavy_run", "gate" => to_string(gate)})
    check
  end

  defp ran_out(check, _st, _change, _gate), do: check

  defp seat_ask(gate),
    do:
      "the #{gate} gate waited for the heavy seat past its bound while another run held it " <>
        "(heavy_run); the loop keeps its slot, and the next watch tick or run --from runs the " <>
        "gate again by #{Lagrange.Loop.SeatWait.rule()}"

  # `coding-loop/FR-2157`, `coding-loop/FR-1952`: a tiered task runs on its tier's entry;
  # `--model` replaces only the standard entry and untiered turns.
  defp coder_entry(st, task) do
    radius = st.radius[task.change]

    if Map.get(st, :mode) == :plan do
      st.config |> Config.model(:planner, radius) |> Tuning.apply(:planner)
    else
      tier = tier_of(st, task)

      case tier_entry(st.config, tier, radius) do
        nil -> operator(st, st.config |> Config.model(:coder, radius) |> Tuning.apply(:coder))
        entry when tier == "standard" -> operator(st, Tuning.apply(entry, :coder))
        entry -> Tuning.apply(entry, tier)
      end
    end
  end

  defp operator(%{coder: name}, entry) when is_binary(name), do: Keyword.put(entry, :model, name)
  defp operator(_st, entry), do: entry

  defp tier_entry(config, tier, radius) do
    case Config.tier(config, tier, radius) do
      :runner ->
        case Config.tier(config, :mechanical, radius) do
          :runner -> nil
          entry -> entry
        end

      entry ->
        entry
    end
  end

  # The tier a task runs at: its marker, climbed by the ladder for each tier whose failed checks
  # reached its rung, counted from the event log so a restart keeps the count
  # (`coding-loop/FR-2157`, `coding-loop/FR-2181`).
  defp tier_of(st, task) do
    tier = Map.get(Map.get(task, :markers) || %{}, "tier")
    if Ladder.climbs?(st.config, tier), do: ladder_tier(st, task, tier), else: tier
  end

  defp tiered(st, task),
    do:
      Map.put(task, :markers, Map.put(Map.get(task, :markers) || %{}, "tier", tier_of(st, task)))

  # coding-loop/FR-2181: the rung the declared ladder reaches from the event log's count.
  defp ladder_tier(st, task, tier), do: Ladder.next(st.config, tier, failed_checks(st, task))

  defp failed_checks(st, task) do
    Event
    |> Ash.Query.for_read(:failed_checks_of_task, %{
      repo_root: st.root,
      change: task.change,
      task: task.id
    })
    |> Ash.read!()
    |> Enum.frequencies_by(& &1.data["tier"])
  end

  defp running(st, task) do
    TaskRun
    |> Ash.Query.for_read(:of_loop, %{loop_id: st.loop.id})
    |> Ash.Query.filter(
      state == :running and change == ^task.change and task == ^task.id and
        not is_nil(session_id)
    )
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
  end

  defp session_for(st, task, entry) do
    reason =
      case st.session do
        nil ->
          "no session"

        %{ended: reason} when is_binary(reason) ->
          reason

        session ->
          join_refusal(st, session, task, entry[:model]) ||
            Batch.over_budget(
              session.peak,
              estimate(st, session, task),
              round(st.config[:session_tokens] * st.config[:soft_share])
            )
      end

    cond do
      st.session && is_nil(reason) ->
        {%{st | session: %{st.session | batch: Batch.add(st.session.batch, task)}}, :same}

      true ->
        if st.session,
          do: record(st, nil, task.change, "rotated", %{"task" => task.id, "reason" => reason})

        started = Map.get(st, :started, 0)
        arm = arm(st.config[:batch_rotate], started)

        session = %{
          id: nil,
          model: entry,
          batch: Batch.new(task, entry[:model], :line),
          peak: 0,
          sizes: [],
          ended: nil,
          arm: arm,
          tier: tier_of(st, task)
        }

        {Map.put(%{st | session: session}, :started, started + 1), :new}
    end
  end

  defp join_refusal(st, session, task, model) do
    tier_refusal(st, session, task) ||
      Batch.refusal(
        session.batch,
        task,
        model,
        :line,
        session_cap(st, session)
      )
  end

  # `coding-loop/FR-2157`: a batch holds tasks of one tier.
  defp tier_refusal(st, %{tier: tier}, task) do
    case tier_of(st, task) do
      ^tier -> nil
      other -> "the task runs at tier #{other || "none"}, the batch at #{tier || "none"}"
    end
  end

  defp tier_refusal(_st, _session, _task), do: nil

  # The join test of `session`: its arm's rule under `batch_rotate: :rule`
  # (`coding-loop/FR-350`), else `batch_rule`.
  defp rule(_st, %{arm: "overlap"}), do: :overlap
  defp rule(_st, %{arm: "affinity"}), do: :affinity
  defp rule(st, _session), do: st.config[:batch_rule]

  # The next task to run and the earlier open tasks of its change it runs
  # ahead of (`coding-loop/FR-348`).
  defp next_task(st, tasks) do
    batch =
      case st.session do
        %{ended: nil, batch: batch} -> batch
        _ -> nil
      end

    Schedule.next(tasks, batch, rule(st, st.session), fn task ->
      is_nil(join_refusal(st, st.session, task, coder_entry(st, task)[:model]))
    end)
  end

  defp arm(true, started), do: if(rem(started, 2) == 0, do: "one", else: "config")
  defp arm(:rule, started), do: if(rem(started, 2) == 0, do: "overlap", else: "affinity")
  defp arm(_, _started), do: nil

  defp session_cap(_st, %{arm: "one"}), do: 1
  defp session_cap(st, _session), do: st.config[:batch_tasks]

  defp plan_session(st, task, entry) do
    prior = st[:prior]
    soft = round(st.config[:session_tokens] * st.config[:soft_share])
    batch = Batch.new(task, entry[:model], :line)

    if prior && prior.session && prior.peak < soft do
      record(st, nil, task.change, "planner_resumed", %{
        "session" => prior.session,
        "peak" => prior.peak
      })

      session = %{
        id: prior.session,
        model: entry,
        batch: batch,
        peak: prior.peak,
        sizes: [],
        ended: nil
      }

      {%{st | session: session}, :same}
    else
      session = %{id: nil, model: entry, batch: batch, peak: 0, sizes: [], ended: nil}
      {%{st | session: session, last_note: (prior && prior.note) || st.last_note}, :new}
    end
  end

  defp estimate(_st, %{sizes: [_ | _] = sizes}, task), do: Batch.estimate(task, sizes, [])

  defp estimate(_st, _session, %{estimate: n} = task) when is_integer(n),
    do: Batch.estimate(task, [], [])

  defp estimate(st, _session, task), do: Batch.estimate(task, [], closed_sizes(st))

  # The sizes of the product's last closed tasks (`coding-loop/FR-052`).
  defp closed_sizes(st) do
    Event
    |> Ash.Query.for_read(:sized_closes_in_repo, %{repo_root: st.root})
    |> Ash.read!()
    |> Enum.map(&trunc(&1.data["size"]))
  end

  # The skills a new session is given, with source and hash (`coding-loop/FR-144`).
  defp session_skills(st, task) do
    Skills.records(st.worktree, [skill_name(st, task), "lagrange-lane-protocol"],
      config_dir: Config.config_dir(st.config)
    )
  end

  defp skill_name(st, task) do
    key =
      if Map.get(st, :mode) == :plan, do: PlanRun.skill_key(st.worktree, task.change), else: :code

    st.config[:skills][key]
  end

  defp skill(_st, _run, %{repair: _}), do: nil

  defp skill(st, run, task) do
    name = skill_name(st, task)

    case Skills.find(st.worktree, name, config_dir: Config.config_dir(st.config)) do
      {:ok, invoked} ->
        invoked

      :error ->
        record(st, run, task.change, "skill_fallback", %{"skill" => name, "task" => task.id})
        nil
    end
  end

  defp pack(st, task, stall) do
    Pack.build(st.worktree, task,
      cap: st.config[:pack_bytes],
      red: stall && stall["finding"]
    )
  end

  defp context(st, task, check, skill, switched) do
    peak = st.session.peak
    findings = agent_findings(check.findings)

    %{
      task: task,
      skill: skill,
      fixed: Prompt.fields(st.worktree, task, st.config, st.session.model, peak),
      findings: findings,
      passed:
        check.passed == true and Map.get(check, :failing, []) == [] and
          not Map.get(check, :unchecked, false),
      handoff:
        Handoff.build(
          st.worktree,
          task.change,
          since(st, st.worktree),
          findings,
          st.last_note
        ),
      brief: if(skill, do: "", else: Handoff.brief(st.worktree, task.change, task.text)),
      switch: switched,
      notes: Map.get(st, :notes, []),
      rules: StoppedRules.recent(st.root)
    }
  end

  defp attempt(st, run, task, %{answer: answer} = a) when answer != nil do
    case idle_twice(st, task) do
      nil ->
        turn_attempt(st, run, task, a)

      idle ->
        Git.run!(st.worktree, ["reset", "-q", "--hard", answer.head])
        Git.run!(st.worktree, ["clean", "-q", "-fd"])
        idle_park(st, run, task, idle, &park_kept(st, run, task, &1, run.ref, &2))
    end
  end

  defp attempt(st, run, task, a) do
    cond do
      hold = file_hold(st, task.change) ->
        held_stop(st, run, task, hold)

      reason = TrainReview.stale(st.root, task.change, base_ref(st)) ->
        {:ok, _ref} = keep(st, run, task)
        Settle.close_live(st.root, run, reason)
        {stop(st, %{by: "runner", reason: reason}), :stopped}

      reason = Spend.check(st.root, task.change, st.config, passed(st)) ->
        park(st, run, task, reason, %{"hold" => "change:#{task.change}"})

      idle = idle_twice(st, task) ->
        idle_park(st, run, task, idle, &park(st, run, task, &1, &2))

      true ->
        turn_attempt(st, run, task, a)
    end
  end

  # `coding-loop/FR-10470`: the last two coder turns of the task edited nothing on
  # the tree the worktree holds now, and no answer to this ask came after them.
  defp idle_twice(st, task) do
    Event
    |> Ash.Query.filter(
      repo_root == ^st.root and change == ^task.change and task == ^task.id and
        ((kind == "turn" and data[:role] == "coder") or kind == "no_edit_twice")
    )
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(2)
    |> Ash.read!()
    |> case do
      [
        %{kind: "turn", data: %{"edited" => false, "tree" => tree} = last},
        %{kind: "turn", data: %{"edited" => false, "tree" => tree} = older}
      ]
      when is_binary(tree) ->
        if tree == Worktree.snapshot_tree(st.worktree), do: {tree, [older, last]}

      _ ->
        nil
    end
  end

  defp idle_park(st, run, task, {tree, turns}, park) do
    notes = Enum.map_join(turns, "; ", &"session #{&1["session"]}: #{&1["note"] || "no note"}")
    record(st, run, task.change, "no_edit_twice", %{"task" => task.id, "tree" => tree})

    ask =
      "task #{task.id}: the last two coder turns edited nothing on tree " <>
        "#{String.slice(tree, 0, 10)} (#{notes}); answer with what the next turn should do, " <>
        "or mark the task for a person, with mix lagrange.loop answer"

    park.(ask, %{"class" => "no_edit_twice", "tree" => tree})
  end

  defp held_stop(st, run, task, hold) do
    ask = "stopped by #{hold.by}: #{hold.reason}; lifts on a #{hold.lifts}"
    {st, :waiting} = park(st, run, task, ask, %{"hold" => "change:#{task.change}"})
    {stop(st, hold), :stopped}
  end

  defp turn_attempt(st, run, task, a) do
    case gate_verdicts(st, run, task, a) do
      {:go, st, a} -> coder_turn(st, run, task, a)
      {:stop, result} -> result
    end
  end

  defp coder_turn(st, run, task, a) do
    before = Worktree.snapshot_tree(st.worktree)
    File.rm(st.soft)
    progress(st, "  coder #{if a.resume, do: "session resumed", else: "session started"}")

    case {turn(st, a, task), a[:answer]} do
      {{:error, :load_wait}, _} ->
        load_held(st, run, task)

      # coding-loop/FR-013: a session the CLI refused ends the turn at once and
      # frees its slot; the watch retries the run once a probe is accepted.
      {{:error, {:limited, text}}, nil} ->
        record(st, run, task.change, "limit_refused", %{"reason" => text})
        park(st, run, task, Settle.limit_ask(text), %{})

      # coding-loop/FR-2135: the machine's failure, parked as a refusal the probe session retries.
      {{:error, {:no_egress, text}}, nil} ->
        record(st, run, task.change, "harness_fault", %{"reason" => text, "cause" => "egress"})
        park(st, run, task, Settle.limit_ask(text), %{})

      # coding-loop/FR-185/S5: a `:quota` reset past `switch_after` ends the
      # batch on its provider: the diff stays, no repair is spent, and the
      # remaining tasks start a fresh session on the next pick from the handoff.
      {{:error, {:switch, provider, reset}}, nil} ->
        record(st, run, task.change, "provider_switch", %{
          "task" => task.id,
          "from" => provider,
          "until" => reset && DateTime.to_iso8601(reset)
        })

        switched(st, run, task, a)

      {{:error, {:agent_exit, status, tail}}, _} ->
        said = %{"session" => a.resume, "status" => status, "error" => error_line(tail)}
        empty_turn(st, run, task, a, said)

      {{:error, reason}, nil} when is_binary(a.fresh) ->
        text = if is_binary(reason), do: reason, else: inspect(reason, limit: 5)
        record(st, run, task.change, "harness_fault", %{"reason" => text, "fresh" => true})
        session = %{st.session | id: nil, peak: 0}

        attempt(%{st | session: session}, run, task, %{
          a
          | prompt: a.fresh,
            resume: nil,
            fresh: nil,
            kind: Turn.First
        })

      {{:error, reason}, nil} ->
        text = if is_binary(reason), do: reason, else: inspect(reason, limit: 5)
        record(st, run, task.change, "harness_fault", %{"reason" => text})
        Ash.update!(run, %{ask: "harness fault: #{text}"}, action: :fault)
        {%{st | session: nil}, :failed}

      {{:error, reason}, answer} ->
        text = if is_binary(reason), do: reason, else: inspect(reason, limit: 5)
        Git.run!(st.worktree, ["reset", "-q", "--hard", answer.head])
        Git.run!(st.worktree, ["clean", "-q", "-fd"])

        record(st, run, task.change, "harness_fault", %{
          "reason" => text,
          "answer" => answer.text,
          "delivered" => false
        })

        Ash.update!(run, %{ask: run.ask, ref: run.ref, session_id: run.session_id}, action: :park)
        {%{st | session: nil}, {:undelivered, limit_wait(reason) || text}}

      {{:ok, turn}, _} ->
        figures =
          edited(
            Stream.figures(
              turn.events,
              Weights.from(st.config),
              Lagrange.Loop.Prices.from(st.config)
            ),
            st,
            before
          )

        if empty?(figures) and not Stream.active?(turn.events) do
          record_turn(st, run, task, a, turn, figures)
          said = %{"session" => turn.session_id, "account" => Map.get(turn, :account)}
          empty_turn(st, run, task, a, Map.put(said, "error", error_line(turn.text)))
        else
          ran(st, run, task, a, {Map.put(turn, :tree, before), figures}, before)
        end
    end
  end

  defp switched(st, run, task, a) do
    session = st.session |> Map.merge(%{id: nil, peak: 0}) |> Map.delete(:provider)
    # The tree moved since the batch's start, so its check is taken again and
    # the handoff is built from it (design D4).
    {st, check} = start_check(%{st | session: session}, task)

    prompt =
      if a[:ctx],
        do: Turn.First.prompt(task, %{ctx: fresh(st, task, a.ctx, check)}),
        else: a[:fresh] || a.prompt

    attempt(
      st,
      run,
      task,
      Map.merge(a, %{prompt: prompt, resume: nil, fresh: nil, kind: Turn.First})
    )
  end

  defp ran(st, run, task, a, {turn, figures}, before) do
    session = %{st.session | id: turn.session_id, peak: max(st.session.peak, figures.peak)}
    session = Map.put(session, :provider, Map.get(turn, :provider))
    session = Map.put_new(session, :start, figures.start_context)
    prior = if a.resume, do: Map.get(st.session, :spent, 0), else: 0
    weights = Weights.from(st.config)

    calls =
      turn.events |> Stream.calls() |> Enum.map(&Weights.weigh(&1, weights)) |> Enum.sum()

    session = Map.put(session, :spent, prior + calls)
    st = %{st | session: session}
    record_turn(st, run, task, a, turn, figures)

    run =
      if run.session_id == turn.session_id,
        do: run,
        else: Ash.update!(run, %{session_id: turn.session_id}, action: :note_session)

    case left_conflict(st, a[:answer]) do
      nil -> checked(st, run, task, a, turn, figures, before)
      conflict -> parked_on_conflict(st, run, task, conflict, turn.session_id)
    end
  end

  # `coding-loop/FR-2048`: no output, no tool call and no spend: the agent never ran.
  defp empty?(figures),
    do: figures.output == 0 and figures.tool_calls == 0 and (figures.cost_usd || 0) == 0

  defp error_line(text) when is_binary(text) do
    lines =
      text
      |> String.split(["\\n", "\n"])
      |> Enum.map(&String.trim(&1, " \"[]"))
      |> Enum.reject(&(&1 == ""))

    Enum.find(Enum.reverse(lines), &(&1 =~ ~r/\*\*|error/i)) || List.last(lines)
  end

  defp error_line(_text), do: nil

  # `coding-loop/FR-2048`: a turn the agent never ran is a harness fault, not a
  # verdict. The first calls the task once more in a fresh session from the
  # handoff; the second parks the run on the harness ask with no session to
  # resume, and keeps one alert per loop host.
  defp empty_turn(st, run, task, a, said) do
    tries = Map.get(a, :empty, 0) + 1

    said =
      Map.merge(said, %{
        "task" => task.id,
        "class" => "empty_turn",
        "cause" => Health.turn_cause(said["error"]),
        "try" => tries,
        "reason" =>
          "the agent did not run: no output, no tool call and no spend" <>
            if(said["error"], do: "; #{said["error"]}", else: "")
      })

    record(st, run, task.change, "harness_fault", said)
    st = %{st | session: %{st.session | id: nil, peak: 0}}

    if tries == 1 do
      attempt(
        st,
        run,
        task,
        Map.merge(a, %{prompt: fresh_prompt(st, task, a), resume: nil, empty: 1})
      )
    else
      Health.empty_turn(st.root, st.config, said)

      ask =
        "the agent did not run: two turns of task #{task.id} reported no output, no tool call " <>
          "and no spend (cause #{said["cause"]}, session #{said["session"] || "none"}, account " <>
          "#{said["account"] || "default"}; last error: #{said["error"] || "none"}); the next " <>
          "answer starts a new session; fix the agent's seat, then answer with mix lagrange.loop answer"

      data = %{"environment" => "harness", "class" => "empty_turn"}

      case a[:answer] do
        nil ->
          park(st, run, task, ask, data)

        answer ->
          Git.run!(st.worktree, ["reset", "-q", "--hard", answer.head])
          Git.run!(st.worktree, ["clean", "-q", "-fd"])
          park_kept(st, run, task, ask, run.ref, data)
      end
    end
  end

  defp fresh_prompt(st, task, a) do
    handoff =
      if a.prompt =~ "## Handoff",
        do: [],
        else: [
          Handoff.brief(st.worktree, task.change, task.text),
          Handoff.build(st.worktree, task.change, since(st, st.worktree), [], st.last_note)
        ]

    Enum.join(
      [
        a.prompt,
        "The earlier session did not run; this is a new session. It starts from the run's handoff."
        | handoff
      ],
      "\n"
    )
  end

  @gate_reds {__MODULE__, :gate_reds}
  @gate_seen {__MODULE__, :gate_seen}
  @gate_gaming {__MODULE__, :gate_gaming}

  defp check_turn(st, run, task, a, turn, figures) do
    phase(st.loop, :gate)
    st = Map.put(st, :placed, &phase(st.loop, &1))

    try do
      a = a |> Map.delete(:answer) |> Map.put(:fresh, nil)
      preformat(st, run, task)
      a = %{a | turns: a.turns ++ [Map.put(figures, :wall_ms, turn.wall_ms)]}

      front? = guarded?(st)

      check =
        cond do
          front? ->
            front_check(st, task, turn)

          check = reused(st, task, Worktree.snapshot_tree(st.worktree)) ->
            reused!(st, task, check, %{"attempt" => length(a.turns)})
            check

          true ->
            ticked_check(st, task, turn, length(a.turns))
        end

      {a, front?, check}
    after
      phase(st.loop, :wait)
    end
  end

  defp checked(st, run, task, a, turn, figures, before) do
    {a, front?, check} = check_turn(st, run, task, a, turn, figures)
    st = %{st | last_check: check}
    if not front?, do: settle_person_reds(st, task.change, check)

    record(
      st,
      run,
      task.change,
      "check",
      check_data(check)
      |> Map.put("attempt", length(a.turns))
      |> then(&if front?, do: Map.put(&1, "front", true), else: &1)
    )

    a = if is_nil(a.first_pass), do: %{a | first_pass: check.passed}, else: a
    judge(st, run, task, a, turn, figures, check, before)
  end

  # `coding-loop/FR-2026`, `coding-loop/FR-2069`: `loop: [task_gate: :async]`, the
  # default, keeps only the guards in front of a task commit; the full gate runs on the
  # commit off the slot.
  defp async_gate?(st), do: st.config[:task_gate] == :async and Map.get(st, :mode) != :plan

  # `coding-loop/FR-2145`: `:end` checks a turn with the guards and the task's Verify tests and
  # gates no task commit; the finish gate judges the head once.
  defp guarded?(st), do: st.config[:task_gate] in [:async, :end] and Map.get(st, :mode) != :plan

  defp ended?(st), do: st.config[:task_gate] == :end and Map.get(st, :mode) != :plan

  defp front_check(st, task, turn) do
    ticked = tick_for_gate(st, task, turn)

    try do
      tree = Worktree.snapshot_tree(st.worktree)

      st.guard.(st.worktree, caught(st, task, ticked, gate_opts(st, task.change, task.id)))
      |> verified(st, task)
      |> Map.merge(%{tree: tree, environment: nil})
    after
      untick(ticked)
    end
  end

  # `verification/FR-10453`: the front check of a tick runs the `Caught-by:` files of the ticks
  # it judges and names those that ran green to `task_ledger` in `GATEHOUSE_TASK_GATE`.
  defp caught(_st, _task, nil, opts), do: opts

  defp caught(st, task, _ticked, opts) do
    tasks = Path.relative_to(Tasks.file(st.worktree, task.change), st.worktree)

    passed =
      for({_task, path} <- TaskLedger.to_prove(st.worktree, tasks), uniq: true, do: path)
      |> Enum.filter(&File.regular?(Path.join(st.worktree, &1)))
      |> green(st)

    {:ok, file} =
      Git.run(st.worktree, [
        "rev-parse",
        "--path-format=absolute",
        "--git-path",
        "lagrange-task-gate.json"
      ])

    File.write!(file, JSON.encode!(%{"passed" => passed}))

    Keyword.update(
      opts,
      :env,
      [{"GATEHOUSE_TASK_GATE", file}],
      &[{"GATEHOUSE_TASK_GATE", file} | &1]
    )
  end

  # One red file hides which of the others ran green, so a red list runs again file by file.
  defp green([], _st), do: []

  defp green(paths, st) do
    cond do
      st.focus.(st.worktree, paths) == 0 -> paths
      match?([_], paths) -> []
      true -> Enum.flat_map(paths, &green([&1], st))
    end
  end

  defp verified(guards, st, task) do
    if ended?(st) and guards.passed do
      verify = st.verify.(st.worktree, task, gate_opts(st, task.change, task.id))

      %{
        guards
        | passed: verify.passed,
          findings: guards.findings ++ verify.findings,
          failing: guards.failing ++ verify.failing
      }
    else
      guards
    end
  end

  defp submit_gate(st, task, sha) do
    tasks = Tasks.all(st.worktree, task.change)

    job = %{
      id: {task.change, task.id, sha},
      run: st.loop.id,
      change: task.change,
      task: task.id,
      sha: sha,
      retries: 0,
      last: tasks != [] and Enum.all?(tasks, &(&1.box == :ticked)),
      scope: gate_scope(st, sha)
    }

    record(st, nil, task.change, "task_gate_started", %{"task" => task.id, "commit" => sha})
    opts = gate_opts(st, job.change, job.task)
    TaskGate.submit(job, fn -> snapshot_check(st, job, opts) end)
  end

  # Runs in the gate's own process: `opts` are read in the runner's.
  defp snapshot_check(st, job, opts) do
    gate = st.config[:gate]
    dir = TaskGate.snapshot(st.worktree, job.sha)
    opts = opts ++ if(job.scope, do: [scope: job.scope], else: [])
    tree = Worktree.snapshot_tree(dir)

    check =
      case gated(st, dir, gate, opts) do
        %{environment: :seat_output} ->
          case gated(st, dir, gate, opts ++ [route: false]) do
            %{environment: :seat_output} = again -> Gate.named(again)
            again -> again
          end

        check ->
          check
      end
      |> Map.put(:tree, tree)

    check
    |> add_finding(gate_changed(dir, tree, Worktree.snapshot_tree(dir)))
    |> add_finding(Finish.build_output(Finish.added(dir, tree)))
    |> add_finding(if job.last, do: Finish.unkeyed(dir, job.change))
  end

  # `coding-loop/FR-2027`: the verdicts that arrived reach the next turn of
  # their change; nothing here waits for one that has not.
  defp gate_verdicts(st, run, task, a) do
    if async_gate?(st) do
      Enum.each(TaskGate.arrived(), &absorb(st, &1))
      {gaming, held} = Map.pop(Process.get(@gate_gaming, %{}), task.change)
      Process.put(@gate_gaming, held)

      if gaming,
        do: {:stop, gaming_refused(st, run, task, gaming)},
        else: gate_reds(st, run, task, a)
    else
      {:go, st, a}
    end
  end

  defp gaming_refused(st, run, task, job) do
    record(st, run, task.change, "verdict", %{
      "task" => task.id,
      "verdict" => "refused",
      "reason" => "gaming",
      "commit" => job.sha
    })

    Ash.update!(run, %{ask: "refused for gaming in the gate on #{String.slice(job.sha, 0, 12)}"},
      action: :refuse
    )

    {%{st | session: nil}, :refused}
  end

  defp gate_reds(st, run, task, a) do
    {reds, stash} = Map.pop(Process.get(@gate_reds, %{}), task.change, [])
    Process.put(@gate_reds, stash)
    seen = Map.get(Process.get(@gate_seen, %{}), task.change, %{})
    thrice = Enum.find(seen, fn {_k, n} -> n >= 3 end)

    cond do
      reds == [] ->
        {:go, st, a}

      thrice ->
        reason = "one finding failed three times in the task gate: #{inspect(elem(thrice, 0))}"
        {:stop, stall(st, run, task, reason)}

      true ->
        text =
          Enum.map_join(reds, "\n", fn {job, findings} ->
            Prompt.red_commit(job.task, job.sha, findings)
          end)

        fresh = if is_binary(a.fresh), do: a.fresh <> "\n\n" <> text, else: a.fresh
        {:go, st, %{a | prompt: a.prompt <> "\n\n" <> text, fresh: fresh}}
    end
  end

  # Records one arrived item; a red's agent findings wait for the next turn
  # of its change, a person's open their items, a harness or environment end
  # runs once more and is then dropped; a gaming red
  # refuses the next turn of its own change.
  defp absorb(st, {:superseded, job}) do
    if job.run == st.loop.id do
      record(st, nil, job.change, "task_gate_superseded", %{
        "task" => job.task,
        "commit" => job.sha
      })
    end

    :ok
  end

  defp absorb(st, {:verdict, %{run: run}, _check}) when run != st.loop.id, do: :ok

  defp absorb(st, {:verdict, job, check}) do
    event = trace(st, job.change, job.task, st.config[:gate], check)
    class = event.data["class"]

    record(st, nil, job.change, "task_verdict", %{
      "task" => job.task,
      "commit" => job.sha,
      "outcome" => event.data["outcome"],
      "class" => class,
      "failing" => check.failing,
      "gate_run" => event.seq
    })

    settle_person_reds(st, job.change, check)

    cond do
      check.passed ->
        Process.put(@gate_seen, Map.delete(Process.get(@gate_seen, %{}), job.change))
        :ok

      check.gaming ->
        Process.put(@gate_gaming, Map.put_new(Process.get(@gate_gaming, %{}), job.change, job))
        :ok

      Map.get(check, :environment) != nil or class == "harness" ->
        rerun_gate(st, job)

      true ->
        for {step, mine} <- Enum.group_by(person_red(check) || [], & &1.step) do
          Inbox.open(st.root, %{
            kind: "person_red",
            addressee: "person",
            change: job.change,
            task: job.task,
            reason: person_reason(step, mine),
            evidence: "openspec/changes/#{job.change}",
            key: "person-red:#{job.change}:#{step}"
          })
        end

        stash_red(job, agent_findings(check.findings))
    end
  end

  defp gate_scope(st, sha) do
    attempt = :rand.uniform(0xFFFFFF) |> Integer.to_string(36) |> String.downcase()
    TaskGate.scope("lagrange-task-gate-#{st.run}-#{String.slice(sha, 0, 12)}-#{attempt}")
  end

  defp rerun_gate(st, job) do
    if job.retries < 1 do
      again = %{job | retries: job.retries + 1, scope: job.scope && gate_scope(st, job.sha)}
      opts = gate_opts(st, job.change, job.task)
      TaskGate.submit(again, fn -> snapshot_check(st, again, opts) end)
    else
      record(st, nil, job.change, "task_gate_dropped", %{"task" => job.task, "commit" => job.sha})
    end

    :ok
  end

  defp stash_red(_job, []), do: :ok

  defp stash_red(job, findings) do
    Process.put(
      @gate_reds,
      Map.update(
        Process.get(@gate_reds, %{}),
        job.change,
        [{job, findings}],
        &(&1 ++ [{job, findings}])
      )
    )

    seen =
      Enum.reduce(findings, Map.get(Process.get(@gate_seen, %{}), job.change, %{}), fn f, acc ->
        Map.update(acc, {f.file, f.message}, 1, &(&1 + 1))
      end)

    Process.put(@gate_seen, Map.put(Process.get(@gate_seen, %{}), job.change, seen))
    :ok
  end

  # `coding-loop/FR-2026`: the hand-off names the task gates of `change`
  # that are still red or still running; the lander proves the change.
  defp task_gates(st, change) do
    if async_gate?(st) do
      Enum.each(TaskGate.arrived(), &absorb(st, &1))
      reds = Map.get(Process.get(@gate_reds, %{}), change, [])

      %{
        "task_gates" => %{
          "red" => for({job, _} <- reds, do: job.task),
          "pending" => for({_, job} <- TaskGate.pending(), job.change == change, do: job.task)
        }
      }
    else
      %{}
    end
  end

  defp stop_task_gate(st) do
    if async_gate?(st) do
      Enum.each(TaskGate.arrived(), &absorb(st, &1))
      pending = for {_, job} <- TaskGate.pending(), do: "#{job.change}:#{job.task}"
      if pending != [], do: record(st, nil, nil, "task_gate_stopped", %{"pending" => pending})
    end

    TaskGate.stop()
    Process.delete(@gate_reds)
    Process.delete(@gate_seen)
    Process.delete(@gate_gaming)
  end

  # `coding-loop/FR-1601`: the gate of a turn that can close its task
  # judges the tick the task commit records; a red recorded on the ticked
  # tree is reused as on the turn's own tree (`coding-loop/FR-526`).
  defp ticked_check(st, task, turn, attempt) do
    ticked = tick_for_gate(st, task, turn)

    try do
      case ticked && reused(st, task, Worktree.snapshot_tree(st.worktree)) do
        nil ->
          run_check(st, task)

        check ->
          reused!(st, task, check, %{"attempt" => attempt})
          check
      end
    after
      untick(ticked)
    end
  end

  # `{path, body}` of `tasks.md` before the tick, which `untick/1` writes
  # back after the gate.
  defp tick_for_gate(st, task, turn) do
    note = valid_note(turn.note)
    path = Tasks.file(st.worktree, task.change)
    closes? = Map.get(st, :mode) != :plan and !task[:repair] and note != nil and !partial?(note)

    with true <- closes?, {:ok, body} <- File.read(path) do
      :ok = Tasks.tick(st.worktree, task.change, task.id)
      {path, body}
    else
      _ -> nil
    end
  end

  defp untick({path, body}), do: File.write!(path, body)
  defp untick(nil), do: :ok

  # coding-loop/FR-2179: every model turn runs from its kind's declaration.
  defp turn(st, a, task) do
    Turn.run(Map.get(a, :kind, Turn.First), seat(st, task), a, task)
  end

  defp seat(st, task) do
    lanes = st.config[:lanes]
    runs = subagent_dir(st.worktree)

    %{
      config: st.config,
      worktree: st.worktree,
      radius: st.radius[st.change],
      session_entry: st.session[:model],
      spent: (st.session || %{})[:spent] || 0,
      soft: st.soft,
      launch_id: "#{task.change}/#{task.id}",
      task_kind: fn -> LaunchWindow.kind(tiered(st, task)) end,
      on_event: &subagent_run(runs, &1),
      record: fn kind, data ->
        record(st, nil, task.change, kind, Map.put(data, "task", task.id))
      end,
      account: fn request, launch -> account_turn(request, st, lanes, launch) end
    }
  end

  defp subagent_dir(worktree) do
    with path when is_binary(path) <- Gatehouse.Events.path(worktree),
         do: Path.join(Path.dirname(path), "agent-runs")
  end

  @subagent_tools ~w(Agent Task)

  @doc """
  Keeps the subagent records of a turn under `dir` from one stream event
  (`observability/FR-040`): a `tool_use` that starts a subagent writes
  `<tool use id>.json` with its session, kind and start, and its
  `tool_result` removes it. A nil `dir` keeps nothing.
  """
  @spec subagent_run(Path.t() | nil, map()) :: :ok
  def subagent_run(nil, _event), do: :ok

  def subagent_run(dir, %{"type" => "assistant", "message" => %{"content" => content}} = event)
      when is_list(content) do
    for %{"type" => "tool_use", "name" => name, "id" => id} = use <- content,
        name in @subagent_tools,
        safe_id?(id) do
      record = %{
        "session" => event["session_id"],
        "kind" => get_in(use, ["input", "subagent_type"]),
        "since" => DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      }

      with :ok <- File.mkdir_p(dir),
           do: File.write(Path.join(dir, id <> ".json"), JSON.encode!(record))
    end

    :ok
  end

  def subagent_run(dir, %{"type" => "user", "message" => %{"content" => content}})
      when is_list(content) do
    for %{"type" => "tool_result", "tool_use_id" => id} <- content,
        safe_id?(id),
        do: File.rm(Path.join(dir, id <> ".json"))

    :ok
  end

  def subagent_run(_dir, _event), do: :ok

  defp safe_id?(id), do: is_binary(id) and Regex.match?(~r/\A[A-Za-z0-9_-]+\z/, id)

  defp phase(loop, name) do
    loop
    |> Ash.Changeset.for_update(:phase, %{phase_at: DateTime.utc_now(), phase: name})
    |> Ash.Changeset.force_change_attribute(:phase, name)
    |> Ash.update!()
  end

  defp account_turn(request, st, lanes, launch) do
    Accounts.turn(
      request,
      fn req ->
        phase(st.loop, :turn)

        try do
          st.agent.turn(req, Agent.opts(st.agent_opts, st.config))
        after
          phase(st.loop, :wait)
        end
      end,
      [
        launch: launch,
        pool: Accounts.pool(st.profile, st.config),
        machine: {HostProfile.turns_dir(st.profile), lanes},
        seats: HostProfile.seats_dir(st.profile),
        waiting: fn ->
          phase(st.loop, :wait)
          source = if Map.has_key?(st.profile.given, :lanes), do: "profile", else: "loop"
          record(st, nil, st.change, "turn_waiting", %{"lanes" => lanes, "source" => source})
        end,
        limit_wait: st.config[:limit_wait],
        load_wait: st.config[:load_wait],
        session_resumes: st.config[:session_resumes],
        root: st.root,
        notify: limit_notify(st, st.change),
        models: entry_models(st.config),
        placement: st.config[:placement],
        switch_after: st.config[:switch_after],
        batch: request[:resume] && (st.session || %{})[:provider]
      ] ++ st.waits
    )
  end

  defp entry_models(config), do: [config[:models], config[:tiers]] |> models_in() |> Enum.uniq()

  defp models_in({:model, model}) when is_binary(model), do: [model]
  defp models_in({_key, value}), do: models_in(value)
  defp models_in(list) when is_list(list), do: Enum.flat_map(list, &models_in/1)
  defp models_in(%{} = map), do: map |> Map.to_list() |> models_in()
  defp models_in(_value), do: []

  defp limit_notify(st, change) do
    fn
      {:picked, event} ->
        record(st, nil, change, "provider_pick", event)

      {:deferred, account, id, reset, reason} ->
        record(st, nil, change, "launch_deferred", %{
          "account" => account,
          "launch" => id,
          "until" => DateTime.to_iso8601(reset),
          "reason" => reason
        })

      {:ran_out, :turn_slot, ms} ->
        record(st, nil, change, "wait_ran_out", %{"on" => "turn_slot", "waited_ms" => ms})

      {:ran_out, :load, ms} ->
        record(st, nil, change, "wait_ran_out", %{"on" => "load", "waited_ms" => ms})

      {:load_waiting, reason} ->
        phase(st.loop, :wait)
        record(st, nil, change, "turn_waiting", %{"source" => "load", "reason" => reason})

      {:waiting, at} ->
        phase(st.loop, :wait)
        record(st, nil, change, "turn_waiting", %{"limit_until" => DateTime.to_iso8601(at)})

      {:held, account, kind, until, _text} ->
        at = DateTime.to_iso8601(until)
        reason = "#{kind} refused on #{account}; coder turns resume at #{at}"
        family = account |> String.split("@", parts: 2) |> Enum.at(1)

        record(
          st,
          nil,
          change,
          "limit_hold",
          Map.merge(
            %{"kind" => Atom.to_string(kind), "until" => at},
            if(family, do: %{"family" => family}, else: %{})
          )
        )

        Inbox.open(st.root, %{
          kind: "notice",
          addressee: "orchestrator",
          change: change,
          reason: reason,
          key: "limit:#{account}:#{at}"
        })

      {:not_signed_in, name, until} ->
        at = DateTime.to_iso8601(until)
        record(st, nil, change, "limit_hold", %{"kind" => "not_signed_in", "until" => at})

        Inbox.open(st.root, %{
          kind: "notice",
          addressee: "orchestrator",
          change: change,
          reason:
            "the agent CLI account #{name} is not signed in; its turns move to the " <>
              "other accounts until #{at}",
          key: "signin:#{name}:#{at}"
        })

      {:none_signed_in, names, text} ->
        record(st, nil, change, "limit_hold", %{"kind" => "none_signed_in"})

        Inbox.open(st.root, %{
          kind: "notice",
          addressee: "orchestrator",
          change: change,
          reason: text,
          key: "signin-none:#{Enum.join(names, ",")}"
        })

      {:no_egress, text, until} ->
        at = DateTime.to_iso8601(until)
        record(st, nil, change, "limit_hold", %{"kind" => "no_egress", "until" => at})
        no_egress_alert(st.root, change, text <> "; coder turns on this host resume at " <> at)

      {:fault, text} ->
        Inbox.open(st.root, %{
          kind: "notice",
          addressee: "orchestrator",
          change: change,
          reason: "usage limit refusal repeated past its reset: #{text}",
          key: "limit-fault:#{change}"
        })
    end
  end

  # A turn edited when it called an edit tool or moved the tree from
  # `before`: a coder that writes files through Bash calls no edit tool
  # (`coding-loop/FR-526`).
  defp edited(figures, st, before),
    do: %{figures | edited: figures.edited or Worktree.snapshot_tree(st.worktree) != before}

  defp record_turn(st, run, task, a, turn, figures) do
    entry = Map.get(turn, :entry) || st.session.model

    record(
      st,
      run,
      task.change,
      "turn",
      %{
        "task" => task.id,
        "kind" => Atom.to_string(Map.get(turn, :kind) || Turn.First.name()),
        "role" => Atom.to_string(a.role),
        "radius" => Atom.to_string(st.radius[task.change]),
        "model" => get_in(turn, [:launch, :model]) || entry[:model],
        "briefed_model" => entry[:model],
        "account" => Map.get(turn, :account),
        "provider" => Map.get(turn, :provider),
        "task_kind" =>
          Atom.to_string(get_in(turn, [:launch, :kind]) || LaunchWindow.kind(tiered(st, task))),
        "tier" => Map.get_lazy(st.session, :tier, fn -> tier_of(st, task) end),
        "start_tier" => get_in(task, [:markers, "tier"]),
        "effort" => entry[:effort],
        "session" => turn.session_id,
        "arm" => Map.get(st.session, :arm),
        "ahead_of" => Map.get(st, :ahead),
        "new_session" => is_nil(a.resume),
        "input" => figures.input,
        "cache_creation" => figures.cache_creation,
        "cache_write_5m" => figures.cache_write_5m,
        "cache_write_1h" => figures.cache_write_1h,
        "cache_read" => figures.cache_read,
        "output" => figures.output,
        "weighted" => figures.weighted,
        "calls" => figures.calls,
        "first_read" => figures.first_read,
        "first_write" => figures.first_write,
        "readings" => figures.readings,
        "turn_peak" => figures.peak,
        "start_context" => figures.start_context,
        "peak" => st.session.peak,
        "spent" => st.session[:spent],
        "budget" => st.config[:session_tokens],
        "cost_usd" => figures.cost_usd,
        "cost" => figures.cost,
        "cost_unpriced_tokens" => figures.cost_unpriced_tokens,
        "cost_gap" => figures.cost_gap,
        "scout_calls" => figures.scout_calls,
        "scout_input" => figures.scout_input,
        "scout_cache_creation" => figures.scout_cache_creation,
        "scout_cache_write_5m" => figures.scout_cache_write_5m,
        "scout_cache_write_1h" => figures.scout_cache_write_1h,
        "scout_cache_read" => figures.scout_cache_read,
        "scout_output" => figures.scout_output,
        "scout_weighted" => figures.scout_weighted,
        "scout_over_100k" => figures.scout_over_100k,
        "wall_ms" => turn.wall_ms,
        "tool_calls" => figures.tool_calls,
        "tool_messages" => figures.tool_messages,
        "tool_wait_ms" => figures.tool_wait_ms,
        "refused_waits" => figures.refused_waits,
        "polls" => figures.polls,
        "before_first_edit" => figures.before_first_edit,
        "before_first_edit_raw" => figures.before_first_edit_raw,
        "idle_capped" => Map.get(turn, :idle_capped, false),
        "edited" => figures.edited,
        "tree" => Map.get(turn, :tree),
        "note" => note_line(turn[:note]),
        "first_edit_round" => figures.first_edit_round,
        "compacted" => figures.compacted,
        "usage_reported" => figures.usage_reported,
        "halted" => turn.halted
      }
      |> Map.merge(subject_record(turn))
    )
  end

  # The subjects of `coding-loop/FR-2182` a kind declared, and their answers, on the turn event.
  defp subject_record(%{subjects: %{subjects: subjects, answers: answers}}) do
    %{
      "subjects" => Enum.map(subjects, &Map.new(&1, fn {k, v} -> {Atom.to_string(k), v} end)),
      "answers" => answers
    }
  end

  defp subject_record(_turn), do: %{}

  # `coding-loop/FR-10242`: a test template that does not build alerts the orchestrator at once,
  # one item per migration.
  defp template_alert(st, task, check, note) do
    b = Blocked.read(note) || %{}

    text =
      [b[:text], b[:evidence] | Enum.map(Map.get(check, :findings, []), & &1.message)]
      |> Enum.reject(&is_nil/1)
      |> Enum.join("\n")

    if migration = Blocked.template_red(text),
      do:
        Inbox.alert(st.root, st.config, %{
          kind: "alert",
          addressee: "orchestrator",
          change: task.change,
          task: task.id,
          key: "template_red:" <> migration,
          reason:
            "the test template does not build at #{migration}; every run on its seats is red " <>
              "until the migration is fixed on the base",
          data: %{"migration" => migration, "evidence" => String.slice(text, 0, 2000)}
        })
  end

  @retried [:harness, :slot, :not_ready, :build_race]
  @retries 2

  defp judge(st, run, task, a, turn, figures, check, before) do
    note = valid_note(turn.note)
    template_alert(st, task, check, note)
    rule = Blocked.check(Blocked.read(note), st.worktree, task.change)
    # `coding-loop/FR-10017`: a kind refused once is gated the second time, never asked.
    rule = if refused_again?(rule, a), do: :gate, else: rule
    note = if rule == :gate, do: Map.delete(note, "blocked"), else: note
    soft = round(st.config[:session_tokens] * st.config[:soft_share])
    overflow = overflow(turn, figures, note, soft)
    scr = scrs(st.worktree, task.change) -- a.scrs

    # `coding-loop/FR-10025`: a turn that edited nothing has gamed nothing.
    cond do
      check.gaming and figures.edited ->
        record(st, run, task.change, "verdict", %{
          "task" => task.id,
          "verdict" => "refused",
          "reason" => "gaming"
        })

        Ash.update!(run, %{ask: "refused for gaming: #{Enum.join(check.failing, ", ")}"},
          action: :refuse
        )

        {%{st | session: nil}, :refused}

      Map.get(check, :environment) in @retried and Map.get(a, :retries, 0) < @retries ->
        retry_check(st, run, task, a, turn, figures, check, before)

      kind = Map.get(check, :environment) ->
        {st, outcome} =
          park(
            st,
            run,
            task,
            machine(kind, check) <> by_cause(kind, check, a),
            %{"environment" => to_string(kind)}
          )

        {machine_parked(st, task, kind), outcome}

      Map.get(check, :class) == "harness" ->
        harness_red(st, run, task, a, turn, figures, check, before)

      findings = person_red(check) ->
        person_park(st, run, task, findings)

      files = main_red(st, check) ->
        park(
          st,
          run,
          task,
          "main is red outside this task's diff in #{Enum.join(files, ", ")}; " <>
            "the loop repairs main and resumes this task once main's static steps are green",
          %{"red_main" => files}
        )

      scr != [] ->
        file = hd(scr)

        park(
          st,
          run,
          task,
          "change request filed: #{file}; answer with mix lagrange.loop answer",
          %{"scr" => file}
        )

      refused = Blocked.contract_ask(Blocked.read(note), st.worktree, task.change) ->
        ask_refused(st, run, task, a, note, refused)

      match?({:decide, _}, rule) ->
        decide_resume(st, run, task, a, note, elem(rule, 1))

      match?({:resume, _}, rule) ->
        blocked_resume(st, run, task, a, note, elem(rule, 1))

      match?({:ask, _}, rule) ->
        blocked_resume(
          st,
          run,
          task,
          Map.put(a, :blocked_rule, elem(rule, 1)),
          note,
          elem(rule, 1)
        )

      line = overflow == nil and note != nil and settled_line(st, run, task, note, a) ->
        settled_resume(st, run, task, a, {figures, note, soft}, line)

      overflow == nil and note != nil and (partial?(note) or Blocked.read(note) != nil) ->
        stopped(st, run, task, figures, note, soft)

      overflow && !(note && not partial?(note) && check.passed) ->
        overflowed(st, run, task, a, {overflow, figures}, note, check)

      follow = check.passed and note != nil and follow(st, task, a, note) ->
        attempt(st, run, task, follow)

      check.passed and note != nil ->
        close(st, run, task, {a, turn, figures, before}, note, overflow)

      true ->
        findings =
          if check.passed,
            do: [
              %{
                step: "closing_note",
                file: nil,
                line: nil,
                message: "the turn ended without a valid closing note",
                fix: "end the turn with the closing note the schema asks for"
              }
            ],
            else: agent_findings(check.findings)

        ladder(st, run, task, a, turn, findings, check, before)
    end
  end

  defp valid_note(%{"done" => d, "fragile" => f, "next" => n} = note)
       when is_binary(d) and is_binary(f) and is_binary(n),
       do: note

  defp valid_note(_), do: nil

  defp partial?(note), do: note["partial"] == true

  defp overflow(turn, figures, note, soft) do
    cond do
      turn.halted and turn[:halt] == :total -> "total"
      turn.halted and turn[:halt] == :rounds -> "rounds"
      turn.halted -> "hard"
      note && partial?(note) && turn[:idle_capped] -> "rounds"
      note && partial?(note) && figures.peak >= soft -> "soft"
      figures.compacted -> "compacted"
      true -> nil
    end
  end

  defp ladder(st, run, task, a, turn, findings, check, before) do
    failures =
      Enum.reduce(findings, a.failures, fn f, acc ->
        Map.update(acc, {f.file, f.message}, 1, &(&1 + 1))
      end)

    a = %{a | failures: failures}
    moved? = Worktree.snapshot_tree(st.worktree) != before
    thrice = Enum.find(failures, fn {_k, n} -> n >= 3 end)
    from = tier_of(st, task)
    record(st, run, task.change, "check_failed", %{"task" => task.id, "tier" => from})
    to = tier_of(st, task)

    cond do
      not moved? ->
        stall(st, run, task, "the turn moved no line" <> cited(check))

      thrice && removed_on_base?(st, elem(elem(thrice, 0), 0)) ->
        park(
          st,
          run,
          task,
          "one finding failed three times: #{inspect(elem(thrice, 0))}, on a file the base removed" <>
            cited(check),
          %{}
        )

      thrice ->
        stall(
          st,
          run,
          task,
          "one finding failed three times: #{inspect(elem(thrice, 0))}" <> cited(check)
        )

      to != from ->
        escalate(st, run, task, a, findings, from, to)

      a.repairs < st.config[:repairs] ->
        repair(st, run, task, a, turn, findings)

      not a.restarted ->
        restart(st, run, task, a, findings, check)

      true ->
        park(
          st,
          run,
          task,
          "the check failed after #{a.repairs} repairs and the restart" <> cited(check),
          %{}
        )
    end
  end

  # coding-loop/FR-10146: a finding's file the worktree's fork point holds and its base no longer does: the base
  # removed it, so the finding is the branch's age, not the turn's work.
  defp removed_on_base?(%{worktree: wt, base: base}, file)
       when is_binary(wt) and is_binary(base) and is_binary(file) do
    with {:ok, fork} <- Git.run(wt, ["merge-base", "HEAD", base]),
         {:ok, _} <- Git.run(wt, ["cat-file", "-e", String.trim(fork) <> ":" <> file]) do
      match?({:error, _}, Git.run(wt, ["cat-file", "-e", base <> ":" <> file]))
    else
      _ -> false
    end
  end

  defp removed_on_base?(_st, _file), do: false

  @follows 3

  # coding-loop/FR-2179: a passing turn whose kind names a next kind starts that kind's turn in
  # a fresh session before the task ticks, at most `@follows` times a task.
  defp follow(st, task, a, note) do
    kind = Map.get(a, :kind, Turn.First)
    follows = Map.get(a, :follows, 0)

    with true <- follows < @follows,
         next when next != nil <- Turn.Registry.follow(st.config, kind, :pass, a.ctx) do
      prompt = next.prompt(task, %{ctx: a.ctx, note: note})
      Map.merge(a, %{kind: next, prompt: prompt, resume: nil, follows: follows + 1, fresh: nil})
    else
      _ -> nil
    end
  end

  defp cited(check), do: if(check[:log], do: " (log: #{check.log})", else: "")

  defp repair(st, run, task, a, turn, findings) do
    record(st, run, task.change, "repair", %{"task" => task.id, "round" => a.repairs + 1})
    fields = Prompt.fields(st.worktree, task, st.config, st.session.model, st.session.peak)

    attempt(st, run, task, %{
      a
      | prompt: Turn.Repair.prompt(task, %{fields: fields, findings: findings, last: turn.text}),
        resume: st.session.id,
        repairs: a.repairs + 1,
        kind: Turn.Repair
    })
  end

  # After two failed checks on its tier a task runs one tier up, in a session of its own
  # (`coding-loop/FR-2157`, `coding-loop/FR-1952`); the record names both models.
  defp escalate(st, run, task, a, findings, from, to) do
    entry = coder_entry(st, task)

    record(st, run, task.change, "repair", %{
      "task" => task.id,
      "round" => a.repairs + 1,
      "model" => entry[:model],
      "from_model" => st.session.model[:model],
      "tier" => to,
      "from_tier" => from
    })

    session = %{
      id: nil,
      model: entry,
      batch: Batch.new(task, entry[:model], :line),
      peak: 0,
      sizes: [],
      ended: "the task moved one tier up",
      tier: to
    }

    st = %{st | session: session}
    ctx = %{a.ctx | fixed: Prompt.fields(st.worktree, task, st.config, entry, 0)}
    failing = findings |> Enum.map(& &1.step) |> Enum.uniq()

    failure = %{findings: findings, files: Git.changed(st.worktree), failing: failing}

    attempt(st, run, task, %{
      a
      | prompt: Turn.Escalate.prompt(task, %{ctx: ctx, failure: failure}),
        resume: nil,
        repairs: a.repairs + 1,
        role: :coder,
        kind: Turn.Escalate
    })
  end

  defp restart(st, run, task, a, findings, check) do
    entry = Turn.entry(Turn.Restart, seat(st, task), task)
    record(st, run, task.change, "restart", %{"task" => task.id, "model" => entry[:model]})
    files = Git.changed(st.worktree)

    session = %{
      id: nil,
      model: entry,
      batch: Batch.new(task, entry[:model], :line),
      peak: 0,
      sizes: [],
      ended: "the restart ran"
    }

    st = %{st | session: session}
    ctx = %{a.ctx | fixed: Prompt.fields(st.worktree, task, st.config, entry, 0)}
    failure = %{findings: findings, files: files, failing: check.failing}
    prompt = Turn.Restart.prompt(task, %{ctx: ctx, failure: failure})
    a = %{a | prompt: prompt, resume: nil, role: :fallback, restarted: true}
    attempt(st, run, task, Map.put(a, :kind, Turn.Restart))
  end

  # `coding-loop/FR-476`: the stall keeps the base commit its branch held
  # and the change's tree there, so the watch starts it again once the base
  # moved past it.
  defp stall(st, run, task, reason) do
    fork = Git.fork_point(st.worktree, st.base)
    base = Git.commit(st.worktree, fork) || fork

    record(st, run, task.change, "verdict", %{
      "task" => task.id,
      "verdict" => "stalled",
      "reason" => reason,
      "base" => base,
      "tree" => Git.tree(st.worktree, base, task.change)
    })

    {:ok, _} = keep(st, run, task)
    Ash.update!(run, %{ask: reason}, action: :stall)
    {%{st | session: nil}, :stalled}
  end

  defp machine(:heavy_run, check), do: seat_ask(Map.get(check, :gate) || "task")

  defp machine(:load_red, %{load_over_s: seconds}),
    do:
      "load-red: the gate's timeouts alone failed while the host's load stayed over its budget for #{seconds} s, " <>
        "not a fault of the diff; answer with mix lagrange.loop answer once the load is under it, and the gate runs again"

  defp machine(:load_red, _check),
    do:
      "load-red: the gate's timeouts alone failed twice while the host ran over its budget, not a fault of the diff; " <>
        "answer with mix lagrange.loop answer once the host's load is under its budget, and the gate runs again"

  defp machine(kind, check) when kind in [:harness, :slot],
    do:
      "the gate failed and named no step, a harness fault (harness): its log #{check[:log]}, " <>
        "its last lines:\n#{check[:tail]}\nfix the harness, then answer with mix lagrange.loop answer"

  # `coding-loop/FR-803`: the stop, not the lines a dying run printed after it.
  defp machine(:wall_time, %{stop: stop} = check) do
    wall = stop.wall || div(Map.get(check, :duration_ms) || 0, 1000)
    [%{message: result} | _] = check.findings

    "the gate was stopped at its wall time of #{wall} s: it printed its test result after " <>
      "#{stop.tests || "an unknown number of"} s, the route had predicted " <>
      "#{stop.route || "nothing"}, and the result before the stop reads: #{result}; its log " <>
      "#{check[:log]}; running it again unchanged meets the same wall: raise the wall, cut what " <>
      "the gate runs or fix the failures, then answer with mix lagrange.loop answer"
  end

  defp machine(kind, %{fix: fix}),
    do: "the machine failed the gate (#{kind}): #{fix}; then answer with mix lagrange.loop answer"

  defp machine(kind, _check),
    do:
      "the machine failed the gate (#{kind}); free it, then answer with mix lagrange.loop answer"

  # `coding-loop/FR-1943`: a harness red is checked again, on the seat the
  # route picks and after the refetch for a worktree that is not ready, before
  # the turn is judged.
  defp retry_check(st, run, task, a, turn, figures, check, before) do
    tries = Map.get(a, :retries, 0) + 1
    retry_fault(st, run, task, check.environment, tries, check[:log])
    check = ticked_check(st, task, turn, length(a.turns))

    record(
      st,
      run,
      task.change,
      "check",
      check_data(check) |> Map.put("attempt", length(a.turns))
    )

    judge(
      %{st | last_check: check},
      run,
      task,
      Map.put(a, :retries, tries),
      turn,
      figures,
      check,
      before
    )
  end

  # One rule for a turn's check and the runner's commit (`coding-loop/FR-12243`).
  defp retry_fault(st, run, task, kind, tries, log) do
    data = %{
      "task" => task.id,
      "try" => tries,
      "environment" => to_string(kind),
      "log" => log
    }

    record(st, run, task.change, "harness_retry", data)
    AskStream.rule_answered(run, "harness_retry", data)
    heal(st)
    if kind in [:not_ready, :slot] and st[:refetch], do: st.refetch.(st.worktree)
  end

  # `coding-loop/FR-1926`: a red the gate classed `harness` reaches no coder
  # turn. It runs once more on the same tree once its cause can have cleared;
  # a second harness red on that tree parks the task with its cause and one
  # alert to the orchestrator naming both logs, unless its cause is only a
  # pattern in the log and it repeats the first red's agent-owned findings:
  # that red is the agent's and goes to the repair prompt.
  defp harness_red(st, run, task, a, turn, figures, check, before) do
    cause = check.cause || "unknown"
    tree = Map.get(check, :tree)

    case Map.get(a, :harness) do
      %{tree: ^tree, log: first} = prior ->
        if GateClass.named?(cause) and owned_repeat?(prior, check) do
          record(st, run, task.change, "harness_owned", %{
            "task" => task.id,
            "cause" => cause,
            "logs" => Enum.reject([first, check[:log]], &is_nil/1)
          })

          a = Map.delete(a, :harness)
          judge(st, run, task, a, turn, figures, Map.put(check, :class, "lint"), before)
        else
          harness_park(st, run, task, cause, [first, check[:log]])
        end

      _none ->
        data = %{
          "task" => task.id,
          "try" => 1,
          "class" => "harness",
          "cause" => cause,
          "log" => check[:log]
        }

        record(st, run, task.change, "harness_retry", data)
        AskStream.rule_answered(run, "harness_retry", data)
        heal(st)
        clear(st, cause)
        again = ticked_check(st, task, turn, length(a.turns))

        record(
          st,
          run,
          task.change,
          "check",
          check_data(again) |> Map.put("attempt", length(a.turns))
        )

        a = Map.put(a, :harness, %{tree: tree, log: check[:log], findings: owned(check)})
        judge(%{st | last_check: again}, run, task, a, turn, figures, again, before)
    end
  end

  defp owned_repeat?(prior, check) do
    findings = owned(check)
    findings != nil and findings == Map.get(prior, :findings)
  end

  defp owned(%{findings: [_ | _] = findings}) do
    if Enum.all?(findings, &(Map.get(&1, :owner, :agent) == :agent)),
      do: findings |> Enum.map(&Map.take(&1, [:step, :file, :line, :message])) |> Enum.sort()
  end

  defp owned(_check), do: nil

  defp clear(st, cause) when cause in ["load-timeouts", "admission"],
    do: under_budget(st, Map.get(st, :waits, []))

  defp clear(st, "cold-build"), do: if(st[:refetch], do: st.refetch.(st.worktree))
  defp clear(_st, _cause), do: :ok

  defp harness_park(st, run, task, cause, logs) do
    logs = Enum.reject(logs, &is_nil/1)

    reason =
      "harness:#{cause}: the gate failed twice on the same tree for a cause outside the diff " <>
        "(#{cause}); logs: #{Enum.join(logs, ", ")}; fix the host, then answer with mix lagrange.loop answer"

    Inbox.alert(st.root, st.config, %{
      kind: "alert",
      addressee: "orchestrator",
      change: task.change,
      task: task.id,
      key: "harness:#{task.change}:#{task.id}:#{cause}",
      reason: reason,
      data: %{"cause" => cause, "logs" => logs}
    })

    park(st, run, task, reason, %{"environment" => "harness", "cause" => cause})
  end

  @causes [
    deps_lock: ~r/match mix\.lock/,
    missing_module:
      ~r/module \S+ is not available|could not load module|is not loaded and could not be found/,
    db_42P07: ~r/42P07|relation "[^"]+" already exists/,
    timeout: ~r/time(d)? ?out/i
  ]

  # One cause per harness red past its retries: the ask's tail names it, so
  # its runs are one cause of `Lagrange.Loop.Causes` and one inbox item.
  defp by_cause(kind, check, a) when kind in @retried do
    said = "#{check[:fix]}\n#{check[:tail]}"

    cause =
      Enum.find_value(@causes, fn {name, re} -> if said =~ re, do: name end) ||
        if(check[:seat], do: :seat, else: kind)

    "; retried #{Map.get(a, :retries, 0)} times; cause: #{cause}; answer every run of it with " <>
      "mix lagrange.loop answer --cause ID (mix lagrange.loop inbox names it)"
  end

  defp by_cause(_kind, _check, _a), do: ""

  # ⚠️ A wall time can come from the diff and a harness fault ran its gate again; any other
  # machine park ends the run.
  defp machine_parked(st, _task, kind) when kind in [:wall_time, :harness, :slot], do: st
  defp machine_parked(st, task, kind), do: Map.put(st, :machine_park, {task, kind})

  defp park(st, run, task, ask, data) do
    {:ok, ref} = keep(st, run, task)
    park_kept(st, run, task, ask, ref, data)
  end

  defp keep(st, run, task) do
    ref = ref(run, task)
    {:ok, _} = Worktree.keep(st.worktree, ref)
    {:ok, ref}
  end

  defp ref(run, task), do: "refs/loop/#{String.slice(run.id, 0, 8)}/#{task.id}"

  defp close(st, run, task, {a, turn, figures, before}, note, overflow) do
    plan? = Map.get(st, :mode) == :plan
    checked = Worktree.snapshot_tree(st.worktree)
    untick = if plan? or task[:repair], do: fn -> :ok end, else: tick(st, task)

    kind =
      cond do
        plan? -> "plan"
        task[:repair] -> "repair"
        true -> "task"
      end

    # `subject:` is a person's answer to a refused commit whose tree changed since.
    commit = fn ->
      close_commit(st.worktree, kind, task,
        note: note["subject"],
        subject: Map.get(st, :subject),
        env: if(guarded?(st), do: [{"GATEHOUSE_IN_HOOK", "1"}], else: [])
      )
    end

    # `coding-loop/FR-826`: a hook red that names an agent's step is judged as a red check is.
    resume = fn red ->
      judge(st, run, task, %{a | first_pass: false}, turn, figures, red, before)
    end

    data = %{"note" => note, "checked_tree" => checked}

    case commit_or_park(st, run, task, {kind, commit, data}, %{untick: untick, resume: resume}) do
      {:ok, sha, dropped} ->
        if async_gate?(st), do: submit_gate(st, task, sha)
        trees = trees(st, checked, sha <> "^{tree}")
        closed(st, run, task, a, note, {overflow, sha, dropped, trees}, plan?)

      {:parked, parked} ->
        parked
    end
  end

  # Ticks `task`; a function that puts `tasks.md` back as the turn left it.
  defp tick(st, task) do
    path = Tasks.file(st.worktree, task.change)
    was = File.read!(path)
    :ok = tick_up(st.worktree, task.change, task.id)
    fn -> File.write!(path, was) end
  end

  # `coding-loop/FR-827`: the tree the passing check ran on, the tree the
  # runner committed or tried to, and the paths that differ between them.
  defp trees(_st, nil, _commit), do: %{}

  defp trees(st, checked, commit) do
    commit = Git.run!(st.worktree, ["rev-parse", commit])
    trees = %{"checked_tree" => checked, "commit_tree" => commit}

    if checked == commit,
      do: trees,
      else: Map.put(trees, "differs", Worktree.differing(st.worktree, checked, commit))
  end

  # The commit that closes `task` as `kind`; `opts` the given subjects of
  # `Lagrange.Loop.Worktree.commit_task/4`, a `subject:` the message of a
  # plan or repair commit.
  defp close_commit(wt, "plan", task, opts),
    do: Worktree.commit(wt, opts[:subject] || "#{task.change}: plan")

  defp close_commit(wt, "repair", task, opts),
    do:
      Worktree.commit(
        wt,
        opts[:subject] || "#{task.change}: repair #{task[:repair]}",
        opts[:env] || []
      )

  defp close_commit(wt, "task", task, opts),
    do: Worktree.commit_task(wt, task.change, task.id, opts)

  # `coding-loop/FR-606`: a commit of the runner's that the repository's hook
  # refuses keeps the worktree's tree under the run's ref (unless `ref:` in
  # `data` names the ref that already holds it) and parks the run with the
  # hook's reason; `{:ok, sha, dropped}` or `{:parked, {st, :waiting}}`.
  # A refusal is judged by its cause first (`coding-loop/FR-826`): `back`
  # holds `:resume` where a turn can go on with the hook's findings, and
  # `:untick`, which takes the runner's tick back for it.
  defp commit_or_park(st, run, task, {kind, commit, data}, back \\ %{}) do
    with {:error, reason} <- committed(st, run, task, commit),
         {:error, reason, merge} <- merged_commit(st, run, task, {commit, data}, reason) do
      {ref, data} = Map.pop(data, "ref")
      back = if merge == %{}, do: back, else: Map.delete(back, :resume)

      {:parked, refused(st, run, task, {kind, reason, ref}, Map.merge(data, merge), back)}
    else
      {:ok, sha} -> {:ok, sha, []}
      {:ok, sha, dropped} -> {:ok, sha, dropped}
    end
  end

  # `coding-loop/FR-1627`: a refused commit of a run whose base moved since its
  # fork merges the base under the kept diff and commits once more, recorded as
  # the rule answer `base_merged_commit`. A conflict or a second refusal comes
  # back with what the merge tried; a base that has not moved, a refusal of the
  # machine's, a tree another ref holds or `refused_commit_rule: false` comes
  # back as it was.
  defp merged_commit(st, run, task, {commit, data}, reason) do
    base = Map.get(st, :brings) || st.base
    first = refusal(reason)

    with true <- st.config[:refused_commit_rule] != false and not Map.has_key?(data, "ref"),
         false <- match?({:machine, _, _}, cause(first)),
         {:moved, from, to} <- base_moved(st.worktree, base) do
      merge_and_commit(st, run, task, commit, {first, base, from, to})
    else
      _ -> {:error, reason, %{}}
    end
  end

  defp base_moved(wt, base) do
    ref =
      case Git.base_ref(wt, base) do
        {:ok, ref} -> ref
        {:error, _tried} -> base
      end

    to = Git.commit(wt, ref)

    cond do
      is_nil(to) or Git.commit(wt, "MERGE_HEAD") != nil ->
        :current

      match?({:ok, _}, Git.run(wt, ["merge-base", "--is-ancestor", to, "HEAD"])) ->
        :current

      true ->
        from = Git.fork_point(wt, base)
        {:moved, Git.commit(wt, from) || from, to}
    end
  end

  defp merge_and_commit(st, run, task, commit, {first, base, from, to}) do
    wt = st.worktree
    head = Git.run!(wt, ["rev-parse", "HEAD"])
    kept = ref(run, task) <> "-merge"
    {:ok, _} = Worktree.keep(wt, kept)
    tried = %{"first_refusal" => first, "base_from" => from, "base_to" => to}

    with {:ok, _} <- Git.run(wt, ["merge", "-q", "--no-edit", base], env: Git.runner_env()),
         :ok <- Worktree.restore(wt, kept) do
      case committed(st, run, task, commit) do
        {:error, second} ->
          {:error, second, Map.put(tried, "merged", Git.run!(wt, ["rev-parse", "HEAD"]))}

        ok ->
          data = %{
            "task" => task.id,
            "rule" => "base_merged_commit",
            "base" => base,
            "from" => from,
            "to" => to,
            "refusal" => first,
            "commit" => elem(ok, 1)
          }

          record(st, run, task.change, "rule_answered", data)
          AskStream.rule_answered(run, "base_merged_commit", Map.delete(data, "rule"))
          ok
      end
    else
      {:error, failed} ->
        paths = unmerged(wt)
        unmerge(wt, head, kept)
        conflict = if paths == [], do: %{"merge_failed" => one_line(failed)}, else: %{}
        {:error, first, tried |> Map.put("conflicts", paths) |> Map.merge(conflict)}
    end
  end

  # Back to `head` with the kept diff on it, as before the merge.
  defp unmerge(wt, head, kept) do
    _ = Git.run(wt, ["merge", "--abort"])
    _ = Git.run(wt, ["cherry-pick", "--quit"])
    Git.run!(wt, ["reset", "-q", "--hard", head])
    Git.run!(wt, ["clean", "-q", "-fd"])
    :ok = Worktree.restore(wt, kept)
  end

  @lock_wait :timer.seconds(30)
  @unstaged ~r/nothing is staged/
  @locked ~r/Unable to create '([^']*index\.lock)': File exists/
  # `coding-loop/FR-745`'s stale slot build; its refusal keeps the FR-606 ask.
  @stale_build ~r/redefining module/
  # `testing/FR-1344`: the hook's gate exited 0 and recorded no green verdict.
  @no_verdict ~r/exited 0 but recorded no green verdict/

  # `coding-loop/FR-826`: a commit that found the index locked is made once
  # more. `coding-loop/FR-1942`: one that found nothing staged on a clean
  # worktree whose HEAD already ticks the task closes it on HEAD, its rule
  # answer the notice. One the machine refused is made again under the turn's
  # check's rule (`coding-loop/FR-12243`).
  defp committed(st, run, task, commit, tries \\ 0) do
    with {:error, reason} = failed <- commit.() do
      fault = cause(refusal(reason))

      cond do
        locked(refusal(reason)) ->
          Keyword.get(st[:waits] || [], :sleep, &Process.sleep/1).(@lock_wait)
          commit.()

        match?({:machine, kind, _} when kind in @retried, fault) and tries < @retries ->
          {:machine, kind, red} = fault
          retry_fault(st, run, task, kind, tries + 1, red.log)
          committed(st, run, task, commit, tries + 1)

        refusal(reason) =~ @unstaged and committed?(st.worktree, task) ->
          head = Git.run!(st.worktree, ["rev-parse", "HEAD"])
          data = %{"task" => task.id, "rule" => "committed", "commit" => head}
          record(st, run, task.change, "rule_answered", data)
          AskStream.rule_answered(run, "committed", Map.delete(data, "rule"))
          {:ok, head}

        true ->
          failed
      end
    end
  end

  defp committed?(wt, task),
    do:
      Git.changed(wt) == [] and
        Enum.any?(Tasks.all(wt, task.change), &(&1.id == task.id and &1.box == :ticked))

  defp locked(output) do
    with [_, lock] <- Regex.run(@locked, output), do: lock
  end

  # `coding-loop/FR-826`: what refused the commit that printed `output`: the
  # machine, a step (a person's or an agent's), or the hook itself.
  defp cause(output) do
    red = output |> said() |> Gate.parse(1) |> Map.put(:log, "the commit hook's output")
    kind = red.environment

    cond do
      lock = locked(output) -> {:machine, :git_lock, %{fix: "another git process holds #{lock}"}}
      output =~ @no_verdict -> {:machine, :harness, Map.put(red, :tail, tail(output))}
      output =~ @stale_build or kind == :harness -> :hook
      kind == :seat_output -> {:machine, :harness, red}
      kind != nil -> {:machine, kind, red}
      findings = person_red(red) -> {:person, findings}
      red.findings != [] -> {:step, red}
      true -> :hook
    end
  end

  defp tail(output),
    do: output |> said() |> String.split("\n", trim: true) |> Enum.take(-8) |> Enum.join("\n")

  # What git and the hook printed, without the words `TaskCommit` puts round it.
  defp said(output) do
    output
    |> String.replace(~r/\Agit commit [^\n]*?: /, "")
    |> String.replace(~r/; if the commit-msg hook refused the subject, give another [^\n]*\z/, "")
  end

  @hook_noise ~r/^\s*(==> |Compiling \d|Generated \S+ app|warning: |\d*\s*│|└─)/u

  defp refused(st, run, task, {kind, reason, ref}, data, back \\ %{}) do
    output = refusal(reason)
    fork = Git.fork_point(st.worktree, st.base)
    {checked, data} = Map.pop(data, "checked_tree")

    data =
      data
      |> Map.merge(%{
        "commit_refused" => true,
        "commit" => kind,
        "reason" => output,
        "base" => Git.commit(st.worktree, fork) || fork
      })
      |> Map.merge(trees(st, checked, Worktree.snapshot_tree(st.worktree)))

    case {cause(output), back} do
      {{:step, red}, %{resume: resume}} ->
        record(st, run, task.change, "commit_refused", Map.put(data, "task", task.id))
        Map.get(back, :untick, fn -> :ok end).()
        resume.(red)

      {{:person, findings}, _back} ->
        {ref, data} = kept_refusal(st, run, task, ref, data)
        person_park(st, run, task, findings, {ref, data})

      {{:machine, env, red}, _back} ->
        {ref, data} = kept_refusal(st, run, task, ref, data)
        data = Map.put(data, "environment", to_string(env))
        ask = machine(env, red) <> by_cause(env, red, %{retries: @retries})
        park_kept(st, run, task, ask, ref, data)

      {_hook, _back} ->
        {ref, data} = kept_refusal(st, run, task, ref, data)
        ask = refusal_ask(kind, task, output, ref) <> merge_note(data)
        park_kept(st, run, task, ask, ref, data)
    end
  end

  # The refused tree under the run's ref, unless `ref` already holds it.
  defp kept_refusal(st, run, task, ref, data) do
    ref =
      if ref do
        :ok = Worktree.clear(st.worktree)
        ref
      else
        {:ok, ref} = keep(st, run, task)
        ref
      end

    {ref, Map.put(data, "tree", Git.run!(st.worktree, ["rev-parse", ref <> "^{tree}"]))}
  end

  defp refusal_ask(kind, task, output, ref) do
    "the repository's hook refused the #{kind} commit of #{task.id}:\n" <>
      refusal_lines(output) <>
      "\nThe checked tree is kept at #{ref}. Answer `subject: TEXT` to commit it with " <>
      "that subject, or say what to change and the coder resumes."
  end

  defp refusal_lines(output) do
    output
    |> said()
    |> String.split("\n", trim: true)
    |> Enum.reject(&(String.trim(&1) == "" or &1 =~ @hook_noise))
    |> Enum.take(-8)
    |> Enum.map_join("\n", &("  " <> &1))
  end

  # `coding-loop/FR-1627`: what merging the moved base tried before the run parked.
  defp merge_note(%{"merged" => merged} = data) do
    "\nThat refusal came after the runner merged the moved base " <>
      "(#{String.slice(data["base_from"], 0, 8)} to #{String.slice(data["base_to"], 0, 8)}, " <>
      "merge #{String.slice(merged, 0, 8)}) and committed again; the first refusal was:\n" <>
      refusal_lines(data["first_refusal"])
  end

  defp merge_note(%{"conflicts" => [_ | _] = paths} = data) do
    "\nMerging the moved base at #{String.slice(data["base_to"], 0, 8)} conflicted in: " <>
      Enum.join(paths, ", ") <> "; the tree is kept unmerged."
  end

  defp merge_note(%{"merge_failed" => failed} = data) do
    "\nMerging the moved base at #{String.slice(data["base_to"], 0, 8)} failed: " <>
      failed <> "; the tree is kept unmerged."
  end

  defp merge_note(_data), do: ""

  defp refusal({_status, output}) when is_binary(output), do: String.trim(output)
  defp refusal(output) when is_binary(output), do: String.trim(output)
  defp refusal(other), do: inspect(other)

  defp closed(st, run, task, a, note, {overflow, sha, dropped, trees}, plan?) do
    if plan?,
      do:
        record(st, run, task.change, "plan_closed", %{
          "session" => st.session.id,
          "peak" => st.session.peak,
          "note" => note,
          "commit" => sha
        })

    size = Batch.size(st.session.peak, a.start_peak, st.session[:start])
    tokens = Enum.sum(for t <- a.turns, do: t.input + t.cache_creation + t.cache_read + t.output)

    record(
      st,
      run,
      task.change,
      "closed",
      Map.merge(trees, %{
        "task" => task.id,
        "arm" => Map.get(st.session, :arm),
        "note" => note,
        "commit" => sha,
        "session" => st.session.id,
        "role" => Atom.to_string(a.role),
        "radius" => Atom.to_string(st.radius[task.change]),
        "model" => st.session.model[:model],
        "estimate" => task.estimate,
        "size" => size,
        "peak" => st.session.peak,
        "budget" => st.config[:session_tokens],
        "tokens" => tokens,
        "input" => Enum.sum(for t <- a.turns, do: t.input),
        "cache_creation" => Enum.sum(for t <- a.turns, do: t.cache_creation),
        "cache_read" => Enum.sum(for t <- a.turns, do: t.cache_read),
        "output" => Enum.sum(for t <- a.turns, do: t.output),
        "weighted" => Enum.sum(for t <- a.turns, do: t.weighted),
        "cost_usd" => Enum.sum(for t <- a.turns, do: t.cost_usd || 0),
        "wall_ms" => Enum.sum(for t <- a.turns, do: t.wall_ms),
        "complete" => Enum.all?(a.turns, & &1.usage_reported),
        "first_pass" => a.first_pass,
        "repairs" => a.repairs,
        "restarted" => a.restarted,
        "overflow" => overflow,
        "apps" => task.apps,
        "dropped" => dropped
      })
    )

    Ash.update!(run, %{session_id: st.session.id}, action: :converge)
    tree = Worktree.snapshot_tree(st.worktree)

    session = %{
      st.session
      | sizes: st.session.sizes ++ [size],
        ended: st.session.ended || if(overflow, do: "the task overflowed")
    }

    {%{st | session: session, last_note: note, last_check: %{st.last_check | tree: tree}},
     :converged}
  end

  # A task is ticked with its last open subtask (`coding-loop/FR-469/S2`).
  defp tick_up(worktree, change, id) do
    :ok = Tasks.tick(worktree, change, id)

    case String.split(id, ".") do
      [_, _, _ | _] = parts ->
        parent = parts |> Enum.drop(-1) |> Enum.join(".")

        if Enum.all?(Tasks.all(worktree, change), fn t ->
             not (is_binary(t.id) and String.starts_with?(t.id, parent <> ".")) or
               t.box == :ticked
           end),
           do: tick_up(worktree, change, parent),
           else: :ok

      _ ->
        :ok
    end
  end

  defp overflowed(st, run, task, a, {kind, figures}, note, check) do
    kept_tree = Worktree.snapshot_tree(st.worktree)
    {:ok, ref} = keep(st, run, task)

    b = Blocked.read(note)
    blocked = (b && (b.text || b.kind)) || over_budget(kind, figures, st.config[:session_tokens])

    # `coding-loop/FR-606`: a refused stable-part commit parks the parent task
    # on the ref that already holds its whole tree.
    case if(blocked, do: nil, else: stable(st, run, task, note, ref)) do
      {:parked, parked} ->
        parked

      stable ->
        overflow_outcome(
          st,
          run,
          task,
          a,
          {kind, note, check},
          {kept_tree, ref, blocked, stable}
        )
    end
  end

  defp overflow_outcome(
         st,
         run,
         task,
         a,
         {kind, note, check},
         {kept_tree, ref, blocked, stable}
       ) do
    rest = note && note["rest_tokens"]
    handoff = div(byte_size(a.ctx.handoff), 4)
    room = round(st.config[:soft_share] * st.config[:session_tokens]) - handoff
    kept_ok = check.passed or length(check.findings) <= st.config[:repairs]

    {outcome, reason} =
      cond do
        blocked ->
          {"blocked", blocked}

        is_integer(rest) and rest <= room and kept_ok ->
          {"continue",
           "the rest's estimate #{rest} fits #{room} tokens of a new session and the kept tree holds #{length(check.findings)} blocking findings"}

        kind == "rounds" and a.continues < st.config[:repairs] ->
          {"continue",
           "the turn passed #{Config.idle_rounds(st.config)} model rounds without an edit or commit; fresh session #{a.continues + 1} of #{st.config[:repairs]} continues from its #{if note, do: "closing note", else: "handoff"}"}

        kind == "rounds" ->
          {"choose",
           "the turn passed #{Config.idle_rounds(st.config)} model rounds without an edit or commit after #{a.continues} fresh sessions"}

        # `coding-loop/FR-377`: a halt at a wall writes no note.
        kind in ["hard", "total"] and is_nil(note) and kept_tree == a.from_tree ->
          parked(
            kind,
            st,
            "the task halted at #{wall(kind)} with no closing note and its session moved no line"
          )

        kind in ["hard", "total"] and is_nil(note) and a.continues < st.config[:repairs] ->
          {"continue",
           "the turn halted at #{wall(kind)} with no closing note and its session moved the tree; fresh session #{a.continues + 1} of #{st.config[:repairs]} continues with #{length(check.findings)} blocking findings"}

        kind in ["hard", "total"] and is_nil(note) ->
          parked(
            kind,
            st,
            "the task halted at #{wall(kind)} with no closing note after #{a.continues} fresh sessions"
          )

        not is_integer(rest) ->
          {"choose", "no estimate of the rest"}

        rest > room ->
          {"split", "the rest's estimate #{rest} does not fit #{room} tokens of a new session"}

        true ->
          {"choose",
           "the rest fits but the kept tree holds #{length(check.findings)} blocking findings; a planner or reviewer chooses continue, split or rewrite"}
      end

    final =
      if outcome == "continue" and a.continues >= st.config[:repairs], do: "choose", else: outcome

    split = standing_split(st, run, task, final, ref, note)

    {recorded, decided} =
      case split do
        {:ok, s} ->
          {"split",
           %{
             "decided_by" => "standing",
             "rest_tokens" => s.estimate,
             "subtasks" => s.ids,
             "split" => s.commit
           }}

        {:error, finding} ->
          {outcome, %{"standing" => finding}}

        nil ->
          {outcome, %{}}
      end

    record(
      st,
      run,
      task.change,
      "overflow",
      Map.merge(decided, %{
        "task" => task.id,
        "kind" => kind,
        "estimate" => task.estimate,
        "size" => Batch.size(st.session.peak, a.start_peak, st.session[:start]),
        "outcome" => recorded,
        "reason" => reason,
        "ref" => ref,
        "stable" => stable,
        "kept_tokens" => st.session.peak - a.start_peak,
        "apps" => task.apps,
        "note" => note
      })
    )

    st = %{st | last_note: note || st.last_note}

    failed =
      case split do
        {:error, finding} -> "; split by standing setting failed: " <> finding
        _ -> ""
      end

    case {split, final} do
      {{:ok, s}, _} ->
        run_split(st, run, task, ref, s)

      {_, "blocked"} ->
        case Blocked.read(note) do
          nil -> park_kept(st, run, task, "blocked: task #{task.id}: #{reason}", ref)
          b -> blocked_park(st, run, task, b, ref)
        end

      {_, "continue"} ->
        :ok = Worktree.restore(st.worktree, ref)
        entry = st.session.model

        session = %{
          id: nil,
          model: entry,
          batch: Batch.new(task, entry[:model], :line),
          peak: 0,
          sizes: [],
          ended: "the task overflowed"
        }

        st = %{st | session: session}

        ctx = %{
          a.ctx
          | fixed: Prompt.fields(st.worktree, task, st.config, entry, 0),
            handoff:
              Handoff.build(
                st.worktree,
                task.change,
                since(st, st.worktree),
                check.findings,
                st.last_note
              )
        }

        attempt(st, run, task, %{
          a
          | prompt: Turn.Continue.prompt(task, %{ctx: ctx, note: note || %{}}),
            resume: nil,
            continues: a.continues + 1,
            from_tree: kept_tree,
            start_peak: 0,
            kind: Turn.Continue
        })

      {_, "split"} ->
        park_kept(
          st,
          run,
          task,
          "overflow: split the rest of task #{task.id} around what is done (#{reason})" <> failed,
          ref
        )

      _ ->
        park_kept(
          st,
          run,
          task,
          "overflow: choose continue, split or rewrite for task #{task.id} (#{reason})" <> failed,
          ref
        )
    end
  end

  # `coding-loop/FR-469`: under `standing: [overflow: :split]` a planner turn
  # splits the rest into subtasks the plan check accepts, unless the radius
  # is reserved or the task lies `split_depth` levels below the first split.
  defp standing_split(st, run, task, outcome, ref, note) do
    standing = st.config[:standing] || []

    cond do
      outcome not in ["split", "choose"] or standing[:overflow] != :split or
        Map.get(st, :mode) == :plan or task[:repair] != nil or
          st.radius[task.change] in standing[:reserve] ->
        nil

      deep = too_deep(st, task, standing[:split_depth]) ->
        {:error, deep}

      true ->
        plan_split(st, run, task, ref, note)
    end
  end

  defp too_deep(st, task, depth) do
    parts = String.split(task.id, ".")
    ids = for n <- 1..length(parts), do: parts |> Enum.take(n) |> Enum.join(".")

    root =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: st.root})
      |> Ash.Query.filter(
        change == ^task.change and kind == "overflow" and task in ^ids and
          data[:decided_by] == "standing"
      )
      |> Ash.read!()
      |> Enum.map(& &1.task)
      |> Enum.min_by(&String.length/1, fn -> nil end)

    levels = if root, do: levels(task.id) - levels(root), else: 0

    if levels >= depth,
      do:
        "task #{task.id} is #{levels} levels below task #{root}, the task the loop first split, at split_depth #{depth}"
  end

  defp levels(id), do: length(String.split(id, "."))

  defp plan_split(st, run, task, ref, note) do
    by_planner(st, run, task, ref, %{note: note})
  end

  # The planner turn that writes `task`'s subtasks, on the kept diff `ref` or, for nil, the
  # clean tree; the split commit when the plan check accepts them.
  defp by_planner(st, run, task, ref, args) do
    wt = st.worktree
    head = Git.run!(wt, ["rev-parse", "HEAD"])
    first = subtasks(wt, task) + 1
    cap = round(st.config[:session_tokens] * st.config[:task_share])
    entry = Turn.entry(Turn.PlanSplit, seat(st, task), task)
    fields = Prompt.fields(wt, Map.put(task, :plan, true), st.config, entry, 0)
    args = Map.merge(args, %{fields: fields, first: "#{task.id}.#{first}", cap: cap})
    prompt = Turn.PlanSplit.prompt(task, args)

    session = %{
      id: nil,
      model: entry,
      batch: Batch.new(task, entry[:model], :line),
      peak: 0,
      sizes: [],
      ended: "the task overflowed"
    }

    result =
      with :ok <- if(ref, do: Worktree.restore(wt, ref), else: :ok),
           before = Worktree.snapshot_tree(wt),
           :ok <- planner_turn(%{st | session: session}, run, task, prompt),
           {:ok, lines} <- split_lines(wt, task, before, first) do
        ids = for line <- lines, %{id: id} <- [Gatehouse.OpenSpec.Tasks.line(line)], do: id
        subs = Enum.filter(Tasks.all(wt, task.change), &(&1.id in ids))

        case PlanCheck.tasks(subs, st.config[:session_tokens], st.config[:task_share]) do
          [] ->
            {:ok, %{ids: ids, lines: lines, estimate: Enum.sum(Enum.map(subs, & &1.estimate))}}

          [finding | _] ->
            {:error, finding.message}
        end
      else
        {:error, reason} when is_binary(reason) -> {:error, reason}
        {:error, reason} -> {:error, "the kept diff did not apply: #{one_line(reason)}"}
      end

    _ = Git.run(wt, ["cherry-pick", "--quit"])
    Git.run!(wt, ["reset", "-q", "--hard", head])
    Git.run!(wt, ["clean", "-q", "-fd"])

    with {:ok, split} <- result do
      :ok = insert_under(wt, task, split.lines)
      message = "#{task.change}: split task #{task.id} into #{Enum.join(split.ids, ", ")}"

      case Worktree.commit(wt, message) do
        {:ok, sha} ->
          {:ok, Map.put(split, :commit, sha)}

        # A hook that refused or outran its bound: the kept diff stays under `ref`.
        {:error, reason} ->
          :ok = Git.unlock(wt)
          :ok = Worktree.clear(wt)
          {:error, "the split's commit was refused: #{one_line(reason)}"}
      end
    end
  end

  defp planner_turn(st, run, task, prompt) do
    a = %{prompt: prompt, resume: nil, role: :planner, kind: Turn.PlanSplit}

    case turn(st, a, task) do
      {:ok, turn} ->
        figures =
          Stream.figures(
            turn.events,
            Weights.from(st.config),
            Lagrange.Loop.Prices.from(st.config)
          )

        record_turn(st, run, task, a, turn, figures)
        if turn.halted, do: {:error, "the planner turn halted at the context budget"}, else: :ok

      {:error, reason} ->
        {:error, "the planner turn failed: #{one_line(reason)}"}
    end
  end

  # The planner's diff: new open subtask lines, numbered from `first`, and nothing else.
  defp split_lines(wt, task, before, first) do
    progress = Path.relative_to(Tasks.file(wt, task.change), wt)
    after_ = Worktree.snapshot_tree(wt)

    changed =
      wt |> Git.run!(["diff", "--name-only", before, after_]) |> String.split("\n", trim: true)

    case changed -- [progress] do
      [path | _] ->
        {:error, "the planner changed #{path}; a split changes only #{progress}"}

      [] ->
        diff = Git.run!(wt, ["diff", "-U0", before, after_, "--", progress]) |> String.split("\n")

        removed =
          for "-" <> line <- diff, not String.starts_with?(line, "-- a/"), do: line

        added =
          for "+" <> line <- diff,
              not String.starts_with?(line, "++ b/"),
              String.trim(line) != "",
              do: line

        case removed do
          [line | _] ->
            {:error, "the planner changed the line `#{String.trim(line)}` of #{progress}"}

          [] ->
            subtask_lines(task, added, first)
        end
    end
  end

  defp subtask_lines(task, added, first) do
    added
    |> Enum.reduce_while({[], first}, fn line, {lines, n} ->
      want = "#{task.id}.#{n}"

      case Gatehouse.OpenSpec.Tasks.line(line) do
        %{id: ^want, box: :open} ->
          {:cont, {lines ++ [line], n + 1}}

        nil when lines != [] ->
          if String.match?(line, ~r/^\s+\S/),
            do: {:cont, {lines ++ [line], n}},
            else: {:halt, {:error, line, want}}

        _ ->
          {:halt, {:error, line, want}}
      end
    end)
    |> case do
      {:error, line, want} ->
        {:error, "`#{String.trim(line)}` is not the next open subtask #{want} of task #{task.id}"}

      {[], _} ->
        {:error, "the planner wrote no subtask under task #{task.id}"}

      {lines, _} ->
        {:ok, lines}
    end
  end

  defp run_split(st, run, task, ref, split) do
    Ash.update!(run, %{session_id: st.session.id}, action: :converge)

    AskStream.standing_decided(run, "overflow", "split", %{
      "subtasks" => split.ids,
      "estimate" => split.estimate,
      "commit" => split.commit
    })

    split_kept(st, run, task, ref)
    st = %{st | session: nil, last_check: nil}
    [first | rest] = Enum.filter(Tasks.all(st.worktree, task.change), &(&1.id in split.ids))

    Enum.reduce_while(rest, start_task(st, first, nil), fn
      sub, {st, :converged} -> {:cont, run_task(st, sub)}
      _sub, done -> {:halt, done}
    end)
  end

  # The kept diff on the split commit: a path both edited (the change's `tasks.md`) keeps the
  # split's side and the rest of the diff stays; a restore that fails otherwise leaves the
  # clean tree. The whole diff stays under `ref` either way.
  defp split_kept(st, run, task, ref) do
    wt = st.worktree

    with {:error, reason} <- Worktree.restore(wt, ref) do
      paths = unmerged(wt)
      if paths != [], do: Git.run!(wt, ["checkout", "HEAD", "--" | paths])
      _ = Git.run(wt, ["cherry-pick", "--quit"])

      if paths == [] do
        Git.run!(wt, ["reset", "-q", "--hard"])
        Git.run!(wt, ["clean", "-q", "-fd"])
      else
        Git.run!(wt, ["reset", "-q"])
      end

      record(st, run, task.change, "split_kept_conflict", %{
        "task" => task.id,
        "ref" => ref,
        "paths" => paths,
        "reason" => one_line(reason)
      })
    end
  end

  # `coding-loop/FR-10295`: a stop with no edit on the base content of the task's
  # last stop with no edit holds until the base changes in the files it names.
  defp stopped(st, run, task, figures, note, soft) do
    {:ok, ref} = keep(st, run, task)

    base =
      if !figures.edited,
        do: Blocked.base_hold(st.worktree, base_ref(st), Map.get(task, :paths, []))

    again = Blocked.repeat?(st.root, task.change, task.id, base)

    record(st, run, task.change, "stopped", %{
      "task" => task.id,
      "peak" => figures.peak,
      "soft" => soft,
      "ref" => ref,
      "note" => note,
      "edited" => figures.edited,
      "base_hold" => base
    })

    reason = Enum.find_value(["not_done", "next"], fn key -> first_line(note[key]) end)

    case Blocked.read(note) do
      nil when again ->
        evidence = "two stops with no edit on the base content #{base}"
        b = %{kind: "no_edit", on: base, evidence: evidence, text: reason}
        blocked_park(%{st | last_note: note}, run, task, b, ref)

      nil ->
        ask = "blocked: task #{task.id}: #{reason}"
        park_kept(%{st | last_note: note}, run, task, ask, ref, %{"blocked_kind" => nil})

      b ->
        blocked_park(%{st | last_note: note}, run, task, %{b | text: first_line(b.text)}, ref)
    end
  end

  # `coding-loop/FR-779`: a wait on a task or a change holds the run with no ask;
  # any other blocked note parks with its kind and evidence. `rule` is the check
  # of `coding-loop/FR-780` the note broke twice, quoted in its ask.
  defp blocked_park(st, run, task, b, ref, rule \\ nil) do
    data = %{"blocked_kind" => b.kind, "evidence" => b.evidence}

    case rule == nil && Blocked.hold(b) do
      hold when is_binary(hold) ->
        data = env_hold(st, task, hold, data)

        record(
          st,
          run,
          task.change,
          "verdict",
          Map.merge(data, %{"task" => task.id, "verdict" => "held", "hold" => hold, "ref" => ref})
        )

        Ash.update!(run, %{ref: ref, session_id: st.session.id}, action: :hold)

        on =
          case b.kind do
            "waits_on_task" -> b.on
            "no_edit" -> task.id
            _ -> :change
          end

        waits =
          Map.update(
            Map.get(st, :wait_holds, %{}),
            task.change,
            [{task.id, on}],
            &[{task.id, on} | &1]
          )

        {Map.put(%{st | session: nil, last_check: nil}, :wait_holds, waits), :waiting}

      _ ->
        ask = Blocked.ask(task.id, b)
        ask = if rule, do: "#{ask}; the runner's rule: #{rule}", else: ask
        park_kept(st, run, task, ask, ref, data)
    end
  end

  # `coding-loop/FR-10182`: a harness cause an escalation names holds as an environment
  # fault, which the next pass retries, and alerts the orchestrator at `Blocked.env_limit/0`.
  defp env_hold(st, task, "env:" <> cause, data) do
    held = Blocked.env_holds(st.root, task.change, task.id) + 1

    if held >= Blocked.env_limit(),
      do:
        Inbox.alert(st.root, st.config, %{
          kind: "alert",
          addressee: "orchestrator",
          change: task.change,
          task: task.id,
          key: "harness:#{task.change}:#{task.id}:#{cause}",
          reason:
            "harness:#{cause}: #{data["evidence"]}; held #{held} times, each pass retries; " <>
              "heal the #{cause} on the host",
          data: %{"cause" => cause, "held" => held}
        })

    Map.merge(data, %{
      "blocked_kind" => "environment",
      "asked" => data["blocked_kind"],
      "cause" => cause
    })
  end

  defp env_hold(_st, _task, _hold, data), do: data

  # `coding-loop/FR-808`: an ask to approve a contract the change does not have goes
  # back to its session with the reason and opens no item; the same ask again
  # parks quoting the reason, as a broken FR-780 rule does.
  defp ask_refused(st, run, task, a, note, reason) do
    if a[:ask_refused] do
      blocked_resume(st, run, task, Map.put(a, :blocked_rule, reason), note, reason)
    else
      record(st, run, task.change, "ask_refused", %{
        "task" => task.id,
        "ask" => Blocked.ask(task.id, Blocked.read(note)),
        "reason" => reason
      })

      fields = Prompt.fields(st.worktree, task, st.config, st.session.model, st.session.peak)
      prompt = Turn.Blocked.prompt(task, %{fields: fields, rule: reason})
      a = %{a | prompt: prompt, resume: st.session.id, kind: Turn.Blocked}
      attempt(st, run, task, Map.put(a, :ask_refused, true))
    end
  end

  defp refused_again?({:decide, _}, a), do: a[:decided] == true or a[:ask_refused] == true
  defp refused_again?(_rule, _a), do: false

  # `coding-loop/FR-10017`: a kind off the escalation list goes back to its session
  # with the line to decide by best practice; `refused_again?/2` gates the next one.
  defp decide_resume(st, run, task, a, note, line) do
    record(st, run, task.change, "block_refused", %{
      "task" => task.id,
      "blocked_kind" => Blocked.read(note).kind,
      "rule" => line
    })

    fields = Prompt.fields(st.worktree, task, st.config, st.session.model, st.session.peak)
    prompt = Turn.Blocked.prompt(task, %{fields: fields, rule: line})
    a = %{a | prompt: prompt, resume: st.session.id, kind: Turn.Blocked}
    attempt(st, run, task, Map.put(a, :decided, true))
  end

  # `coding-loop/FR-10402`: a stop that names no block gets the settle pass's answer
  # in its session, once, before any ask opens.
  defp settled_line(st, run, task, note, a) do
    with true <- partial?(note) and Blocked.read(note) == nil and !a[:settled],
         base when is_binary(base) <- Git.commit(st.worktree, base_ref(st)) do
      reason = Enum.find_value(["not_done", "next"], fn key -> first_line(note[key]) end)
      Settle.in_session(st.root, base, run, "blocked: task #{task.id}: #{reason}")
    else
      _ -> nil
    end
  end

  defp settled_resume(st, run, task, a, {figures, note, soft}, {class, line}) do
    base =
      if !figures.edited,
        do: Blocked.base_hold(st.worktree, base_ref(st), Map.get(task, :paths, []))

    record(st, run, task.change, "stopped", %{
      "task" => task.id,
      "peak" => figures.peak,
      "soft" => soft,
      "note" => note,
      "edited" => figures.edited,
      "base_hold" => base
    })

    record(st, run, task.change, "settled", %{
      "task" => task.id,
      "run" => run.id,
      "class" => class,
      "action" => "answer",
      "reason" => line,
      "in_session" => true
    })

    fields = Prompt.fields(st.worktree, task, st.config, st.session.model, st.session.peak)
    prompt = Turn.Blocked.prompt(task, %{fields: fields, rule: line})
    a = %{a | prompt: prompt, resume: st.session.id, kind: Turn.Blocked}
    attempt(st, run, task, Map.put(a, :settled, true))
  end

  # `coding-loop/FR-780`: a blocked note that is not one goes back to its session
  # once; the same note again parks as an ask that quotes the rule.
  defp blocked_resume(st, run, task, a, note, rule) do
    if a[:blocked_rule] do
      {:ok, ref} = keep(st, run, task)
      blocked_park(%{st | last_note: note}, run, task, Blocked.read(note), ref, rule)
    else
      record(st, run, task.change, "blocked_check", %{"task" => task.id, "rule" => rule})
      fields = Prompt.fields(st.worktree, task, st.config, st.session.model, st.session.peak)
      prompt = Turn.Blocked.prompt(task, %{fields: fields, rule: rule})
      a = %{a | prompt: prompt, resume: st.session.id, kind: Turn.Blocked}
      attempt(st, run, task, Map.put(a, :blocked_rule, rule))
    end
  end

  defp first_line(text) when is_binary(text) do
    case text |> String.split("\n", parts: 2) |> hd() |> String.trim() do
      "" -> nil
      line -> String.slice(line, 0, 200)
    end
  end

  defp first_line(_text), do: nil

  defp note_line(%{} = note),
    do: Enum.find_value(["not_done", "next", "done"], &first_line(note[&1]))

  defp note_line(_note), do: nil

  # `coding-loop/FR-885`: a turn held for load past `load_wait` holds its run on
  # the load hold with its diff kept and no ask; `Blocked.lift/2` ends the hold
  # once the load hold stands no more, and the watch starts the change again.
  defp load_held(st, run, task) do
    {:ok, ref} = keep(st, run, task)
    hold = "load:" <> HostProfile.turns_dir(st.profile)

    record(st, run, task.change, "verdict", %{
      "task" => task.id,
      "verdict" => "held",
      "reason" => "load",
      "hold" => hold,
      "blocked_kind" => "load",
      "evidence" => "the turn waited past load_wait for the servers to have room",
      "ref" => ref
    })

    Ash.update!(run, %{ref: ref, session_id: st.session.id}, action: :hold)

    waits =
      Map.update(
        Map.get(st, :wait_holds, %{}),
        task.change,
        [{task.id, :change}],
        &[{task.id, :change} | &1]
      )

    {Map.put(%{st | session: nil, last_check: nil}, :wait_holds, waits), :waiting}
  end

  defp park_kept(st, run, task, ask, ref, data \\ %{}) do
    {kind, ask, data} = machine_cause(st, park_kind(st, task, data), ask, data)

    # `coding-loop/FR-795`: the base commit the branch held when it parked.
    data =
      Map.put_new_lazy(data, "base", fn ->
        fork = Git.fork_point(st.worktree, Map.get(st, :brings) || st.base)
        Git.commit(st.worktree, fork) || fork
      end)

    record(
      st,
      run,
      task.change,
      "verdict",
      Map.merge(data, %{"task" => task.id, "verdict" => "waiting", "ask" => ask, "ref" => ref})
    )

    Ash.update!(
      run,
      %{ask: ask, ref: ref, session_id: st.session.id, kind: kind},
      action: :park
    )

    {%{st | session: nil, last_check: nil}, :waiting}
  end

  # `coding-loop/FR-2061`: a coder's stop off the escalation list whose cause the runner can
  # check is the machine's, not a person's.
  defp machine_cause(st, kind, ask, data) do
    host = %{
      wall_time: kind == "wall_time",
      per_core: st.config[:load_per_core],
      reading: Map.get(st, :load_reader) || (&HostProfile.reading/0)
    }

    stop? = Map.has_key?(data, "blocked_kind") and data["blocked_kind"] not in Blocked.kinds()

    with true <- kind == "wall_time" or (kind == "agent" and stop?),
         {:fail, cause, evidence} <- MachineCheck.run(st.worktree, host) do
      {cause, "#{ask}; the runner's check: #{cause}: #{evidence}", Map.put(data, "cause", cause)}
    else
      _ -> {kind, ask, data}
    end
  end

  # `coding-loop/FR-792`: the kind is read from the runner's facts, not the ask.
  # `coding-loop/FR-10465`: a seat, build-root or load fault is the machine's too.
  defp park_kind(_st, _task, %{"environment" => env})
       when env in ~w(harness slot not_ready build_race unreachable seat_output load_red),
       do: "harness"

  defp park_kind(_st, _task, %{"red_main" => _files}), do: "red_main"

  # `coding-loop/FR-803`
  defp park_kind(_st, _task, %{"environment" => "wall_time"}), do: "wall_time"

  # `coding-loop/FR-1511`
  defp park_kind(_st, _task, %{"environment" => "heavy_run"}), do: "heavy_run"

  defp park_kind(st, task, _data) do
    if stale_approval?(st.worktree, st.brings || st.base, task.change),
      do: "stale_approval",
      else: "agent"
  end

  defp stale_approval?(wt, base, change) do
    path = Path.join(["openspec", "changes", change, ".openspec.yaml"])

    approved?(Git.run(wt, ["show", "#{base}:#{path}"])) and
      not approved?(Git.run(wt, ["show", "HEAD:#{path}"]))
  end

  defp approved?({:ok, text}) do
    case Gatehouse.OpenSpec.Metadata.parse(text) do
      {:ok, meta} ->
        Gatehouse.OpenSpec.Metadata.text(meta, "status") in ["approved", "in-progress"]

      _ ->
        false
    end
  end

  defp approved?(_), do: false

  defp over_budget("hard", %{tool_calls: 0, start_context: start}, budget)
       when is_integer(start) and start >= budget,
       do:
         "the prompt starts at #{start} tokens, over the session budget of #{budget}, before any tool call; " <>
           "a continue meets the same wall: shrink what the prompt inlines or raise loop session_tokens"

  defp over_budget(_kind, _figures, _budget), do: nil

  defp session_total(config), do: Turn.session_total(config)

  # A halt that cannot continue: at the session spend it parks `blocked` with the ask of
  # `coding-loop/FR-285`, at the context budget it parks `choose` (`coding-loop/FR-377`).
  defp parked("total", st, _reason), do: {"blocked", over_total(st)}
  defp parked(_kind, _st, reason), do: {"choose", reason}

  defp wall("total"), do: "the session spend"
  defp wall(_kind), do: "the context budget"

  defp over_total(st) do
    spent = Map.get(st.session, :spent, 0)
    total = session_total(st.config)

    "the session's calls sum to #{spent} weighted tokens, at or over session_spend #{st.config[:session_spend]} " <>
      "times session_tokens = #{total}; split the task or answer with a narrower step"
  end

  defp stable(_st, _run, _task, nil, _ref), do: nil
  # A repair task has no line in `tasks.md` a stable part could go under.
  defp stable(_st, _run, %{line: nil}, _note, _ref), do: nil

  defp stable(st, run, task, note, ref) do
    progress = "openspec/changes/#{task.change}/tasks.md"

    case Enum.reject(List.wrap(note["stable_files"]), &(&1 == progress)) do
      [_ | _] = files ->
        id = "#{task.id}.#{subtasks(st.worktree, task) + 1}"

        with {:ok, _} <- Git.run(st.worktree, ["checkout", ref, "--" | files]),
             :ok <- add_subtask(st.worktree, task, id, files),
             %{passed: true} <- run_check(st, task) do
          message = "#{task.change}: task #{id}, a stable part of #{task.id}"
          commit = fn -> Worktree.commit(st.worktree, message) end
          data = %{"ref" => ref, "note" => note}

          case commit_or_park(%{st | last_note: note}, run, task, {"stable-part", commit, data}) do
            {:ok, sha, _dropped} -> %{"id" => id, "commit" => sha, "files" => files}
            {:parked, parked} -> {:parked, parked}
          end
        else
          _ ->
            Git.run!(st.worktree, ["reset", "-q", "--hard", "HEAD"])
            Git.run!(st.worktree, ["clean", "-q", "-fd"])
            nil
        end

      _ ->
        nil
    end
  end

  defp subtasks(worktree, task) do
    prefix = task.id <> "."

    worktree
    |> Tasks.all(task.change)
    |> Enum.count(&(is_binary(&1.id) and String.starts_with?(&1.id, prefix)))
  end

  defp add_subtask(worktree, task, id, files),
    do:
      insert_under(worktree, task, [
        "  - [x] #{id} Stable part: #{Enum.map_join(files, ", ", &"`#{&1}`")}"
      ])

  # `new` goes after the task's line, its continued lines and its subtasks.
  defp insert_under(worktree, task, new) do
    task_id = task.id
    path = Tasks.file(worktree, task.change)
    lines = path |> File.read!() |> String.split("\n")
    at = Enum.find_index(lines, &match?(%{id: ^task_id}, Gatehouse.OpenSpec.Tasks.line(&1)))
    {before, after_} = Enum.split(lines, (at || task.line - 1) + 1)
    {continued, rest} = Enum.split_while(after_, &String.match?(&1, ~r/^\s+\S/))
    File.write!(path, Enum.join(before ++ continued ++ new ++ rest, "\n"))
  end

  defp scrs(worktree, change),
    do:
      Path.wildcard(Path.join([worktree, "openspec", "changes", change, "scr", "*.md"]))
      |> Enum.map(&Path.relative_to(&1, worktree))

  defp check_data(check) do
    %{
      "passed" => check.passed,
      "gaming" => check.gaming,
      "failing" => check.failing,
      "findings" =>
        Enum.map(check.findings, &Map.new(&1, fn {k, v} -> {Atom.to_string(k), v} end)),
      "tree" => check[:tree]
    }
  end

  @doc false
  def record(st, run, change, kind, data) do
    data =
      case kind in ["closed", "verdict", "harness_fault"] && get_in(st, [:streams, change]) do
        stream when is_binary(stream) -> Map.put(data, "stream", stream)
        _ -> data
      end

    data =
      case kind == "closed" && get_in(st, [:levels, change]) do
        level when is_binary(level) -> Map.put(data, "level", level)
        _ -> data
      end

    data = parked_base(st, kind, data)

    Ash.create!(
      Event,
      %{
        loop_id: st.loop.id,
        task_run_id: run && run.id,
        repo_root: st.root,
        change: change,
        task: data["task"],
        kind: kind,
        data: data
      },
      action: :record
    )
    |> tap(fn _ -> envelope(st, change, kind, data) end)
    |> tap(fn _ -> progress(st, Progress.line(kind, data)) end)
  end

  # `coding-loop/FR-797`: a waiting verdict keeps the base commit the run's
  # `brings` named when it parked, which the watch's base-changed answer reads.
  defp parked_base(%{worktree: wt} = st, "verdict", %{"verdict" => "waiting"} = data)
       when is_binary(wt) do
    with ref when is_binary(ref) <- Map.get(st, :brings) || Map.get(st, :base),
         commit when is_binary(commit) <- Git.commit(wt, ref) do
      Map.put_new(data, "base_at_park", commit)
    else
      _ -> data
    end
  end

  defp parked_base(_st, _kind, data), do: data

  defp progress(%{progress: sink}, line) when is_function(sink, 1) and is_binary(line),
    do: sink.(line)

  defp progress(_st, _line), do: :ok

  # The shared event envelope (`verification/FR-1127`) of a turn, repair,
  # verdict and outcome: figures and keys only, its context declared as
  # the `GATEHOUSE_*` variables the loop's gates get, under actor `loop`.
  @envelope %{
    "turn" => "loop_turn",
    "repair" => "loop_repair",
    "verdict" => "loop_verdict",
    "closed" => "loop_outcome",
    "loop_ended" => "loop_outcome"
  }

  defp task_landed(st, change, m) do
    env = Map.new([{"GATEHOUSE_ACTOR", "loop"} | env(st, change, nil, nil, nil)])

    case Gatehouse.OpenSpec.Metrics.Landed.record(st.root, m <> "^1", m, source: "loop", env: env) do
      :ok -> :ok
      {:error, line} -> IO.puts(:stderr, "loop: #{line}")
    end
  end

  defp envelope(st, change, kind, data) do
    with name when is_binary(name) <- @envelope[kind] do
      vars = env(st, change, data["task"], data["model"], data["effort"])
      env = Map.new([{"GATEHOUSE_ACTOR", "loop"} | vars])

      case Gatehouse.Events.append(Map.get(st, :worktree) || st.root, name, figures(kind, data),
             source: "loop",
             env: env
           ) do
        :ok -> :ok
        {:error, line} -> IO.puts(:stderr, "loop: #{line}")
      end
    end
  end

  defp figures("turn", d),
    do: %{
      "role" => d["role"],
      "input" => d["input"],
      "cache_write" => d["cache_creation"],
      "cache_read" => d["cache_read"],
      "output" => d["output"],
      "usd" => d["cost_usd"],
      "wall_ms" => d["wall_ms"],
      "tool_calls" => d["tool_calls"],
      "tool_messages" => d["tool_messages"],
      "tool_wait_ms" => d["tool_wait_ms"],
      "refused_waits" => d["refused_waits"],
      "polls" => d["polls"],
      "new_session" => d["new_session"]
    }

  defp figures("repair", d), do: %{"round" => d["round"]}
  defp figures("verdict", d), do: %{"verdict" => d["verdict"]}

  defp figures("closed", d),
    do: %{
      "scope" => "task",
      "outcome" => "converged",
      "input" => d["input"],
      "cache_write" => d["cache_creation"],
      "cache_read" => d["cache_read"],
      "output" => d["output"],
      "usd" => d["cost_usd"],
      "wall_ms" => d["wall_ms"],
      "first_pass" => d["first_pass"],
      "repairs" => d["repairs"],
      "restarted" => d["restarted"],
      "estimate" => d["estimate"],
      "size" => d["size"],
      "stream" => d["stream"],
      "level" => d["level"]
    }

  defp figures("loop_ended", d),
    do: %{"scope" => "loop", "outcome" => to_string(d["outcome"]), "exit" => d["exit"]}

  @doc """
  Records `check` of `gate` for `change` and `task` as one `gate_run` event
  (`coding-loop/FR-265`) with the tree, the base commit, the environment
  fingerprint, the outcome, the route (`coding-loop/FR-824`) and, for a red,
  its findings (`coding-loop/FR-526`, `coding-loop/FR-527`).
  """
  def trace(st, change, task, gate, check) do
    exit = Map.get(check, :exit, if(check.passed, do: 0, else: 1))
    touched = if(check.passed, do: nil, else: touched(st))
    outcome = outcome(check, exit, touched)

    data = %{
      "task" => task,
      "gate" => gate,
      "exit" => exit,
      "duration_ms" => Map.get(check, :duration_ms),
      "log" => Map.get(check, :log),
      "tree" => check[:tree] || (st[:worktree] && Worktree.snapshot_tree(st.worktree)),
      "base" => st[:worktree] && (Git.commit(st.worktree, st.base) || st.base),
      "env" => fingerprint(st, change, task),
      "outcome" => outcome,
      "route" => route(check)
    }

    data =
      if outcome == "green",
        do: data,
        else:
          Map.merge(data, %{
            "findings" =>
              Enum.map(check.findings, &Map.new(&1, fn {k, v} -> {Atom.to_string(k), v} end)),
            "failing" => Map.get(check, :failing, []),
            "gaming" => Map.get(check, :gaming, false)
          })

    data =
      if stop = Map.get(check, :stop),
        do: Map.put(data, "stop", Map.new(stop, fn {k, v} -> {Atom.to_string(k), v} end)),
        else: data

    record(st, nil, change, "gate_run", Map.merge(data, class(check, exit, touched || [])))
  end

  # `coding-loop/FR-1925`: the run's class and cause, from its exit, steps and log;
  # `coding-loop/FR-12242`: a red's first error.
  defp class(check, exit, touched) do
    log = if exit == 0, do: "", else: Verdict.log(check)
    c = gate_class(check, exit, log)

    data = %{"class" => c.class, "cause" => c.cause, "tests" => c.tests}

    if c.class == "green",
      do: data,
      else:
        data
        |> Map.merge(GateClass.first_error(c, log, Map.get(check, :findings, []), touched))
        |> Map.merge(crash(check))
  end

  # A gate whose process died wrote no log: the reason it died of is its first error.
  defp crash(%{environment: :task_gate_crashed, reason: reason}), do: %{"first_error" => reason}
  defp crash(_check), do: %{}

  defp gate_class(check, exit, log) do
    GateClass.of(%{
      exit: exit,
      passed: check.passed,
      environment: Map.get(check, :environment),
      failing: Map.get(check, :failing, []),
      findings: Map.get(check, :findings, []),
      log: log
    })
  end

  # coding-loop/FR-824: where the check ran and why; a check that names no
  # route ran on its seat, or here.
  defp route(%{route: %{} = route}), do: route

  defp route(check) do
    seat = check[:seat]
    %{"place" => if(seat, do: "remote", else: "local"), "seat" => seat, "reason" => nil}
  end

  defp fingerprint(st, change, task),
    do: (st[:fingerprint] || (&Gatehouse.Environment.fingerprint/1)).(env(st, change, task))

  @doc """
  The `coding-loop/FR-527` outcome of `check`, whose gate exited `exit`: a red
  whose `coding-loop/FR-1925` class is `harness` is `harness`, and one whose
  findings all lie outside `touched`, the task's diff, is `red_main`
  (`coding-loop/FR-10187`).
  """
  @spec outcome(map(), integer() | nil, [String.t()] | nil) :: String.t()
  def outcome(check, exit, touched \\ nil) do
    cond do
      exit == 0 and check.passed ->
        "green"

      exit == 75 ->
        "capped"

      Map.get(check, :environment) in [:harness, :slot] or
          gate_class(check, exit, Verdict.log(check)).class == "harness" ->
        "harness"

      person_red(check) != nil ->
        "red_person"

      touched && check.passed == false && MainStatic.outside(check.findings, touched) ->
        "red_main"

      true ->
        "red_agent"
    end
  end

  defp touched(%{worktree: wt} = st) when is_binary(wt) do
    if since = Map.get(st, :brings) || Map.get(st, :base),
      do: Git.touched(wt, Git.fork_point(wt, since))
  end

  defp touched(_st), do: nil

  defp main_red(st, check) do
    with false <- check.passed,
         nil <- Map.get(check, :environment),
         touched when is_list(touched) <- touched(st),
         do: MainStatic.outside(check.findings, touched),
         else: (_ -> nil)
  end

  # The `GATEHOUSE_*` context of a gate run or event for `change` and
  # `task`: the lane is the change's branch, model and effort the
  # session's unless given.
  defp gate_opts(st, change, task),
    do:
      [
        env: env(st, change, task),
        run: st.loop.id,
        log_dir: HostProfile.gates_dir(st.profile),
        seat_wait: &record(st, nil, change, &1, Map.put(&2, "task", task))
      ] ++ if(placed = st[:placed], do: [placed: placed], else: [])

  defp env(st, change, task, model \\ nil, effort \\ nil) do
    entry = (Map.get(st, :session) || %{})[:model] || []

    [
      {"LANE", change && Map.get(st, :branches, %{})[change]},
      {"CHANGE", change},
      {"TASK", task},
      {"MODEL", model || entry[:model]},
      {"EFFORT", effort || entry[:effort]}
    ]
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Enum.map(fn {key, value} -> {"GATEHOUSE_" <> key, to_string(value)} end)
  end

  defp answer_profile(root, opts) do
    with {:refused, [reason]} <- profile(root, opts), do: {:error, reason}
  end

  @doc """
  Answers a parked task's ask (`coding-loop/FR-005`): restores its kept
  diff, resumes its coder's session with the answer and the request's
  file, and runs its check and ladder as before. An answer `rewrite:
  REASON` to an overflow's ask (`coding-loop/FR-053`) instead reverts the
  task's stable parts and starts it again in a new session from the
  partial notes, the kept diff staying under its ref. An answer `subject:
  TEXT` to a refused commit's ask (`coding-loop/FR-606`) commits the kept
  tree with TEXT as its subject, with no turn and no check, while the answer
  brought no base commit in; any other answer to it resumes the coder with
  the hook's reason. `{:ok, outcome}`.
  A harness fault on the answer's first turn leaves the run waiting as
  it was and returns `{:error, text}` (`coding-loop/FR-250`). A missing
  worktree is added back first (`coding-loop/FR-375`). `:answered_by`
  (`rule:NAME`) is recorded in the `answered` event as who answered, and
  `:cause` as the cause whose one answer this was (`coding-loop/FR-433`).
  """
  @spec answer(Path.t(), String.t(), String.t(), keyword()) ::
          {:ok, atom()} | {:error, String.t()}
  def answer(root, prefix, text, opts \\ []) do
    root = Path.expand(root)

    with {:ok, run} <- parked(root, prefix),
         {:ok, rewrite} <- rewrite_reason(run, text),
         {:ok, profile} <- answer_profile(root, opts),
         loop = Ash.get!(Loop, run.loop_id),
         config = HostProfile.on_host(profile, Config.load(root)),
         brings = Git.start_point(root, loop.base),
         pool = opts[:slots] || HostProfile.pool(profile),
         {:ok, restored, loop} <-
           restore_worktree(
             root,
             {loop, run, brings},
             {pool, config, text},
             opts
             |> Keyword.put(:share, share_slot?(profile, config))
             |> Keyword.put(:pool_profile, opts[:slots] == nil && profile)
           ) do
      # `coding-loop/FR-587`: a slot the answer took goes back when the answer
      # ends, however it ends, while it is still the loop's (`coding-loop/FR-835`).
      try do
        resume(root, {loop, run, brings}, {restored, rewrite, profile, config}, {text, opts})
      after
        if restored["slot"], do: Gc.return_slot(root, loop.worktree, loop.base, loop.id)
      end
    end
  end

  # `coding-loop/FR-296`: the peak and the spend the run's session has reached.
  defp session_use(run) do
    Event
    |> Ash.Query.filter(
      task_run_id == ^run.id and kind == "turn" and data[:session] == ^run.session_id
    )
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
    |> case do
      nil -> {0, 0}
      %{data: turn} -> {turn["peak"] || 0, turn["spent"] || turn["weighted"] || 0}
    end
  end

  defp resume(root, {loop, run, brings}, {restored, rewrite, profile, config}, {text, opts}) do
    worktree = loop.worktree

    with :ok <- settle_left(root, loop, run),
         aside = set_aside(worktree, run, config),
         :ok <- step("switch to #{run.branch}", Worktree.switch(worktree, run.branch)),
         deps = %{loop: loop, root: root, worktree: worktree, profile: profile},
         :ok <- step("bring deps/ to mix.lock", sync_deps(deps, run, run.change)),
         {:ok, task} <- task_of(worktree, run) do
      radius = run.radius || :coupled
      entry = Config.model(config, :coder, radius) |> Keyword.put(:model, run.model)
      {peak, spent} = session_use(run)

      st = %{
        loop: loop,
        root: root,
        run: String.slice(loop.id, 0, 8),
        worktree: worktree,
        base: loop.base,
        brings: brings,
        restored: restored,
        aside: aside,
        config: config,
        coder: nil,
        profile: profile,
        check:
          opts |> Keyword.get_lazy(:check, fn -> yielding(config) end) |> Gate.on_host(profile),
        guard: Keyword.get(opts, :guard, &TaskGate.guards/2),
        verify: Keyword.get(opts, :verify, &Lagrange.Loop.TaskVerify.run/3),
        focus: Keyword.get(opts, :focus, &Lagrange.Loop.FocusedTests.run/2),
        agent: Keyword.get(opts, :agent, Lagrange.Loop.Agent.Cli),
        agent_opts: Keyword.get(opts, :agent_opts, []),
        branches: %{run.change => run.branch},
        waits: Keyword.get(opts, :waits, []),
        change: run.change,
        radius: %{run.change => radius},
        session: %{
          id: run.session_id,
          model: entry,
          batch: Batch.new(task, entry[:model], :line),
          peak: peak,
          spent: spent,
          sizes: [],
          ended: "answered"
        },
        last_check: nil,
        last_note: nil,
        soft: Path.join(System.tmp_dir!(), "loop-soft-#{String.slice(run.id, 0, 8)}")
      }

      # `coding-loop/FR-606`: the commit the hook refused, and a `subject:` answer to it.
      refused = refused_commit(run)
      st = Map.merge(st, %{refused: refused, subject: refused && subject_answer(text)})

      file = scr_of(run.ask)
      if restored, do: record(st, run, run.change, "worktree_restored", restored)

      record(
        st,
        run,
        run.change,
        "answered",
        %{"task" => run.task, "answer" => text, "scr" => file}
        |> Map.merge(Reap.mark())
        |> Map.merge(if by = opts[:answered_by], do: %{"answered_by" => by}, else: %{})
        |> Map.merge(if cause = opts[:cause], do: %{"cause" => cause}, else: %{})
      )

      asked = run.ask
      run = Ash.update!(run, %{}, action: :resume)

      kept = if rewrite || match?(%{"source" => "base"}, restored), do: nil, else: run.ref

      answered(st, {run, task, asked}, {rewrite, text, file}, kept)
    end
  end

  # `coding-loop/FR-790`: the worktree's uncommitted files go under a ref before the switch, so it
  # meets a clean tree; `loop: [answer_keeps_uncommitted: false]` keeps the refusal of a dirty one.
  defp set_aside(worktree, run, config) do
    if Keyword.get(config, :answer_keeps_uncommitted, true) do
      ref = "refs/loop/#{String.slice(run.id, 0, 8)}/#{run.task}-uncommitted"

      with %{} = aside <- Worktree.set_aside(worktree, ref) do
        same =
          run.ref != nil and
            Git.run(worktree, ["rev-parse", run.ref <> "^{tree}"]) == {:ok, aside.tree}

        Map.merge(aside, %{ref: ref, same: same})
      end
    end
  end

  # `coding-loop/FR-790`: after the kept diff is back, the files set aside go on top, uncommitted;
  # a conflict goes to the answer's turn. Files the answer could not put back stay under the ref.
  defp put_back(restored, %{aside: nil}, _run, _head), do: restored

  defp put_back(:ok, %{aside: %{same: true} = aside} = st, run, _head) do
    Git.run!(st.worktree, ["read-tree", "-u", "--reset", aside.tree])
    Git.run!(st.worktree, ["reset", "-q"])

    say_aside(
      st,
      run,
      aside,
      "the kept diff was already on the worktree, as #{aside.ref} holds it"
    )

    :ok
  end

  defp put_back(:ok, %{aside: aside} = st, run, head) do
    wt = st.worktree

    Git.run!(wt, [
      "reset",
      "-q",
      "--hard",
      Git.run!(wt, ["commit-tree", Worktree.snapshot_tree(wt), "-p", head, "-m", "restored"])
    ])

    picked = Git.run(wt, ["cherry-pick", "--no-commit", aside.commit])
    paths = unmerged(wt)
    _ = Git.run(wt, ["cherry-pick", "--quit"])
    Git.run!(wt, ["reset", "-q", head])

    case {picked, paths} do
      {{:ok, _}, _} ->
        say_aside(st, run, aside, "put back #{Enum.join(aside.files, ", ")} from #{aside.ref}")
        :ok

      {_, [_ | _]} ->
        say_aside(st, run, aside, "#{Enum.join(paths, ", ")} from #{aside.ref} conflict")
        {:conflict_in_turn, conflict} = in_turn(st, run.change, "uncommitted", paths, head)
        {:conflict_in_turn, Map.put(conflict, :ref, aside.ref)}

      {{:error, reason}, []} ->
        say_aside(st, run, aside, "#{aside.ref} stays aside: #{one_line(reason)}")
        :ok
    end
  end

  defp put_back(restored, %{aside: aside} = st, run, _head) do
    say_aside(st, run, aside, "#{Enum.join(aside.files, ", ")} stay under #{aside.ref}")
    restored
  end

  defp say_aside(st, run, aside, line) do
    IO.puts("uncommitted files: " <> line)

    record(st, run, run.change, "worktree_restored", %{
      "source" => "uncommitted",
      "ref" => aside.ref,
      "files" => aside.files,
      "note" => line
    })
  end

  # `coding-loop/FR-462`: what an earlier delivery left in the worktree goes under a
  # ref of the run, so the kept tree restores and the branch switches on a clean one.
  # Any other change stays in the file for the restore to name (`coding-loop/FR-381/S4`).
  defp settle_left(root, loop, run) do
    ref = "refs/loop/#{String.slice(run.id, 0, 8)}/left-#{System.os_time(:millisecond)}"

    case delivery_left?(run) && Worktree.settle(loop.worktree, ref) do
      {:kept, commit} ->
        data = %{"ref" => ref, "commit" => commit, "worktree" => loop.worktree}
        record(%{loop: loop, root: root}, run, run.change, "worktree_settled", data)
        :ok

      _clean_or_not_left ->
        :ok
    end
  end

  # An earlier answer resumed `run` and no verdict followed it.
  defp delivery_left?(run) do
    newest =
      Event
      |> Ash.Query.filter(task_run_id == ^run.id and kind in ["answered", "verdict"])
      |> Ash.Query.sort(seq: :desc)
      |> Ash.Query.limit(1)
      |> Ash.read_one!()

    match?(%{kind: "answered"}, newest)
  end

  # `coding-loop/FR-10150`: the base the answer merged may lock other deps than
  # the branch did when its slot was synced; they meet the merged lock before the
  # turn, else the run holds on `env:slot-deps` with no turn.
  defp merged_deps(st, run, task, {:merge, _base}) do
    case sync_deps(st, run, run.change) do
      :ok ->
        :ok

      {:error, reason} ->
        {_st, outcome} = deps_park(st, task, run, reason)
        {:ok, outcome}
    end
  end

  defp merged_deps(_st, _run, _task, _state), do: :ok

  defp answered(st, {run, task, asked}, {rewrite, text, file}, kept) do
    root = st.root
    head = Git.run!(st.worktree, ["rev-parse", "HEAD"])
    state = base_state(st)
    st = Map.put(st, :base_line, base_noted(st, run, state, head))

    # A worktree that held exactly the kept diff gets it back from the ref it was set aside under.
    restore = if match?(%{same: true}, st.aside), do: nil, else: kept
    on = if rewrite, do: :task, else: {:answer, run, task}
    restored = bring_base(st, run.change, restore, on, state)

    case put_back(restored, st, run, head) do
      :ok ->
        Inbox.withdraw_group(root, run, asked)

        with :ok <- merged_deps(st, run, task, state) do
          if direct?(st, kept, head),
            do: commit_answer(st, run, task, text),
            else: deliver(st, run, task, rewrite, text, file)
        end

      {:conflict_in_turn, conflict} ->
        Inbox.withdraw_group(root, run, asked)
        st = st |> Map.put(:conflict, conflict) |> Map.delete(:base_line)
        deliver(st, run, task, rewrite, text, file)

      {:error, reason} ->
        record(st, run, run.change, "verdict", %{
          "task" => run.task,
          "verdict" => "waiting",
          "ask" => asked,
          "ref" => run.ref,
          "reason" => reason
        })

        Ash.update!(run, %{ask: asked, ref: run.ref, session_id: run.session_id}, action: :park)

        {:error, "answer: #{reason}; run #{String.slice(run.id, 0, 8)} still waits on its ask"}

      {:unresolved, ask} ->
        Inbox.withdraw_group(root, run, asked)

        record(st, run, run.change, "verdict", %{
          "task" => run.task,
          "verdict" => "waiting",
          "ask" => ask,
          "ref" => run.ref
        })

        Ash.update!(run, %{ask: ask, ref: run.ref, session_id: run.session_id}, action: :park)
        {:ok, :waiting}

      {:conflict, ask, _paths} ->
        Inbox.withdraw_group(root, run, asked)

        record(st, run, run.change, "verdict", %{
          "task" => run.task,
          "verdict" => "waiting",
          "ask" => ask,
          "ref" => run.ref
        })

        Ash.update!(run, %{ask: ask, ref: run.ref, session_id: run.session_id}, action: :park)
        {:ok, :waiting}
    end
  end

  # `coding-loop/FR-606`: the verdict that parked `run` on a refused commit,
  # while its ask is still that refusal's.
  defp refused_commit(%{ask: "the repository's hook refused " <> _} = run) do
    Event
    |> Ash.Query.for_read(:refusals_of_run, %{task_run_id: run.id})
    |> Ash.read!()
    |> List.last()
    |> case do
      %{data: data} -> data
      nil -> nil
    end
  end

  defp refused_commit(_run), do: nil

  defp subject_answer(text) do
    case Regex.run(~r/\A\s*subject:[ \t]*(\S.*?)\s*\z/, text) do
      [_, subject] -> subject
      nil -> nil
    end
  end

  # A `subject:` answer commits the kept tree as it is only while it is the
  # tree the check passed: the kept diff is back on the head it was kept on
  # and the answer brought no base commit in.
  defp direct?(%{subject: subject, refused: %{"commit" => kind}} = st, kept, head)
       when is_binary(subject) and is_binary(kept) and kind in ["task", "repair"] do
    Git.run!(st.worktree, ["rev-parse", "HEAD"]) == head and
      Git.commit(st.worktree, kept <> "^") == head
  end

  defp direct?(_st, _kept, _head), do: false

  # `coding-loop/FR-606/S2`: commits the kept tree with the answer's subject
  # and closes the task with no turn and no check; refused again, the run
  # parks again with the new reason, or goes on with the coder where the
  # hook names a step of its own (`coding-loop/FR-826`).
  defp commit_answer(st, run, task, text) do
    kind = st.refused["commit"]
    commit = fn -> close_commit(st.worktree, kind, task, subject: st.subject) end
    data = Map.take(st.refused, ["note", "checked_tree"])

    resume = fn red ->
      reason = Prompt.findings("Its findings", agent_findings(red.findings))
      st = %{st | refused: %{"commit" => kind, "reason" => reason}}
      deliver(st, run, task, nil, text, nil)
    end

    case commit_or_park(st, run, task, {kind, commit, data}, %{resume: resume}) do
      {:parked, {:error, reason}} ->
        {:error, reason}

      {:ok, sha, dropped} ->
        record(st, run, task.change, "closed", answer_closed(st, run, task, {sha, dropped}))
        Ash.update!(run, %{session_id: run.session_id}, action: :converge)
        {:ok, :converged}

      {:parked, {_st, outcome}} ->
        {:ok, outcome}
    end
  end

  # The `closed` event of a task an answer committed: no turn, so no tokens.
  defp answer_closed(st, run, task, {sha, dropped}) do
    zero =
      Map.new(
        ~w(size peak tokens input cache_creation cache_read output weighted cost_usd wall_ms repairs),
        &{&1, 0}
      )

    zero
    |> Map.merge(trees(st, st.refused["checked_tree"], sha <> "^{tree}"))
    |> Map.merge(%{
      "task" => task.id,
      "note" => st.refused["note"],
      "commit" => sha,
      "session" => run.session_id,
      "role" => "coder",
      "radius" => Atom.to_string(st.radius[task.change]),
      "model" => st.session.model[:model],
      "estimate" => task[:estimate],
      "budget" => st.config[:session_tokens],
      "complete" => true,
      "first_pass" => nil,
      "restarted" => false,
      "overflow" => nil,
      "apps" => task[:apps],
      "dropped" => dropped,
      "answered" => true,
      "subject" => st.subject
    })
  end

  defp refused_turn(%{"commit" => kind, "reason" => reason}) do
    "The repository's hook refused the runner's #{kind} commit of the checked tree:\n" <>
      reason <>
      "\nThe tree is back in the worktree, uncommitted. Change what the answer asks; " <>
      "the runner checks and commits it again."
  end

  # `coding-loop/FR-375`: at the recorded path, from the branch, else the head the run
  # parked on, else the base. A recorded slot whose owner file names another loop, or
  # none, is not the loop's any more: the answer takes a slot of the pool in the same
  # order (`coding-loop/FR-587`). So is one another run of the loop still runs in: the
  # loop itself, or another answer (`coding-loop/FR-668`). A gone worktree outside this
  # host's slot root takes a slot here, or ends the run abandoned when its kept work is
  # not in this repository (`coding-loop/FR-2237`). `{:ok, restored | nil, loop}`.
  defp restore_worktree(root, {loop, run, brings}, {pool, config, _text} = slot, opts) do
    path = loop.worktree
    prepare = [prepare: Keyword.get(opts, :prepare, true), steps: config[:prepare]]

    taking =
      prepare ++
        [slot_waits: opts[:slot_waits], share: opts[:share], pool_profile: opts[:pool_profile]]

    cond do
      Slot.slot?(path) and not answer_holds?(loop, run, path) ->
        take_slot(root, {loop, run, brings}, slot, taking)

      File.dir?(path) ->
        {:ok, nil, loop}

      pool && Path.dirname(path) != Path.expand(pool.dir) ->
        rehome(root, {loop, run, brings}, slot, taking)

      true ->
        _ = Git.run(root, ["worktree", "prune"])

        {source, from, added} =
          restore_from(root, run, brings, fn
            {:checkout, branch} -> Worktree.checkout(root, path, branch, prepare)
            {:create, branch, at} -> Worktree.create(root, path, branch, at, prepare)
          end)

        with :ok <- step("add the worktree #{path} from #{source} #{from}", added),
             do: {:ok, %{"source" => source, "from" => from, "worktree" => path}, loop}
    end
  end

  defp rehome(root, {loop, run, _brings} = parked, {pool, _config, _text} = slot, taking) do
    kept = run.ref || "refs/heads/" <> run.branch
    from = loop.worktree

    if Git.commit(root, kept) do
      with {:ok, restored, loop} <- take_slot(root, parked, slot, taking),
           do: {:ok, Map.put(restored, "rehomed_from", from), loop}
    else
      reason =
        "its worktree #{loop.worktree} lies outside this host's slot root #{pool.dir} " <>
          "and its kept work #{kept} is not in this repository"

      Inbox.abandon_run(root, run, reason)
      Lagrange.Loop.Store.LoopMove.settle_loop(loop.id)
      IO.puts("run #{String.slice(run.id, 0, 8)} abandoned: #{reason}")
      {:ok, :abandoned}
    end
  end

  # The recorded slot is the answer's while its owner file names the loop and no
  # other run of the loop is `running` in it.
  defp answer_holds?(loop, run, path) do
    Slot.owner(path) == loop.id and
      TaskRun
      |> Ash.Query.for_read(:of_loop, %{loop_id: loop.id})
      |> Ash.Query.filter(id != ^run.id and state == :running)
      |> Ash.read!()
      |> Enum.empty?()
  end

  defp restore_from(root, run, brings, add) do
    cond do
      Git.commit(root, "refs/heads/" <> run.branch) ->
        {"branch", run.branch, add.({:checkout, run.branch})}

      run.ref && Git.commit(root, run.ref) ->
        {"ref", run.ref, add.({:create, run.branch, run.ref <> "^"})}

      true ->
        {"base", brings, add.({:create, run.branch, brings})}
    end
  end

  defp take_slot(_root, {loop, _run, _brings}, {nil, _config, _text}, _opts),
    do:
      {:error,
       "answer: the slot #{loop.worktree} is no longer loop #{String.slice(loop.id, 0, 8)}'s " <>
         "and the host profile gives no pool to take another from"}

  defp take_slot(root, {loop, run, brings}, {pool, config, text}, opts) do
    taking =
      Keyword.merge(opts,
        slots: pool,
        owner: loop.id,
        slot_waits:
          slot_waits(root, loop, pool, config,
            slot_waits: opts[:slot_waits],
            pool_profile: opts[:pool_profile]
          )
      )

    {source, from, taken} =
      restore_from(root, run, brings, fn
        {:checkout, branch} -> Worktree.checkout(root, nil, branch, taking)
        {:create, branch, at} -> Worktree.create(root, nil, branch, at, taking)
      end)

    case taken do
      {:ok, slot} ->
        loop = Ash.update!(loop, %{worktree: slot}, action: :place)
        {:ok, %{"source" => source, "from" => from, "worktree" => slot, "slot" => true}, loop}

      {:error, :slot_timeout} ->
        answer_slot_timeout(root, {loop, run}, pool, {config[:slot_wait_minutes], text})

      error ->
        step("take a slot of #{pool.dir} from #{source} #{from}", error)
    end
  end

  @no_slot "no free slot of"

  # The run stays `waiting` on its ask; the answer stays in the event for the
  # watch's delivery (`coding-loop/FR-462`). Not `slot_timeout`: that one makes
  # the watch start the change again.
  defp answer_slot_timeout(root, {loop, run}, pool, {minutes, text}) do
    short = String.slice(run.id, 0, 8)

    record(%{loop: loop, root: root}, run, run.change, "answer_slot_timeout", %{
      "pool" => pool.dir,
      "minutes" => minutes,
      "holders" => Gc.holders(Slot.held(pool.dir)),
      "run" => short,
      "task" => run.task,
      "answer" => text
    })

    {:error,
     "answer: #{@no_slot} #{pool.dir} in #{minutes} minutes; run #{short} " <>
       "still waits on its ask, the answer kept"}
  end

  @limit_wait "limit refused:"

  # `coding-loop/FR-10328`: a usage limit or egress refusal during a delivery is a wait.
  defp limit_wait({kind, text}) when kind in [:limited, :no_egress], do: {:limit, text}
  defp limit_wait(_reason), do: nil

  @doc """
  Whether the answer error `reason` is a wait that counts towards no try: no free slot
  (`coding-loop/FR-587`) or a usage limit refusal (`coding-loop/FR-10328`).
  """
  @spec wait?(term()) :: boolean()
  def wait?(reason),
    do:
      slot_wait?(reason) or
        (is_binary(reason) and String.starts_with?(reason, "answer: #{@limit_wait}"))

  @doc "Whether the answer error `reason` is a wait for a free slot (`coding-loop/FR-587`)."
  @spec slot_wait?(term()) :: boolean()
  def slot_wait?(reason),
    do: is_binary(reason) and String.starts_with?(reason, "answer: #{@no_slot}")

  defp gone(st),
    do:
      "The run's earlier work is gone: its worktree, branch and kept diff were " <>
        "removed, and the worktree starts again from the base #{st.brings}."

  defp step(_name, :ok), do: :ok

  defp step(name, {:error, reason}), do: {:error, "answer: #{name}: #{one_line(reason)}"}

  defp deliver(st, run, task, rewrite, text, file) do
    worktree = st.worktree
    conflict = Map.get(st, :conflict)
    head = if conflict, do: conflict.head, else: Git.run!(worktree, ["rev-parse", "HEAD"])
    fixed = Prompt.fields(worktree, task, st.config, st.session.model, 0)

    case answer_prompt(st, run, task, rewrite, fixed, text, file) do
      {:parked, {_st, outcome}} ->
        {:ok, outcome}

      {st, prompt, resume} ->
        deliver_turn(st, {run, task, fixed}, {prompt, resume}, {head, text, conflict})
    end
  end

  defp deliver_turn(st, {run, task, fixed}, {{kind, prompt}, resume}, {head, text, conflict}) do
    worktree = st.worktree

    prompt =
      if match?(%{"source" => "base"}, st.restored), do: prompt <> "\n" <> gone(st), else: prompt

    {kind, prompt} = conflict_prompt(st, run, task, {kind, prompt}, conflict)

    prompt =
      if line = Map.get(st, :base_line), do: prompt <> "\n" <> line, else: prompt

    prompt =
      if refused = Map.get(st, :refused),
        do: prompt <> "\n" <> refused_turn(refused),
        else: prompt

    ctx = %{
      task: task,
      skill: nil,
      fixed: fixed,
      findings: [],
      handoff: "",
      brief: "",
      switch: nil
    }

    {_st, outcome} =
      attempt(st, run, task, %{
        prompt: prompt,
        resume: resume,
        role: :coder,
        kind: kind,
        repairs: 0,
        restarted: false,
        continues: 0,
        from_tree: Worktree.snapshot_tree(worktree),
        failures: %{},
        start_peak: st.session.peak,
        first_pass: nil,
        turns: [],
        scrs: Enum.uniq(scrs(worktree, run.change) ++ kept_scrs(worktree, run)),
        ctx: ctx,
        answer: %{head: head, text: text, conflict: conflict}
      })

    case outcome do
      {:undelivered, {:limit, text}} ->
        {:error,
         "answer: #{@limit_wait} #{text}; run #{String.slice(run.id, 0, 8)} still waits on its " <>
           "ask, the answer kept for the next delivery"}

      {:undelivered, fault} ->
        {:error,
         "the answer was not delivered: #{fault}\nrun #{run.id} still waits on a person " <>
           "with its kept diff; answer it again once that is fixed"}

      outcome ->
        {:ok, outcome}
    end
  end

  # coding-loop/FR-382: an answer that met a conflict hands it to its coder as the conflict kind.
  defp conflict_prompt(_st, _run, _task, kind_prompt, nil), do: kind_prompt

  defp conflict_prompt(st, run, task, {_kind, prompt}, conflict) do
    args = %{
      prompt: prompt,
      conflict: conflict,
      worktree: st.worktree,
      brings: st.brings,
      ref: run.ref
    }

    {Turn.Conflict, Turn.Conflict.prompt(task, args)}
  end

  defp kept_scrs(_wt, %{ref: nil}), do: []

  defp kept_scrs(wt, run) do
    dir = Path.join(["openspec", "changes", run.change, "scr"])

    case Git.run(wt, ["diff", "--name-only", run.ref <> "^", run.ref, "--", dir]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      {:error, _} -> []
    end
  end

  # `coding-loop/FR-382`: the conflict an answer's turn took, if the turn left it.
  defp left_conflict(st, %{conflict: %{} = conflict}) do
    wt = st.worktree
    base = Git.commit(wt, base_ref(st))

    merged =
      base != nil and
        match?({:ok, _}, Git.run(wt, ["merge-base", "--is-ancestor", base, "HEAD"]))

    if Git.commit(wt, "MERGE_HEAD") != nil or not merged or
         Enum.any?(conflict.paths, &marked?(wt, &1)),
       do: conflict
  end

  defp left_conflict(_st, _answer), do: nil

  defp marked?(wt, path) do
    case File.read(Path.join(wt, path)) do
      {:ok, body} -> Regex.match?(~r/^(<{7}|>{7})( |$)/m, body)
      {:error, _} -> false
    end
  end

  defp parked_on_conflict(st, run, task, conflict, session_id) do
    Git.run!(st.worktree, ["reset", "-q", "--hard", conflict.head])
    Git.run!(st.worktree, ["clean", "-q", "-fd"])
    ask = conflict_ask(st, task.change, conflict.paths)

    record(st, run, task.change, "verdict", %{
      "task" => task.id,
      "verdict" => "waiting",
      "ask" => ask,
      "ref" => run.ref
    })

    Ash.update!(run, %{ask: ask, ref: run.ref, session_id: session_id}, action: :park)
    {%{st | session: nil, last_check: nil}, :waiting}
  end

  defp parked(root, prefix) do
    runs =
      TaskRun
      |> Ash.Query.for_read(:in_repo, %{repo_root: root, prefix: prefix})
      |> Ash.read!()

    case runs do
      [%{state: :waiting} = run] -> {:ok, run}
      [run] -> {:error, "run #{run.id} is #{run.state}, not waiting on a person"}
      [] -> {:error, "no run of #{root} starts with #{prefix}"}
      _ -> {:error, "#{prefix} names more than one run; give more of its id"}
    end
  end

  defp task_of(worktree, run) do
    case Enum.filter(Tasks.all(worktree, run.change), &(&1.id == run.task)) do
      [task] -> {:ok, Map.put(task, :change, run.change)}
      [] -> repair_of(run)
    end
  end

  @doc """
  Why the waiting `run` of `root` can never resume, or `nil`: its change is
  archived on the base, or its task is in neither the tasks.md of its kept
  ref or its branch (of the base when the branch is gone) nor a recorded repair.
  """
  @spec left(Path.t(), struct()) :: String.t() | nil
  def left(root, run) do
    base = Gatehouse.Base.ref(root)
    ref = if run.branch && Git.commit(root, run.branch), do: run.branch, else: base

    cond do
      Blocked.archived?(root, base, run.change) ->
        "its change #{run.change} is archived on #{base}"

      not Enum.any?([run.ref, ref], &(&1 && listed?(root, &1, run))) and
          match?({:error, _}, repair_of(run)) ->
        "task #{run.task} is in neither tasks.md of #{ref} nor a recorded repair"

      true ->
        nil
    end
  end

  defp listed?(root, ref, run) do
    case Git.run(root, ["show", "#{ref}:openspec/changes/#{run.change}/tasks.md"]) do
      {:ok, body} -> Enum.any?(Gatehouse.OpenSpec.Tasks.parse(body), &(&1.id == run.task))
      {:error, _} -> false
    end
  end

  defp repair_of(run) do
    Event
    |> Ash.Query.for_read(:repairs_of_task, %{
      loop_id: run.loop_id,
      change: run.change,
      task: run.task
    })
    |> Ash.read!()
    |> List.last()
    |> case do
      %{data: %{"kind" => kind, "text" => text}} when is_binary(text) ->
        {:ok, Finish.recorded_repair(run.change, String.to_existing_atom(kind), run.task, text)}

      _ ->
        {:error, "run #{run.id}'s task #{run.task} is in neither tasks.md nor a recorded repair"}
    end
  end

  defp rewrite_reason(run, text) do
    overflow? = is_binary(run.ask) and String.starts_with?(run.ask, "overflow:")

    case Regex.run(~r/\A\s*rewrite\b[\s:,-]*(.*)\z/s, text) do
      nil ->
        {:ok, nil}

      _ when not overflow? ->
        {:error, "run #{run.id} did not overflow; a rewrite answers an overflow's ask"}

      [_, ""] ->
        {:error, "a rewrite needs a stated reason: rewrite: REASON"}

      [_, reason] ->
        {:ok, String.trim(reason)}
    end
  end

  # A session at its `session_spend` takes no further call (`coding-loop/FR-285`), so its answer
  # opens a new one, as an overflow's does.
  defp answer_prompt(st, run, task, nil, fixed, text, file) do
    if match?("overflow:" <> _, run.ask) or st.session.spent >= session_total(st.config) do
      new_session_prompt(st, run, task, fixed, text, file)
    else
      prompt = Turn.Answer.prompt(task, %{fixed: fixed, text: text, file: file})
      {st, {Turn.Answer, prompt}, run.session_id}
    end
  end

  # `coding-loop/FR-606`: a refused revert commit parks the run on the ref
  # that still holds the overflow's kept tree.
  defp answer_prompt(st, run, task, reason, fixed, _text, _file) do
    case revert_stable(st.worktree, since(st, st.worktree), task) do
      {:refused, output} -> {:parked, refused(st, run, task, {"revert", output, run.ref}, %{})}
      reverted -> rewrite_prompt(st, run, task, {reason, reverted}, fixed)
    end
  end

  defp new_session_prompt(st, run, task, fixed, text, file) do
    note = List.last(overflow_notes(run)) || %{}

    ctx = %{
      fixed: fixed,
      task: task,
      skill: nil,
      brief: Handoff.brief(st.worktree, task.change, task.text),
      handoff: Handoff.build(st.worktree, task.change, since(st, st.worktree), [], note)
    }

    prompt = Turn.Answer.prompt(task, %{overflow: note, ctx: ctx, text: text, file: file})
    {%{st | session: %{st.session | id: nil, peak: 0}}, {Turn.Answer, prompt}, nil}
  end

  defp rewrite_prompt(st, run, task, {reason, reverted}, fixed) do
    notes = overflow_notes(run)

    record(st, run, task.change, "outcome", %{
      "task" => task.id,
      "outcome" => "rewrite",
      "reason" => reason,
      "reverted" => reverted,
      "ref" => run.ref,
      "apps" => task.apps
    })

    ctx = %{
      fixed: fixed,
      task: task,
      skill: nil,
      brief: Handoff.brief(st.worktree, task.change, task.text),
      handoff:
        Handoff.build(st.worktree, task.change, since(st, st.worktree), [], List.last(notes))
    }

    prompt = Turn.Rewrite.prompt(task, %{ctx: ctx, notes: notes, reason: reason})
    {%{st | session: %{st.session | id: nil, peak: 0}}, {Turn.Rewrite, prompt}, nil}
  end

  defp overflow_notes(run) do
    Event
    |> Ash.Query.for_read(:overflows_of_run, %{task_run_id: run.id})
    |> Ash.read!()
    |> Enum.map(& &1.data["note"])
    |> Enum.reject(&is_nil/1)
  end

  defp revert_stable(worktree, base, task) do
    stable =
      ~r/^(\S+) #{Regex.escape(task.change)}: task #{Regex.escape(task.id)}\.\d+, a stable part of /

    shas =
      for line <-
            worktree |> Git.run!(["log", "--format=%H %s", "#{base}..HEAD"]) |> String.split("\n"),
          [_, sha] <- [Regex.run(stable, line)],
          do: sha

    if shas != [] do
      tasks = Path.relative_to(Tasks.file(worktree, task.change), worktree)
      for sha <- shas, do: unapply(worktree, sha, tasks)
      remove_subtasks(worktree, task)
      message = "#{task.change}: revert the stable parts of task #{task.id} for a rewrite"

      case Worktree.commit(worktree, message) do
        {:ok, _} -> shas
        {:error, reason} -> {:refused, reason}
      end
    else
      shas
    end
  end

  defp unapply(worktree, sha, tasks) do
    diff =
      Git.run!(worktree, ["diff", "--binary", "#{sha}~1", sha, "--", ".", ":(exclude)#{tasks}"])

    Gatehouse.TempPath.with_path("loop-revert", fn patch ->
      File.write!(patch, diff <> "\n")
      Git.run!(worktree, ["apply", "-R", "--index", patch])
    end)
  end

  defp remove_subtasks(worktree, task) do
    path = Tasks.file(worktree, task.change)
    lines = path |> File.read!() |> String.split("\n")
    File.write!(path, lines |> Enum.reject(&subtask?(&1, task.id)) |> Enum.join("\n"))
  end

  # An indented task numbered `ID.N` (`coding-loop/FR-2045`: through the one reader).
  defp subtask?(line, id) do
    with true <- String.starts_with?(line, [" ", "\t"]),
         %{id: sub} when is_binary(sub) <- Gatehouse.OpenSpec.Tasks.line(line),
         "." <> rest <- String.replace_prefix(sub, id, "") do
      rest =~ ~r/^\d+$/
    else
      _ -> false
    end
  end

  defp scr_of(nil), do: nil

  defp scr_of(ask) do
    case Regex.run(~r/change request filed: (\S+);/, ask) do
      [_, file] -> file
      nil -> nil
    end
  end
end
