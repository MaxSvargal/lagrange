defmodule Lagrange.Loop.Worktree do
  @moduledoc """
  A change's worktree and branch `loop/<change>/<run>` (`coding-loop/FR-001`),
  its task commits, and a parked task's diff kept under a ref of its run
  (`coding-loop/FR-033`). Every worktree or slot it places has the merge
  drivers of `mix setup` registered (`coding-loop/FR-2692`).
  """
  @moduledoc tier: :internal

  require Logger

  alias Gatehouse.OpenSpec.DepsCache
  alias Gatehouse.OpenSpec.LaneNew
  alias Gatehouse.OpenSpec.TaskCommit
  alias Gatehouse.OpenSpec.WorktreeReady
  alias Lagrange.Loop.{Git, Pin, Prepared, ServiceUnit, Slot, Warm}

  @prepare [["deps.get"], ["compile"], ["gatehouse.githooks"]]
  # The commit hook runs the guards through Mix, which compiles a product whose build here is stale.
  @commit_seconds 3600

  @doc "The branch of `change` in the loop run `run`."
  @spec branch(String.t(), String.t()) :: String.t()
  def branch(change, run), do: "loop/#{change}/#{run}"

  @doc """
  Adds a worktree at `path` on a new branch `branch` cut from `from`, a
  commit-ish of `repo`, and prepares it as a session's checkout is
  prepared (`testing/FR-1003`) unless `prepare: false`. A prepared worktree
  is then checked against its `mix.lock`, fetched once when its dependencies
  do not match, and `{:error, {:not_ready, line}}` when that fetch does not
  mend them; `ready: false` skips the check (`coding-loop/FR-832`).

  With `slots:` (a pool, `Lagrange.Loop.Slot`) the checkout is instead a
  warm slot of that pool taken for `owner:` (`coding-loop/FR-447`), waiting
  while the pool is full, and the result is `{:ok, slot}`; `path` is not
  used. A slot of the pool that has the branch checked out is the one taken,
  waited for while another loop holds it (`coding-loop/FR-2244`).
  Files an ended loop left changed or untracked in the taken slot are
  first kept under `refs/loop/salvage/<slot>/<time>`, recorded `salvaged`. A
  slot `Lagrange.Loop.Slot.switch/4` leaves dirty, or whose files cannot be
  kept, is held as broken (`Lagrange.Loop.Slot.broken/2`) and another taken. `:slot_waits` holds options of `Lagrange.Loop.Slot.wait/3`; a wait
  past its deadline is `{:error, :slot_timeout}`. With `share: true` (a
  turn of the run may go as a pool user) the slot is shared with its pool's
  group first (`deployment/FR-525`, `Lagrange.Loop.Slot.share/2`) and its
  `prepared` event holds `repaired`. A cold worktree's
  preparation records its cost in `repo` too.
  """
  @spec create(Path.t(), Path.t(), String.t(), String.t(), keyword()) ::
          :ok | {:ok, Path.t()} | {:error, term()}
  def create(repo, path, branch, from, opts \\ []) do
    if pool = opts[:slots] do
      slotted(repo, pool, {:create, branch, from}, from, opts)
    else
      File.mkdir_p!(Path.dirname(path))

      with {:ok, _} <- Git.run(repo, ["worktree", "add", "-b", branch, path, from]),
           do: placed(repo, path, opts)
    end
  end

  @doc """
  Adds a worktree at `path` on the existing `branch`, prepared as `create/5`
  prepares one; with `slots:` a slot of that pool, `{:ok, slot}`. With
  `warm:` (the warm store) and no pool, the worktree is first seeded from
  the seed of its lock key when that is whole, as `warm/3` seeds a slot.
  """
  @spec checkout(Path.t(), Path.t(), String.t(), keyword()) ::
          :ok | {:ok, Path.t()} | {:error, term()}
  def checkout(repo, path, branch, opts \\ []) do
    if pool = opts[:slots] do
      slotted(repo, pool, {:checkout, branch}, branch, opts)
    else
      File.mkdir_p!(Path.dirname(path))

      with {:ok, _} <- Git.run(repo, ["worktree", "add", path, branch]),
           do: placed(repo, path, opts)
    end
  end

  defp placed(repo, path, opts) do
    drivers(path)
    LaneNew.node_modules(repo, path)
    source = seeded(path, opts[:warm])

    if Keyword.get(opts, :prepare, true) do
      prep = [root: repo, source: source, offline: source == "seed"]

      with :ok <- prepare(path, Keyword.merge(prep_opts(opts), prep)),
           do: ready(path, opts)
    else
      :ok
    end
  end

  # The drivers name the scripts of the checkout's own gatehouse, at the place
  # it has in the loop's project, so every worktree of the repository finds them.
  defp drivers(path) do
    case gatehouse() do
      nil ->
        :ok

      package ->
        rel = Path.relative_to(package, File.cwd!())
        Gatehouse.MergeDrivers.register(path, Path.join(rel, "priv/tasks_merge.exs"))
    end
  rescue
    error -> Logger.warning("merge drivers of #{path}: " <> Exception.message(error))
  end

  defp gatehouse do
    key = {__MODULE__, :gatehouse, File.cwd!()}

    with :unset <- :persistent_term.get(key, :unset) do
      package = Mix.Project.deps_paths()[:gatehouse]
      :persistent_term.put(key, package)
      package
    end
  end

  defp seeded(_path, nil), do: "cold"

  defp seeded(path, warm) do
    key = Warm.key_of_dir(path)
    if key && Warm.seed_slot(warm, key, path) == :hit, do: "seed", else: "cold"
  end

  defp ready(path, opts) do
    with true <- Keyword.get(opts, :ready, true) != false,
         false <- remote?(opts),
         {:refused, :not_ready, line} <-
           WorktreeReady.check(path, cmd: opts[:cmd] || (&Prepared.run_mix/3), build: false) do
      {:error, {:not_ready, line}}
    else
      _ready_or_off -> :ok
    end
  end

  defp slotted(repo, pool, how, from, opts) do
    waits =
      Keyword.take(opts, [:waiting, :sleep, :every_ms]) ++
        (opts[:slot_waits] || []) ++ [branch: {repo, elem(how, 1)}]

    case Slot.wait(pool, opts[:owner], waits) do
      {:ok, slot} ->
        Git.unlock(slot)

        with :ok <- salvage(repo, slot, opts[:owner]),
             {:error, {why, out}} when why in [:dirty, :unread] <- Slot.switch(repo, slot, how) do
          Slot.broken(slot, out)
          slotted(repo, pool, how, from, opts)
        else
          {:error, {:salvage, why}} ->
            Slot.broken(slot, why)
            slotted(repo, pool, how, from, opts)

          switched ->
            switched(repo, pool, slot, from, switched, opts)
        end

      {:error, :timeout} ->
        {:error, :slot_timeout}
    end
  end

  # A slot taken with work an ended loop left in it (changed or untracked
  # files, in a repository git still reads) keeps that work under `refs/loop/salvage/<slot>/<time>` with a
  # `salvaged` event before the switch resets it; a save that fails leaves
  # the slot held as broken, its files as they are.
  defp salvage(repo, slot, taker) do
    if File.exists?(Path.join(slot, ".git")) and
         match?({:ok, _}, Git.run(slot, ["rev-parse", "--git-common-dir"])) and
         Git.changed(slot) != [] do
      files = Git.changed(slot)
      branch = Git.run!(slot, ["rev-parse", "--abbrev-ref", "HEAD"])
      time = Calendar.strftime(DateTime.utc_now(), "%Y%m%dT%H%M%SZ")
      ref = "refs/loop/salvage/#{Path.basename(slot)}/#{time}"
      {:ok, commit} = keep(slot, ref)

      Ash.create!(
        Lagrange.Loop.Store.Event,
        %{
          repo_root: repo,
          kind: "salvaged",
          data: %{
            "slot" => slot,
            "ref" => ref,
            "commit" => commit,
            "branch" => branch,
            "files" => files,
            "taker" => taker
          }
        },
        action: :record
      )

      :ok
    else
      :ok
    end
  rescue
    e -> {:error, {:salvage, "its work could not be saved: " <> Exception.message(e)}}
  end

  defp switched(repo, pool, slot, from, switched, opts) do
    with :ok <- switched,
         repaired = if(opts[:share] == true, do: Slot.share(slot)),
         :ok <- warm(repo, slot, Keyword.merge(opts, warm: pool[:warm], repaired: repaired)) do
      {:ok, slot}
    else
      error ->
        Slot.return(slot, from)
        error
    end
  end

  defp prep_opts(opts) do
    Keyword.merge(Keyword.take(opts, [:cmd, :clock, :cpu, :steps, :repaired, :mix]),
      loop_id: opts[:owner]
    )
  end

  @doc """
  Prepares the checkout at the fixed path `dir` of `repo` from the warm
  seed under `warm:` (`coding-loop/FR-446` to `coding-loop/FR-448`): a
  checkout last prepared at its lock key (`<dir>.key`) is a `slot` and
  compiles only what changed; one at another key is seeded from the seed of
  its key (`seed`) when that is whole, else prepared from nothing (`cold`).
  The lock key written there carries `:steps`, so a checkout prepared
  under other steps is not a `slot` (`coding-loop/FR-645`).
  With the seed whole, `deps.get` runs offline first. The preparation
  records a `prepared` event in `repo`; `prepare: false` seeds and stops.
  """
  @spec warm(Path.t(), Path.t(), keyword()) :: :ok | {:error, term()}
  def warm(repo, dir, opts \\ []) do
    drivers(dir)
    LaneNew.node_modules(repo, dir)
    key = Warm.key_of_dir(dir)
    file = dir <> ".key"
    warm = opts[:warm]
    prepared = key && prepared_key(key, opts[:steps] || [])
    same = key != nil and File.read(file) == {:ok, prepared}
    whole = key != nil and warm != nil and match?({:ok, _}, Warm.seed(warm, key))

    {source, offline} =
      cond do
        same ->
          Gatehouse.OpenSpec.Warm.relink(dir)
          {"slot", whole}

        whole and Warm.seed_slot(warm, key, dir) == :hit ->
          {"seed", true}

        true ->
          {"cold", false}
      end

    if source != "slot", do: File.rm(file)

    if Keyword.get(opts, :prepare, true) do
      result =
        prepare(
          dir,
          Keyword.merge(prep_opts(opts), root: repo, source: source, offline: offline)
        )

      if result == :ok and key, do: File.write!(file, prepared)
      result
    else
      :ok
    end
  end

  defp prepared_key(key, []), do: key
  defp prepared_key(key, steps), do: key <> "\n" <> inspect(steps)

  @doc "Adds a branch `branch` from `from` in `repo` without checking it out."
  @spec add_branch(Path.t(), String.t(), String.t()) :: :ok | {:error, term()}
  def add_branch(repo, branch, from) do
    with {:ok, _} <- Git.run(repo, ["branch", branch, from]), do: :ok
  end

  @doc "Switches the worktree at `path` to `branch` (`coding-loop/FR-051`)."
  @spec switch(Path.t(), String.t()) :: :ok | {:error, term()}
  def switch(path, branch) do
    with {:ok, _} <- Git.run(path, ["switch", branch]), do: :ok
  end

  @doc """
  Prepares a checkout as `testing/FR-1003` prepares a session's: deps,
  compile, git hooks. Option `:cmd` (`fn argv, dir, env -> {output,
  status} end`) runs each mix command in place of `System.cmd/3`.
  `:steps` lists the product's mix commands run after those, each a list
  of arguments (`coding-loop/FR-645`).

  With `offline: true` (the seed of the checkout's lock key is there,
  `coding-loop/FR-448`) `deps.get` runs with `HEX_OFFLINE=1` and, when that
  fails, once more with the network. A failed `deps.get` with a git
  dependency of `mix.lock` whose checkout under `deps/` is no git directory
  removes that checkout and runs once more, naming it when that fails too
  (`coding-loop/FR-1599`). With `:root` the preparation records a
  `prepared` event there (`coding-loop/FR-451`) once its last step ended:
  its wall and CPU time (`:clock` and `:cpu` move them, for a test),
  `:source` (default `cold`), `:loop_id`, `hit` and `miss`, and
  `:repaired` when given (`deployment/FR-525`), with `steps_ms`, the wall of
  each step (`coding-loop/FR-2129`); a failed preparation adds its
  `failed_step`, its `exit` (`timeout` past the runner's deadline) and the
  `tail` of its output.

  Where `mix` (`:mix`; without it, the `mix` on `PATH` unless a `:cmd`
  runner is given, which runs the steps itself) is `lagrange-mix`, each
  mix command would run on a check host's seat in its own build and bring
  back neither `deps/` nor `_build/`: the preparation runs none, records
  `remote: true` and is `:ok` (`coding-loop/FR-2128`).
  """
  @spec prepare(Path.t(), keyword()) :: :ok | {:error, term()}
  def prepare(path, opts \\ []) do
    run = opts[:cmd] || (&Prepared.run_mix/3)
    offline = opts[:offline] == true
    remote = remote?(opts)
    clock = opts[:clock] || fn -> System.monotonic_time(:millisecond) end

    {{result, fetch, walls, failed}, cost} =
      Prepared.measure(
        fn ->
          if remote,
            do: shim_deps(path, run, offline, clock, ServiceUnit.mix()),
            else: steps(path, run, offline, opts[:steps] || [], clock)
        end,
        Keyword.take(opts, [:clock, :cpu])
      )

    if root = opts[:root] do
      data =
        Map.merge(cost, %{
          "source" => opts[:source] || "cold",
          "hit" => fetch == :hit,
          "miss" => fetch == :miss,
          "dir" => path,
          "remote" => remote,
          "steps_ms" => walls,
          "status" => if(result == :ok, do: "ok", else: "failed")
        })
        |> Map.merge(failed)

      repaired = opts[:repaired]
      data = if repaired, do: Map.put(data, "repaired", repaired), else: data
      Prepared.record(root, opts[:loop_id], data)
    end

    result
  end

  @doc """
  Whether the executable `exe` resolves, through its links, to
  `lagrange-mix` (`coding-loop/FR-1919`): every mix command it runs builds
  on a check host's seat, never here.
  """
  @spec seat_built?(String.t()) :: boolean()
  def seat_built?(exe) do
    case System.find_executable(exe) do
      nil -> false
      path -> Path.basename(resolved(path, 8)) == "lagrange-mix"
    end
  end

  defp remote?(opts) do
    cond do
      mix = opts[:mix] -> seat_built?(mix)
      opts[:cmd] -> false
      true -> seat_built?("mix")
    end
  end

  defp resolved(path, 0), do: path

  defp resolved(path, hops) do
    case File.read_link(path) do
      {:ok, target} -> resolved(Path.expand(target, Path.dirname(path)), hops - 1)
      {:error, _} -> path
    end
  end

  # `coding-loop/FR-448`, `coding-loop/FR-2128`: on a shim host `deps.get` alone
  # runs, with the toolchain's mix, so `deps/` holds every dependency `mix.lock`
  # locks; the seat builds, so a failed fetch is logged and fails no preparation.
  defp shim_deps(path, run, offline, clock, {:ok, mix}) do
    local = fn ["mix" | args], dir, env -> run.([mix | args], dir, env) end

    case run_steps([["deps.get"]], path, local, offline, clock) do
      {{:error, {:prepare, _, out}}, fetch, walls, _} ->
        Logger.warning("prepare #{path}: deps.get failed on a shim host:\n" <> Pin.tail(out))
        {:ok, fetch, walls, %{}}

      done ->
        done
    end
  end

  defp shim_deps(path, _run, _offline, _clock, {:error, why}) do
    Logger.warning("prepare #{path}: no deps.get on a shim host: #{why}")
    {:ok, nil, %{}, %{}}
  end

  defp steps(path, run, offline, extra, clock),
    do: run_steps(@prepare ++ extra, path, run, offline, clock)

  defp run_steps(list, path, run, offline, clock) do
    Enum.reduce_while(list, {:ok, :online, %{}, %{}}, fn args, {:ok, fetch, walls, none} ->
      t0 = clock.()
      done = step(run, path, args, offline)
      name = Enum.join(args, " ")
      walls = Map.put(walls, name, clock.() - t0)

      case done do
        {{_, 0}, f} ->
          {:cont, {:ok, f || fetch, walls, none}}

        {{out, status}, f} ->
          exit = if status == 124, do: "timeout", else: status
          failed = %{"failed_step" => name, "exit" => exit, "tail" => Pin.tail(out)}
          {:halt, {{:error, {:prepare, name, out}}, f || fetch, walls, failed}}
      end
    end)
  end

  @env [{"MIX_ENV", "test"}]

  # testing/FR-1109: a `deps/` copied from the shared cache of the lock is fetched, its
  # stale builds marked as Mix's fetch marks them; one linked elsewhere becomes the
  # checkout's own before the fetch writes it.
  defp step(run, path, ["deps.get"] = args, offline) do
    if DepsCache.cached?(path) do
      Warm.mark_stale(path)
      {{"deps/ is a copy of the shared cache of mix.lock", 0}, nil}
    else
      DepsCache.own(path)

      case fetch(run, path, args, offline) do
        {{_, 0}, _} = done -> done
        {failed, f} -> {mend(run, path, args, failed), f}
      end
    end
  end

  defp step(run, path, args, _offline), do: {run.(["mix" | args], path, @env), nil}

  defp fetch(run, path, args, true) do
    case run.(["mix" | args], path, @env ++ [{"HEX_OFFLINE", "1"}]) do
      {_, 0} = done -> {done, :hit}
      _ -> {run.(["mix" | args], path, @env), :miss}
    end
  end

  defp fetch(run, path, args, _offline), do: {run.(["mix" | args], path, @env), nil}

  # `coding-loop/FR-1599`: a git dependency whose checkout under `deps/` is no
  # git directory (a copy cut short) is removed and fetched once more.
  defp mend(run, path, args, failed) do
    case broken_git_deps(path) do
      [] ->
        failed

      names ->
        Enum.each(names, &File.rm_rf!(Path.join([path, "deps", &1])))
        listed = Enum.join(names, ", ")

        Logger.warning(
          "prepare #{path}: removed deps/ checkouts that are no git directory: #{listed}"
        )

        case run.(["mix" | args], path, @env) do
          {_, 0} = done ->
            done

          {out, status} ->
            {"deps.get failed again after removing the checkouts of #{listed} under deps/, " <>
               "which were no git directories:\n" <> out, status}
        end
    end
  end

  defp broken_git_deps(path) do
    case File.read(Path.join(path, "mix.lock")) do
      {:ok, lock} ->
        for [_, name] <- Regex.scan(~r/"([^"]+)": \{:git, /, lock),
            dir = Path.join([path, "deps", name]),
            File.dir?(dir),
            not git_dir?(dir),
            do: name

      {:error, _} ->
        []
    end
  end

  defp git_dir?(dir) do
    git = Gatehouse.Executable.command("git")

    match?(
      {_, 0},
      Lagrange.Loop.Spawn.cmd(
        git,
        ["--git-dir=" <> Path.join(dir, ".git"), "rev-parse", "--git-dir"],
        deadline: 60_000,
        stderr_to_stdout: true
      )
    )
  end

  @doc """
  Commits everything the worktree holds as the runner (`coding-loop/FR-007`),
  with `env` added to the runner's environment; the new commit's sha. Bounded at an hour, not at
  the 600 seconds of `Git.run/3`: the hook compiles first (`coding-loop/FR-10319`).
  """
  @spec commit(Path.t(), String.t(), [{String.t(), String.t()}]) ::
          {:ok, String.t()} | {:error, term()}
  def commit(path, message, env \\ []) do
    with {:ok, _} <- Git.run(path, ["add", "-A"]),
         {:ok, _} <-
           Git.run(path, ["commit", "-q", "--allow-empty", "-m", message],
             env: Git.runner_env() ++ env,
             timeout: @commit_seconds
           ) do
      Git.run(path, ["rev-parse", "HEAD"])
    end
  end

  @doc "Commits `paths` of the worktree and nothing else as the runner; the new commit's sha."
  @spec commit_paths(Path.t(), [String.t()], String.t()) :: {:ok, String.t()} | {:error, term()}
  def commit_paths(path, paths, message) do
    with {:ok, _} <- Git.run(path, ["reset", "-q"]),
         {:ok, _} <- Git.run(path, ["add", "-A", "--" | paths]),
         {:ok, _} <-
           Git.run(path, ["commit", "-q", "-m", message],
             env: Git.runner_env(),
             timeout: @commit_seconds
           ) do
      Git.run(path, ["rev-parse", "HEAD"])
    end
  end

  @doc """
  Commits every change in the worktree as `task` of `change` through
  `Gatehouse.OpenSpec.TaskCommit` (`coding-loop/FR-145`), the one task
  commit shape a lane writes too, under the runner's environment. `subjects`
  are the given subjects: `note:` the closing note's (`coding-loop/FR-237`),
  `subject:` a person's answer to a refused commit (`coding-loop/FR-606`).
  A marker or note subject outside printable ASCII is dropped for the next
  (`coding-loop/FR-607`); `{:ok, sha, dropped}` names those dropped. `env:`
  adds to the runner's environment.
  """
  @spec commit_task(Path.t(), String.t(), String.t(), keyword()) ::
          {:ok, String.t(), [String.t()]} | {:error, term()}
  def commit_task(path, change, task, subjects) do
    env = Git.runner_env() ++ Keyword.get(subjects, :env, [])
    opts = [env: env, ascii: true] ++ Keyword.take(subjects, [:note, :subject])

    with {:ok, _} <- Git.run(path, ["add", "-A"]),
         {:ok, sha, dropped} <- TaskCommit.commit(path, change, task, [], opts),
         do: {:ok, sha, dropped}
  end

  @doc """
  Keeps the worktree's diff under `ref` as a commit on top of HEAD, then
  resets the worktree to HEAD (`coding-loop/FR-033/S3`). The ref is never deleted.
  """
  @spec keep(Path.t(), String.t()) :: {:ok, String.t()}
  def keep(path, ref) do
    tree = snapshot_tree(path)
    head = Git.run!(path, ["rev-parse", "HEAD"])
    commit = Git.run!(path, ["commit-tree", tree, "-p", head, "-m", "kept #{ref}"])
    Git.run!(path, ["update-ref", ref, commit])
    :ok = clear(path)
    {:ok, commit}
  end

  @doc """
  Puts the worktree back at HEAD, untracked files removed. Where another git
  process holds the index, the files are put back through a scratch index and
  the held one stays as it is (`coding-loop/FR-826`).
  """
  @spec clear(Path.t()) :: :ok
  def clear(path) do
    with {:error, {_status, out}} <- Git.run(path, ["reset", "-q", "--hard", "HEAD"]) do
      unless out =~ "index.lock", do: raise("git reset in #{path}: #{out}")

      scratch(path, fn env ->
        Git.run!(path, ["reset", "-q", "--hard", "HEAD"], env: env)
      end)
    end

    Git.run!(path, ["clean", "-q", "-fd"])
    :ok
  end

  @doc """
  Sets the worktree's uncommitted and untracked files aside under `ref`, as
  `keep/2` keeps a diff, and cleans the worktree (`coding-loop/FR-790`):
  `nil` for a clean worktree, else the commit, its tree and the files.
  """
  @spec set_aside(Path.t(), String.t()) ::
          %{commit: String.t(), tree: String.t(), files: [String.t()]} | nil
  def set_aside(path, ref) do
    case Git.changed(path) do
      [] ->
        nil

      files ->
        {:ok, commit} = keep(path, ref)
        %{commit: commit, tree: Git.run!(path, ["rev-parse", commit <> "^{tree}"]), files: files}
    end
  end

  @doc """
  Keeps what an earlier turn or delivery left in the worktree, uncommitted
  changes or a stopped merge or cherry-pick, under `ref` and puts the
  worktree back at HEAD (`coding-loop/FR-462`): `:clean` when nothing was
  left, else `{:kept, commit}`.
  """
  @spec settle(Path.t(), String.t()) :: :clean | {:kept, String.t()}
  def settle(path, ref) do
    stopped = Enum.any?(~w(MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD), &Git.commit(path, &1))

    if stopped or Git.changed(path) != [],
      do: keep(path, ref) |> then(fn {:ok, commit} -> {:kept, commit} end),
      else: :clean
  end

  @doc "Puts the diff kept under `ref` back on the worktree, uncommitted."
  @spec restore(Path.t(), String.t()) :: :ok | {:error, term()}
  def restore(path, ref) do
    with {:ok, _} <- Git.run(path, ["cherry-pick", "--no-commit", ref]),
         {:ok, _} <- Git.run(path, ["reset", "-q"]) do
      :ok
    end
  end

  @doc """
  The tree of the worktree as it stands, untracked files included, the index untouched. A
  clean worktree's is HEAD's, with no copy of the index written. The scratch index in the
  host's temp dir carries the OS process id, so loops on one host never share it.
  """
  @spec snapshot_tree(Path.t()) :: String.t()
  def snapshot_tree(path) do
    case Git.run(path, ~w(--no-optional-locks status --porcelain --untracked-files=normal)) do
      {:ok, ""} ->
        Git.run!(path, ["rev-parse", "HEAD^{tree}"])

      _changed ->
        scratch(path, fn env ->
          Git.run!(path, ["add", "-A"], env: env)
          Git.run!(path, ["write-tree"], env: env)
        end)
    end
  end

  # Runs `fun` with the environment of a scratch copy of the worktree's index.
  defp scratch(path, fun) do
    Gatehouse.TempPath.with_path("loop-index", fn index ->
      real = Git.run!(path, ["rev-parse", "--path-format=absolute", "--git-path", "index"])
      copy(real, index)
      env = [{"GIT_INDEX_FILE", index}]

      fun.(env)
    end)
  end

  # The copy keeps the index's time: git reads a file written in the same
  # second as its entry again only while the index is not newer than both.
  defp copy(real, index) do
    with {:ok, %{mtime: time}} <- File.stat(real, time: :posix) do
      File.cp!(real, index)
      File.touch!(index, time)
    end
  end

  @doc "The files that differ between two refs of the worktree's repository."
  @spec differing(Path.t(), String.t(), String.t()) :: [String.t()]
  def differing(path, from, to),
    do: path |> Git.run!(["diff", "--name-only", from, to]) |> String.split("\n", trim: true)
end
