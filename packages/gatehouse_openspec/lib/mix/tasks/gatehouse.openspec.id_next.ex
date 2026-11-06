defmodule Mix.Tasks.Gatehouse.Openspec.IdNext do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints the next free requirement ids of a capability"
  @moduledoc """
  Prints the next free `CAPABILITY/FR-NNN` ids, counting every id the specs
  and the open changes hold, the base branch declares and another lane has
  reserved, and reserves them for this branch in
  `<git-common-dir>/gatehouse/ids.tsv` (`verification/FR-1105`). A
  reservation ends when the base branch declares its id or its branch is
  deleted.

      mix gatehouse.openspec.id_next CAPABILITY [--count N]
      mix gatehouse.openspec.id_next CAPABILITY --peek   # shows, reserves nothing
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, args, _} = OptionParser.parse(argv, strict: [count: :integer, peek: :boolean])
    root = Gatehouse.Config.root()

    capability =
      case args do
        [capability] -> capability
        _ -> Mix.raise("usage: mix gatehouse.openspec.id_next CAPABILITY [--count N] [--peek]")
      end

    dir = Gatehouse.OpenSpec.settings(root)[:root]

    allocate =
      if opts[:peek],
        do: &Gatehouse.OpenSpec.IdNext.next/4,
        else: &Gatehouse.OpenSpec.IdNext.reserve/4

    case allocate.(capability, opts[:count] || 1, root, dir) do
      {:ok, ids} ->
        Enum.each(ids, &Mix.shell().info(&1))
        if opts[:peek], do: Mix.shell().info("(not reserved: --peek records nothing)")

      {:error, message} ->
        Mix.raise("gatehouse.openspec.id_next: " <> message)
    end
  end
end
