defmodule Ops.Land do
  @moduledoc """
  The orchestrator's landing of branches up to the push
  (`coding-loop/FR-249`): a `land/NAME` worktree from `origin/main` made
  by `Gatehouse.OpenSpec.LaneNew`, each branch merged as the orchestrator,
  `mix precommit`, `mix openspec.check`, then `origin/main` fetched and
  checked to be an ancestor of the tree. It returns the push command and
  never pushes. The first failing step stops it with that step's fix; an
  existing `land/NAME` tree is reused, so running it again continues.
  """

  alias Gatehouse.OpenSpec.LaneNew

  @unset ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS)
  @keepalive ~s(GIT_SSH_COMMAND="ssh -o ServerAliveInterval=20 -o ServerAliveCountMax=200")

  @doc """
  Lands `branches` from checkout `root`. Options: `:name` (default the
  first branch's last segment), `:dir` (default `<repo>-wt/land-NAME`),
  `:mix` (the executable, default `mix`) and `:env` (extra environment
  for every step).
  """
  @spec run(Path.t(), [String.t()], keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def run(root, [first | _] = branches, opts \\ []) do
    name = opts[:name] || Path.basename(first)
    dir = Path.expand(opts[:dir] || LaneNew.default_dir(root, "land-" <> name))
    env = [{"GATEHOUSE_ACTOR", "orchestrator"} | opts[:env] || []]
    mix = opts[:mix] || "mix"

    with :ok <- git(root, ["fetch", "origin"], env, "fetch origin"),
         :ok <- known(root, branches),
         :ok <- tree(root, name, dir, env),
         :ok <- merge(dir, branches, env),
         :ok <- gate(mix, dir, "precommit", env),
         :ok <- gate(mix, dir, "openspec.check", env),
         :ok <- git(dir, ["fetch", "origin"], env, "fetch origin"),
         :ok <- ancestor(dir, env) do
      {:ok, "#{@keepalive} git -C #{dir} push origin HEAD:main"}
    end
  end

  defp known(root, branches) do
    verify = &cmd(root, ["rev-parse", "--verify", "-q", &1 <> "^{commit}"], [])

    case Enum.reject(branches, &match?({_, 0}, verify.(&1))) do
      [] -> :ok
      missing -> {:error, "no such branch: #{Enum.join(missing, ", ")}; nothing created"}
    end
  end

  defp tree(root, name, dir, env) do
    branch = "land/" <> name

    cond do
      not File.dir?(dir) ->
        opts = [base: "origin/main", dir: dir, branch: branch, env: env]
        with {:ok, _dir} <- LaneNew.create(root, "land-" <> name, opts), do: :ok

      current(dir, env) == branch ->
        :ok

      true ->
        {:error,
         "#{dir} exists and is not on #{branch}.\n" <>
           "fix: pass --name, or `git -C #{root} worktree remove #{dir}`"}
    end
  end

  defp current(dir, env) do
    {out, _} = cmd(dir, ["branch", "--show-current"], env)
    String.trim(out)
  end

  defp merge(dir, branches, env) do
    Enum.reduce_while(branches, :ok, fn branch, :ok ->
      case cmd(dir, ["merge", "--no-edit", branch], env) do
        {_, 0} ->
          {:cont, :ok}

        {out, _} ->
          {:halt,
           {:error,
            "merging #{branch} failed in #{dir}:\n#{String.trim(out)}\n" <>
              "fix: resolve it there, `git -C #{dir} commit --no-edit`, " <>
              "then run this command again"}}
      end
    end)
  end

  defp gate(mix, dir, step, env) do
    case System.cmd(mix, [step],
           cd: dir,
           env: Enum.map(@unset, &{&1, nil}) ++ env,
           into: IO.stream(:stdio, :line),
           stderr_to_stdout: true
         ) do
      {_, 0} ->
        :ok

      _ ->
        {:error,
         "`mix #{step}` failed in #{dir}; its report above names each step's fix.\n" <>
           "fix: apply it there (`mix fix` takes the mechanical ones), commit, " <>
           "then run this command again"}
    end
  end

  defp ancestor(dir, env) do
    case cmd(dir, ["merge-base", "--is-ancestor", "origin/main", "HEAD"], env) do
      {_, 0} ->
        :ok

      {_, 1} ->
        {:error,
         "origin/main moved past this tree's base.\n" <>
           "fix: `git -C #{dir} merge --no-edit origin/main`, then run this command again"}

      {out, _} ->
        {:error, "could not compare origin/main with #{dir}:\n" <> String.trim(out)}
    end
  end

  defp git(dir, args, env, step) do
    case cmd(dir, args, env) do
      {_, 0} -> :ok
      {out, _} -> {:error, "#{step} failed in #{dir}:\n" <> String.trim(out)}
    end
  end

  defp cmd(dir, args, env),
    do: System.cmd("git", ["-C", dir | args], env: env, stderr_to_stdout: true)
end
