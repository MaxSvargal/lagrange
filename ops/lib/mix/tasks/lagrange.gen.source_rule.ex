defmodule Mix.Tasks.Lagrange.Gen.SourceRule do
  @shortdoc "Writes a source rule with its fixture test"
  @moduledoc """
  Writes a source rule with its fixture test (`Ops.Gen`): ids come from
  `mix gatehouse.openspec.id_next`, every test stub fails until its body is
  written, and what is left to write is printed. An existing file is never
  overwritten.

      mix lagrange.gen.source_rule NAME --change CHANGE
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Ops.Gen.cli("source_rule", argv)
end
