defmodule Mix.Tasks.Gatehouse.Lane.Push do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Pushes the lane's HEAD to its branch on server, after the gate checks"
  @moduledoc """
  The push a lane's hand-back requests (`coding-loop/FR-495`): when HEAD is
  on a `lane/NAME` branch, the worktree is clean and an `ok` `precommit`
  verdict is recorded for HEAD's tree, it runs one plain `git push server
  HEAD:refs/heads/lane/NAME` and prints the hand-back block. It takes only
  an optional PATH: no remote, ref or force option exists.

      mix gatehouse.lane.push
      mix gatehouse.lane.push PATH
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {_opts, args} = OptionParser.parse!(argv, strict: [])

    path =
      case args do
        [] -> Gatehouse.Config.root()
        [path] -> Path.expand(path)
        _ -> Mix.raise("usage: mix gatehouse.lane.push [PATH]")
      end

    case Gatehouse.OpenSpec.LanePush.push(path) do
      {:ok, block} -> Mix.shell().info(block)
      {:error, message} -> Mix.raise("gatehouse.lane.push: " <> message)
    end
  end
end
