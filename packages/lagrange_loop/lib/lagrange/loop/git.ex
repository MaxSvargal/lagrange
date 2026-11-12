defmodule Lagrange.Loop.Git do
  @moduledoc "The git commands the loop runs, each naming its checkout with `-C`."
  @moduledoc tier: :internal

  @runner_env [{"GATEHOUSE_ACTOR", "runner"}, {"GATEHOUSE_LOOP", "1"}]

  @doc "Runs git in `dir`; `{:ok, trimmed output}` or `{:error, {status, output}}`."
  @spec run(Path.t(), [String.t()], keyword()) ::
          {:ok, String.t()} | {:error, {integer(), String.t()}}
  def run(dir, args, opts \\ []) do
    env = Keyword.get(opts, :env, [])

    case System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, status} -> {:error, {status, out}}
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

  @doc "The environment of every commit the runner makes (`coding-loop/FR-007`)."
  @spec runner_env() :: [{String.t(), String.t()}]
  def runner_env, do: @runner_env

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

  @doc false
  @spec start_point(Path.t(), String.t(), [String.t()]) :: String.t()
  def start_point(dir, base, changes) do
    green = "origin/green"

    if base in ["main", "origin/main"] and commit(dir, "refs/remotes/" <> green) != nil and
         Enum.all?(changes, &same?(dir, green, base, Path.join("openspec/changes", &1))),
       do: green,
       else: base
  end

  defp same?(dir, a, b, path),
    do: match?({:ok, _}, run(dir, ["diff", "--quiet", a, b, "--", path]))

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
  def fetch_base(dir, base) do
    with [remote, _branch] <- String.split(base, "/", parts: 2),
         {:ok, remotes} <- run(dir, ["remote"]),
         true <- remote in String.split(remotes, "\n", trim: true) do
      run(dir, ["fetch", "-q", remote])
      :ok
    else
      _ ->
        case follow(dir, base) do
          {:diverged, _, _, _, _, _} = diverged -> diverged
          _ -> :ok
        end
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
          fast_forward(dir, branch, upstream, up)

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

  defp ancestor?(dir, a, b), do: match?({:ok, _}, run(dir, ["merge-base", "--is-ancestor", a, b]))

  defp say(line), do: IO.puts(:stderr, "loop: " <> line)

  @doc "The paths the working tree of `dir` changes against HEAD, untracked ones included."
  @spec changed(Path.t()) :: [String.t()]
  def changed(dir) do
    dir
    |> run!(["status", "--porcelain", "--untracked-files=all"])
    |> String.split("\n", trim: true)
    |> Enum.map(fn line ->
      line |> String.slice(3..-1//1) |> String.split(" -> ") |> List.last()
    end)
  end
end
