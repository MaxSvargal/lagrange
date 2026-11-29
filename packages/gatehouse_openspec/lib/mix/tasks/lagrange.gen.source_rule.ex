defmodule Mix.Tasks.Lagrange.Gen.SourceRule do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Writes a source rule with its fixture test"
  @moduledoc """
  Writes a source rule with its fixture test (`Gatehouse.OpenSpec.Gen`): ids come from
  `mix gatehouse.openspec.id_next`, every test stub fails until its body is
  written, and what is left to write is printed. An existing file is never
  overwritten.

      mix lagrange.gen.source_rule NAME --change CHANGE
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Gatehouse.OpenSpec.Gen.cli("source_rule", argv)
end
