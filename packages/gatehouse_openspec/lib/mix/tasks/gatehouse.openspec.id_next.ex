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
      mix gatehouse.openspec.id_next --claim ID...       # claims ids written by hand

  Each id is also claimed on the shared remote as `refs/ids/<id>`, and an id
  another clone holds is skipped (`verification/FR-1158`); with no remote
  that answers it reserves in this clone only and says so on stderr.
  """
  use Mix.Task

  @usage "usage: mix gatehouse.openspec.id_next CAPABILITY [--count N] [--peek] | --claim ID..."

  @impl Mix.Task
  def run(argv) do
    {opts, args, _} =
      OptionParser.parse(argv, strict: [count: :integer, peek: :boolean, claim: :boolean])

    root = Gatehouse.Config.root()

    dir = Gatehouse.OpenSpec.settings(root)[:root]

    if opts[:claim], do: claim(args, root, dir), else: allocate(args, opts, root, dir)
  end

  defp claim([], _root, _dir), do: Mix.raise(@usage)

  defp claim(ids, root, dir) do
    case Gatehouse.OpenSpec.IdNext.claim(ids, root, dir) do
      {:ok, ids} ->
        Enum.each(ids, &Mix.shell().info(&1))
        no_remote(root)

      {:error, message} ->
        Mix.raise("gatehouse.openspec.id_next: " <> message)
    end
  end

  defp no_remote(root) do
    unless Gatehouse.OpenSpec.IdClaims.remote(root) do
      Mix.shell().error("claims not shared: no remote for id claims; reserved in this clone only")
    end
  end

  defp allocate(args, opts, root, dir) do
    capability =
      case args do
        [capability] -> capability
        _ -> Mix.raise(@usage)
      end

    allocate =
      if opts[:peek],
        do: &Gatehouse.OpenSpec.IdNext.next/4,
        else: &Gatehouse.OpenSpec.IdNext.reserve/4

    case allocate.(capability, opts[:count] || 1, root, dir) do
      {:ok, ids} ->
        Enum.each(ids, &Mix.shell().info(&1))
        if opts[:peek], do: Mix.shell().info("(not reserved: --peek records nothing)")
        if !opts[:peek], do: no_remote(root)

      {:error, message} ->
        Mix.raise("gatehouse.openspec.id_next: " <> message)
    end
  end
end
