defmodule Mix.Tasks.Gatehouse.Worktree.Ready do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Makes a worktree's dependencies match its lock, or names why not"
  @moduledoc """
  Runs the worktree readiness check of `coding-loop/FR-833` on DIR (default
  this worktree): `mix deps.loadpaths --no-compile`, one `mix deps.get` and
  a second check when the dependencies do not match `mix.lock`, then the
  build's links into `deps/`. Prints `ready`, or exits 1 naming each
  finding. It changes no tracked file; it may change `deps/` and `_build/`.

      mix gatehouse.worktree.ready [DIR]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    dir =
      case argv do
        [] -> Gatehouse.Config.root()
        [dir] -> Path.expand(dir)
        _ -> Mix.raise("usage: mix gatehouse.worktree.ready [DIR]")
      end

    case Gatehouse.OpenSpec.WorktreeReady.check(dir, cmd: Gatehouse.Config.override(:ready_cmd)) do
      :ok -> Mix.shell().info("ready")
      {:refused, :not_ready, line} -> Mix.raise("gatehouse.worktree.ready: #{dir}\n" <> line)
    end
  end
end
