defmodule Mix.Tasks.Gatehouse.Openspec.Backlog do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Lists open changes that look like duplicates or stand untouched"
  @moduledoc """
  Prints the open changes to look at (`verification/FR-9125`):
  `pair A B SCORE SCORE` for each two that may be duplicates, and
  `stale CHANGE last commit DATE` for each untouched for 30 days. The loop's
  runs are not read here; the steward's daily pass counts them.

      mix gatehouse.openspec.backlog --hygiene
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: [hygiene: :boolean])
    if !opts[:hygiene], do: Mix.raise("usage: mix gatehouse.openspec.backlog --hygiene")

    Gatehouse.Config.root()
    |> Gatehouse.OpenSpec.BacklogHygiene.lines()
    |> Enum.each(fn line -> Mix.shell().info(line) end)
  end
end
