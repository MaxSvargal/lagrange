defmodule Lagrange.Loop.Gc do
  @moduledoc """
  Finds what the loop left behind (`coding-loop/FR-026`): the worktrees
  and branches of runs that ended, and `loop/` branches the base already
  holds. A parked run, a live run and a branch the loop did not make are
  kept; a run whose runner died is named as interrupted and kept. A warm
  slot (`Lagrange.Loop.Slot`) is never removed as a worktree: the slot of
  a loop that ended goes back to its pool, and a parked run's loop keeps
  its slot (`coding-loop/FR-449`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Slot, Worktree}
  require Ash.Query

  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @parked [:waiting, :stalled]

  @doc """
  What `gc` would do in `root` against the local branch `base`:
  `{:worktree, path}`, `{:branch, name}`, `{:interrupted, loop_id}`,
  `{:parked, run, loop_id, ask}`, the ask's first line, `{:unclean, path}`
  for a worktree with uncommitted changes, and, with `slots:` (the pool
  directory), `{:slot, path, base}` for each slot whose holder is neither
  live, parked nor interrupted. Worktrees come from git, not from the store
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

    in_use = MapSet.new(for l <- kept ++ interrupted, l.worktree, do: l.worktree)
    recorded = MapSet.new(for l <- ended, l.worktree, do: l.worktree)

    parked_branches =
      MapSet.new(for {_, runs} <- parked, r <- runs, r.branch, do: r.branch)

    tree =
      if opts[:worktrees] == false,
        do: [],
        else: classify(root, base, in_use, recorded, parked_branches)

    removed = for {:worktree, _, b} <- tree, b, do: b
    worktrees = for {:worktree, path, _} <- tree, do: {:worktree, path}
    unclean = for {:unclean, path, _} <- tree, do: {:unclean, path}
    keep = MapSet.union(keep, MapSet.new(for {:unclean, _, b} <- tree, b, do: b))

    holders = MapSet.new(kept ++ interrupted, & &1.id)

    slots =
      for {path, owner} <- Slot.held(opts[:slots]),
          not MapSet.member?(holders, owner),
          do: {:slot, path, base}

    gone =
      for b <- Enum.uniq(branches ++ removed),
          not MapSet.member?(keep, b),
          b in removed or b in Enum.flat_map(ended, &own_branches/1) or
            merged_loop_branch?(root, b, base),
          do: {:branch, b}

    held =
      for l <- kept, run <- Map.get(parked, l.id, []) do
        {:parked, String.slice(run.id, 0, 8), l.id,
         run.ask |> to_string() |> String.split("\n") |> hd()}
      end

    worktrees ++
      unclean ++ slots ++ gone ++ Enum.map(interrupted, &{:interrupted, &1.id}) ++ held
  end

  # Every worktree on a `plan/` or `loop/` branch, and the recorded worktree
  # of an ended loop, that no live, interrupted or parked run uses: removed
  # when recorded as ended, or clean and held by the base; listed unclean
  # when it holds uncommitted changes.
  defp classify(root, base, in_use, recorded, parked_branches) do
    for {path, branch} <- git_worktrees(root),
        not Slot.slot?(path),
        not MapSet.member?(in_use, path),
        not MapSet.member?(parked_branches, branch),
        MapSet.member?(recorded, path) or (loop_branch?(branch) and merged?(path, base)),
        do: if(dirty?(path), do: {:unclean, path, branch}, else: {:worktree, path, branch})
  end

  defp loop_branch?(b), do: is_binary(b) and String.starts_with?(b, ["loop/", "plan/"])

  defp merged?(path, base),
    do: match?({:ok, _}, Git.run(path, ["merge-base", "--is-ancestor", "HEAD", base]))

  defp dirty?(path) do
    case Git.run(path, ["status", "--porcelain"]) do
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
  Applies `plan`'s removals in `root`; interrupted, parked and unclean
  entries are left in place. Before a worktree goes, the files under it its
  own account cannot remove are listed: each one owned by an account of
  `accounts:` is removed as that account through `lagrange-as`, never
  `sudo rm`; a file of any other owner, or a failed removal, keeps the
  worktree whole (`coding-loop/FR-352`). Returns `%{done: actions,
  failed: [{worktree, [{file, owner}]}]}`. Options (the `:gc_removal` application env wins, for tests): `:accounts`, `:helper`, `:sudo` (`nil` runs
  the helper directly) and `:owner_of` (a path's owner name).
  """
  @spec apply(Path.t(), [tuple()], keyword()) :: %{done: [tuple()], failed: [tuple()]}
  def apply(root, actions, opts \\ []) do
    cfg = Keyword.merge(opts, Application.get_env(:lagrange_loop, :gc_removal, []))

    results =
      for {:worktree, path} = a <- actions, do: {a, remove_worktree(root, path, cfg)}

    failed = for {{:worktree, path}, {:error, files}} <- results, do: {path, files}
    failed_paths = Enum.map(failed, &elem(&1, 0))

    done_trees =
      for {{:worktree, path} = a, :ok} <- results, path not in failed_paths, do: a

    for {:slot, path, base} <- actions, do: Slot.return(path, base)

    done_branches =
      for {:branch, b} = a <- actions, match?({:ok, _}, Git.run(root, ["branch", "-D", b])), do: a

    Git.run(root, ["worktree", "prune"])

    done =
      done_trees ++ done_branches ++ for({:slot, _, _} = a <- actions, do: a)

    %{done: done, failed: failed}
  end

  @doc false
  @spec remove_worktree(Path.t(), Path.t(), keyword()) :: :ok | {:error, [{Path.t(), String.t()}]}
  def remove_worktree(root, path, cfg) do
    foreign = foreign_files(path, cfg)
    accounts = Keyword.get(cfg, :accounts, [])
    {mine, stuck} = Enum.split_with(foreign, fn {_, owner} -> owner in accounts end)

    cond do
      stuck != [] ->
        {:error, stuck}

      true ->
        failed = for {file, owner} <- mine, not as_owner(owner, file, cfg), do: {file, owner}

        with [] <- failed,
             {:ok, _} <- Git.run(root, ["worktree", "remove", "--force", path]) do
          :ok
        else
          [_ | _] = failed -> {:error, failed}
          {:error, _} -> {:error, [{path, owner_of(path, cfg)}]}
        end
    end
  end

  defp as_owner(owner, file, cfg) do
    helper = Keyword.get(cfg, :helper, "/usr/local/bin/lagrange-as")
    args = [helper, owner, "rm", "-rf", "--", file]

    {cmd, argv} =
      case Keyword.get(cfg, :sudo, "sudo") do
        nil -> {helper, tl(args)}
        sudo -> {System.find_executable(sudo) || sudo, ["-n" | args]}
      end

    match?({_, 0}, System.cmd(cmd, argv, stderr_to_stdout: true))
  end

  # The paths under `path` its own account cannot remove: owned by another
  # uid, or inside a directory it cannot write, with their owners.
  defp foreign_files(path, cfg) do
    me = my_uid()
    walk(path, me, cfg, true) |> Enum.reverse()
  end

  defp walk(dir, me, cfg, top?) do
    case File.ls(dir) do
      {:ok, names} ->
        writable? = writable?(dir, me)

        for name <- names, not (top? and name == ".git"), reduce: [] do
          acc ->
            file = Path.join(dir, name)

            case File.lstat(file) do
              {:ok, %{uid: uid}} when uid != me ->
                [{file, owner_of(file, cfg)} | acc]

              {:ok, %{type: :directory}} ->
                sub = walk(file, me, cfg, false)
                if writable?, do: sub ++ acc, else: sub ++ [{file, owner_of(file, cfg)} | acc]

              {:ok, _} ->
                if writable?, do: acc, else: [{file, owner_of(file, cfg)} | acc]

              {:error, _} ->
                acc
            end
        end

      {:error, _} ->
        [{dir, owner_of(dir, cfg)}]
    end
  end

  defp writable?(dir, me) do
    case File.lstat(dir) do
      {:ok, %{uid: ^me, mode: mode}} -> Bitwise.band(mode, 0o200) != 0
      _ -> false
    end
  end

  defp my_uid do
    {out, 0} = System.cmd("id", ["-u"])
    String.to_integer(String.trim(out))
  end

  defp owner_of(path, cfg) do
    case Keyword.get(cfg, :owner_of) do
      fun when is_function(fun, 1) ->
        fun.(path)

      _ ->
        with {:ok, %{uid: uid}} <- File.lstat(path),
             {name, 0} <- System.cmd("id", ["-nu", to_string(uid)], stderr_to_stdout: true) do
          String.trim(name)
        else
          _ -> "unknown"
        end
    end
  end

  @doc "Whether a task run of the loop `loop_id` waits on an ask or stalled (`coding-loop/FR-374`)."
  @spec parked?(Path.t(), String.t()) :: boolean()
  def parked?(root, loop_id), do: Map.has_key?(parked_runs(root), loop_id)

  defp sort(loops, parked) do
    Enum.reduce(loops, {[], [], []}, fn l, {kept, ended, interrupted} ->
      cond do
        l.outcome in @parked or Map.has_key?(parked, l.id) -> {[l | kept], ended, interrupted}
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

  defp alive?(pid),
    do: match?({_, 0}, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))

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
end
