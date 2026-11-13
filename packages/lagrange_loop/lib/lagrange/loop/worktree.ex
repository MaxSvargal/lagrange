defmodule Lagrange.Loop.Worktree do
  @moduledoc """
  A change's worktree and branch `loop/<change>/<run>` (`coding-loop/FR-001`),
  its task commits, and a parked task's diff kept under a ref of its run
  (`coding-loop/FR-033`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.LaneNew
  alias Gatehouse.OpenSpec.TaskCommit
  alias Lagrange.Loop.Git

  @prepare [["deps.get"], ["compile"], ["gatehouse.githooks"]]

  @doc "The branch of `change` in the loop run `run`."
  @spec branch(String.t(), String.t()) :: String.t()
  def branch(change, run), do: "loop/#{change}/#{run}"

  @doc """
  Adds a worktree at `path` on a new branch `branch` cut from `from`, a
  commit-ish of `repo`, and prepares it as a session's checkout is
  prepared (`testing/FR-1003`) unless `prepare: false`.
  """
  @spec create(Path.t(), Path.t(), String.t(), String.t(), keyword()) :: :ok | {:error, term()}
  def create(repo, path, branch, from, opts \\ []) do
    File.mkdir_p!(Path.dirname(path))

    with {:ok, _} <- Git.run(repo, ["worktree", "add", "-b", branch, path, from]),
         do: placed(repo, path, opts)
  end

  @doc "Adds a worktree at `path` on the existing `branch`, prepared as `create/5` prepares one."
  @spec checkout(Path.t(), Path.t(), String.t(), keyword()) :: :ok | {:error, term()}
  def checkout(repo, path, branch, opts \\ []) do
    File.mkdir_p!(Path.dirname(path))

    with {:ok, _} <- Git.run(repo, ["worktree", "add", path, branch]),
         do: placed(repo, path, opts)
  end

  defp placed(repo, path, opts) do
    LaneNew.node_modules(repo, path)
    if Keyword.get(opts, :prepare, true), do: prepare(path), else: :ok
  end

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
  """
  @spec prepare(Path.t(), keyword()) :: :ok | {:error, term()}
  def prepare(path, opts \\ []) do
    run = opts[:cmd] || (&mix/3)

    Enum.reduce_while(@prepare, :ok, fn args, :ok ->
      case run.(["mix" | args], path, [{"MIX_ENV", "test"}]) do
        {_, 0} -> {:cont, :ok}
        {out, _} -> {:halt, {:error, {:prepare, Enum.join(args, " "), out}}}
      end
    end)
  end

  defp mix([exe | args], dir, env),
    do: System.cmd(exe, args, cd: dir, env: env, stderr_to_stdout: true)

  @doc "Commits everything the worktree holds as the runner (`coding-loop/FR-007`); the new commit's sha."
  @spec commit(Path.t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def commit(path, message) do
    with {:ok, _} <- Git.run(path, ["add", "-A"]),
         {:ok, _} <-
           Git.run(path, ["commit", "-q", "--allow-empty", "-m", message], env: Git.runner_env()) do
      Git.run(path, ["rev-parse", "HEAD"])
    end
  end

  @doc """
  Commits every change in the worktree as `task` of `change` through
  `Gatehouse.OpenSpec.TaskCommit` (`coding-loop/FR-145`), the one task
  commit shape a lane writes too, under the runner's environment.
  """
  @spec commit_task(Path.t(), String.t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def commit_task(path, change, task) do
    with {:ok, _} <- Git.run(path, ["add", "-A"]),
         {:ok, sha} <- TaskCommit.commit(path, change, task, [], env: Git.runner_env()),
         do: {:ok, sha}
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
    Git.run!(path, ["reset", "-q", "--hard", "HEAD"])
    Git.run!(path, ["clean", "-q", "-fd"])
    {:ok, commit}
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
  The tree of the worktree as it stands, untracked files included, the index untouched. The
  scratch index in the host's temp dir carries the OS process id, so loops on one host never
  share it.
  """
  @spec snapshot_tree(Path.t()) :: String.t()
  def snapshot_tree(path) do
    index =
      Path.join(
        System.tmp_dir!(),
        "loop-index-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    real = Git.run!(path, ["rev-parse", "--path-format=absolute", "--git-path", "index"])
    if File.exists?(real), do: File.cp!(real, index)
    env = [{"GIT_INDEX_FILE", index}]

    try do
      Git.run!(path, ["add", "-A"], env: env)
      Git.run!(path, ["write-tree"], env: env)
    after
      File.rm(index)
    end
  end

  @doc "The files that differ between two refs of the worktree's repository."
  @spec differing(Path.t(), String.t(), String.t()) :: [String.t()]
  def differing(path, from, to),
    do: path |> Git.run!(["diff", "--name-only", from, to]) |> String.split("\n", trim: true)
end
