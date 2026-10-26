defmodule Mix.Tasks.Gatehouse.Openspec.IdNext do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints the next free requirement ids of a capability"
  @moduledoc """
  Prints the next free `CAPABILITY/FR-NNN` ids, counting every id the specs
  and the open changes hold.

      mix gatehouse.openspec.id_next CAPABILITY [--count N]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, args, _} = OptionParser.parse(argv, strict: [count: :integer])
    root = Gatehouse.Config.root()

    capability =
      case args do
        [capability] -> capability
        _ -> Mix.raise("usage: mix gatehouse.openspec.id_next CAPABILITY [--count N]")
      end

    dir = Gatehouse.OpenSpec.settings(root)[:root]

    case Gatehouse.OpenSpec.IdNext.next(capability, opts[:count] || 1, root, dir) do
      {:ok, ids} -> Enum.each(ids, &Mix.shell().info(&1))
      {:error, message} -> Mix.raise("gatehouse.openspec.id_next: " <> message)
    end
  end
end
