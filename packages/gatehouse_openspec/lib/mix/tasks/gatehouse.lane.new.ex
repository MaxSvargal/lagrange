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
  `--change`, it first claims CHANGE for `lane/NAME` (`coding-loop/FR-241`) and
  prints the tasks of CHANGE the loop runs or converged unlanded, which the
  lane does not do. The changes the host's lane queue names for NAME are claimed
  with it; one refusal claims none.
  `--after LANE` (a lane name or a branch) starts a continuation at the
  predecessor's pushed tip while the base does not hold it, else at the base.
  `--branch` names the branch in place of `lane/NAME`. `--kit PATH` writes the
  kit checkout's absolute path to `lagrange-path` in the worktree's git
  directory, the `LAGRANGE_PATH` of the lane's hooks; one that is not a
  directory creates nothing (`verification/FR-1300`). After the preparation
  the lane's dependencies are checked against its `mix.lock` and fetched once
  when they do not match; `--no-ready` skips that (`coding-loop/FR-832`).
  `--account ACCOUNT` names the host account that works in the lane: its build is
  copied once, as that account, which then owns it (`testing/FR-12277`).
  It first waits its turn in the host's waiting room (`testing/FR-9332`), ranked by
  the change's value, until the host has room for a lane; a deferred change takes no place.

      mix gatehouse.lane.new NAME [--base REF] [--after LANE] [--dir PATH] [--branch BRANCH] [--change CHANGE] [--kit PATH] [--account ACCOUNT] [--no-ready]
  """
  use Mix.Task

  @usage "usage: mix gatehouse.lane.new NAME [--base REF] [--after LANE] [--dir PATH] " <>
           "[--branch BRANCH] [--change CHANGE] [--kit PATH] [--account ACCOUNT] [--no-ready]"

  @impl Mix.Task
  def run(argv) do
    {opts, args, invalid} =
      OptionParser.parse(argv,
        strict: [
          base: :string,
          after: :string,
          dir: :string,
          branch: :string,
          change: :string,
          kit: :string,
          account: :string,
          no_ready: :boolean
        ]
      )

    for {option, _} <- invalid, do: Mix.raise("unknown option #{option}; " <> @usage)

    name =
      case args do
        [name] -> name
        _ -> Mix.raise(@usage)
      end

    root = Gatehouse.Config.root()

    with {:error, reason} <- Gatehouse.HeavyRun.Room.wait("lane", rank(root, opts[:change])),
         do: Mix.raise("gatehouse.lane.new: " <> reason)

    case Gatehouse.OpenSpec.LaneNew.create(root, name, opts) do
      {:ok, path} -> Mix.shell().info(path)
      {:error, message} -> Mix.raise("gatehouse.lane.new: " <> message)
    end
  end

  defp rank(_root, nil), do: {3, 0}

  defp rank(root, change) do
    roadmap = Gatehouse.OpenSpec.Roadmap.build(root)

    case Enum.find(roadmap.changes, &(&1.id == change)) do
      %{state: :deferred} ->
        nil

      %{priority: 0} ->
        {0, 0}

      row when row != nil ->
        if Enum.any?(roadmap.changes, &(change in &1.unmet_dependencies)),
          do: {1, row.priority || 0},
          else: if(row.priority, do: {2, row.priority}, else: {3, 0})

      nil ->
        {3, 0}
    end
  end
end
