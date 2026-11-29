defmodule Mix.Tasks.Lagrange.Gen.StewardRule do
  @shortdoc "Writes a steward policy entry with its trigger and test"
  @moduledoc """
  Writes a steward policy entry with its trigger and test (`Ops.Gen`): ids come from
  `mix gatehouse.openspec.id_next`, every test stub fails until its body is
  written, and what is left to write is printed. An existing file is never
  overwritten.

      mix lagrange.gen.steward_rule NAME --action ACTION --change CHANGE
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv), do: Ops.Gen.cli("steward_rule", argv)
end
