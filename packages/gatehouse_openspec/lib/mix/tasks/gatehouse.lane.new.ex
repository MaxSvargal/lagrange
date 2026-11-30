defmodule Mix.Tasks.Gatehouse.Lane.New do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Creates and prepares a lane worktree"
  @moduledoc """
  Creates the lane worktree `lane/NAME` from `--base` (default the base branch's
  upstream, else the base branch; a remote branch is fetched first; `local` for
  this checkout's HEAD; any other base must be a commit a remote holds) at
  `--dir` (default `<repo>-wt/NAME` beside the main checkout), clones this
  checkout's `deps/` and `_build/` into it, runs the session hook's
  once-per-lock preparation and installs the githooks, then prints the path
  (`testing/FR-1109`). It refuses an existing branch or directory. With
  `--change`, it first claims CHANGE for `lane/NAME` (`coding-loop/FR-241`).
  `--branch` names the branch in place of `lane/NAME`. `--kit PATH` writes the
  kit checkout's absolute path to `lagrange-path` in the worktree's git
  directory, the `LAGRANGE_PATH` of the lane's hooks; one that is not a
  directory creates nothing (`verification/FR-1300`). After the preparation
  the lane's dependencies are checked against its `mix.lock` and fetched once
  when they do not match; `--no-ready` skips that (`coding-loop/FR-832`).

      mix gatehouse.lane.new NAME [--base REF] [--dir PATH] [--branch BRANCH] [--change CHANGE] [--kit PATH] [--no-ready]
  """
  use Mix.Task

  @usage "usage: mix gatehouse.lane.new NAME [--base REF] [--dir PATH] " <>
           "[--branch BRANCH] [--change CHANGE] [--kit PATH] [--no-ready]"

  @impl Mix.Task
  def run(argv) do
    {opts, args, invalid} =
      OptionParser.parse(argv,
        strict: [
          base: :string,
          dir: :string,
          branch: :string,
          change: :string,
          kit: :string,
          no_ready: :boolean
        ]
      )

    for {option, _} <- invalid, do: Mix.raise("unknown option #{option}; " <> @usage)

    name =
      case args do
        [name] -> name
        _ -> Mix.raise(@usage)
      end

    case Gatehouse.OpenSpec.LaneNew.create(Gatehouse.Config.root(), name, opts) do
      {:ok, path} -> Mix.shell().info(path)
      {:error, message} -> Mix.raise("gatehouse.lane.new: " <> message)
    end
  end
end
