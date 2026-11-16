defmodule Mix.Tasks.Gatehouse.ReapWorktrees do
  use Boundary, classify_to: Gatehouse

  @shortdoc "Removes the temporary gate worktrees whose owner is gone"
  @moduledoc """
  Removes the hand-back trial worktrees whose process no longer exists and
  the shadow worktrees whose checkout is gone or that were not used for 2
  days (`testing/FR-1232`), then prunes the checkout's worktree list. The
  gate worker runs it before its first step.

      mix gatehouse.reap_worktrees
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    Mix.Task.run("compile")

    for result <- Gatehouse.Handback.Reap.run(Gatehouse.Config.root()) do
      case result do
        {:reaped, path} ->
          Mix.shell().info("reaped #{path}")

        {:kept, path, files} ->
          for {file, owner} <- files,
              do: Mix.shell().info("cannot remove #{file} (owner #{owner}); #{path} kept")
      end
    end

    :ok
  end
end
