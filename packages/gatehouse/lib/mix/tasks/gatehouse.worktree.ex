defmodule Mix.Tasks.Gatehouse.Worktree do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Adds a worktree that owns its deps and _build"
  @moduledoc """
  Adds the linked worktree PATH on BRANCH (created from HEAD when missing)
  with its own copy-on-write clones of the main checkout's `deps`,
  `_build/dev` and `_build/test`, then runs `mix deps.get` in it, so the
  main checkout's `deps` stays as it is (`testing/FR-1024`). Rerun on an
  existing worktree, it clones only what is missing and runs `mix deps.get`.

      mix gatehouse.worktree add PATH BRANCH
  """
  use Mix.Task

  @impl Mix.Task
  def run(["add", path, branch]) do
    case Gatehouse.Worktrees.Add.run(Gatehouse.Config.root(), path, branch) do
      :ok -> Mix.shell().info(Path.expand(path))
      {:error, message} -> Mix.raise(message)
    end
  end

  def run(_argv), do: Mix.raise("usage: mix gatehouse.worktree add PATH BRANCH")
end
