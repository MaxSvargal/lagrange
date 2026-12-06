defmodule Mix.Tasks.Gatehouse.Githooks.Hook do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs the logic of a shipped git hook"
  @moduledoc """
  Runs what a shipped hook does beyond its shell, so a product that keeps
  hooks of its own calls the same command (`coding-loop/FR-612`).

      mix gatehouse.githooks.hook post-commit

  `post-commit` starts the command named in `.gatehouse.exs`
  `githooks: [claim: CMD]` for each change the new commit works on.
  """
  use Mix.Task

  @impl Mix.Task
  def run(["post-commit"]) do
    Gatehouse.Githooks.PostCommit.run(Gatehouse.Config.root())
    :ok
  end

  def run(_args), do: Mix.raise("usage: mix gatehouse.githooks.hook post-commit")
end
