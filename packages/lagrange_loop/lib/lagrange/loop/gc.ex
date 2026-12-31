defmodule Lagrange.Loop.Gc do
  @moduledoc """
  Finds what the loop left behind (`coding-loop/FR-026`): the worktrees
  and branches of runs that ended, and `loop/` branches the base already
  holds. A parked run, a live run and a branch the loop did not make are
  kept; a run whose runner died is named as interrupted and kept, its row ended
  once it holds no lease. A warm
  slot (`Lagrange.Loop.Slot`) is never removed as a worktree: the slot of
  a loop that ended goes back to its pool (`coding-loop/FR-449`), a parked
  run's changes kept under its ref first (`coding-loop/FR-587`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Inbox, Reap, Slot, Watch, Worktree}
  require Ash.Query
  require Logger

  alias Lagrange.Loop.Store.{Event, Lease, Loop, LoopMove, TaskRun}

  @parked [:waiting, :stalled]

  @doc """
  What `gc` would do in `root` against the local branch `base`:
  `{:worktree, path}`, `{:branch, name}`, `{:attic, name, commits, ref}`
  before the branch of a name holding commits the base lacks, kept at `ref`
  (`coding-loop/FR-510`),
  `{:kept_branch, name, path}` for a branch checked out in a worktree gc
  keeps (`coding-loop/FR-511`), `{:interrupted, loop_id}`,
  `{:parked, run, loop_id, ask}`, the ask's first line, `{:unclean, path}`
  for a worktree with uncommitted changes, and, with `slots:` (the pool
  directory), `{:slot, path, base, owner}` for each slot whose holder has ended,
  parked or not, or is unknown, and whose taker's process is gone
  (`Slot.live?/1`). Worktrees come from git, not from the store
  (`coding-loop/FR-352`): the store says which are in use. `worktrees:
  false` leaves them out.
  """
  @spec plan(Path.t(), String.t(), keyword()) :: [tuple()]
  def plan(root, base, opts \\ []) do
    loops = Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()
    branches = local_branches(root)
    parked = parked_runs(root)
    {kept, ended, interrupted} = sort(loops, parked)
    keep = MapSet.new(Enum.flat_map(kept ++ interrupted, &own_branches/1))

    in_use = MapSet.new(for l <- kept, l.worktree, do: l.worktree)
    recorded = MapSet.new(for l <- ended, l.worktree, do: l.worktree)

    parked_branches =
      MapSet.new(for {_, runs} <- parked, r <- runs, r.branch, do: r.branch)

    tree =
      if opts[:worktrees] == false,
        do: [],
        else: classify(root, base, in_use, recorded, parked_branches, opts[:ttl_days])

    removed = for {:worktree, _, b} <- tree, b, do: b
    worktrees = for {:worktree, path, _} <- tree, do: {:worktree, path}
    aged = for {:aged, path, b} <- tree, do: {:aged, path, b}
    unclean = for {:unclean, path, _} <- tree, do: {:unclean, path}

    keep =
      MapSet.union(
        keep,
        MapSet.new(for {kind, _, b} <- tree, kind in [:unclean, :aged], b, do: b)
      )

    slots = slots(root, base, opts[:slots])

    leaving =
      MapSet.new(for({:worktree, p} <- worktrees, do: p) ++ for({:slot, p, _, _} <- slots, do: p))

    checked =
      Map.new(
        for {path, b} <- git_worktrees(root), b, not MapSet.member?(leaving, path), do: {b, path}
      )

    gone =
      for b <- Enum.uniq(branches ++ removed),
          not MapSet.member?(keep, b),
          b in removed or b in Enum.flat_map(ended, &own_branches/1) or
            merged_loop_branch?(root, b, base),
          a <- branch_actions(root, b, base, checked),
          do: a

    held =
      for l <- kept, run <- Map.get(parked, l.id, []) do
        {:parked, String.slice(run.id, 0, 8), l.id,
         run.ask |> to_string() |> String.split("\n") |> hd()}
      end

    worktrees ++
      aged ++ unclean ++ slots ++ gone ++ Enum.map(interrupted, &{:interrupted, &1.id}) ++ held
  end

  @doc """
  The `:slot` actions of `plan/3` alone: each slot of the pool directory `dir`
  whose holder has ended. It reads the loops that hold a slot and asks git
  nothing, so a watch may ask it every tick; `plan/3` also asks git for each
  loop branch of the repository.
  """
  @spec slots(Path.t(), String.t(), Path.t() | nil) :: [tuple()]
  def slots(root, base, dir) do
    held = for {path, owner} <- Slot.held(dir), not Slot.live?(path), do: {path, owner}
    owners = for {_, owner} <- held, uuid?(owner), uniq: true, do: owner

    # A loop that ended holds no slot, parked or not: `return_slot/3` keeps a
    # parked run's changes first (`coding-loop/FR-587`). A parked loop whose run
    # an answer resumed holds the slot the answer took until its turn ends, and
    # a slot whose taker lives is held from its take (`coding-loop/FR-836`).
    {kept, _ended, interrupted} = sort(loops_of(root, owners), parked_runs(root))

    holders =
      MapSet.new(for l <- kept ++ interrupted, is_nil(l.outcome) or answering?(l), do: l.id)

    for {path, owner} <- held,
        not MapSet.member?(holders, owner),
        do: {:slot, path, base, owner}
  end

  defp loops_of(_root, []), do: []

  defp loops_of(root, ids) do
    Loop
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(id in ^ids)
    |> Ash.read!()
  end

  # Every worktree on a `plan/` or `loop/` branch, and the recorded worktree
  # of an ended loop, that no live, interrupted or parked run uses: removed
  # when recorded as ended, or clean and held by the base; listed unclean
  # when it holds uncommitted changes.
  defp classify(root, base, in_use, recorded, parked_branches, ttl_days) do
    for {path, branch} <- git_worktrees(root),
        not Slot.slot?(path),
        not MapSet.member?(in_use, path),
        not MapSet.member?(parked_branches, branch),
        kind = kind(root, base, path, branch, recorded, ttl_days),
        do: {kind, path, branch}
  end

  # What gc does with one worktree no live or parked run uses: remove it
  # when the store says its loop ended, or it is clean and the base holds it;
  # list it unclean when it has changes; age it out, saving the changes, once
  # it is older than `ttl_days` (`coding-loop/FR-353`).
  defp kind(_root, base, path, branch, recorded, ttl_days) do
    removable? = MapSet.member?(recorded, path) or (loop_branch?(branch) and merged?(path, base))
    ours? = removable? or loop_branch?(branch)
    aged? = ours? and aged?(path, ttl_days)

    cond do
      removable? and not dirty?(path) -> :worktree
      aged? -> :aged
      removable? -> :unclean
      true -> nil
    end
  end

  defp aged?(_path, nil), do: false

  defp aged?(path, ttl_days) do
    last_change(path) < System.os_time(:second) - ttl_days * 86_400
  end

  # The newest sign of life: the head commit, the worktree directory, its
  # index and each changed file.
  defp last_change(path) do
    index = Git.run(path, ["rev-parse", "--path-format=absolute", "--git-path", "index"])
    commit = Git.run(path, ["log", "-1", "--format=%ct"])

    changed =
      case Git.run(path, ["--no-optional-locks", "status", "--porcelain"]) do
        {:ok, out} ->
          for <<_::binary-size(3), file::binary>> <- String.split(out, "\n", trim: true),
              do: Path.join(path, String.trim(file, "\""))

        _ ->
          []
      end

    times =
      for p <- [path | changed] ++ List.wrap(elem_ok(index)),
          {:ok, %{mtime: m}} <- [File.stat(p, time: :posix)],
          do: m

    Enum.max([parse_int(elem_ok(commit)) | times])
  end

  defp elem_ok({:ok, v}), do: v
  defp elem_ok(_), do: nil

  defp parse_int(nil), do: 0

  defp parse_int(s) do
    case Integer.parse(s) do
      {n, _} -> n
      :error -> 0
    end
  end

  defp loop_branch?(b), do: is_binary(b) and String.starts_with?(b, ["loop/", "plan/"])

  defp merged?(path, base),
    do: match?({:ok, _}, Git.run(path, ["merge-base", "--is-ancestor", "HEAD", base]))

  defp dirty?(path) do
    case Git.run(path, ["--no-optional-locks", "status", "--porcelain"]) do
      {:ok, ""} -> false
      _ -> true
    end
  end

  @doc "The linked worktrees of `root` as `{path, branch | nil}`, from git."
  @spec git_worktrees(Path.t()) :: [{Path.t(), String.t() | nil}]
  def git_worktrees(root) do
    main = Path.expand(root)

    root
    |> Git.run!(["worktree", "list", "--porcelain"])
    |> String.split("\n\n", trim: true)
    |> Enum.map(fn block ->
      lines = String.split(block, "\n", trim: true)

      path =
        Enum.find_value(lines, "", fn
          "worktree " <> p -> p
          _ -> nil
        end)

      branch =
        Enum.find_value(lines, fn
          "branch refs/heads/" <> b -> b
          _ -> nil
        end)

      {path, branch}
    end)
    |> Enum.reject(fn {path, _} -> Path.expand(path) == main end)
  end

  @doc """
  Applies `plan`'s removals in `root`; parked and unclean entries are left
  in place, and an interrupted loop that holds no lease and whose owner is
  gone ends `failed` (`coding-loop/FR-2261`). Before a worktree goes, the files under it its
  own account cannot remove are listed: each one owned by an account of
  `accounts:` is removed as that account through `lagrange-as`, never
  `sudo rm`; a file of any other owner, or a failed removal, keeps the
  worktree whole (`coding-loop/FR-352`). A branch whose attic write failed
  stays. Returns `%{done: actions, failed: [{worktree, [{file, owner}]}],
  errors: [{branch_action, git_first_line}]}`. Options (the `:gc_removal` application env wins, for tests): `:accounts`, `:helper`, `:sudo` (`nil` runs
  the helper directly) and `:owner_of` (a path's owner name).
  """
  @spec apply(Path.t(), [tuple()], keyword()) :: %{
          done: [tuple()],
          failed: [tuple()],
          errors: [tuple()]
        }
  def apply(root, actions, opts \\ []) do
    cfg = Keyword.merge(opts, Application.get_env(:lagrange_loop, :gc_removal, []))

    results =
      for a <- actions, match?({:worktree, _}, a) or match?({:aged, _, _}, a) do
        path = elem(a, 1)

        case save_attic(root, a) do
          :ok -> {a, remove_worktree(root, path, cfg)}
          {:error, why} -> {a, {:error, [{path, why}]}}
        end
      end

    failed = for {a, {:error, files}} <- results, do: {elem(a, 1), files}
    failed_paths = Enum.map(failed, &elem(&1, 0))

    done_trees =
      for {a, :ok} <- results, elem(a, 1) not in failed_paths, do: a

    done_slots =
      for {:slot, path, base, owner} = a <- actions,
          return_or_set_aside(root, path, base, owner) == :ok,
          do: a

    attics = for {:attic, b, _, ref} = a <- actions, do: {a, b, keep_branch(root, b, ref)}
    unkept = for {_, b, {:error, line}} <- attics, into: %{}, do: {b, line}

    branches =
      for {:branch, b} = a <- actions do
        case Map.fetch(unkept, b) do
          {:ok, line} -> {a, {:error, "attic not written: " <> line}}
          :error -> {a, delete_branch(root, b)}
        end
      end

    Git.run(root, ["worktree", "prune"])

    closed = for {:interrupted, id} = a <- actions, close(root, id), do: a
    if closed != [], do: Lagrange.Loop.Reap.reap(root)

    done =
      done_trees ++
        for({a, _, :ok} <- attics, do: a) ++
        for({a, :ok} <- branches, do: a) ++ done_slots ++ closed

    %{done: done, failed: failed, errors: for({a, {:error, line}} <- branches, do: {a, line})}
  end

  # `coding-loop/FR-2261`: an interrupted loop that holds no lease ends failed
  # with an `orphaned` event, as `mix lagrange.loop reap` ends one.
  defp close(root, id) do
    with {:ok, %{outcome: nil} = loop} <- Ash.get(Loop, id),
         false <- loop.owner != nil and Watch.alive?(loop.owner, Lagrange.Env.get("PATH", "")),
         false <-
           Lease
           |> Ash.Query.filter(loop_id == ^id and (is_nil(expires_at) or expires_at > now()))
           |> Ash.exists?() do
      Ash.create!(
        Event,
        %{
          loop_id: id,
          repo_root: root,
          change: List.first(loop.changes),
          kind: "orphaned",
          data: %{
            "owner" => loop.owner,
            "by" => "gc",
            "reason" => "gc: its owner is gone and it holds no key"
          }
        },
        action: :record
      )

      LoopMove.finish(loop, :failed)
      true
    else
      _ -> false
    end
  end

  defp delete_branch(root, b) do
    case Git.run(root, ["branch", "-D", b]) do
      {:ok, _} -> :ok
      {:error, {_, out}} -> {:error, first_line(out)}
    end
  end

  # Writes the worktree's uncommitted changes, untracked files included, as a
  # commit on `refs/loop-attic/<branch>` before an aged worktree goes, so a
  # person can recover them; a clean worktree needs none (`coding-loop/FR-353`).
  defp save_attic(_root, {:worktree, _}), do: :ok

  defp save_attic(_root, {:aged, path, branch}) do
    case Git.run(path, ["--no-optional-locks", "status", "--porcelain"]) do
      {:ok, ""} -> :ok
      {:ok, _} -> write_attic(path, branch || Path.basename(path))
      {:error, _} -> {:error, "attic not written"}
    end
  end

  defp write_attic(path, name) do
    index = Git.run!(path, ["rev-parse", "--path-format=absolute", "--git-path", "index"])

    Gatehouse.TempPath.with_path("gc-attic", fn tmp ->
      env = [{"GIT_INDEX_FILE", tmp}]

      File.cp!(index, tmp)

      with {:ok, _} <- Git.run(path, ["add", "-A"], env: env),
           {:ok, tree} <- Git.run(path, ["write-tree"], env: env),
           {:ok, commit} <-
             Git.run(path, ["commit-tree", tree, "-p", "HEAD", "-m", "gc attic: " <> name],
               env: env ++ identity()
             ),
           {:ok, _} <- Git.run(path, ["update-ref", "refs/loop-attic/" <> name, commit]) do
        :ok
      else
        _ -> {:error, "attic not written"}
      end
    end)
  end

  defp identity do
    [
      {"GIT_AUTHOR_NAME", "lagrange gc"},
      {"GIT_AUTHOR_EMAIL", "gc@lagrange.invalid"},
      {"GIT_COMMITTER_NAME", "lagrange gc"},
      {"GIT_COMMITTER_EMAIL", "gc@lagrange.invalid"}
    ]
  end

  @doc false
  @spec remove_worktree(Path.t(), Path.t(), keyword()) :: :ok | {:error, [{Path.t(), String.t()}]}
  def remove_worktree(root, path, cfg), do: Lagrange.Loop.PoolFiles.remove(root, path, cfg)

  @doc """
  Returns the slot at `path` to its pool for the loop `loop_id`, detached at
  `base` (`coding-loop/FR-587`), only while its owner file names that loop
  (`coding-loop/FR-835`): the owner is read and the slot returned under the
  pool's take lock, so a take cannot fall between them. Another owner, or
  none, leaves the slot as it is, records `slot_return_refused` and gives
  `:refused`. When the owner loop has a parked run, the slot's
  uncommitted changes are kept first: under the run's kept ref while git has
  none there, else under `refs/loop-attic/<run>/<task>`, so a ref a park
  wrote is never moved. A `slot_returned` event then names the slot, the run
  and the ref. Its branches and kept refs remain. An owned slot directory that
  is no git worktree is set aside instead (`coding-loop/FR-2047`). With
  `locked: true` the caller already holds the take lock (a take's `:reclaim`).
  """
  @spec return_slot(Path.t(), Path.t(), String.t(), String.t() | nil, keyword()) ::
          :ok | :refused
  def return_slot(root, path, base, loop_id, opts \\ []) do
    if opts[:locked] do
      return_owned(root, path, base, loop_id)
    else
      case Slot.locked(path, fn -> return_owned(root, path, base, loop_id) end) do
        {:error, :busy} ->
          Logger.warning("slot #{path} not returned for #{loop_id}: its pool's take lock is busy")
          :refused

        returned ->
          returned
      end
    end
  end

  # `coding-loop/FR-2047`: a slot whose return raises is set aside, so one bad
  # slot never stops the watch.
  defp return_or_set_aside(root, path, base, owner) do
    return_slot(root, path, base, owner)
  rescue
    e -> set_aside(root, path, "failed its return: " <> Exception.message(e))
  end

  # Moves the slot's directory aside with its files, frees the slot, records
  # `slot_broken` and alerts the orchestrator once per moved directory. A
  # directory that cannot be moved keeps the slot held, since the next take
  # removes whatever lies at the slot's path (`Slot.switch/4`).
  defp set_aside(root, path, why) do
    aside = path <> ".broken-" <> Integer.to_string(System.os_time(:second))

    case if(File.exists?(path), do: File.rename(path, aside), else: :gone) do
      {:error, error} ->
        broken(
          root,
          path,
          why,
          nil,
          "it could not be moved aside (#{error}), so the slot stays held"
        )

      moved ->
        File.rm(path <> ".owner")
        _ = Git.run(root, ["worktree", "prune"])

        if moved == :ok,
          do:
            broken(
              root,
              path,
              why,
              aside,
              "its files are kept at #{aside} and the slot is free again"
            ),
          else: broken(root, path, why, nil, "nothing was moved and the slot is free again")
    end

    :ok
  end

  defp broken(root, path, why, aside, kept) do
    alert =
      Inbox.alert(root, nil, %{
        kind: "slot_broken",
        addressee: "orchestrator",
        key: "slot_broken:" <> (aside || path),
        reason: "slot #{path} #{why}; #{kept}",
        evidence: aside || path
      })

    if alert == :new,
      do:
        Ash.create!(
          Event,
          %{
            repo_root: root,
            kind: "slot_broken",
            data: %{"slot" => path, "aside" => aside, "why" => why}
          },
          action: :record
        )
  end

  defp return_owned(root, path, base, loop_id) do
    case Slot.owner(path) do
      ^loop_id when is_binary(loop_id) ->
        if File.dir?(path) and Git.gone?(path),
          do: set_aside(root, path, "is not a git worktree"),
          else: return_held(root, path, base, loop_id)

      owner ->
        refuse_return(root, path, loop_id, owner)
    end
  end

  defp refuse_return(root, path, loop_id, owner) do
    Logger.warning("slot #{path} not returned for #{loop_id}: its owner is #{inspect(owner)}")

    Ash.create!(
      Event,
      %{
        loop_id: if(uuid?(loop_id), do: loop_id),
        repo_root: root,
        kind: "slot_return_refused",
        data: %{"slot" => path, "by" => loop_id, "owner" => owner}
      },
      action: :record
    )

    :refused
  end

  defp uuid?(id) when is_binary(id), do: match?({:ok, _}, Ash.Type.UUID.cast_input(id, []))
  defp uuid?(_id), do: false

  defp return_held(root, path, base, owner) do
    run = root |> parked_runs() |> Map.get(owner, []) |> List.first()

    if run do
      ref = run.ref || "refs/loop/#{String.slice(run.id, 0, 8)}/#{run.task}"
      ref = if File.dir?(path) and dirty?(path), do: keep_parked(path, run, ref), else: ref

      Ash.create!(
        Event,
        %{
          loop_id: owner,
          task_run_id: run.id,
          repo_root: root,
          change: run.change,
          task: run.task,
          kind: "slot_returned",
          data: %{
            "slot" => path,
            "run" => String.slice(run.id, 0, 8),
            "ref" => ref,
            "base" => base
          }
        },
        action: :record
      )
    end

    Slot.return(path, base)
  end

  defp keep_parked(path, run, ref) do
    if match?({:ok, _}, Git.run(path, ["rev-parse", "--verify", "-q", ref])) do
      name = "#{String.slice(run.id, 0, 8)}/#{run.task}"
      :ok = write_attic(path, name)
      "refs/loop-attic/" <> name
    else
      {:ok, _} = Worktree.keep(path, ref)
      ref
    end
  end

  @doc """
  Whether a take may return the slot at `path` that `owner` holds
  (`coding-loop/FR-2245`): no live process holds it (`Slot.live?/1`) and
  `gone_holder?/1`.
  """
  @spec reclaimable?(Path.t(), String.t()) :: boolean()
  def reclaimable?(path, owner), do: not Slot.live?(path) and gone_holder?(owner)

  @doc """
  Whether the loop `owner` holds its slot no more (`coding-loop/FR-1505`):
  it ended and no answer resumed it, or it runs with a recorded process that
  is gone. A holder with no loop row is kept.
  """
  @spec gone_holder?(String.t()) :: boolean()
  def gone_holder?(owner) do
    case Ash.get(Loop, owner) do
      {:ok, %{outcome: nil, owner: nil}} -> false
      {:ok, %{outcome: nil} = l} -> not Watch.alive?(l.owner, Lagrange.Env.get("PATH", ""))
      {:ok, l} -> not answering?(l)
      _ -> false
    end
  end

  @doc """
  The holders of the slots `held` (`Slot.held/1`), for the slot wait of
  `coding-loop/FR-586`: by slot, its holder's loop id, changes and outcome
  (`running` while it has none) and, when a parked run keeps it, that run's
  short id and the first line of its ask.
  """
  @spec holders([{Path.t(), String.t()}]) :: [map()]
  def holders(held) do
    for {path, owner} <- held do
      loop = with {:ok, l} <- Ash.get(Loop, owner), do: l, else: (_ -> nil)
      run = loop && Enum.find(runs_of(loop.id), &(&1.state in @parked))

      %{
        "slot" => path,
        "loop" => owner,
        "changes" => if(loop, do: loop.changes, else: []),
        "outcome" =>
          if(loop && loop.outcome && not answering?(loop),
            do: to_string(loop.outcome),
            else: "running"
          ),
        "run" => run && String.slice(run.id, 0, 8),
        "ask" => run && run.ask |> to_string() |> String.split("\n") |> hd()
      }
    end
  end

  defp runs_of(loop_id),
    do: TaskRun |> Ash.Query.for_read(:of_loop, %{loop_id: loop_id}) |> Ash.read!()

  # A parked loop with a run back at `running`, or an ended one whose answer lives:
  # `Runner.answer/4` resumed it.
  defp answering?(%{outcome: nil}), do: false

  defp answering?(loop),
    do:
      (loop.outcome in @parked and Enum.any?(runs_of(loop.id), &(&1.state == :running))) or
        MapSet.member?(Reap.answering([loop.id]), loop.id)

  defp sort(loops, parked) do
    Enum.reduce(loops, {[], [], []}, fn l, {kept, ended, interrupted} ->
      cond do
        Map.has_key?(parked, l.id) or answering?(l) -> {[l | kept], ended, interrupted}
        is_nil(l.outcome) and alive?(l.owner) -> {[l | kept], ended, interrupted}
        is_nil(l.outcome) -> {kept, ended, [l | interrupted]}
        true -> {kept, [l | ended], interrupted}
      end
    end)
  end

  defp parked_runs(root) do
    TaskRun
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(state in ^@parked)
    |> Ash.read!()
    |> Enum.group_by(& &1.loop_id)
  end

  defp alive?(nil), do: false

  # A loop started under systemd records its unit; it is live while the unit
  # is active, however its pid fares (`coding-loop/FR-353`).
  defp alive?("lagrange-loop-" <> _ = unit) do
    case Application.get_env(:lagrange_loop, :systemctl) || System.find_executable("systemctl") do
      nil ->
        false

      systemctl ->
        match?(
          {"active\n", 0},
          Lagrange.Loop.Spawn.cmd(systemctl, ["--user", "is-active", unit],
            stderr_to_stdout: true,
            deadline: 60_000
          )
        )
    end
  end

  defp alive?(pid),
    do:
      match?(
        {_, 0},
        Lagrange.Loop.Spawn.cmd("kill", ["-0", pid], stderr_to_stdout: true, deadline: 10_000)
      )

  defp own_branches(l) do
    run = String.slice(l.id, 0, 8)
    Enum.flat_map(l.changes, &[Worktree.branch(&1, run), "plan/#{&1}/#{run}"])
  end

  defp local_branches(root) do
    root
    |> Git.run!([
      "for-each-ref",
      "--format=%(refname:short)",
      "refs/heads/loop/",
      "refs/heads/plan/"
    ])
    |> String.split("\n", trim: true)
  end

  defp merged_loop_branch?(root, branch, base) do
    String.starts_with?(branch, "loop/") and
      match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", branch, base]))
  end

  # `coding-loop/FR-511`: a branch checked out in a worktree gc keeps stays,
  # listed. `coding-loop/FR-510`: a branch holding commits the base lacks is
  # kept under `refs/loop-attic/<branch>` before it goes.
  defp branch_actions(root, b, base, checked) do
    case Map.fetch(checked, b) do
      {:ok, path} ->
        [{:kept_branch, b, path}]

      :error ->
        case Git.run(root, ["rev-list", "--count", "#{base}..refs/heads/#{b}"]) do
          {:ok, n} when n not in ["", "0"] ->
            [{:attic, b, String.to_integer(n), attic_ref(root, b)}, {:branch, b}]

          _ ->
            [{:branch, b}]
        end
    end
  end

  # `refs/loop-attic/<branch>`, or the same name with the head's sha8 when that
  # ref holds another commit: a branch that grew after an earlier copy keeps both.
  defp attic_ref(root, b) do
    ref = "refs/loop-attic/" <> b
    head = "refs/heads/" <> b

    with {:ok, _} <- Git.run(root, ["rev-parse", "--verify", "-q", ref]),
         {:error, _} <- Git.run(root, ["merge-base", "--is-ancestor", head, ref]),
         {:ok, sha} <- Git.run(root, ["rev-parse", "--verify", "-q", head]) do
      ref <> "-" <> String.slice(sha, 0, 8)
    else
      _ -> ref
    end
  end

  # The attic ref of a branch about to go: written when absent, kept when it
  # already holds the head, never moved off another commit.
  defp keep_branch(root, b, ref) do
    with {:ok, head} <- Git.run(root, ["rev-parse", "--verify", "-q", "refs/heads/#{b}"]) do
      case Git.run(root, ["rev-parse", "--verify", "-q", ref]) do
        {:ok, _} ->
          case Git.run(root, ["merge-base", "--is-ancestor", head, ref]) do
            {:ok, _} -> :ok
            _ -> {:error, "#{ref} holds another commit"}
          end

        _ ->
          case Git.run(root, ["update-ref", ref, head, ""]) do
            {:ok, _} -> :ok
            {:error, {_, out}} -> {:error, first_line(out)}
          end
      end
    else
      {:error, {_, out}} -> {:error, first_line(out)}
    end
  end

  defp first_line(out), do: out |> to_string() |> String.trim() |> String.split("\n") |> hd()
end
