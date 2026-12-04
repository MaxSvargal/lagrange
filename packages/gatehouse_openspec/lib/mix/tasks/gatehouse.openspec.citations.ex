defmodule Mix.Tasks.Gatehouse.Openspec.Citations do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Shifts open changes' line citations by the diff since each document's commit"
  @moduledoc """
  Maps each line citation of an open change's `proposal.md` and `design.md`
  through `git diff -U0` from the last commit that touched the document to
  the working tree (`HEAD` and any uncommitted edit), and prints each it
  shifts and each it leaves: inside a changed hunk (it needs a reader), on
  a path missing at that commit or now, or in a document with uncommitted
  edits.
  `--write` applies the shifts.

      mix gatehouse.openspec.citations --remap [--write]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _, _} = OptionParser.parse(argv, strict: [remap: :boolean, write: :boolean])
    if !opts[:remap], do: Mix.raise("usage: mix gatehouse.openspec.citations --remap [--write]")
    root = Gatehouse.Config.root()

    for {doc, text, notes} <- Gatehouse.OpenSpec.Citations.remap(root) do
      for note <- notes, do: Mix.shell().info(note)
      if opts[:write], do: write(Path.join(root, doc), text)
    end
  end

  defp write(path, text) do
    if File.read!(path) != text, do: File.write!(path, text)
  end
end
