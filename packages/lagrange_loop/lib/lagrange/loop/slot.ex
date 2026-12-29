defmodule Lagrange.Loop.Slot do
  @moduledoc """
  The pool of warm slots of one checkout (`coding-loop/FR-447`): worktrees
  at the fixed paths `<pool>/1` to `<pool>/<size>`, kept with their `deps/`
  and `_build/` from one loop to the next, since Mix's manifests hold a
  build's path and a build copied to a new path compiles again. A slot is
  held while `<n>.owner` names its holder, a loop's id, until the loop ends;
  a parked run's changes then stay under its kept ref, not in the slot
  (`coding-loop/FR-587`), and `<n>.hold` names the process that took it
  (`coding-loop/FR-836`). Takes and owner-checked returns are one at a
  time under `<pool>/take.lock`, a `flock(1)` the taker holds. The file
  `<pool>/POOL` marks the directory as a pool, so `Gc` never removes a slot
  as a worktree.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Skills, Warm}

  require Logger

  @marker "POOL"
  @every_ms 5_000

  @typedoc "`%{dir:, size:, warm:}`, as `Lagrange.Loop.HostProfile.pool/1` gives it."
  @type pool :: %{dir: Path.t(), size: pos_integer(), warm: Path.t() | nil}

  @doc "The path of slot `n` of `pool`."
  @spec path(pool(), pos_integer()) :: Path.t()
  def path(pool, n), do: Path.join(pool.dir, Integer.to_string(n))

  @doc "Whether `path` is a slot of a pool."
  @spec slot?(Path.t() | nil) :: boolean()
  def slot?(nil), do: false
  def slot?(path), do: File.exists?(Path.join(Path.dirname(path), @marker))

  @doc "The holder of the slot at `path`, or nil when it is free."
  @spec owner(Path.t()) :: String.t() | nil
  def owner(path) do
    case File.read(path <> ".owner") do
      {:ok, owner} -> String.trim(owner)
      {:error, _} -> nil
    end
  end

  @doc "The held slots of the pool directory `dir`: `[{path, owner}]`."
  @spec held(Path.t() | nil) :: [{Path.t(), String.t()}]
  def held(nil), do: []

  def held(dir) do
    for file <- Path.wildcard(Path.join(dir, "*.owner")),
        path = String.replace_suffix(file, ".owner", ""),
        owner = owner(path),
        do: {path, owner}
  end

  @doc """
  The ids of the live `loops` (rows with `id` and `worktree`) that hold no
  worktree while they wait for a slot of `pool` (`coding-loop/FR-588`): no
  slot names them as its owner and their recorded worktree is no plain one.
  With no pool, none: a loop without a pool never waits for a slot.
  """
  @spec waiting([map()], map() | nil) :: MapSet.t(String.t())
  def waiting(_loops, nil), do: MapSet.new()

  def waiting(loops, pool) do
    owners = MapSet.new(held(pool.dir), &elem(&1, 1))

    for l <- loops,
        not MapSet.member?(owners, l.id),
        not plain?(l.worktree),
        into: MapSet.new(),
        do: l.id
  end

  defp plain?(nil), do: false
  defp plain?(path), do: not slot?(path) and File.dir?(path)

  @doc "The lock key each slot of the pool directory `dir` was last prepared at."
  @spec keys(Path.t() | nil) :: [String.t()]
  def keys(nil), do: []

  def keys(dir) do
    for file <- Path.wildcard(Path.join(dir, "*.key")),
        {:ok, key} <- [File.read(file)],
        do: String.trim(key)
  end

  @doc """
  Runs `fun` under the take lock of the pool the slot at `path` belongs to,
  so no take falls between what `fun` reads and what it changes
  (`coding-loop/FR-835`): its result, or `{:error, :busy}` when the lock
  stayed held through `:tries` waits of `:every_ms`.
  """
  @spec locked(Path.t(), (-> result), keyword()) :: result | {:error, :busy} when result: term()
  def locked(path, fun, opts \\ []) do
    lock = Path.join(Path.dirname(path), "take.lock")
    locked(lock, fun, opts[:tries] || 300, opts[:every_ms] || 100)
  end

  defp locked(lock, fun, tries, every_ms) do
    case Warm.take_lock(lock) do
      :ok ->
        try do
          fun.()
        after
          Warm.release_lock(lock)
        end

      :busy when tries > 0 ->
        Process.sleep(every_ms)
        locked(lock, fun, tries - 1, every_ms)

      :busy ->
        {:error, :busy}
    end
  end

  @doc """
  Takes a free slot of `pool` for `owner`: `{:ok, path}`, or `:full`. With
  `:reclaim`, `fn path, holder -> boolean end`, a held slot is taken when the
  function returned it to the pool (`coding-loop/FR-1505`). With `:branch`,
  `{repo, branch}`, a slot of the pool that has `branch` checked out is the
  only one it may take (`coding-loop/FR-2244`).
  """
  @spec take(pool(), String.t(), keyword()) :: {:ok, Path.t()} | :full
  def take(pool, owner, opts \\ []) do
    reclaim = opts[:reclaim] || fn _path, _holder -> false end

    File.mkdir_p!(pool.dir)
    File.write!(Path.join(pool.dir, @marker), "")
    lock = Path.join(pool.dir, "take.lock")

    case Warm.take_lock(lock) do
      :ok ->
        try do
          Enum.find_value(candidates(pool, opts[:branch]), :full, fn n ->
            path = path(pool, n)

            holder = owner(path)

            if holder == nil or reclaim.(path, holder) do
              File.write!(path <> ".owner", owner)
              hold(path)
              {:ok, path}
            end
          end)
        after
          Warm.release_lock(lock)
        end

      :busy ->
        :full
    end
  end

  defp candidates(pool, nil), do: 1..pool.size

  defp candidates(pool, {repo, branch}) do
    with at when is_binary(at) <- Lagrange.Loop.Land.checkout_of(repo, branch),
         true <- Path.dirname(Path.expand(at)) == Path.expand(pool.dir),
         {n, ""} <- Integer.parse(Path.basename(at)) do
      [n]
    else
      _ -> 1..pool.size
    end
  end

  @doc """
  Writes the hold file of the slot at `path` (`coding-loop/FR-836`): the OS
  pid `pid`, this process's by default, and its start time as `ps` prints it.
  """
  @spec hold(Path.t(), String.t()) :: :ok
  def hold(path, pid \\ System.pid()), do: File.write!(path <> ".hold", "#{pid} #{started(pid)}")

  @doc """
  Whether the slot at `path` is held by a live taker (`coding-loop/FR-837`):
  the pid its hold file names exists and started at the recorded time, read
  with `ps -p`, which sees every account's processes, never from a
  process's cwd.
  """
  @spec live?(Path.t()) :: boolean()
  def live?(path) do
    with {:ok, text} <- File.read(path <> ".hold"),
         [pid | start] <- String.split(text),
         [_ | _] <- start,
         now when is_binary(now) <- started(pid) do
      now == Enum.join(start, " ")
    else
      _ -> false
    end
  end

  defp started(pid) do
    with {_, ""} <- Integer.parse(pid),
         {out, 0} <-
           Lagrange.Loop.Spawn.cmd("ps", ["-o", "lstart=", "-p", pid],
             deadline: 10_000,
             env: [{"LC_ALL", "C"}, {"TZ", "UTC"}],
             stderr_to_stdout: true
           ),
         [_ | _] = words <- String.split(out) do
      Enum.join(words, " ")
    else
      _ -> nil
    end
  end

  @doc """
  Takes a slot of `pool` for `owner`, waiting while the pool is full: the
  loop waits in line and adds no worktree of its own (`coding-loop/FR-586`).
  `:waiting` runs when it first waits and again each time the holders
  change: `fn holders -> any end` gets `held/1` of the pool, `fn -> any end`
  nothing. `:started`, `fn holders -> any end`, runs once when it first
  waits, and `:taken`, `fn waited_ms -> any end`, when it takes a slot after
  waiting. Past `:deadline_ms` the wait ends `{:error, :timeout}`.
  `:pool_now`, `fn -> pool | {:error, reason} end`, reads the pool again
  before each try (`coding-loop/FR-589`); on an error the wait keeps the
  last pool and writes one `warning:` line. `:reclaim` and `:branch` are `take/3`'s.
  `:sleep`, `:every_ms` and `:clock` (milliseconds) pace the wait.
  """
  @spec wait(pool(), String.t(), keyword()) :: {:ok, Path.t()} | {:error, :timeout}
  def wait(pool, owner, opts \\ []) do
    clock = opts[:clock] || fn -> System.monotonic_time(:millisecond) end
    start = clock.()
    deadline = if ms = opts[:deadline_ms], do: start + ms
    w = %{deadline: deadline, start: start, seen: nil, warned: false}
    wait(pool, owner, Keyword.put(opts, :clock, clock), w)
  end

  defp wait(pool, owner, opts, w) do
    {pool, w} = current(pool, opts[:pool_now], w)

    case take(pool, owner, Keyword.take(opts, [:reclaim, :branch])) do
      {:ok, path} ->
        if w.seen && opts[:taken], do: opts[:taken].(opts[:clock].() - w.start)
        {:ok, path}

      :full ->
        holders = held(pool.dir)
        if w.seen == nil && opts[:started], do: opts[:started].(holders)
        if holders != w.seen, do: tell(opts[:waiting], holders)

        if w.deadline && opts[:clock].() >= w.deadline do
          {:error, :timeout}
        else
          (opts[:sleep] || (&Process.sleep/1)).(opts[:every_ms] || @every_ms)
          wait(pool, owner, opts, %{w | seen: holders})
        end
    end
  end

  defp current(pool, nil, w), do: {pool, w}

  defp current(pool, reader, w) do
    case reader.() do
      %{dir: _, size: _} = now ->
        {now, w}

      {:error, reason} ->
        if not w.warned,
          do: IO.puts(:stderr, "warning: the slot wait keeps #{pool.size} slots: #{reason}")

        {pool, %{w | warned: true}}
    end
  end

  defp tell(nil, _holders), do: :ok
  defp tell(waiting, _holders) when is_function(waiting, 0), do: waiting.()
  defp tell(waiting, holders), do: waiting.(holders)

  @doc """
  Makes the slot at `path` a worktree of `repo` on `how`, `{:create,
  branch, from}` (a new branch cut from `from`) or `{:checkout, branch}`,
  with every untracked and ignored file removed but `deps/` and `_build/`,
  an untracked directory holding only those (a build of a path the branch
  does not track) removed too, and each build tree of `_build/` that holds a file another account owns
  removed too (`own_build/2`), and each file of `deps/` another account owns
  replaced by this account's copy (`own_deps/2`): `:ok`, or `{:error, {:dirty, status}}` when
  `git status` is not clean. Option `:uid` is the account the trees must be
  owned by (this process's). A slot git cannot read is `{:error, {:unread, output}}`
  and stays as it is (`coding-loop/FR-12300`).

  First every process whose working directory lies inside the slot, left
  by a loop that ended, is stopped: TERM, then KILL 2 s on
  (`coding-loop/FR-2043`), and every process of any account in the cgroup
  of the run unit that switched the slot last, `<n>.cgroup`, is killed
  (`coding-loop/FR-10322`). A host without `/proc` skips the stop. A clean
  that still fails stops them again and cleans once more. A run unit
  (`LAGRANGE_LOOP_RUN` set) that switched the slot records its own cgroup.
  """
  @spec switch(Path.t(), Path.t(), tuple(), keyword()) :: :ok | {:error, term()}
  def switch(repo, path, how, opts \\ []) do
    from = from(how)
    stop_inside(path)

    with :ok <- place(repo, path, from),
         {:ok, _} <- Git.run(path, ["reset", "-q", "--hard"]),
         {:ok, _} <- clean(path),
         {:ok, _} <- Git.run(path, switch_args(how)),
         {:ok, _} <- clean(path),
         {:ok, ""} <- status(path) do
      own(path, Keyword.get_lazy(opts, :uid, &uid/0))
      link_skills(path)
      record_user(path)
      :ok
    else
      {:ok, status} -> {:error, {:dirty, status}}
      {:error, _} = error -> error
    end
  end

  @clean ["clean", "-q", "-ffdx", "-e", "deps/", "-e", "_build/"]

  defp clean(path) do
    with {:error, _} <- Git.run(path, @clean) do
      stop_inside(path)
      Git.run(path, @clean)
    end
  end

  @stop_grace_ms 2_000
  @stop_poll_ms 100

  defp stop_inside(path) do
    stop_user(path)

    case inside(Path.expand(path)) do
      [] ->
        :ok

      pids ->
        Lagrange.Loop.Spawn.cmd("kill", ["-s", "TERM" | pids],
          stderr_to_stdout: true,
          deadline: 10_000
        )

        left = await_gone(pids, @stop_grace_ms)

        if left != [],
          do:
            Lagrange.Loop.Spawn.cmd("kill", ["-s", "KILL" | left],
              stderr_to_stdout: true,
              deadline: 10_000
            )

        Logger.info(
          "slot #{path}: stopped #{length(pids)} process(es) a loop left in it, #{length(left)} by KILL"
        )
    end
  end

  # ⚠️ A process whose directory was removed reads as `DIR (deleted)`.
  defp inside(root) do
    own = System.pid()

    case File.ls("/proc") do
      {:ok, names} ->
        for name <- names,
            name =~ ~r/^\d+$/,
            name not in [own, "1"],
            {:ok, cwd} <- [File.read_link("/proc/#{name}/cwd")],
            cwd == root or String.starts_with?(cwd, root <> "/") or
              String.starts_with?(cwd, root <> " "),
            do: name

      {:error, _} ->
        []
    end
  end

  defp await_gone(pids, left_ms) do
    alive = Enum.filter(pids, &match?({:ok, _}, File.read_link("/proc/#{&1}/cwd")))

    if alive == [] or left_ms <= 0 do
      alive
    else
      Process.sleep(@stop_poll_ms)
      await_gone(alive, left_ms - @stop_poll_ms)
    end
  end

  @cgroups "/sys/fs/cgroup"

  defp record_user(path) do
    with run when is_binary(run) <- Lagrange.Env.get("LAGRANGE_LOOP_RUN"),
         group when is_binary(group) <- own_cgroup(),
         {:ok, %File.Stat{inode: inode}} <- File.stat(@cgroups <> group) do
      File.write(path <> ".cgroup", "#{inode} #{group}")
    else
      _ -> File.rm(path <> ".cgroup")
    end
  end

  defp stop_user(path) do
    with {:ok, text} <- File.read(path <> ".cgroup"),
         [inode, group] <- String.split(text),
         {inode, ""} <- Integer.parse(inode),
         own when is_binary(own) <- own_cgroup(),
         false <- String.starts_with?(own <> "/", group <> "/"),
         {:ok, %File.Stat{inode: ^inode}} <- File.stat(@cgroups <> group),
         :ok <- File.write(Path.join([@cgroups, group, "cgroup.kill"]), "1") do
      Logger.info("slot #{path}: killed the processes of #{group}, which switched it last")
    end
  end

  defp own_cgroup do
    with {:ok, text} <- File.read("/proc/self/cgroup"),
         [_, group] <- Regex.run(~r/^0::(\S+)$/m, text),
         do: group,
         else: (_ -> nil)
  end

  @warm ["deps", "_build"]

  defp status(path) do
    with {:ok, status} <- Git.run(path, ["status", "--porcelain"]) do
      case orphan_builds(path, status) do
        [] ->
          {:ok, status}

        orphans ->
          Enum.each(orphans, &File.rm_rf!(Path.join(path, &1)))
          Git.run(path, ["status", "--porcelain"])
      end
    end
  end

  defp orphan_builds(path, status) do
    for "?? " <> entry <- String.split(status, "\n", trim: true),
        dir = String.trim_trailing(entry, "/"),
        Path.basename(dir) not in @warm,
        only_builds?(Path.join(path, dir)),
        do: dir
  end

  defp only_builds?(dir) do
    case File.ls(dir) do
      {:ok, [_ | _] = names} -> Enum.all?(names, &build_dir?(Path.join(dir, &1)))
      _ -> false
    end
  end

  defp build_dir?(path) do
    match?({:ok, %File.Stat{type: :directory}}, File.lstat(path)) and
      (Path.basename(path) in @warm or only_builds?(path))
  end

  @doc """
  Holds the slot at `path` as broken, so no loop takes it until `Gc`
  returns it: `switch/4` left it dirty with `status`. Its branch is let go,
  so another slot can take it.
  """
  @spec broken(Path.t(), String.t()) :: :ok
  def broken(path, status) do
    Logger.warning("slot #{path} released as broken, dirty after its clean:\n#{status}")
    Git.run(path, ["switch", "-q", "--detach"])
    File.rm(path <> ".hold")
    File.write!(path <> ".owner", "broken")
  end

  @doc "Gives account `uid` (this process's) the build and dependency files of the slot at `path`."
  @spec own(Path.t(), String.t()) :: :ok
  def own(path, uid \\ uid()) do
    own_build(path, uid)
    own_deps(path, uid)
    :ok
  end

  @doc """
  Removes each build tree under `path`'s `_build/` (`_build/ENV/lib/APP`,
  else `_build/ENV/DIR` or the file) that holds a file account `uid` does
  not own, so the
  next compile here writes it again. Mix stamps a manifest with explicit
  times, which only the file's owner may do: a tree another account
  compiled fails this account's compile with "not owner"
  (`deployment/FR-494`). The coder's own trees under `_build/as-USER` stay.
  The removed trees, relative to `path`.
  """
  @spec own_build(Path.t(), String.t()) :: [String.t()]
  def own_build(path, uid) do
    build = Path.join(path, "_build")

    with true <- File.dir?(build),
         {out, 0} <-
           Lagrange.Loop.Spawn.cmd(
             "find",
             [".", "-path", "./as-*", "-prune", "-o", "-type", "f", "!", "-user", uid, "-print"],
             deadline: 600_000,
             cd: build,
             stderr_to_stdout: true
           ) do
      trees =
        for line <- String.split(out, "\n", trim: true),
            tree = tree(Path.split(line)),
            uniq: true,
            do: tree

      for tree <- trees do
        File.rm_rf(Path.join(build, tree))
        Path.join("_build", tree)
      end
    else
      _ -> []
    end
  end

  @own_copy ~S"""
  for f; do
    cp -p "$f" "$f.own-$$" 2>/dev/null && mv -f "$f.own-$$" "$f" 2>/dev/null ||
      { rm -f "$f.own-$$"; printf '%s\n' "$f"; }
  done
  """

  @doc """
  Replaces each file under `path`'s `deps/` that account `uid` does not own
  with its own copy, contents, mode and times kept, through the group-writable
  directory: Mix copies a dependency's files with their mode, which only the
  owner may set, so a file another pool account wrote fails the compile with
  "not owner" (`coding-loop/FR-10190`). The files it could not replace,
  relative to `path`, each logged.
  """
  @spec own_deps(Path.t(), String.t()) :: [String.t()]
  def own_deps(path, uid) do
    with true <- File.dir?(Path.join(path, "deps")),
         {out, _} <-
           Lagrange.Loop.Spawn.cmd(
             "find",
             [
               "deps",
               "-type",
               "f",
               "!",
               "-user",
               uid,
               "-exec",
               "sh",
               "-c",
               @own_copy,
               "sh",
               "{}",
               "+"
             ],
             cd: path,
             deadline: 600_000,
             stderr_to_stdout: true
           ) do
      left = String.split(out, "\n", trim: true)

      if left != [],
        do: Logger.warning("slot #{path}: another account's files kept: #{Enum.join(left, ", ")}")

      left
    else
      _ -> []
    end
  end

  @doc """
  Links each skill of the platform's Claude plugin into the slot's
  `.claude/skills/` where the slot has none of that name, so a coder run
  with `--setting-sources project` invokes it by its bare name
  (`coding-loop/FR-10459`), and lists each link in the repository's
  `info/exclude`, so no commit takes it. The names linked.
  """
  @spec link_skills(Path.t()) :: [String.t()]
  def link_skills(path) do
    skills = Path.join(path, ".claude/skills")

    linked =
      for root <- List.wrap(Skills.platform(path)),
          dir <- Path.wildcard(Path.join(root, "*")),
          name = Path.basename(dir),
          not match?({:ok, _}, File.lstat(Path.join(skills, name))),
          :ok <- [File.mkdir_p(skills)],
          :ok <- [File.ln_s(dir, Path.join(skills, name))],
          do: name

    exclude(path, Enum.map(linked, &"/.claude/skills/#{&1}"))
    linked
  end

  defp exclude(_path, []), do: :ok

  defp exclude(path, lines) do
    with {:ok, common} <- common_dir(path) do
      file = Path.join(common, "info/exclude")

      text =
        case File.read(file) do
          {:ok, text} -> text
          {:error, _} -> ""
        end

      new = lines -- String.split(text, "\n")
      sep = if text == "" or String.ends_with?(text, "\n"), do: "", else: "\n"
      File.mkdir_p(Path.dirname(file))
      if new != [], do: File.write(file, [sep | Enum.map(new, &[&1, "\n"])], [:append])
    end
  end

  @doc """
  Shares the slot at `path`, before a turn run as a pool user starts there
  (`deployment/FR-525`), with the loop group the loop_host role gave its
  pool directory (set-group-ID): each entry account `:uid` (this
  process's) owns there that fails the unshared test of `deployment/FR-414`
  gets that group, the group bits its owner has, and set-group-ID for a
  directory. A shared slot is only read. The number of entries repaired;
  0 when the pool directory is not set-group-ID, so names no group.
  """
  @spec share(Path.t(), keyword()) :: non_neg_integer()
  def share(path, opts \\ []) do
    uid = Keyword.get_lazy(opts, :uid, &uid/0)

    with {:ok, %File.Stat{gid: gid, mode: mode}} <- File.stat(Path.dirname(path)),
         true <- Bitwise.band(mode, 0o2000) != 0,
         true <- File.dir?(path),
         gid = Integer.to_string(gid),
         {out, 0} <- find(path, uid, unshared(gid) ++ ["-print"]),
         [_ | _] = unshared <- String.split(out, "\n", trim: true) do
      for {test, action} <- repairs(gid),
          do: find(path, uid, test ++ ["-exec" | action] ++ ["{}", "+"])

      length(unshared)
    else
      _ -> 0
    end
  end

  defp repairs(gid) do
    [
      {["!", "-group", gid], ["chgrp", gid]},
      {["-perm", "-0400", "!", "-perm", "-0040"], ["chmod", "g+r"]},
      {["-perm", "-0200", "!", "-perm", "-0020"], ["chmod", "g+w"]},
      {["-perm", "-0100", "!", "-perm", "-0010"], ["chmod", "g+x"]},
      {["-type", "d", "!", "-perm", "-2000"], ["chmod", "g+s"]}
    ]
  end

  defp unshared(gid) do
    tests = Enum.map(repairs(gid), &(["("] ++ elem(&1, 0) ++ [")"]))
    List.flatten([["("], Enum.intersperse(tests, ["-o"]), [")"]])
  end

  defp find(path, uid, tail),
    do:
      Lagrange.Loop.Spawn.cmd("find", [path, "-user", uid, "!", "-type", "l" | tail],
        stderr_to_stdout: true,
        deadline: 300_000
      )

  defp tree([".", env, "lib", app | _]), do: Path.join([env, "lib", app])
  defp tree([".", env, dir | _]), do: Path.join(env, dir)
  defp tree(_), do: nil

  @doc "This process's user id."
  @spec uid() :: String.t()
  def uid do
    {out, 0} = Lagrange.Loop.Spawn.cmd("id", ["-u"], deadline: 10_000)
    String.trim(out)
  end

  defp from({:create, _branch, from}), do: from
  defp from({:checkout, branch}), do: branch

  defp switch_args({:create, branch, from}),
    do: ["switch", "-q", "--discard-changes", "-C", branch, from]

  defp switch_args({:checkout, branch}), do: ["switch", "-q", "--discard-changes", branch]

  # A slot counts as placed only when it is a worktree of `repo` with its
  # admin dir still there: one left by a repository since removed (a
  # scratch repository made again at the same path) or by another repository is
  # added again. A git that fails is no answer and removes nothing (`coding-loop/FR-12300`).
  defp place(repo, path, from) do
    with {:ok, false} <- placed?(repo, path) do
      File.rm_rf!(path)
      _ = Git.run(repo, ["worktree", "prune"])

      with {:ok, _} <- Git.run(repo, ["worktree", "add", "-q", "--detach", path, from]),
           do: :ok
    else
      {:ok, true} -> :ok
      {:error, _} = error -> error
    end
  end

  defp placed?(repo, path) do
    with false <- Git.gone?(path),
         {:ok, own} <- common_dir(repo) do
      case common_dir(path) do
        {:ok, dir} -> {:ok, dir == own}
        {:error, {_status, out}} -> {:error, {:unread, out}}
      end
    else
      true -> {:ok, false}
      {:error, _} = error -> error
    end
  end

  defp common_dir(dir),
    do: Git.run(dir, ["rev-parse", "--path-format=absolute", "--git-common-dir"])

  @doc """
  Returns the slot at `path` to its pool: detached at `base`, its changes
  discarded, free for the next loop. Its `deps/` and `_build/` stay.
  """
  @spec return(Path.t(), String.t()) :: :ok
  def return(path, base) do
    if File.exists?(Path.join(path, ".git")),
      do: _ = Git.run(path, ["switch", "-q", "--discard-changes", "--detach", base])

    File.rm(path <> ".hold")
    File.rm(path <> ".owner")
    :ok
  end
end
