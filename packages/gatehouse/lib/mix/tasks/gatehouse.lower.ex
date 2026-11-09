defmodule Mix.Tasks.Gatehouse.Lower do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Lowers the ratchet rows a green run measured, in a commit of their own"
  @moduledoc """
  Runs the lowering writers (the `maintain:` steps declared `keep:
  :lowering`) on a clean tree and names each row they lowered or removed
  (`testing/FR-1038`, through `Gatehouse.Bookkeeping.Lower`). Run it after
  a green gate run; nothing is written while `GATEHOUSE_LOOP` is set.

      mix gatehouse.lower            # lowers the rows, leaving them uncommitted
      mix gatehouse.lower --commit   # commits them alone as `Lower ratchet rows`
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: [commit: :boolean])

    case Gatehouse.Bookkeeping.Lower.run(Gatehouse.Config.root(), commit: opts[:commit] == true) do
      {:committed, rows} -> Mix.shell().info("lower: committed\n" <> lines(rows))
      {:lowered, rows} -> Mix.shell().info("lower: lowered, uncommitted\n" <> lines(rows))
      {:skipped, reason} -> Mix.shell().info("lower: skipped: " <> reason)
      :unchanged -> Mix.shell().info("lower: no row to lower")
    end
  end

  defp lines(rows), do: Enum.map_join(rows, "\n", &("  " <> &1))
end
