defmodule Gatehouse.Worktrees.Add do
  @moduledoc """
  A linked worktree that owns its `deps` and `_build` (`testing/FR-1024`):
  `git worktree add`, then `deps`, `_build/dev` and `_build/test` cloned from
  the main checkout (`cp -c`, copy-on-write on APFS; elsewhere a plain copy,
  its size printed first), then `mix deps.get` in the worktree to bring them
  to its own `mix.lock`. On an existing worktree only what is missing is
  cloned before `mix deps.get`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Config, Worktrees}

  @owned ["deps", "_build/dev", "_build/test"]
  @unset ["MIX_DEPS_PATH", "MIX_BUILD_PATH", "MIX_LOCKFILE", "MIX_BUILD_ROOT"]

  @doc "The Mix variables a worktree must not inherit from its caller."
  @spec unset() :: [String.t()]
  def unset, do: @unset

  @doc "Adds or refreshes the worktree `path` on `branch` from the repository at `root`."
  @spec run(Path.t(), Path.t(), String.t(), (String.t() -> any())) :: :ok | {:error, String.t()}
  def run(root, path, branch, say \\ fn line -> Mix.shell().info(line) end) do
    path = Path.expand(path)
    main = Worktrees.main(root)

    with :ok <- add(root, path, branch) do
      for rel <- @owned,
          from = Path.join(main, rel),
          to = Path.join(path, rel),
          File.dir?(from) and not File.exists?(to),
          do: clone(from, to, say)

      deps_get(path)
    end
  end

  defp add(root, path, branch) do
    if File.exists?(Path.join(path, ".git")) do
      :ok
    else
      new =
        if git(root, ["rev-parse", "--verify", "-q", "refs/heads/" <> branch]) |> elem(1) == 0,
          do: [path, branch],
          else: ["-b", branch, path]

      case git(root, ["worktree", "add", "-q" | new]) do
        {_, 0} -> :ok
        {out, _} -> {:error, "git worktree add failed:\n" <> String.trim(out)}
      end
    end
  end

  defp clone(from, to, say) do
    File.mkdir_p!(Path.dirname(to))

    case :os.type() do
      {:unix, :darwin} ->
        case System.cmd("cp", ["-c", "-p", "-R", from, to], stderr_to_stdout: true) do
          {_, 0} -> :ok
          _ -> plain(from, to, say)
        end

      _ ->
        plain(from, to, say)
    end
  end

  defp plain(from, to, say) do
    File.rm_rf!(to)

    size =
      case System.cmd("du", ["-sh", from], stderr_to_stdout: true) do
        {out, 0} -> out |> String.split() |> hd()
        _ -> "an unknown size"
      end

    say.("worktree: copying #{from} (#{size}), no copy-on-write here")
    {_, 0} = System.cmd("cp", ["-p", "-R", from, to], stderr_to_stdout: true)
    :ok
  end

  defp deps_get(path) do
    env = Enum.map(@unset, &{&1, nil})

    case System.cmd(Config.override(:mix) || "mix", ["deps.get"],
           cd: path,
           env: env,
           stderr_to_stdout: true
         ) do
      {_, 0} -> :ok
      {out, status} -> {:error, "mix deps.get in #{path} exited #{status}:\n" <> String.trim(out)}
    end
  end

  defp git(root, args), do: System.cmd("git", ["-C", root | args], stderr_to_stdout: true)
end
