defmodule Mix.Tasks.Gatehouse.Registries do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Fails on a registry key declared and never used, or used and never declared"
  @moduledoc """
  Checks each registry's declared keys against the keys code uses
  (`testing/FR-307`): rows outside `registries.baseline` and stale
  baseline rows fail; computed keys and unverified rows are reported.

      mix gatehouse.registries
      mix gatehouse.registries --write   # first run: baseline every row; later: drop stale rows
  """
  use Mix.Task

  alias Gatehouse.Registries

  @impl Mix.Task
  def run(argv) do
    root = Gatehouse.Config.root()

    for path <- if("--write" in argv, do: Registries.write(root), else: []),
        do: Mix.shell().info("registries: wrote #{path}")

    {failing, reported} = Registries.check(root)

    if reported != [],
      do: Mix.shell().info([:yellow, "registries: reported\n", Enum.join(reported, "\n")])

    case failing do
      [] ->
        Mix.shell().info("registries: every declared key is used and every used key declared")
        Gatehouse.Gates.reported(reported)

      _ ->
        Mix.raise("registries:\n" <> Enum.join(failing, "\n"))
    end
  end
end
