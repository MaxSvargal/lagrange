defmodule Mix.Tasks.Gatehouse.Openspec.Tier do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints, or with --write writes, the tier each open task gets"
  @moduledoc """
  Prints each `{tier:}` assignment `Gatehouse.OpenSpec.Tier` would make
  over the named changes, or every open change (`verification/FR-9145`);
  `--write` writes them into each `tasks.md`.

      mix gatehouse.openspec.tier [CHANGE...] [--write]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{Tier, Tree}

  @impl Mix.Task
  def run(argv) do
    {opts, names, []} = OptionParser.parse(argv, strict: [write: :boolean])
    root = Gatehouse.Config.root()
    changes = Tree.load(root, Gatehouse.OpenSpec.settings(root)).changes

    for change <- changes,
        names == [] or change.id in names,
        a <- if(opts[:write], do: Tier.write(root, change), else: Tier.assign(root, change)),
        do: Mix.shell().info(Tier.describe(change.id, a))

    :ok
  end
end
