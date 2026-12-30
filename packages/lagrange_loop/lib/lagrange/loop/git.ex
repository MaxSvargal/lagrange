defmodule Lagrange.Loop.Git do
  @moduledoc """
  The git commands the loop runs, each naming its checkout with `-C`. The
  git executable is found once per `PATH` value (`Gatehouse.Executable`),
  not searched for on every command.
  """
  @moduledoc tier: :internal

  @runner_env [{"GATEHOUSE_ACTOR", "runner"}, {"GATEHOUSE_LOOP", "1"}]
  @sha ~r/\A[0-9a-f]{40}\z/
  @run_key {__MODULE__, :run}
  @network ~w(fetch ls-remote push pull clone)
  @hook_log "gatehouse-commit.log.step"

  @doc """
  Runs git in `dir`; `{:ok, trimmed output}` (untrimmed with `trim: false`) or
  `{:error, {status, output}}`. A call over `:timeout` seconds (default 120 for
  a network verb, 3600 for a runner's commit, whose hook compiles first, else
  600) is killed and exits 124. A runner's commit (`runner_env/0`) killed so is
  made once more (`coding-loop/FR-12439`).
  """
  @spec run(Path.t(), [String.t()], keyword()) ::
          {:ok, String.t()} | {:error, {integer(), String.t()}}
  def run(dir, args, opts \\ []) do
    env = Keyword.get(opts, :env, [])
    commit? = hd(args) == "commit" and hd(@runner_env) in env
    args = run_trailer(args, env)
    opts = Keyword.put_new_lazy(opts, :timeout, fn -> timeout(args, commit?) end)

    with {:error, {124, _}} when commit? <- call(dir, args, env, opts),
         :ok <- unlock(dir),
         {:error, {124, out}} <- call(dir, args, env, opts),
         :ok <- unlock(dir) do
      {:error, {124, out <> hook_said(dir)}}
    end
  end

  defp call(dir, args, env, opts) do
    git = Gatehouse.Config.override(:git) || Gatehouse.Executable.command("git")
    seconds = opts[:timeout]

    case Lagrange.Loop.Spawn.cmd(git, ["-C", dir | args],
           env: env,
           stderr_to_stdout: true,
           deadline: seconds * 1000
         ) do
      {out, 0} ->
        {:ok, if(Keyword.get(opts, :trim, true), do: String.trim(out), else: out)}

      {out, 124} ->
        {:error, {124, "git #{Enum.join(args, " ")} timed out after #{seconds} s\n" <> out}}

      {out, status} ->
        {:error, {status, out}}
    end
  end

  # coding-loop/FR-10319: no git call holds a watch tick past its bound.
  defp timeout(_args, true), do: 3600
  defp timeout(args, _commit?), do: if(Enum.any?(args, &(&1 in @network)), do: 120, else: 600)

  # The hook writes what its guards print to a file of the git directory, not to git's output.
  defp hook_said(dir) do
    with {:ok, log} <-
           run(dir, ["rev-parse", "--path-format=absolute", "--git-path", @hook_log]),
         {:ok, said} <- File.read(log) do
      "\nthe commit hook's last lines:\n" <>
        (said |> String.split("\n", trim: true) |> Enum.take(-5) |> Enum.join("\n"))
    else
      _ -> ""
    end
  end

  @doc "As `run/3`, raising on a failure."
  @spec run!(Path.t(), [String.t()], keyword()) :: String.t()
  def run!(dir, args, opts \\ []) do
    case run(dir, args, opts) do
      {:ok, out} -> out
      {:error, {status, out}} -> raise "git #{Enum.join(args, " ")} exited #{status}: #{out}"
    end
  end

  @doc """
  The environment of every commit the runner makes (`coding-loop/FR-007`),
  with `GATEHOUSE_LOOP_RUN` naming the run this process makes it for
  (`put_run/1`); `run/3` writes it as the `Loop-Run:` trailer of a commit
  (`coding-loop/FR-1645`).
  """
  @spec runner_env() :: [{String.t(), String.t()}]
  def runner_env do
    case Process.get(@run_key) do
      nil -> @runner_env
      run -> @runner_env ++ [{"GATEHOUSE_LOOP_RUN", run}]
    end
  end

  @doc """
  Removes the `index.lock` a killed git left in the checkout `dir`. Only for a
  caller that holds `dir` under a lock of its own, where no other git runs.
  """
  @spec unlock(Path.t()) :: :ok
  def unlock(dir) do
    with true <- File.exists?(Path.join(dir, ".git")),
         {:ok, lock} <-
           run(dir, ["rev-parse", "--path-format=absolute", "--git-path", "index.lock"]),
         do: File.rm(lock)

    :ok
  end

  @doc "Names `run` as the run whose commits this process makes (`coding-loop/FR-1645`)."
  @spec put_run(String.t()) :: :ok
  def put_run(run) do
    Process.put(@run_key, run)
    :ok
  end

  @doc "Runs `fun` with `run` named as in `put_run/1`, then restores the name it replaced."
  @spec with_run(String.t(), (-> result)) :: result when result: term()
  def with_run(run, fun) do
    previous = Process.put(@run_key, run)

    try do
      fun.()
    after
      if previous, do: Process.put(@run_key, previous), else: Process.delete(@run_key)
    end
  end

  defp run_trailer(["commit" | rest] = args, env) do
    case List.keyfind(env, "GATEHOUSE_LOOP_RUN", 0) do
      {_, run} -> ["commit", "--trailer", "Loop-Run: " <> run | rest]
      nil -> args
    end
  end

  defp run_trailer(args, _env), do: args

  @doc "The commit `ref` names in `dir`, or `nil`."
  @spec commit(Path.t(), String.t()) :: String.t() | nil
  def commit(dir, ref) do
    case run(dir, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]) do
      {:ok, sha} -> sha
      {:error, _} -> nil
    end
  end

  @doc """
  The commit `dir`'s `HEAD` forked from `start`, what a loop diffs its
  branch against (`coding-loop/FR-290`); `start` itself when they share none.
  """
  @spec fork_point(Path.t(), String.t()) :: String.t()
  def fork_point(dir, start) do
    case run(dir, ["merge-base", "HEAD", start]) do
      {:ok, sha} when sha != "" -> sha
      _ -> start
    end
  end

  @doc """
  Where a loop on `base` cuts its branches (`coding-loop/FR-261`): `base`, or
  its upstream when the two diverged.
  """
  @spec start_point(Path.t(), String.t()) :: String.t()
  def start_point(dir, base) do
    case diverged(dir, base) do
      %{ref: upstream} -> upstream
      nil -> base
    end
  end

  @doc """
  Fetches the remote a base ref like `origin/main` names, when `dir`'s
  repository has it; a local base branch with an upstream is fetched and
  fast-forwarded to it (`coding-loop/FR-268`). A failed fetch leaves the
  local ref as it was. A local base that diverged from its upstream is
  kept and returned as `{:diverged, local, upstream, ahead, behind,
  subjects}`: the two commits, the counts of commits only on each side
  and the subjects of up to five local-only commits (`coding-loop/FR-318`).
  """
  @spec fetch_base(Path.t(), String.t()) ::
          :ok
          | {:diverged, String.t(), String.t(), non_neg_integer(), non_neg_integer(),
             [String.t()]}
  def fetch_base(dir, base), do: advance(dir, base, pending(dir, base))

  @doc """
  Fetches the base as `fetch_base/2` does without moving it: `:ok`, the
  `{:diverged, ...}` of `fetch_base/2`, or `{:behind, upstream, commit}`
  for a local base its upstream is ahead of, which `advance/3` moves.
  """
  @spec pending(Path.t(), String.t()) :: :ok | {:behind, String.t(), String.t()} | tuple()
  def pending(dir, base) do
    with [remote, _branch] <- String.split(base, "/", parts: 2),
         {:ok, remotes} <- run(dir, ["remote"]),
         true <- remote in String.split(remotes, "\n", trim: true) do
      run(dir, ["fetch", "-q", remote])
      :ok
    else
      _ ->
        case follow(dir, base) do
          {:diverged, _, _, _, _, _} = diverged -> diverged
          {:behind, _, _} = behind -> behind
          _ -> :ok
        end
    end
  end

  @mirrors ["origin", "server"]

  @doc """
  The ref `base` is brought by, after fetching it: `{:ok, ref}` for the first
  of `origin/BASE`, `server/BASE` and the local `BASE` that names a commit,
  else `{:error, tried}` (`coding-loop/FR-805`). A base that already names a
  remote of `dir` is that ref alone. `fetch: false` reads the refs as they are.
  """
  @spec base_ref(Path.t(), String.t(), keyword()) :: {:ok, String.t()} | {:error, [String.t()]}
  def base_ref(dir, base, opts \\ []) do
    fetch? = Keyword.get(opts, :fetch, true)
    remotes = remotes(dir)

    named? =
      case String.split(base, "/", parts: 2) do
        [remote, _] -> remote in remotes or remote in @mirrors
        _ -> false
      end

    tried = if named?, do: [base], else: candidates(base)

    found =
      Enum.find(tried, fn ref ->
        remote = ref |> String.split("/", parts: 2) |> hd()

        cond do
          remote in remotes ->
            if fetch?, do: fetch_base(dir, ref)
            commit(dir, ref) != nil

          named? ->
            commit(dir, ref) != nil

          remote in @mirrors ->
            false

          true ->
            commit(dir, ref) != nil
        end
      end)

    if found, do: {:ok, found}, else: {:error, tried}
  end

  defp candidates(base), do: Enum.map(@mirrors, &(&1 <> "/" <> base)) ++ [base]

  defp remotes(dir) do
    case run(dir, ["remote"]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      {:error, _} -> []
    end
  end

  @doc "Fast-forwards the base by what `pending/2` returned; the result of `fetch_base/2`."
  @spec advance(Path.t(), String.t(), term()) :: :ok | tuple()
  def advance(dir, base, {:behind, upstream, up}) do
    fast_forward(dir, base, upstream, up)
    :ok
  end

  def advance(_dir, _base, pending), do: pending

  @doc "Moves the local branch `branch` of `dir`, and the checkout when it is on it, back to `commit`."
  @spec rewind(Path.t(), String.t(), String.t()) :: :ok
  def rewind(dir, branch, commit) do
    case move(dir, branch, commit) do
      :ok -> :ok
      {:error, out} -> raise "git: moving #{branch} to #{commit} failed: #{out}"
    end
  end

  @doc "As `rewind/3`: `:ok`, or `{:error, output}` with the branch where it was."
  @spec move(Path.t(), String.t(), String.t()) :: :ok | {:error, String.t()}
  def move(dir, branch, commit) do
    args =
      case run(dir, ["symbolic-ref", "-q", "--short", "HEAD"]) do
        {:ok, ^branch} -> ["reset", "-q", "--keep", commit]
        _ -> ["update-ref", "refs/heads/" <> branch, commit]
      end

    case run(dir, args, env: @runner_env) do
      {:ok, _} -> :ok
      {:error, {_status, out}} -> {:error, out}
    end
  end

  @doc """
  `%{local:, upstream:, ref:}` when the local branch `branch` and its
  upstream `ref` each hold commits the other lacks, else `nil`; it reads the
  refs as they are and fetches nothing (`coding-loop/FR-882`).
  """
  @spec diverged(Path.t(), String.t()) ::
          %{local: String.t(), upstream: String.t(), ref: String.t()} | nil
  def diverged(dir, branch) do
    with {:ok, ref} <- run(dir, ["rev-parse", "--abbrev-ref", branch <> "@{upstream}"]),
         local when is_binary(local) <- commit(dir, "refs/heads/" <> branch),
         up when is_binary(up) <- commit(dir, ref),
         false <- ancestor?(dir, up, local) or ancestor?(dir, local, up) do
      %{local: local, upstream: up, ref: ref}
    else
      _ -> nil
    end
  end

  @doc """
  The commits `local` holds and `up` lacks, oldest first, each with its
  subject, `author` (`Name <email>`), whether it is a merge, and the values
  of its `Change:`, `Approved-By:` (`coding-loop/FR-881`) and `Loop-Run:`
  (`coding-loop/FR-1645`) trailers.
  """
  @spec local_only(Path.t(), String.t(), String.t()) :: [map()]
  def local_only(dir, up, local) do
    format =
      "%H%x1f%s%x1f%an <%ae>%x1f%P%x1f" <>
        "%(trailers:key=Change,valueonly,separator=%x2C)%x1f" <>
        "%(trailers:key=Approved-By,valueonly,separator=%x2C)%x1f" <>
        "%(trailers:key=Loop-Run,valueonly,separator=%x2C)%x1e"

    dir
    |> run!(["log", "--reverse", "--format=" <> format, up <> ".." <> local], trim: false)
    |> String.split("\x1e")
    |> Enum.map(&String.trim_leading/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(fn record ->
      [sha, subject, author, parents, change, approved, run] = String.split(record, "\x1f")

      %{
        commit: sha,
        subject: subject,
        author: author,
        merge: length(String.split(parents)) > 1,
        change: values(change),
        approved: values(approved),
        run: values(run)
      }
    end)
  end

  defp values(trailer),
    do: trailer |> String.split(",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

  @doc """
  When `local` and `up` diverged, in Unix seconds: the later of the
  committer times of the oldest commit only on each side (`coding-loop/FR-883`).
  """
  @spec diverged_since(Path.t(), String.t(), String.t()) :: integer()
  def diverged_since(dir, local, up) do
    [up <> ".." <> local, local <> ".." <> up]
    |> Enum.map(fn range ->
      dir
      |> run!(["log", "--reverse", "--format=%ct", range])
      |> String.split("\n", trim: true)
      |> List.first("0")
      |> String.to_integer()
    end)
    |> Enum.max()
  end

  @doc """
  Puts the non-merge `commits` of `local_only/3`, in order, onto `up` on the
  new branch `branch`, checked out in the new worktree `lane`
  (`coding-loop/FR-881`): `:ok`, or `{:conflict, commit}` with the branch and
  the worktree removed.
  """
  @spec rebuild(Path.t(), Path.t(), String.t(), String.t(), [map()]) ::
          :ok | {:conflict, String.t()}
  def rebuild(dir, lane, branch, up, commits) do
    _ = run(dir, ["worktree", "prune"])

    result =
      case run(dir, ["worktree", "add", "-q", "-b", branch, lane, up], env: @runner_env) do
        {:ok, _} -> pick(lane, for(c <- commits, not c.merge, do: c.commit))
        {:error, _} -> {:conflict, up}
      end

    with {:conflict, _} <- result do
      _ = run(dir, ["worktree", "remove", "--force", lane])
      _ = run(dir, ["branch", "-D", branch])
      result
    end
  end

  defp pick(_lane, []), do: :ok

  defp pick(lane, [sha | rest]) do
    case run(lane, ["cherry-pick", "--keep-redundant-commits", "--allow-empty", sha],
           env: @runner_env
         ) do
      {:ok, _} ->
        pick(lane, rest)

      {:error, _} ->
        _ = run(lane, ["cherry-pick", "--abort"])
        {:conflict, sha}
    end
  end

  defp follow(dir, branch) do
    with {:ok, upstream} <-
           run(dir, ["rev-parse", "--symbolic-full-name", branch <> "@{upstream}"]),
         {:ok, remote} <- run(dir, ["config", "branch.#{branch}.remote"]) do
      if remote != ".", do: run(dir, ["fetch", "-q", remote])
      local = commit(dir, "refs/heads/" <> branch)
      up = commit(dir, upstream)

      cond do
        is_nil(up) or local == up or ancestor?(dir, up, local) ->
          :ok

        ancestor?(dir, local, up) ->
          {:behind, upstream, up}

        true ->
          say(
            "base #{branch} diverged from #{upstream}: local #{local}, upstream #{up}; kept local"
          )

          {:diverged, local, up, count(dir, up <> ".." <> local), count(dir, local <> ".." <> up),
           run!(dir, ["log", "-5", "--format=%s", up <> ".." <> local])
           |> String.split("\n", trim: true)}
      end
    end
  end

  defp count(dir, range), do: dir |> run!(["rev-list", "--count", range]) |> String.to_integer()

  defp fast_forward(dir, branch, upstream, up) do
    case run(dir, ["symbolic-ref", "-q", "--short", "HEAD"]) do
      {:ok, ^branch} ->
        if run(dir, ["status", "--porcelain", "--untracked-files=no"]) == {:ok, ""},
          do: run(dir, ["merge", "--ff-only", "-q", up], env: @runner_env),
          else:
            say("base #{branch} is behind #{upstream} at #{up}; the checkout has changes, kept")

      _ ->
        run(dir, ["fetch", "-q", ".", upstream <> ":refs/heads/" <> branch], env: @runner_env)
    end
  end

  @doc "Whether commit `a` is an ancestor of (or is) commit `b` in `dir`."
  @spec ancestor?(Path.t(), String.t(), String.t()) :: boolean()
  def ancestor?(dir, a, b) do
    if a =~ @sha and b =~ @sha do
      key = {__MODULE__, :ancestor, dir, a}
      seen = :persistent_term.get(key, nil)

      cond do
        seen == b -> true
        seen != nil and seen != a and ancestor?(dir, seen, b) -> true
        ancestor_now?(dir, a, b) -> :persistent_term.put(key, b) == :ok
        true -> false
      end
    else
      ancestor_now?(dir, a, b)
    end
  end

  defp ancestor_now?(dir, a, b),
    do: match?({:ok, _}, run(dir, ["merge-base", "--is-ancestor", a, b]))

  @doc """
  Whether the checkout at `dir` is gone (`coding-loop/FR-12301`): the directory, its
  `.git` or the git directory that names is missing. Any other failure to read
  them is no answer, so not gone.
  """
  @spec gone?(Path.t()) :: boolean()
  def gone?(dir) do
    case File.read(Path.join(dir, ".git")) do
      {:ok, "gitdir: " <> to} -> missing?(File.stat(Path.expand(String.trim(to), dir)))
      other -> missing?(other)
    end
  end

  defp missing?({:error, reason}), do: reason in [:enoent, :enotdir]
  defp missing?(_there), do: false

  @doc "The tree id of `change`'s directory at `commit` in `dir`, or `nil` when it has none."
  @spec tree(Path.t(), String.t() | nil, String.t()) :: String.t() | nil
  def tree(_dir, nil, _change), do: nil

  def tree(dir, commit, change) do
    case run(dir, ["rev-parse", "#{commit}:openspec/changes/#{change}"]) do
      {:ok, sha} -> String.trim(sha)
      _ -> nil
    end
  end

  defp say(line), do: IO.puts(:stderr, "loop: " <> line)

  @doc "The paths the working tree of `dir` changes against `since`, untracked ones included."
  @spec touched(Path.t(), String.t()) :: [String.t()]
  def touched(dir, since) do
    committed =
      case run(dir, ["diff", "--name-only", since]) do
        {:ok, out} -> String.split(out, "\n", trim: true)
        {:error, _} -> []
      end

    Enum.uniq(committed ++ changed(dir))
  end

  @doc "The paths the working tree of `dir` changes against HEAD, untracked ones included."
  @spec changed(Path.t()) :: [String.t()]
  def changed(dir) do
    dir
    |> run!(["status", "--porcelain", "--untracked-files=all"], trim: false)
    |> String.split("\n", trim: true)
    |> Enum.map(fn line ->
      line |> String.slice(3..-1//1) |> String.split(" -> ") |> List.last()
    end)
  end
end
