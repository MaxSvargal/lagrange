defmodule Lagrange.Loop.Watch do
  @moduledoc """
  The watch (`coding-loop/FR-015`, `coding-loop/FR-016`,
  `coding-loop/FR-017`, `coding-loop/FR-038`): each tick fetches the
  base, reads the change metadata at its commit through the product's
  dialect, and starts a loop for each approved, planned change whose
  dependencies are archived, whose locks are free and that no one else
  claims (`coding-loop/FR-241`), again from its branch when its loops were
  only orphaned (`coding-loop/FR-015`), and a plan run for each change that needs
  a plan. Last, it hands the base head to the staging deploy
  (`Lagrange.Loop.Staging`, `coding-loop/FR-045`). `decide/2` is the start rule, a pure
  function of the base's changes, the live loops and the holds; blast
  radius is not in it.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Gatehouse.OpenSpec.{Escalation, Metadata, Roadmap, Tree}
  alias Lagrange.Loop.{BaseProof, Claims, Config, Git, HostProfile, Inbox, Locks, Preflight}
  alias Lagrange.Loop.{PriorityHold, StreamCost, Tasks}
  alias Lagrange.Loop.Store.{Event, Hold, Loop}

  @type row :: %{
          id: String.t(),
          status: String.t() | nil,
          planned: boolean(),
          plan_ready: boolean(),
          open: [String.t()],
          dangling: [String.t()],
          priority: integer() | nil,
          stream: String.t() | nil,
          locks: [String.t()],
          apps: [String.t()],
          tasks: non_neg_integer(),
          specs: boolean(),
          state: atom(),
          person: [String.t()],
          radius: String.t() | nil
        }

  @doc """
  One read of the base: fetches it, reads its changes, starts what the
  start rule allows and records what waits. Options: `:base`, `:start`
  (`fn kind, changes, opts -> any end`, run for each loop the tick
  creates; the default runs it in a task), `:worktrees`, `:staging` (the
  options of `Lagrange.Loop.Staging.tick/4`), and the runner options
  passed through. Returns the decision with the commit read.
  """
  @spec tick(Path.t(), keyword()) :: map()
  def tick(root, opts \\ []) do
    root = Path.expand(root)
    config = Config.load(root)
    base = opts[:base] || Gatehouse.Base.ref(root)
    Git.fetch_base(root, base)
    commit = Git.run!(root, ["rev-parse", base <> "^{commit}"])
    view = view(root, commit, opts)
    settings = Gatehouse.OpenSpec.settings(view)
    rows = read(view, settings)
    orphans(root)
    Inbox.withdraw(root, view)
    live = live(root)
    claimed = claimed(root, live)
    {proving, unproven} = base_proofs(root, base, rows, config, opts[:profile])
    {ran, resume, exhausted} = ran(root, commit)
    exhausted(root, exhausted, rows)

    ctx = %{
      paused: paused(root),
      unprioritized: PriorityHold.reason(root),
      streams: StreamCost.check(root, rows, config),
      limit: Lagrange.Loop.Limits.turns(),
      plan_approval: config[:plan_approval],
      line_tasks: config[:line_tasks],
      followups: Lagrange.Loop.Followup.open(root, rows),
      followups_max: config[:followups_max],
      ran: ran,
      planning: planning(root),
      claimed: claimed,
      proving: proving,
      unproven: unproven
    }

    decision = decide(rows, Map.put(ctx, :live, live))

    {lines, lost} = Enum.split_with(decision.start, &Enum.all?(&1, fn c -> claim(root, c) end))
    {plans, lost_plans} = Enum.split_with(decision.plan, &claim(root, &1))

    decision = %{
      decision
      | start: lines,
        plan: plans,
        waiting:
          decision.waiting ++
            for(c <- List.flatten(lost) ++ lost_plans, do: {c, "claimed elsewhere"})
    }

    started =
      Enum.map(
        decision.start,
        &launch(root, "code", &1, rows, commit, base, Keyword.put(opts, :resume, resume))
      )

    planned = Enum.map(decision.plan, &launch(root, "plan", [&1], rows, commit, base, opts))
    Inbox.waits(root, decision.waiting)

    decision =
      Map.merge(decision, %{commit: commit, loops: started ++ planned, rows: rows, view: view})

    if decision.start == [] and decision.plan == [] and live == [],
      do: Inbox.digest(root, commit, rows, config)

    staging_opts = Keyword.merge([base: base, worktrees: opts[:worktrees]], opts[:staging] || [])
    Map.put(decision, :staging, Lagrange.Loop.Staging.tick(root, commit, config, staging_opts))
  end

  @doc """
  The start rule over the base's `rows` and `ctx` (`:live` loops as
  `%{changes, locks, kind}`, `:paused`, `:limit`, `:plan_approval`,
  `:line_tasks`, `:followups`, `:followups_max`, `:ran`, `:planning`, and
  optionally `:claimed`, the holders of changes others claim, `:unprioritized`, the reason `coding-loop/FR-233` holds changes
  without a priority, and `:streams`, the reason by stream name that
  `coding-loop/FR-031` holds it, `:proving`, the reason by change that
  `coding-loop/FR-260` holds it while its start commit is being proved, and
  `:unproven`, the unproven start commit by change, of which one line per
  commit starts in a tick).
  Returns `%{start: [line], plan: [change], waiting: [{change, reason}]}`,
  each line a list of changes in run order.
  """
  @spec decide([row()], map()) :: map()
  def decide(rows, ctx) do
    by_id = Map.new(rows, &{&1.id, &1})

    drafts =
      Enum.count(rows, &(MapSet.member?(ctx.followups, &1.id) and &1.status in [nil, "draft"]))

    backlog = drafts > ctx.followups_max
    held = for l <- ctx.live, l.kind == "code", do: {holder(l.changes), l.locks}
    room = room(ctx)

    approved =
      rows
      |> Enum.filter(&(&1.status == "approved" and &1.planned))
      |> Enum.reject(&MapSet.member?(ctx.ran, &1.id))
      |> Enum.sort_by(&order/1)

    {ready, blocked} = Enum.split_with(approved, &(&1.open == [] and &1.dangling == []))

    waiting =
      for r <- blocked do
        {r.id, dependency_reason(r)}
      end

    {starts, waiting, _held} =
      Enum.reduce(ready, {[], waiting, held}, fn r, {starts, waiting, held} ->
        cond do
          ctx.paused ->
            {starts, [{r.id, ctx.paused} | waiting], held}

          holder = ctx[:claimed][r.id] ->
            {starts, [{r.id, "waiting on the claim held by #{holder}"} | waiting], held}

          reason = unprioritized(r, ctx) ->
            {starts, [{r.id, reason} | waiting], held}

          reason = StreamCost.held(r, ctx) ->
            {starts, [{r.id, reason} | waiting], held}

          backlog and not MapSet.member?(ctx.followups, r.id) ->
            {starts,
             [
               {r.id,
                "the follow-up backlog of #{drafts} drafts is over followups_max #{ctx.followups_max}"}
               | waiting
             ], held}

          reason = ctx[:proving][r.id] ->
            {starts, [{r.id, reason} | waiting], held}

          length(starts) >= room ->
            {starts, [{r.id, "the machine's limit of #{ctx.limit} loops at once"} | waiting],
             held}

          exclusive = behind_exclusive(r, starts, waiting, by_id) ->
            {starts, [{r.id, "waiting behind exclusive change #{exclusive}"} | waiting], held}

          conflict = Locks.conflict(r.locks, held) ->
            {lock, holder} = conflict

            {starts, [{r.id, "waiting on #{Locks.describe(lock)} held by #{holder}"} | waiting],
             held}

          true ->
            {starts ++ [r], waiting, held ++ [{holder([r.id]), r.locks}]}
        end
      end)

    {lines, waiting} = lines(starts, waiting, by_id, ctx)
    {lines, waiting} = one_prover(lines, waiting, ctx)

    {plan_rows, plan_claimed} =
      if ctx.paused,
        do: {[], []},
        else:
          rows |> Enum.filter(&plan?(&1, ctx)) |> Enum.split_with(&is_nil(ctx[:claimed][&1.id]))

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
        if room == :infinity, do: ids, else: Enum.take(ids, max(room - length(lines), 0))
      end)

    %{start: lines, plan: plans, waiting: Enum.reverse(waiting)}
  end

  defp one_prover(lines, waiting, ctx) do
    unproven = ctx[:unproven] || %{}

    {lines, {waiting, _taken}} =
      Enum.flat_map_reduce(lines, {waiting, %{}}, fn line, {waiting, taken} ->
        shas = line |> Enum.map(&unproven[&1]) |> Enum.reject(&is_nil/1)

        case Enum.find(shas, &Map.has_key?(taken, &1)) do
          nil ->
            {[line], {waiting, Enum.reduce(shas, taken, &Map.put_new(&2, &1, holder(line)))}}

          sha ->
            reason =
              "the base #{String.slice(sha, 0, 8)} is being proved by #{taken[sha]} first"

            {[], {Enum.reduce(line, waiting, &[{&1, reason} | &2]), taken}}
        end
      end)

    {lines, waiting}
  end

  defp base_proofs(root, base, rows, config, profile) do
    case profile || HostProfile.load(root) do
      {:error, _} ->
        {%{}, %{}}

      {:ok, profile} ->
        base_proofs(root, base, rows, config, profile)

      profile ->
        dir = HostProfile.proofs_dir(profile)

        ats =
          for r <- rows, r.status == "approved", do: {r.id, Git.start_point(root, base, [r.id])}

        states =
          ats
          |> Enum.map(&elem(&1, 1))
          |> Enum.uniq()
          |> Map.new(&{&1, base_state(root, &1, config, dir)})

        {for({id, at} <- ats, {:proving, reason} <- [states[at]], into: %{}, do: {id, reason}),
         for({id, at} <- ats, {:unproven, sha} <- [states[at]], into: %{}, do: {id, sha})}
    end
  end

  defp base_state(root, at, config, dir) do
    with sha when is_binary(sha) <- Git.commit(root, at),
         nil <- Preflight.proven(root, at, config[:finish_gate]) do
      case BaseProof.prover(dir, BaseProof.mirror(root, at), sha) do
        nil -> {:unproven, sha}
        by -> {:proving, "the base #{String.slice(sha, 0, 8)} is being proved by #{by}"}
      end
    else
      _ -> nil
    end
  end

  defp unprioritized(%{priority: nil}, %{unprioritized: reason}) when is_binary(reason),
    do: reason

  defp unprioritized(_row, _ctx), do: nil

  defp room(%{limit: nil}), do: :infinity
  defp room(%{limit: n, live: live}), do: max(n - length(live), 0)

  defp order(r), do: {r.priority || :infinity, r.id}

  defp holder(changes), do: Enum.join(changes, "+") <> "'s loop"

  defp dependency_reason(%{open: open, dangling: dangling}) do
    named = Enum.map(dangling, &"#{&1}, which names no change")
    "waiting on " <> Enum.join(open ++ named, ", ")
  end

  defp behind_exclusive(r, starts, waiting, by_id) do
    if starts == [] do
      Enum.find_value(waiting, fn {id, _reason} ->
        e = by_id[id]

        if e && id != r.id && "exclusive" in e.locks && e.open == [] && order(e) < order(r),
          do: id
      end)
    end
  end

  defp plan?(r, ctx) do
    cond do
      MapSet.member?(ctx.planning, r.id) -> false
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
              if t.id != r.id and not MapSet.member?(taken, t.id) and t.apps == r.apps and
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
          r.apps == first.apps,
          do: r

    Enum.reduce(joiners, {line, waiting}, fn r, {line, waiting} ->
      if tasks(line) + r.tasks <= ctx.line_tasks and
           Enum.all?(r.open, fn dep -> Enum.any?(line, &(&1.id == dep)) end),
         do: {line ++ [r], List.keydelete(waiting, r.id, 0)},
         else: {line, waiting}
    end)
  end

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

  @doc "One line per tick: the commit read, what started and what waits."
  @spec summary(map()) :: String.t()
  def summary(decision) do
    waiting = Enum.map(decision.waiting, fn {id, reason} -> "\n  #{id}: #{reason}" end)

    "#{String.slice(decision.commit, 0, 12)}: started #{inspect(decision.start)}, planning #{inspect(decision.plan)}, waiting #{length(decision.waiting)}" <>
      staging(decision[:staging]) <> Enum.join(waiting)
  end

  defp staging(nil), do: ""
  defp staging(:off), do: ""
  defp staging({:waiting, reason}), do: ", staging waits: #{reason}"
  defp staging({:deployed, %{commit: c}}), do: ", staging deployed #{String.slice(c, 0, 12)}"
  defp staging({:failed, %{step: step}}), do: ", staging failed at #{step} and is held"

  @doc "The changes on the base under `view`, as rows of the start rule."
  @spec read(Path.t(), keyword()) :: [row()]
  def read(view, settings) do
    roadmap = Roadmap.build(view, settings)
    tree = Tree.load(view, settings)
    by_id = Map.new(tree.changes, &{&1.id, &1})
    dangling = Enum.group_by(roadmap.dangling, &elem(&1, 0), &elem(&1, 1))

    for row <- roadmap.changes, change = by_id[row.id] do
      keys = Locks.contract_keys(view, change.dir, settings)

      %{
        id: row.id,
        status: row.status,
        planned: Roadmap.planned?(view, change, settings),
        plan_ready: Metadata.text(change.metadata, "plan") == "ready",
        open: row.open_dependencies,
        dangling: Map.get(dangling, row.id, []),
        priority: priority(Metadata.text(change.metadata, "priority")),
        stream: Metadata.text(change.metadata, "stream"),
        locks: Locks.of(keys, row.exclusive),
        apps: apps(keys),
        tasks: length(Tasks.open(view, row.id)),
        specs: File.dir?(Path.join([view, change.dir, "specs"])),
        state: row.state,
        person: Escalation.reasons(view, settings, change),
        radius: row.radius,
        origin: row.origin
      }
    end
  end

  defp priority(nil), do: nil

  defp priority(text) do
    case Integer.parse(text) do
      {n, ""} -> n
      _ -> nil
    end
  end

  defp apps(nil), do: []

  defp apps(keys) do
    case Gatehouse.OpenSpec.Contract.parse(JSON.encode!(keys)) do
      {:ok, %{scenarios: scenarios}} ->
        scenarios |> Enum.map(& &1.app) |> Enum.reject(&is_nil/1) |> Enum.uniq() |> Enum.sort()

      _ ->
        []
    end
  end

  @doc """
  A detached checkout of `commit` beside the loop's worktrees, made once
  and moved on each read, where the dialect reads the base.
  """
  @spec view(Path.t(), String.t(), keyword()) :: Path.t()
  def view(root, commit, opts) do
    dir =
      Path.join(
        opts[:worktrees] || worktrees_dir(root, opts[:profile]),
        "watch"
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

  defp claim(root, change),
    do: not match?({:taken, _}, Claims.claim(root, change, Claims.loop(root)))

  @doc "The live loops of `root`: `%{loop, changes, locks, kind}`."
  @spec live(Path.t()) :: [map()]
  def live(root) do
    Loop
    |> Ash.Query.for_read(:live, %{repo_root: root})
    |> Ash.read!()
    |> Enum.map(&%{loop: &1, changes: &1.changes, locks: &1.locks, kind: &1.kind})
  end

  defp claimed(root, live) do
    running = for l <- live, c <- l.changes, into: MapSet.new(), do: c
    loop = Claims.loop(root)

    for {change, holder} <- Claims.read(root), reduce: %{} do
      acc ->
        cond do
          not Claims.mine?(holder, loop) ->
            Map.put(acc, change, holder)

          MapSet.member?(running, change) ->
            acc

          true ->
            Claims.release(root, change, loop)
            acc
        end
    end
  end

  @orphan_limit 3

  # `{ran, resume, exhausted}`: the changes a code loop ran, loops refused at a base commit
  # other than `commit` aside, less those whose every loop was orphaned fewer than
  # `@orphan_limit` times; `resume`, the branch of the newest such loop by change;
  # `exhausted`, the changes orphaned that often, with the newest loop.
  defp ran(root, commit) do
    {refused, loops} =
      Loop
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "code")
      |> Ash.read!()
      |> Enum.split_with(&(&1.outcome == :refused))

    held = for l <- refused, l.commit == commit, c <- l.changes, into: MapSet.new(), do: c

    orphaned =
      Event
      |> Ash.Query.for_read(:in_repo, %{repo_root: root})
      |> Ash.Query.filter(kind == "orphaned")
      |> Ash.read!()
      |> MapSet.new(& &1.loop_id)

    by_change =
      for l <- loops,
          c <- l.changes,
          reduce: %{},
          do: (acc -> Map.update(acc, c, [l], &(&1 ++ [l])))

    Enum.reduce(by_change, {held, %{}, %{}}, fn {change, [newest | _] = ls},
                                                {ran, resume, exhausted} ->
      cond do
        not Enum.all?(ls, &MapSet.member?(orphaned, &1.id)) ->
          {MapSet.put(ran, change), resume, exhausted}

        length(ls) >= @orphan_limit ->
          {MapSet.put(ran, change), resume, Map.put(exhausted, change, {length(ls), newest})}

        true ->
          {ran, resume_from(root, resume, change, ls), exhausted}
      end
    end)
  end

  defp resume_from(root, resume, change, loops) do
    loops
    |> Enum.map(&Lagrange.Loop.Worktree.branch(change, String.slice(&1.id, 0, 8)))
    |> Enum.find(&Git.commit(root, "refs/heads/" <> &1))
    |> case do
      nil -> resume
      branch -> Map.put(resume, change, branch)
    end
  end

  defp exhausted(root, exhausted, rows) do
    approved = for r <- rows, r.status == "approved", into: MapSet.new(), do: r.id

    keys =
      for {change, {n, loop}} <- exhausted, MapSet.member?(approved, change) do
        key = "orphaned:#{change}:#{loop.id}"

        Inbox.open(root, %{
          kind: "orphaned",
          addressee: "person",
          change: change,
          reason:
            "its loops were orphaned #{n} times in a row; the watch no longer restarts it: run it by hand with mix lagrange.loop run #{change} --from #{String.slice(loop.id, 0, 8)}",
          evidence: "mix lagrange.loop log #{String.slice(loop.id, 0, 8)}",
          key: key
        })

        key
      end

    Inbox.close(root, "orphaned:", keys)
  end

  defp planning(root) do
    root
    |> live()
    |> Enum.filter(&(&1.kind == "plan"))
    |> Enum.flat_map(& &1.changes)
    |> MapSet.new()
  end

  defp orphans(root) do
    for %{loop: loop} <- live(root), loop.owner && not alive?(loop.owner) do
      Ash.create!(
        Event,
        %{loop_id: loop.id, repo_root: root, kind: "orphaned", data: %{"owner" => loop.owner}},
        action: :record
      )

      Ash.update!(loop, %{outcome: :failed}, action: :finish)
    end
  end

  defp alive?(owner) do
    if owner == System.pid(),
      do: true,
      else: match?({_, 0}, System.cmd("kill", ["-0", owner], stderr_to_stdout: true))
  end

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
    from = Map.take(resume, changes)
    opts = if from == %{}, do: opts, else: Keyword.put(opts, :from, from)

    locks =
      rows |> Enum.filter(&(&1.id in changes)) |> Enum.flat_map(& &1.locks) |> Enum.uniq()

    locks = if kind == "plan", do: [], else: locks

    loop =
      Ash.create!(
        Loop,
        %{
          repo_root: root,
          changes: changes,
          base: base,
          kind: kind,
          commit: commit,
          locks: locks,
          owner: System.pid()
        },
        action: :start
      )

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: hd(changes),
        kind: "watch_started",
        data: %{
          "commit" => commit,
          "kind" => kind,
          "changes" => changes,
          "locks" => locks,
          "resumed" => from
        }
      },
      action: :record
    )

    depends = Map.new(rows, &{&1.id, Enum.filter(&1.open, fn d -> d in changes end)})

    case Keyword.get(opts, :start, :task) do
      :task ->
        runner_opts = Keyword.merge(opts, loop: loop, base: base, depends: depends)
        Task.start(fn -> guarded(root, kind, changes, loop, runner_opts) end)

      fun when is_function(fun, 3) ->
        fun.(kind, changes, Keyword.merge(opts, loop: loop, base: base, depends: depends))
    end

    loop
  end

  defp guarded(root, kind, changes, loop, opts) do
    run(root, kind, changes, opts)
  rescue
    e ->
      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: hd(changes),
          kind: "crashed",
          data: %{"error" => Exception.format(:error, e, __STACKTRACE__)}
        },
        action: :record
      )

      Ash.update!(Ash.get!(Loop, loop.id), %{outcome: :failed}, action: :finish)
  end

  @doc "Runs a loop the watch started: a coding loop, or a plan run."
  @spec run(Path.t(), String.t(), [String.t()], keyword()) :: term()
  def run(root, "code", changes, opts), do: Lagrange.Loop.Runner.run(root, changes, opts)
  def run(root, "plan", [change], opts), do: Lagrange.Loop.PlanRun.run(root, change, opts)

  # The profile's worktrees directory (`coding-loop/FR-140`), else beside the checkout.
  defp worktrees_dir(root, nil), do: Path.join(Path.dirname(root), Path.basename(root) <> ".loop")
  defp worktrees_dir(_root, profile), do: Lagrange.Loop.HostProfile.worktrees_dir(profile)
end
