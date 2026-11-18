defmodule Mix.Tasks.Gatehouse.Openspec.Locks do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints the shape and write locks each open change's contract implies"
  @moduledoc """
  Prints, for each open change, a shape lock on each resource its contract
  lists as `modified` or `removed` (`verification/FR-1025`), a shared write
  lock on each resource it lists under `writes:`, and each shape lock beside
  a write lock of a change neither reaches the other from
  (`verification/FR-1032`). Read by the
  watch to keep such changes apart (`coding-loop/FR-016`).

      mix gatehouse.openspec.locks
      mix gatehouse.openspec.locks CHANGE... --json
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{Locks, Tree}

  @impl Mix.Task
  def run(argv) do
    {opts, only, _} = OptionParser.parse(argv, strict: [json: :boolean])
    root = Gatehouse.Config.root()
    settings = Gatehouse.OpenSpec.settings(root)
    tree = Tree.load(root, settings)

    case only -- Enum.map(tree.changes, & &1.id) do
      [] -> :ok
      unknown -> Mix.raise("locks: no open change named #{Enum.join(unknown, ", ")}")
    end

    tree
    |> Locks.build(settings, only)
    |> Locks.render(if(opts[:json], do: :json, else: :text))
    |> Mix.shell().info()
  end
end
